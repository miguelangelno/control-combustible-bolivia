#!/usr/bin/env bash
# =====================================================================
#  db/instalar.sh - Instalación / reconstrucción COMPLETA de la base
#
#  Se ejecuta DENTRO del contenedor Oracle (tiene SQL*Plus y los secretos):
#     docker compose exec oracle bash /opt/proyecto/db/instalar.sh --reconstruir
#
#  Opciones:
#     --reconstruir   elimina todos los objetos del proyecto y vuelve a
#                     crearlos desde cero (estructura + datos + seguridad)
#     --sin-reinicio  no reinicia la instancia al final (los parámetros
#                     estáticos quedan pendientes del próximo arranque)
#
#  Orden (cada paso se detiene ante el primer error):
#     00_admin       SYS          tablespaces, perfiles, cuentas, instancia
#     01_estructura  COMBUSTIBLE  las 23 tablas del modelo, índices, comentarios
#     02_logica      COMBUSTIBLE  funciones, paquetes, triggers, vistas, jobs
#     03_datos       COMBUSTIBLE  catálogos, generación sintética, verificación
#     04_seguridad   COMBUSTIBLE / SEC_AUDITADMIN / SYS
#     05_finalizar   COMBUSTIBLE  recompilación y habilitación de jobs
#
#  COMBUSTIBLE no tiene contraseña: se accede por proxy dba_admin[combustible].
#  Las contraseñas se leen de /run/secrets/cuentas_bd.env y se envían a
#  SQL*Plus por la entrada estándar (nunca como argumentos visibles en ps).
# =====================================================================
set -euo pipefail

DB_DIR="$(cd "$(dirname "$0")" && pwd)"
PDB="${ORACLE_PDB:-FREEPDB1}"
SECRETOS="${SECRETOS_BD:-/run/secrets/cuentas_bd.env}"
LOG_DIR="/opt/oracle/backup/logs"
LOG="${LOG_DIR}/instalacion_$(date +%Y%m%d_%H%M%S).log"
CONEXION="//localhost:1521/${PDB}"
# Los scripts están en UTF-8 (tildes, eñes): el cliente debe declararlo o
# SQL*Plus convertiría los caracteres no ASCII al insertarlos.
export NLS_LANG=AMERICAN_AMERICA.AL32UTF8

RECONSTRUIR=0
SIN_REINICIO=0
for opcion in "$@"; do
    case "$opcion" in
        --reconstruir)  RECONSTRUIR=1 ;;
        --sin-reinicio) SIN_REINICIO=1 ;;
        -h|--help)      sed -n '2,27p' "$0"; exit 0 ;;
        *) echo "Opción desconocida: $opcion" >&2; exit 2 ;;
    esac
done

# --------------------------------------------------------------------
# Secretos
# --------------------------------------------------------------------
if [[ ! -r "$SECRETOS" ]]; then
    echo "ERROR: no se puede leer $SECRETOS (ejecute scripts/generar_secretos.sh en el host)." >&2
    exit 1
fi
# shellcheck disable=SC1090
source "$SECRETOS"
for variable in PWD_APP PWD_DASH PWD_MON PWD_AUD PWD_OPE PWD_SECADM PWD_DBA; do
    if [[ -z "${!variable:-}" ]]; then
        echo "ERROR: falta $variable en $SECRETOS" >&2
        exit 1
    fi
done

mkdir -p "$LOG_DIR"
exec > >(tee -a "$LOG") 2>&1

INICIO=$SECONDS
paso() {
    printf '\n==================================================================\n'
    printf ' [%s] %s\n' "$(date '+%H:%M:%S')" "$*"
    printf '==================================================================\n'
}

# Directivas comunes: cualquier error SQL u OS aborta la sesión con código != 0
DIRECTIVAS="WHENEVER OSERROR EXIT FAILURE
WHENEVER SQLERROR EXIT SQL.SQLCODE"
FORMATO="SET ECHO OFF VERIFY OFF FEEDBACK ON TAB OFF TRIMOUT ON
SET SQLBLANKLINES ON LINESIZE 200 PAGESIZE 100 LONG 20000
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED"

# Falla si quedó algún objeto PL/SQL con errores de compilación
VERIFICAR_COMPILACION="SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM user_errors WHERE attribute = 'ERROR';
    IF v_n > 0 THEN
        FOR e IN (SELECT name, type, line, position, text
                    FROM user_errors WHERE attribute = 'ERROR'
                   ORDER BY name, type, sequence) LOOP
            DBMS_OUTPUT.PUT_LINE(e.type || ' ' || e.name || ' (' || e.line || ',' || e.position || '): ' || e.text);
        END LOOP;
        RAISE_APPLICATION_ERROR(-20000, v_n || ' error(es) de compilación.');
    END IF;
END;
/"

ejecutar_sqlplus() {   # stdin = guion completo
    sqlplus -s -L /nolog
}

# $1 = script relativo a db/, $2 = contenedor (PDB | ROOT), $3 = DEFINEs opcionales
como_sys() {
    local script="$1" contenedor="${2:-PDB}" defines="${3:-}"
    paso "SYS@${contenedor}  ${script}"
    {
        echo "$DIRECTIVAS"
        echo "CONNECT / AS SYSDBA"
        [[ "$contenedor" == "PDB" ]] && echo "ALTER SESSION SET CONTAINER = ${PDB};"
        echo "$FORMATO"
        [[ -n "$defines" ]] && echo "$defines"
        echo "@${DB_DIR}/${script}"
        echo "EXIT"
    } | ejecutar_sqlplus
}

