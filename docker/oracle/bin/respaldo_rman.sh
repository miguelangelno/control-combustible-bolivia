#!/usr/bin/env bash
# =====================================================================
#  respaldo_rman.sh - Respaldo físico en línea con RMAN (CDB + PDB)
#
#  Uso (desde el host):
#     docker compose exec oracle /opt/proyecto/bin/respaldo_rman.sh completo
#     docker compose exec oracle /opt/proyecto/bin/respaldo_rman.sh incremental
#     docker compose exec oracle /opt/proyecto/bin/respaldo_rman.sh archivelog
#
#  Política:
#     completo     nivel 0 + archivelogs + verificación de restaurabilidad
#     incremental  nivel 1 (solo bloques cambiados) + archivelogs
#     archivelog   solo archivelogs (acota la pérdida máxima de datos, RPO)
#     Ventana de recuperación: 7 días. Autorespaldo del control file y
#     del spfile en cada ejecución. Destino: volumen de respaldos,
#     separado del volumen de los datafiles.
# =====================================================================
source "$(dirname "$0")/comun.sh"

TIPO="${1:-completo}"
case "$TIPO" in
    completo)    CUERPO="BACKUP AS COMPRESSED BACKUPSET INCREMENTAL LEVEL 0 DATABASE TAG 'COMB_NIVEL0';" ;;
    incremental) CUERPO="BACKUP AS COMPRESSED BACKUPSET INCREMENTAL LEVEL 1 DATABASE TAG 'COMB_NIVEL1';" ;;
    archivelog)  CUERPO="" ;;
    -h|--help)   sed -n '2,17p' "$0"; exit 0 ;;
    *) fallar "tipo desconocido: $TIPO (completo | incremental | archivelog)" ;;
esac
VALIDAR=""
[[ "$TIPO" == "completo" ]] && VALIDAR="RESTORE DATABASE VALIDATE;"

LOG="${DIR_LOGS}/rman_${TIPO}_$(sello).log"
registrar "Respaldo RMAN (${TIPO}) -> ${DIR_RMAN}"
ejecutar_rman "$LOG" <<RMAN
CONFIGURE RETENTION POLICY TO RECOVERY WINDOW OF 7 DAYS;
CONFIGURE CONTROLFILE AUTOBACKUP ON;
CONFIGURE CONTROLFILE AUTOBACKUP FORMAT FOR DEVICE TYPE DISK TO '${DIR_RMAN}/auto_%F';
CONFIGURE CHANNEL DEVICE TYPE DISK FORMAT '${DIR_RMAN}/%d_%T_%U.bkp';
CONFIGURE ARCHIVELOG DELETION POLICY TO BACKED UP 1 TIMES TO DISK;
${CUERPO}
SQL 'ALTER SYSTEM ARCHIVE LOG CURRENT';
BACKUP AS COMPRESSED BACKUPSET ARCHIVELOG ALL NOT BACKED UP 1 TIMES TAG 'COMB_ARCHIVE';
CROSSCHECK BACKUP;
CROSSCHECK ARCHIVELOG ALL;
DELETE NOPROMPT OBSOLETE;
${VALIDAR}
LIST BACKUP SUMMARY;
RMAN

# Registros de piezas que ya no están en disco. Solo se ejecuta si existen:
# en 26ai Free, DELETE EXPIRED sin coincidencias produce RMAN-00600 [8534].
VENCIDAS="$(sql_raiz <<<"SELECT COUNT(*) FROM v\$backup_piece WHERE status = 'X';" | tr -d '[:space:]')"
if [[ "$VENCIDAS" != "0" ]]; then
    ejecutar_rman "${LOG%.log}_vencidas.log" <<'RMAN'
DELETE NOPROMPT EXPIRED BACKUP;
RMAN
    registrar "Registros vencidos eliminados: ${VENCIDAS}"
fi

sed -n '/List of Backups/,/Recovery Manager complete/p' "$LOG" | grep -v '^Recovery Manager' | tail -n 15
registrar "Respaldo RMAN correcto (registro: ${LOG}; tamaño total: $(du -sh "$DIR_RMAN" | cut -f1))"
