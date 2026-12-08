#!/usr/bin/env bash
# =====================================================================
#  ejecutar.sh - Ejecuta un guion de consultas como dueño del esquema
#  (proxy dba_admin[combustible]; la contraseña no se muestra).
#
#  Uso (desde el host):
#     docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh 01_ejemplos_plsql.sql
#  Para una sesión interactiva (defensa): omitir el nombre del guion.
# =====================================================================
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
source "${SECRETOS_BD:-/run/secrets/cuentas_bd.env}"
export NLS_LANG=AMERICAN_AMERICA.AL32UTF8
CONECTAR="$(printf 'CONNECT dba_admin[combustible]/"%s"@//localhost:1521/%s' "$PWD_DBA" "${ORACLE_PDB:-FREEPDB1}")"
if [[ $# -eq 0 ]]; then
    guion="$(mktemp /tmp/ses_XXXXXX.sql)"; chmod 600 "$guion"
    trap 'rm -f "$guion"' EXIT
    printf '%s\nSET LINESIZE 160 PAGESIZE 100 SERVEROUTPUT ON SIZE UNLIMITED\n' "$CONECTAR" > "$guion"
    sqlplus -L /nolog @"$guion"
else
    [[ -f "$DIR/$1" ]] || { echo "No existe $DIR/$1" >&2; exit 2; }
    { echo "$CONECTAR"; echo "@$DIR/$1"; echo "EXIT"; } | sqlplus -s -L /nolog
fi