# $1 = script, $2 = 1 si debe verificarse la compilación
como_propietario() {
    local script="$1" compilar="${2:-0}"
    paso "COMBUSTIBLE (proxy dba_admin)  ${script}"
    {
        echo "$DIRECTIVAS"
        printf 'CONNECT dba_admin[combustible]/"%s"@%s\n' "$PWD_DBA" "$CONEXION"
        echo "$FORMATO"
        echo "@${DB_DIR}/${script}"
        [[ "$compilar" == "1" ]] && echo "$VERIFICAR_COMPILACION"
        echo "EXIT"
    } | ejecutar_sqlplus
}

como_auditor_admin() {
    local script="$1"
    paso "SEC_AUDITADMIN  ${script}"
    {
        echo "$DIRECTIVAS"
        printf 'CONNECT sec_auditadmin/"%s"@%s\n' "$PWD_SECADM" "$CONEXION"
        echo "$FORMATO"
        echo "@${DB_DIR}/${script}"
        echo "EXIT"
    } | ejecutar_sqlplus
}

consulta_sys() {   # devuelve el resultado de una consulta escalar en el PDB
    sqlplus -s -L /nolog <<SQL | tr -d '[:space:]'
WHENEVER SQLERROR EXIT FAILURE
CONNECT / AS SYSDBA
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 VERIFY OFF
ALTER SESSION SET CONTAINER = ${PDB};
$1
EXIT
SQL
}

# --------------------------------------------------------------------
# Comprobaciones previas
# --------------------------------------------------------------------
paso "Comprobaciones previas"
ESTADO_PDB="$(consulta_sys "SELECT open_mode FROM v\$pdbs WHERE name = '${PDB}';")"
if [[ "$ESTADO_PDB" != *READWRITE* ]]; then
    echo "ERROR: el PDB ${PDB} no está abierto en lectura/escritura (estado: ${ESTADO_PDB})." >&2
    exit 1
fi
TABLAS="$(consulta_sys "SELECT COUNT(*) FROM dba_tables WHERE owner = 'COMBUSTIBLE';")"
echo "PDB ${PDB}: abierto. Tablas existentes del esquema: ${TABLAS}"
if [[ "${TABLAS}" != "0" && "$RECONSTRUIR" -eq 0 ]]; then
    echo "ERROR: el esquema ya existe. Use --reconstruir para recrearlo desde cero." >&2
    exit 1
fi

# --------------------------------------------------------------------
# 00 Administración (SYS)
# --------------------------------------------------------------------
if [[ "$RECONSTRUIR" -eq 1 ]]; then
    como_sys 00_admin/00_desinstalar.sql
fi
como_sys 00_admin/01_tablespaces.sql
como_sys 00_admin/02_perfiles.sql
como_sys 00_admin/03_usuarios_roles.sql PDB "DEFINE PWD_APP = \"${PWD_APP}\"
DEFINE PWD_DASH = \"${PWD_DASH}\"
DEFINE PWD_MON = \"${PWD_MON}\"
DEFINE PWD_AUD = \"${PWD_AUD}\"
DEFINE PWD_OPE = \"${PWD_OPE}\"
DEFINE PWD_SECADM = \"${PWD_SECADM}\"
DEFINE PWD_DBA = \"${PWD_DBA}\""
mkdir -p "${ORACLE_BASE:-/opt/oracle}/oradata/fra"
como_sys 00_admin/04_configuracion_instancia.sql ROOT
como_sys 00_admin/05_configuracion_pdb.sql

# --------------------------------------------------------------------
# 01 Estructura y 02 lógica (propietario)
# --------------------------------------------------------------------
for script in 01_estructura/02_tablas.sql 01_estructura/03_indices.sql \
              01_estructura/04_comentarios.sql; do
    como_propietario "$script"
done
for script in "${DB_DIR}"/02_logica/*.sql; do
    como_propietario "02_logica/$(basename "$script")" 1
done

# --------------------------------------------------------------------
# 03 Datos
# --------------------------------------------------------------------
como_propietario 03_datos/01_catalogos.sql
como_propietario 03_datos/02_generador.sql 1
como_propietario 03_datos/03_generar.sql
como_propietario 03_datos/04_verificacion.sql
como_propietario 03_datos/05_verificacion_modelo.sql

# --------------------------------------------------------------------
# 04 Seguridad
# --------------------------------------------------------------------
como_propietario   04_seguridad/01_privilegios_objetos.sql
como_auditor_admin 04_seguridad/02_auditoria_unificada.sql
como_sys           04_seguridad/03_endurecimiento.sql

# --------------------------------------------------------------------
# 05 Finalización
# --------------------------------------------------------------------
como_propietario 05_finalizar.sql 1

if [[ "$SIN_REINICIO" -eq 0 ]]; then
    paso "Reinicio controlado de la instancia (aplica parámetros estáticos)"
    sqlplus -s -L /nolog <<SQL
WHENEVER SQLERROR EXIT FAILURE
CONNECT / AS SYSDBA
SHUTDOWN IMMEDIATE
STARTUP
WHENEVER SQLERROR CONTINUE
ALTER PLUGGABLE DATABASE ALL OPEN;
SELECT name, open_mode FROM v\$pdbs;
SELECT name, value FROM v\$parameter
 WHERE name IN ('allow_weak_crypto', 'global_names', 'sql92_security',
                'sec_max_failed_login_attempts', 'db_recovery_file_dest');
EXIT
SQL
fi

DURACION=$((SECONDS - INICIO))
paso "INSTALACIÓN COMPLETADA en $((DURACION / 60)) min $((DURACION % 60)) s"
echo "Registro completo: ${LOG}"
