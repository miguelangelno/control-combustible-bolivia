#!/usr/bin/env bash
# =====================================================================
#  db/pruebas/seguridad.sh - Verificación ejecutable de los controles de
#  seguridad dentro de la base. Cada prueba intenta realmente la acción
#  y compara con el resultado esperado (permitido o error ORA concreto).
#
#  Uso (desde el host):
#     docker compose exec oracle bash /opt/proyecto/db/pruebas/seguridad.sh
#
#  No altera datos: las escrituras se rechazan o se revierten. Crea una
#  cuenta temporal TST_SEGURIDAD (que elimina al terminar). No imprime
#  contraseñas. Código de salida 0 solo si todo es CONFORME.
# =====================================================================
source /opt/proyecto/bin/comun.sh
# shellcheck disable=SC1090
source "$SECRETOS"

TMPU="TST_SEGURIDAD"
CLAVE_TMP="Zq7#kw$(tr -dc 'a-z' < /dev/urandom | head -c 8 || true)WX42_$(tr -dc 'a-z' < /dev/urandom | head -c 4 || true)"

credencial() {
    case "$1" in
        app)    printf 'app_combustible/"%s"' "$PWD_APP" ;;
        dash)   printf 'dash_lector/"%s"' "$PWD_DASH" ;;
        mon)    printf 'mon_monitor/"%s"' "$PWD_MON" ;;
        aud)    printf 'aud_lector/"%s"' "$PWD_AUD" ;;
        ope)    printf 'ope_estacion01/"%s"' "$PWD_OPE" ;;
        secadm) printf 'sec_auditadmin/"%s"' "$PWD_SECADM" ;;
        dba)    printf 'dba_admin/"%s"' "$PWD_DBA" ;;
        dueno)  printf 'dba_admin[combustible]/"%s"' "$PWD_DBA" ;;
        tmp)    printf '%s/"%s"' "$TMPU" "$CLAVE_TMP" ;;
        malo)   printf '%s/"Clave_incorrecta_9#Zz"' "$TMPU" ;;
    esac
}

# $1 = clave de credencial; SQL por la entrada estándar. Devuelve la salida.
sesion() {
    {
        echo "SET HEADING OFF FEEDBACK OFF PAGESIZE 0 VERIFY OFF LINESIZE 200 TRIMSPOOL ON DEFINE OFF"
        printf 'CONNECT %s@%s\n' "$(credencial "$1")" "$CONEXION"
        cat
        echo "ROLLBACK;"
        echo "EXIT"
    } | sqlplus -s -L /nolog 2>&1 | grep -v '^Help: ' || true
}

TOTAL=0; FALLOS=0
anotar() {   # $1 = id, $2 = control, $3 = esperado, $4 = obtenido, $5 = 0 conforme
    TOTAL=$((TOTAL + 1))
    local r="CONFORME"
    if [[ "$5" != "0" ]]; then r="NO CONFORME"; FALLOS=$((FALLOS + 1)); fi
    printf '%-5s | %-11s | %-66s | esperado: %-26s | obtenido: %s\n' "$1" "$r" "$2" "$3" "$4"
}
primer_error() { grep -oE '(ORA|PLS|SP2)-[0-9]+' <<<"$1" | head -n 1 || true; }

debe_fallar() {   # id, control, credencial, SQL, regex de códigos admitidos
    local salida codigo
    salida="$(sesion "$3" <<<"$4")"
    codigo="$(primer_error "$salida")"
    if [[ -n "$codigo" && "$codigo" =~ ^($5)$ ]]; then anotar "$1" "$2" "rechazo ($5)" "$codigo" 0
    else anotar "$1" "$2" "rechazo ($5)" "${codigo:-sin error}" 1; fi
}
debe_valer() {    # id, control, credencial, SQL, valor esperado
    local salida valor
    salida="$(sesion "$3" <<<"$4")"
    valor="$(tr -d '[:space:]' <<<"$salida")"
    if [[ "$valor" == "$5" ]]; then anotar "$1" "$2" "$5" "$valor" 0
    else anotar "$1" "$2" "$5" "$(primer_error "$salida")${valor:0:60}" 1; fi
}
sistema() {       # id, control, consulta como SYSDBA en el PDB, valor esperado
    local valor
    valor="$(valor_pdb "$3")"
    if [[ "$valor" == "$4" ]]; then anotar "$1" "$2" "$4" "$valor" 0; else anotar "$1" "$2" "$4" "${valor:0:60}" 1; fi
}

