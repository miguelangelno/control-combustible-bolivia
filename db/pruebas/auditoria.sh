#!/usr/bin/env bash
# =====================================================================
#  db/pruebas/auditoria.sh - Evidencias de auditoría (sección 3.10).
#  Genera un evento de cada tipo exigido y a continuación lo localiza en
#  la auditoría unificada con la cuenta de solo lectura AUD_LECTOR,
#  mostrando QUIÉN, CUÁNDO, SOBRE QUÉ OBJETO y QUÉ OPERACIÓN.
#
#  Uso (desde el host):
#     docker compose exec oracle bash /opt/proyecto/db/pruebas/auditoria.sh
#
#  No deja cambios en los datos (las escrituras se revierten y los objetos
#  temporales se eliminan). No imprime contraseñas.
# =====================================================================
source /opt/proyecto/bin/comun.sh
# shellcheck disable=SC1090
source "$SECRETOS"

credencial() {
    case "$1" in
        dash)  printf 'dash_lector/"%s"' "$PWD_DASH" ;;
        ope)   printf 'ope_estacion01/"%s"' "$PWD_OPE" ;;
        malo)  printf 'ope_estacion01/"Clave_incorrecta_9#Zz"' ;;
        aud)   printf 'aud_lector/"%s"' "$PWD_AUD" ;;
        dba)   printf 'dba_admin/"%s"' "$PWD_DBA" ;;
        dueno) printf 'dba_admin[combustible]/"%s"' "$PWD_DBA" ;;
    esac
}
sesion() {   # $1 = credencial; $2 = identificador de cliente; SQL por stdin
    {
        echo "SET DEFINE OFF FEEDBACK OFF VERIFY OFF SERVEROUTPUT OFF"
        printf 'CONNECT %s@%s\n' "$(credencial "$1")" "$CONEXION"
        [[ -n "${2:-}" ]] && printf "EXEC DBMS_SESSION.SET_IDENTIFIER('%s')\n" "$2"
        cat
        echo "ROLLBACK;"
        echo "EXIT"
    } | sqlplus -s -L /nolog 2>&1 | grep -v '^Help: ' || true
}

INICIO="$(valor_pdb "SELECT TO_CHAR(SYSTIMESTAMP,'YYYY-MM-DD\"T\"HH24:MI:SS.FF6') FROM dual;")"
MARCA="evidencia.auditoria"

echo "Evidencias de auditoría - $(date '+%Y-%m-%d %H:%M:%S') - PDB ${PDB}"
echo
echo ">> Generando eventos"
echo "   1. Inicio y cierre de sesión (DASH_LECTOR)"
sesion dash "" > /dev/null <<<"SELECT 1 FROM dual;"
echo "   2. Intento de autenticación fallido (OPE_ESTACION01) y acceso correcto posterior"
sesion malo "" > /dev/null <<<"SELECT 1 FROM dual;"
sesion ope  "" > /dev/null <<<"SELECT 1 FROM dual;"
echo "   3. Inserción, actualización y eliminación sobre tablas críticas (se revierten)"
sesion dueno "$MARCA" > /dev/null <<'SQL'
INSERT INTO surtidor (id_sucursal, numero, tipo_combustible)
SELECT MIN(id_sucursal), 99, 'GASOLINA' FROM sucursal;
UPDATE surtidor SET activo = 0 WHERE numero = 99;
DELETE FROM surtidor WHERE numero = 99;
ROLLBACK;
SQL
echo "   4. Cambio de estructura (tabla temporal de evidencia)"
sesion dueno "$MARCA" > /dev/null <<'SQL'
CREATE TABLE evd_auditoria (x NUMBER);
ALTER TABLE evd_auditoria ADD (y NUMBER);
DROP TABLE evd_auditoria PURGE;
SQL
echo "   5. Alta de usuario, asignación y retiro de privilegios, baja"
sesion dba "$MARCA" > /dev/null <<'SQL'
CREATE USER tst_auditoria NO AUTHENTICATION;
GRANT CREATE SESSION TO tst_auditoria;
REVOKE CREATE SESSION FROM tst_auditoria;
DROP USER tst_auditoria;
SQL
echo "   6. Actividad administrativa (cambio de perfil de contraseñas, sin variar valores)"
sesion dba "$MARCA" > /dev/null <<'SQL'
ALTER PROFILE pf_comb_personal LIMIT PASSWORD_REUSE_MAX 12;
SQL
echo "   7. Acceso a información sensible (cuentas de la aplicación)"
sesion aud "$MARCA" > /dev/null <<<"SELECT COUNT(*) FROM combustible.v_usuario_sistema;"
sleep 3

