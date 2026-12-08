#!/usr/bin/env bash
# =====================================================================
#  restaurar_completo.sh - Recuperación completa de la base con RMAN
#  (pérdida o corrupción de datafiles, con control file disponible).
#
#  Uso (desde el host):
#     docker compose stop backend
#     docker compose exec oracle /opt/proyecto/bin/restaurar_completo.sh --confirmar
#     docker compose start backend
#
#  DETIENE la base de datos. Restaura los datafiles del último respaldo y
#  aplica los redo hasta el final: no se pierden transacciones confirmadas
#  mientras sobrevivan los redo en línea.
# =====================================================================
source "$(dirname "$0")/comun.sh"

if [[ "${1:-}" != "--confirmar" ]]; then
    sed -n '2,14p' "$0"
    fallar "operación destructiva: repita con --confirmar"
fi
ls "${DIR_RMAN}"/*.bkp > /dev/null 2>&1 || fallar "no hay respaldos RMAN en ${DIR_RMAN}"

INICIO=$SECONDS
registrar "Deteniendo la instancia y montando la base"
sql_raiz <<'SQL'
SHUTDOWN ABORT
STARTUP MOUNT
SQL

LOG="${DIR_LOGS}/rman_restauracion_$(sello).log"
registrar "Restaurando y recuperando (registro: ${LOG})"
ejecutar_rman "$LOG" <<'RMAN'
RESTORE DATABASE;
RECOVER DATABASE;
SQL 'ALTER DATABASE OPEN';
SQL 'ALTER PLUGGABLE DATABASE ALL OPEN';
RMAN

ESTADO="$(sql_raiz <<<"SELECT open_mode FROM v\$pdbs WHERE name = '${PDB}';" | tr -d '[:space:]')"
[[ "$ESTADO" == "READWRITE" ]] || fallar "el PDB quedó en estado ${ESTADO}"
registrar "Recuperación completa correcta en $((SECONDS - INICIO)) s. PDB ${PDB}: ${ESTADO}"