borrar_tmp() {
    sql_pdb > /dev/null 2>&1 <<SQL || true
WHENEVER SQLERROR CONTINUE
DROP USER ${TMPU} CASCADE;
SQL
}
trap 'borrar_tmp; limpiar_parfile' EXIT
borrar_tmp
INICIO_PRUEBA="$(valor_pdb "SELECT TO_CHAR(SYSTIMESTAMP,'YYYY-MM-DD\"T\"HH24:MI:SS.FF6') FROM dual;")"

echo "Verificación de seguridad - $(date '+%Y-%m-%d %H:%M:%S') - PDB ${PDB}"
echo
echo "== Gestión de usuarios, roles y mínimo privilegio"
DENEGADO="ORA-00942|ORA-01031|ORA-41900|ORA-06550|PLS-00201"
sistema S01 "El esquema propietario no tiene contraseña (schema-only)" \
    "SELECT authentication_type FROM dba_users WHERE username='COMBUSTIBLE';" "NONE"
sistema S02 "Ningún rol ni cuenta tiene DML directo sobre tablas del esquema" \
    "SELECT COUNT(*) FROM dba_tab_privs WHERE owner='COMBUSTIBLE' AND privilege IN ('INSERT','UPDATE','DELETE','ALTER');" "0"
debe_fallar S03 "Aplicación: no puede leer la tabla PERSONA (datos personales)" app \
    "SELECT COUNT(*) FROM combustible.persona;" "$DENEGADO"
debe_fallar S04 "Aplicación: no puede modificar cargas con SQL directo" app \
    "UPDATE combustible.transaccion_carga SET litros_total = 1 WHERE ROWNUM = 1;" "$DENEGADO"
debe_fallar S05 "Aplicación: no puede eliminar objetos" app \
    "DROP TABLE combustible.transaccion_carga;" "$DENEGADO"
debe_valer  S06 "Dashboard: puede consultar indicadores" dash \
    "SELECT CASE WHEN COUNT(*) > 0 THEN 'SI' ELSE 'NO' END FROM combustible.v_balance_tanque;" "SI"
debe_fallar S07 "Dashboard: no puede escribir" dash \
    "INSERT INTO combustible.regla_negocio (codigo) VALUES ('X');" "$DENEGADO"
debe_fallar S08 "Dashboard: no accede a datos personales identificables" dash \
    "SELECT COUNT(*) FROM combustible.v_persona_protegida;" "$DENEGADO"
debe_fallar S09 "Operador: no puede consultar las transacciones completas" ope \
    "SELECT COUNT(*) FROM combustible.transaccion_carga;" "$DENEGADO"
debe_fallar S10 "Operador: no puede suplantar a un usuario fijando el contexto" ope \
    "BEGIN combustible.pkg_contexto.pr_limpiar; END;
/" "$DENEGADO"
debe_fallar S11 "Monitoreo: ve vistas de rendimiento pero no datos del negocio" mon \
    "SELECT COUNT(*) FROM combustible.transaccion_carga;" "$DENEGADO"
debe_fallar S12 "Administrador de auditoría: no tiene acceso a los datos" secadm \
    "SELECT COUNT(*) FROM combustible.persona;" "$DENEGADO"

