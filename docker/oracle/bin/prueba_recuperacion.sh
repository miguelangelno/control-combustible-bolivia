#!/usr/bin/env bash
# =====================================================================
#  prueba_recuperacion.sh - Demostración y verificación automática de la
#  recuperación de información. No modifica los datos productivos: los
#  errores se provocan en una copia y en un tablespace de ensayo.
#
#  Uso (desde el host):
#     docker compose exec oracle /opt/proyecto/bin/prueba_recuperacion.sh
#
#  Escenarios:
#     R1  Respaldo lógico y restauración en un esquema de recuperación
#     R2  UPDATE erróneo      -> reparación con Flashback Query
#     R3  DELETE masivo       -> FLASHBACK TABLE a un SCN anterior
#     R4  DROP TABLE          -> FLASHBACK TABLE ... TO BEFORE DROP
#     R5  Pérdida de datafile -> RMAN restore + recover sin pérdida
#  Código de salida 0 solo si todos los escenarios resultan CONFORMES.
# =====================================================================
source "$(dirname "$0")/comun.sh"

BIN="$(dirname "$0")"
REC="COMB_REC"
TS="TS_PRUEBA_REC"
INFORME="${DIR_LOGS}/prueba_recuperacion_$(sello).log"
exec > >(tee -a "$INFORME") 2>&1

FALLOS=0
escenario() { printf '\n---- %s\n' "$*"; }
comprobar() {   # $1 = descripción, $2 = esperado, $3 = obtenido
    if [[ "$2" == "$3" ]]; then
        printf '   CONFORME     %-52s esperado=%s obtenido=%s\n' "$1" "$2" "$3"
    else
        printf '   NO CONFORME  %-52s esperado=%s obtenido=%s\n' "$1" "$2" "$3"
        FALLOS=$((FALLOS + 1))
    fi
}

limpieza_final() {
    limpiar_parfile
    sql_pdb > /dev/null 2>&1 <<SQL || true
WHENEVER SQLERROR CONTINUE
DROP TABLESPACE ${TS} INCLUDING CONTENTS AND DATAFILES;
DROP USER ${REC} CASCADE;
SQL
}
trap limpieza_final EXIT

# --------------------------------------------------------------------
escenario "R1  Respaldo lógico (Data Pump) y restauración verificada"
"${BIN}/respaldo_logico.sh"
DUMP="$(cd "$DIR_DATAPUMP" && ls -1 comb_*.dmp | sort | tail -n 1)"
SCN="$(cat "${DIR_DATAPUMP}/${DUMP%.dmp}.scn")"
"${BIN}/restaurar_logico.sh" --archivo "$DUMP" --reemplazar

# Compara cada tabla de la copia con la producción en el SCN del respaldo
COMPARACION="$(sql_pdb <<SQL | sed '/^[[:space:]]*$/d' | tail -n 1
DECLARE
    v_origen NUMBER; v_copia NUMBER; v_tablas PLS_INTEGER := 0;
    v_distintas PLS_INTEGER := 0; v_filas NUMBER := 0;
BEGIN
    FOR t IN (SELECT table_name FROM dba_tables
               WHERE owner = '${ESQUEMA}'
                 AND table_name NOT IN (SELECT mview_name FROM dba_mviews WHERE owner = '${ESQUEMA}')
               ORDER BY table_name) LOOP
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ${ESQUEMA}.' || t.table_name || ' AS OF SCN ${SCN}' INTO v_origen;
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ${REC}.' || t.table_name INTO v_copia;
        v_tablas := v_tablas + 1;
        v_filas := v_filas + v_copia;
        IF v_origen <> v_copia THEN v_distintas := v_distintas + 1; END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(v_tablas || ' ' || v_distintas || ' ' || v_filas);