consultar() {   # $1 = título, $2 = filtro adicional
    echo
    echo "== $1"
    sesion aud "" <<SQL
SET FEEDBACK ON HEADING ON PAGESIZE 100 LINESIZE 190 TRIMSPOOL ON TAB OFF
COLUMN cuando   FORMAT A12
COLUMN quien    FORMAT A30
COLUMN cliente  FORMAT A20
COLUMN accion   FORMAT A14
COLUMN objeto   FORMAT A32
COLUMN rc       FORMAT 99999
COLUMN politica FORMAT A34
COLUMN equipo   FORMAT A12
SELECT TO_CHAR(event_timestamp, 'HH24:MI:SS.FF2') AS cuando,
       dbusername || CASE WHEN dbproxy_username IS NOT NULL THEN ' (vía ' || dbproxy_username || ')' END AS quien,
       client_identifier AS cliente, action_name AS accion,
       CASE WHEN object_name IS NOT NULL THEN object_schema || '.' || object_name
            ELSE SUBSTR(target_user, 1, 32) END AS objeto,
       return_code AS rc, SUBSTR(unified_audit_policies, 1, 34) AS politica,
       SUBSTR(userhost, 1, 12) AS equipo
  FROM unified_audit_trail
 WHERE event_timestamp >= TO_TIMESTAMP('${INICIO}', 'YYYY-MM-DD"T"HH24:MI:SS.FF6')
   AND $2
 ORDER BY event_timestamp
 FETCH FIRST 20 ROWS ONLY;
SQL
}

consultar "1-2. Sesiones e intentos fallidos (rc 1017 = credencial inválida)" \
    "action_name IN ('LOGON','LOGOFF') AND dbusername IN ('DASH_LECTOR','OPE_ESTACION01')"
consultar "3. INSERT / UPDATE / DELETE sobre tablas críticas" \
    "object_schema = 'COMBUSTIBLE' AND object_name = 'SURTIDOR' AND action_name IN ('INSERT','UPDATE','DELETE')"
consultar "4. Cambios de estructura" \
    "object_name = 'EVD_AUDITORIA'"
consultar "5. Usuarios y privilegios" \
    "dbusername = 'DBA_ADMIN' AND action_name IN ('CREATE USER','DROP USER','GRANT','REVOKE')"
consultar "6. Actividad administrativa" \
    "action_name = 'ALTER PROFILE'"
consultar "7. Acceso a información sensible" \
    "object_name = 'V_USUARIO_SISTEMA' AND dbusername = 'AUD_LECTOR'"

echo
echo "== Sentencia completa registrada (ejemplo: la inserción del punto 3)"
sesion aud "" <<SQL
SET HEADING OFF FEEDBACK OFF LONG 400 LINESIZE 120
SELECT sql_text FROM unified_audit_trail
 WHERE event_timestamp >= TO_TIMESTAMP('${INICIO}', 'YYYY-MM-DD"T"HH24:MI:SS.FF6')
   AND object_name = 'SURTIDOR' AND action_name = 'INSERT' FETCH FIRST 1 ROW ONLY;
SQL

echo
echo "== Bitácora funcional (qué fila cambió y con qué valores)"
sesion aud "" <<'SQL'
SET FEEDBACK ON HEADING ON PAGESIZE 50 LINESIZE 190 TRIMSPOOL ON TAB OFF
COLUMN cuando      FORMAT A18
COLUMN tabla       FORMAT A20
COLUMN registro    FORMAT A9
COLUMN operacion   FORMAT A9
COLUMN usuario_bd  FORMAT A26
COLUMN usuario_app FORMAT A18
SELECT TO_CHAR(fecha_hora, 'DD/MM HH24:MI:SS') AS cuando, tabla_afectada AS tabla,
       id_registro AS registro, operacion, usuario_bd, usuario_app
  FROM combustible.v_auditoria_operacion
 ORDER BY id_auditoria DESC FETCH FIRST 8 ROWS ONLY;
SQL

echo
echo "== Volumen de la auditoría por política (histórico completo)"
sesion aud "" <<'SQL'
SET FEEDBACK ON HEADING ON PAGESIZE 50 LINESIZE 120 TRIMSPOOL ON TAB OFF
COLUMN politica FORMAT A60
SELECT unified_audit_policies AS politica, COUNT(*) AS eventos,
       COUNT(CASE WHEN return_code <> 0 THEN 1 END) AS fallidos
  FROM unified_audit_trail
 WHERE unified_audit_policies IS NOT NULL
 GROUP BY unified_audit_policies
 ORDER BY eventos DESC FETCH FIRST 12 ROWS ONLY;
SQL
echo
echo "La protección de estos registros se verifica en db/pruebas/seguridad.sh (S22-S28)."
