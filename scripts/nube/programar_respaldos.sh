#!/usr/bin/env bash
# =====================================================================
#  programar_respaldos.sh - Instala en el crontab del usuario la política
#  de respaldos (se puede ejecutar varias veces sin duplicar entradas).
#
#     Domingo 02:00      RMAN completo (nivel 0)
#     Lun-Sáb 02:00      RMAN incremental (nivel 1)
#     Cada 4 horas       RMAN archivelog          -> RPO máximo 4 h
#     Diario 03:00       Data Pump del esquema    (retención 7 días)
# =====================================================================
set -euo pipefail
RAIZ="$(cd "$(dirname "$0")/../.." && pwd)"
EJEC="docker exec tbd-oracle /opt/proyecto/bin"
LOG="$RAIZ/respaldos_cron.log"
MARCA="# tbd-combustible"
{
    crontab -l 2>/dev/null | grep -vF "$MARCA" || true
    echo "0 2 * * 0 $EJEC/respaldo_rman.sh completo >> $LOG 2>&1 $MARCA"
    echo "0 2 * * 1-6 $EJEC/respaldo_rman.sh incremental >> $LOG 2>&1 $MARCA"
    echo "30 */4 * * * $EJEC/respaldo_rman.sh archivelog >> $LOG 2>&1 $MARCA"
    echo "0 3 * * * $EJEC/respaldo_logico.sh >> $LOG 2>&1 $MARCA"
} | crontab -
echo "Respaldos programados:"
crontab -l | grep -F "$MARCA" | sed "s| $MARCA||"