END;
/
SQL
)"
read -r TABLAS DISTINTAS FILAS <<<"$COMPARACION"
echo "   Filas restauradas en total: ${FILAS}"
comprobar "Tablas del modelo restauradas" 23 "$TABLAS"
comprobar "Tablas con diferencia de filas respecto al SCN" 0 "$DISTINTAS"
comprobar "Litros totales (copia = producción en el SCN)" \
    "$(valor_pdb "SELECT SUM(litros_total) FROM ${ESQUEMA}.transaccion_carga AS OF SCN ${SCN};")" \
    "$(valor_pdb "SELECT SUM(litros_total) FROM ${REC}.transaccion_carga;")"

sql_pdb <<SQL
ALTER TABLE ${REC}.medicion_tanque ENABLE ROW MOVEMENT;
SQL
sleep 5
FILAS_MED="$(valor_pdb "SELECT COUNT(*) FROM ${REC}.medicion_tanque;")"
SUMA_MED="$(valor_pdb "SELECT SUM(litros_medidos) FROM ${REC}.medicion_tanque;")"

# --------------------------------------------------------------------
escenario "R2  UPDATE erróneo y reparación con Flashback Query"
SCN="$(valor_pdb 'SELECT current_scn FROM v$database;')"
sql_pdb <<SQL
UPDATE ${REC}.medicion_tanque SET litros_medidos = 0;
COMMIT;
SQL
comprobar "Error provocado: suma de litros medidos" 0 "$(valor_pdb "SELECT SUM(litros_medidos) FROM ${REC}.medicion_tanque;")"
sql_pdb <<SQL
MERGE INTO ${REC}.medicion_tanque actual
USING (SELECT id_medicion, litros_medidos FROM ${REC}.medicion_tanque AS OF SCN ${SCN}) antes
   ON (actual.id_medicion = antes.id_medicion)
 WHEN MATCHED THEN UPDATE SET actual.litros_medidos = antes.litros_medidos;
COMMIT;
SQL
comprobar "Suma de litros medidos recuperada" "$SUMA_MED" "$(valor_pdb "SELECT SUM(litros_medidos) FROM ${REC}.medicion_tanque;")"

# --------------------------------------------------------------------
escenario "R3  DELETE masivo y FLASHBACK TABLE a un SCN"
SCN="$(valor_pdb 'SELECT current_scn FROM v$database;')"
sql_pdb <<SQL
DELETE FROM ${REC}.medicion_tanque;
COMMIT;
SQL
comprobar "Error provocado: filas tras el DELETE" 0 "$(valor_pdb "SELECT COUNT(*) FROM ${REC}.medicion_tanque;")"
sql_pdb <<SQL
FLASHBACK TABLE ${REC}.medicion_tanque TO SCN ${SCN};
SQL
comprobar "Filas recuperadas con FLASHBACK TABLE" "$FILAS_MED" "$(valor_pdb "SELECT COUNT(*) FROM ${REC}.medicion_tanque;")"

# --------------------------------------------------------------------
escenario "R4  DROP TABLE y recuperación desde la papelera (recycle bin)"
sql_pdb <<SQL
DROP TABLE ${REC}.medicion_tanque;
SQL
comprobar "Error provocado: la tabla ya no existe" 0 \
    "$(valor_pdb "SELECT COUNT(*) FROM dba_tables WHERE owner = '${REC}' AND table_name = 'MEDICION_TANQUE';")"
sql_pdb <<SQL
FLASHBACK TABLE ${REC}.medicion_tanque TO BEFORE DROP;
SQL
comprobar "Filas recuperadas con TO BEFORE DROP" "$FILAS_MED" "$(valor_pdb "SELECT COUNT(*) FROM ${REC}.medicion_tanque;")"