echo
echo "== Autenticación y política de contraseñas"
sql_pdb > /dev/null <<SQL
CREATE USER ${TMPU} IDENTIFIED BY "${CLAVE_TMP}" PROFILE pf_comb_personal;
GRANT CREATE SESSION TO ${TMPU};
SQL
debe_fallar S13 "Se rechaza una contraseña débil (función de verificación)" dba \
    "ALTER USER ${TMPU} IDENTIFIED BY \"abc123\";" "ORA-28003|ORA-20000"
for _ in 1 2 3 4 5; do sesion malo <<<"SELECT 1 FROM dual;" > /dev/null; done
debe_fallar S14 "La cuenta se bloquea tras 5 intentos fallidos" tmp \
    "SELECT 1 FROM dual;" "ORA-28000"
sistema S15 "No hay cuentas abiertas con contraseña por omisión" \
    "SELECT COUNT(*) FROM dba_users_with_defpwd d JOIN dba_users u ON u.username=d.username WHERE u.account_status='OPEN';" "0"
sistema S16 "SYSTEM y PDBADMIN bloqueadas en el PDB" \
    "SELECT COUNT(*) FROM dba_users WHERE username IN ('SYSTEM','PDBADMIN') AND account_status LIKE '%LOCKED%';" "2"

echo
echo "== Endurecimiento de la instancia y la red"
sistema S17 "PUBLIC sin EXECUTE sobre paquetes de red y sistema de archivos" \
    "SELECT COUNT(*) FROM dba_tab_privs WHERE grantee='PUBLIC' AND owner='SYS' AND privilege='EXECUTE' AND table_name IN ('UTL_TCP','UTL_SMTP','UTL_HTTP','UTL_INADDR','UTL_FILE','DBMS_LDAP','HTTPURITYPE','DBMS_SCHEDULER','DBMS_SQL');" "0"
sistema S18 "Parámetros CIS: sql92_security, sin banner, sin cripto débil" \
    "SELECT COUNT(*) FROM v\$parameter WHERE (name='sql92_security' AND value='TRUE') OR (name='sec_return_server_release_banner' AND value='FALSE') OR (name='allow_weak_crypto' AND value='FALSE');" "3"
RED="${ORACLE_BASE:-/opt/oracle}/oradata/dbconfig/${ORACLE_SID:-FREE}/sqlnet.ora"
if grep -qi '^TCP.VALIDNODE_CHECKING *= *YES' "$RED" && grep -qi '^TCP.INVITED_NODES' "$RED"; then
    anotar S19 "El listener solo admite nodos de la red interna (sqlnet.ora)" "lista activa" "$(grep -i '^TCP.INVITED_NODES' "$RED" | tr -d ' ' | cut -d= -f2)" 0
else
    anotar S19 "El listener solo admite nodos de la red interna (sqlnet.ora)" "lista activa" "no configurada" 1
fi
sistema S20 "Base en modo ARCHIVELOG (recuperación a un punto en el tiempo)" \
    "SELECT log_mode FROM v\$database;" "ARCHIVELOG"

echo
echo "== Protección de la auditoría y de la bitácora"
sistema S21 "Políticas de auditoría del proyecto habilitadas" \
    "SELECT COUNT(DISTINCT policy_name) FROM audit_unified_enabled_policies WHERE policy_name LIKE 'POL\\_COMB\\_%' ESCAPE '\\';" "8"
debe_fallar S22 "Ni siquiera el DBA puede borrar la auditoría unificada" dba \
    "DELETE FROM audsys.aud\$unified;" "ORA-46385|ORA-01031|ORA-41900|ORA-00942"
debe_fallar S23 "El lector de auditoría no puede depurar registros" aud \
    "BEGIN DBMS_AUDIT_MGMT.CLEAN_AUDIT_TRAIL(DBMS_AUDIT_MGMT.AUDIT_TRAIL_UNIFIED, FALSE); END;
