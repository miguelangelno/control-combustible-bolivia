#!/usr/bin/env bash
# =====================================================================
#  comun.sh - Funciones compartidas por los scripts de respaldo y
#  recuperación. Se incluye con "source"; no se ejecuta directamente.
#
#  Autenticación:
#    * RMAN y tareas SYSDBA: autenticación del sistema operativo dentro
#      del contenedor (sin contraseñas).
#    * Data Pump: cuenta DBA_ADMIN (no se usa SYSDBA para exportar). La
#      contraseña se lee del secreto de Docker y viaja en un parfile
#      temporal con permisos 600: nunca aparece en la línea de comandos.
# =====================================================================
set -euo pipefail

PDB="${ORACLE_PDB:-FREEPDB1}"
CONEXION="//localhost:1521/${PDB}"
SECRETOS="${SECRETOS_BD:-/run/secrets/cuentas_bd.env}"
BASE_RESPALDO="/opt/oracle/backup"
DIR_DATAPUMP="${BASE_RESPALDO}/datapump"
DIR_RMAN="${BASE_RESPALDO}/rman"
DIR_LOGS="${BASE_RESPALDO}/logs"
ESQUEMA="COMBUSTIBLE"
export NLS_LANG=AMERICAN_AMERICA.AL32UTF8
umask 027
mkdir -p "$DIR_DATAPUMP" "$DIR_RMAN" "$DIR_LOGS"

PARFILE_TEMPORAL=""
limpiar_parfile() { if [[ -n "$PARFILE_TEMPORAL" ]]; then rm -f "$PARFILE_TEMPORAL"; fi; }
trap limpiar_parfile EXIT

registrar() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"; }
fallar()    { registrar "ERROR: $*" >&2; exit 1; }
sello()     { date '+%Y%m%d_%H%M%S'; }

# Ejecuta como SYSDBA dentro del PDB el SQL recibido por la entrada estándar
sql_pdb() {
    {
        echo "WHENEVER OSERROR EXIT FAILURE"
        echo "WHENEVER SQLERROR EXIT FAILURE"
        echo "SET HEADING OFF FEEDBACK OFF PAGESIZE 0 VERIFY OFF LINESIZE 200 TRIMSPOOL ON"
        echo "ALTER SESSION SET CONTAINER = ${PDB};"
        echo "SET SERVEROUTPUT ON"   # se activa DESPUÉS de cambiar de contenedor
        cat
        echo "EXIT"
    } | sqlplus -s -L / as sysdba
}

# Ejecuta como SYSDBA en CDB$ROOT el SQL recibido por la entrada estándar
sql_raiz() {
    {
        echo "WHENEVER OSERROR EXIT FAILURE"
        echo "WHENEVER SQLERROR EXIT FAILURE"
        echo "SET HEADING OFF FEEDBACK OFF PAGESIZE 0 VERIFY OFF LINESIZE 200 TRIMSPOOL ON"
        cat
        echo "EXIT"
    } | sqlplus -s -L / as sysdba
}

# Devuelve el resultado de una consulta escalar en el PDB, sin espacios
valor_pdb() { sql_pdb <<<"$1" | tr -d '[:space:]'; }

# Crea un parfile temporal de Data Pump con la conexión de DBA_ADMIN
crear_parfile() {
    [[ -r "$SECRETOS" ]] || fallar "no se puede leer $SECRETOS"
    # shellcheck disable=SC1090
    source "$SECRETOS"
    [[ -n "${PWD_DBA:-}" ]] || fallar "falta PWD_DBA en $SECRETOS"
    limpiar_parfile
    PARFILE_TEMPORAL="$(mktemp /tmp/dp_XXXXXX.par)"
    chmod 600 "$PARFILE_TEMPORAL"
    printf 'userid=dba_admin/"%s"@%s\n' "$PWD_DBA" "$CONEXION" > "$PARFILE_TEMPORAL"
    printf '%s\n' "$@" >> "$PARFILE_TEMPORAL"
}

# Ejecuta RMAN contra la instancia local con el guion de la entrada estándar
ejecutar_rman() {   # $1 = archivo de registro
    rman target / log="$1" > /dev/null || { tail -n 40 "$1" >&2; fallar "RMAN terminó con errores (ver $1)"; }
}