# --------------------------------------------------------------------
escenario "R5  Pérdida física de un datafile y recuperación con RMAN"
DIR_DATOS="$(valor_pdb "SELECT SUBSTR(file_name, 1, INSTR(file_name, '/', -1) - 1) FROM dba_data_files WHERE tablespace_name = 'SYSTEM' AND ROWNUM = 1;")"
ARCHIVO="${DIR_DATOS}/ts_prueba_rec01.dbf"
sql_pdb <<SQL
CREATE TABLESPACE ${TS} DATAFILE '${ARCHIVO}' SIZE 10M REUSE;
ALTER USER ${REC} QUOTA UNLIMITED ON ${TS};
CREATE TABLE ${REC}.prueba_medio (id NUMBER, momento VARCHAR2(20)) TABLESPACE ${TS};
INSERT INTO ${REC}.prueba_medio SELECT level, 'ANTES_RESPALDO' FROM dual CONNECT BY level <= 1000;
COMMIT;
SQL
ejecutar_rman "${DIR_LOGS}/rman_prueba_respaldo_$(sello).log" <<RMAN
BACKUP TABLESPACE ${PDB}:${TS} FORMAT '${DIR_RMAN}/prueba_%U.bkp' TAG 'PRUEBA_REC';
RMAN
echo "   Respaldo RMAN del tablespace de ensayo realizado"
sql_pdb <<SQL
INSERT INTO ${REC}.prueba_medio SELECT 1000 + level, 'DESPUES_RESPALDO' FROM dual CONNECT BY level <= 500;
COMMIT;
SQL
sql_raiz <<'SQL'
ALTER SYSTEM ARCHIVE LOG CURRENT;
SQL
sql_pdb <<SQL
ALTER TABLESPACE ${TS} OFFLINE IMMEDIATE;
SQL
rm -f "$ARCHIVO"
comprobar "Desastre provocado: datafile eliminado del disco" "no" "$([[ -e "$ARCHIVO" ]] && echo si || echo no)"

INICIO=$SECONDS
ejecutar_rman "${DIR_LOGS}/rman_prueba_restauracion_$(sello).log" <<RMAN
RESTORE TABLESPACE ${PDB}:${TS};
RECOVER TABLESPACE ${PDB}:${TS};
RMAN
sql_pdb <<SQL
ALTER TABLESPACE ${TS} ONLINE;
SQL
echo "   Tiempo de restauración y recuperación: $((SECONDS - INICIO)) s"
comprobar "Datafile restaurado" "si" "$([[ -e "$ARCHIVO" ]] && echo si || echo no)"
comprobar "Filas anteriores al respaldo" 1000 "$(valor_pdb "SELECT COUNT(*) FROM ${REC}.prueba_medio WHERE momento = 'ANTES_RESPALDO';")"
comprobar "Filas posteriores al respaldo (recuperadas por redo)" 500 "$(valor_pdb "SELECT COUNT(*) FROM ${REC}.prueba_medio WHERE momento = 'DESPUES_RESPALDO';")"

# El respaldo de ensayo se borra pieza por pieza: en 26ai Free se observó que
# DELETE BACKUP TAG puede fallar con el error interno RMAN-00600 [8534].
BORRADO="$(sql_raiz <<'SQL'
SELECT 'DELETE NOPROMPT BACKUPPIECE ''' || handle || ''';' FROM v$backup_piece WHERE tag = 'PRUEBA_REC' AND status = 'A';
SQL
)"
ejecutar_rman "${DIR_LOGS}/rman_prueba_limpieza_$(sello).log" <<<"$BORRADO"
comprobar "Respaldo de ensayo eliminado" 0 "$(sql_raiz <<'SQL' | tr -d '[:space:]'
SELECT COUNT(*) FROM v$backup_piece WHERE tag = 'PRUEBA_REC' AND status = 'A';
SQL
)"

printf '\n==================================================================\n'
if [[ "$FALLOS" -eq 0 ]]; then
    registrar "PRUEBA DE RECUPERACIÓN CONFORME (informe: ${INFORME})"
else
    registrar "PRUEBA DE RECUPERACIÓN CON ${FALLOS} FALLO(S) (informe: ${INFORME})"
    exit 1
fi