/" "$DENEGADO|ORA-46258|ORA-46248"
debe_fallar S24 "El operador no puede desactivar políticas de auditoría" ope \
    "NOAUDIT POLICY pol_comb_dml_critico;" "$DENEGADO"
debe_fallar S25 "La bitácora funcional rechaza UPDATE incluso al dueño" dueno \
    "UPDATE auditoria_operacion SET usuario_bd = 'X' WHERE ROWNUM = 1;" "ORA-20[0-9]{3}"
debe_fallar S26 "La bitácora funcional rechaza DELETE incluso al dueño" dueno \
    "DELETE FROM auditoria_operacion WHERE ROWNUM = 1;" "ORA-20[0-9]{3}"

# Riesgo residual: el rol DBA de Oracle incluye AUDIT SYSTEM, por lo que un DBA
# PUEDE desactivar una política. Control compensatorio: NOAUDIT se audita de
# forma obligatoria y ese registro no puede eliminarse. Aquí se comprueba.
sesion dba > /dev/null <<'SQL'
NOAUDIT POLICY pol_comb_esquema_ddl;
AUDIT POLICY pol_comb_esquema_ddl;
SQL
sleep 2
debe_valer  S27 "Si el DBA desactiva una política, queda registrado (compensatorio)" aud     "SELECT CASE WHEN COUNT(*) > 0 THEN 'SI' ELSE 'NO' END FROM unified_audit_trail WHERE dbusername = 'DBA_ADMIN' AND action_name = 'NOAUDIT' AND event_timestamp >= TO_TIMESTAMP('${INICIO_PRUEBA}','YYYY-MM-DD\"T\"HH24:MI:SS.FF6');" "SI"
sistema S28 "La política quedó habilitada nuevamente"     "SELECT COUNT(DISTINCT policy_name) FROM audit_unified_enabled_policies WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\';" "8"

echo
echo "== Integridad: se impiden operaciones inconsistentes"
debe_fallar S29 "No se pueden eliminar cargas registradas (ni el dueño)" dueno \
    "DELETE FROM transaccion_carga WHERE ROWNUM = 1;" "ORA-20[0-9]{3}|ORA-02292"
debe_fallar S30 "No se pueden alterar los litros de una carga registrada" dueno \
    "UPDATE transaccion_carga SET litros_total = litros_total + 1 WHERE ROWNUM = 1;" "ORA-20[0-9]{3}"

echo
echo "== Registro de auditoría de las pruebas anteriores"
sleep 2
FILTRO="event_timestamp >= TO_TIMESTAMP('${INICIO_PRUEBA}','YYYY-MM-DD\"T\"HH24:MI:SS.FF6')"
debe_valer  S31 "Los intentos de ingreso fallidos quedaron registrados" aud \
    "SELECT CASE WHEN COUNT(*) >= 5 THEN 'SI' ELSE 'NO(' || COUNT(*) || ')' END FROM unified_audit_trail WHERE dbusername = '${TMPU}' AND action_name = 'LOGON' AND return_code = 1017 AND ${FILTRO};" "SI"
debe_valer  S32 "La creación de la cuenta temporal y su GRANT quedaron registrados" aud \
    "SELECT CASE WHEN COUNT(DISTINCT action_name) >= 2 THEN 'SI' ELSE 'NO' END FROM unified_audit_trail WHERE action_name IN ('CREATE USER','GRANT') AND ${FILTRO};" "SI"
debe_valer  S33 "Los accesos rechazados quedaron registrados con su código" aud \
    "SELECT CASE WHEN COUNT(*) > 0 THEN 'SI' ELSE 'NO' END FROM unified_audit_trail WHERE dbusername = 'APP_COMBUSTIBLE' AND return_code <> 0 AND object_schema = 'COMBUSTIBLE' AND ${FILTRO};" "SI"

echo
echo "TOTAL: ${TOTAL} pruebas, ${FALLOS} no conformes"
[[ "$FALLOS" -eq 0 ]]
