#!/usr/bin/env bash
# =====================================================================
#  respaldo_logico.sh - Exportación Data Pump del esquema COMBUSTIBLE
#
#  Uso (desde el host):
#     docker compose exec oracle /opt/proyecto/bin/respaldo_logico.sh
#     docker compose exec oracle /opt/proyecto/bin/respaldo_logico.sh --retener 14
#
#  Genera en /opt/oracle/backup/datapump (volumen de respaldos):
#     comb_<fecha>.dmp          volcado consistente a un único SCN
#     comb_<fecha>_exp.log      registro de la exportación
#     comb_<fecha>.scn          SCN de la fotografía exportada
#     comb_<fecha>.sha256       huella para verificar integridad
#  Elimina los juegos con más de N días (7 por omisión).
# =====================================================================
source "$(dirname "$0")/comun.sh"

RETENER=7
while [[ $# -gt 0 ]]; do
    case "$1" in
        --retener) RETENER="${2:?falta el número de días}"; shift 2 ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) fallar "opción desconocida: $1" ;;
    esac
done
[[ "$RETENER" =~ ^[0-9]+$ ]] || fallar "--retener requiere un número de días"

NOMBRE="comb_$(sello)"
SCN="$(valor_pdb 'SELECT current_scn FROM v$database;')"
[[ "$SCN" =~ ^[0-9]+$ ]] || fallar "no se pudo obtener el SCN actual"

registrar "Exportando el esquema ${ESQUEMA} (SCN ${SCN}) -> ${NOMBRE}.dmp"
crear_parfile "schemas=${ESQUEMA}" \
              "directory=DIR_RESPALDO_COMB" \
              "dumpfile=${NOMBRE}.dmp" \
              "logfile=${NOMBRE}_exp.log" \
              "flashback_scn=${SCN}" \
              "metrics=yes"
expdp parfile="$PARFILE_TEMPORAL" > /dev/null 2>&1 || {
    tail -n 30 "${DIR_DATAPUMP}/${NOMBRE}_exp.log" >&2 || true
    fallar "la exportación falló"
}
grep -q "successfully completed" "${DIR_DATAPUMP}/${NOMBRE}_exp.log" \
    || fallar "la exportación terminó con advertencias; revisar ${NOMBRE}_exp.log"

echo "$SCN" > "${DIR_DATAPUMP}/${NOMBRE}.scn"
( cd "$DIR_DATAPUMP" && sha256sum "${NOMBRE}.dmp" > "${NOMBRE}.sha256" )
chmod 640 "${DIR_DATAPUMP}/${NOMBRE}".*

find "$DIR_DATAPUMP" -maxdepth 1 -type f -name 'comb_*' -mtime +"$RETENER" -print -delete

registrar "Respaldo lógico correcto: ${DIR_DATAPUMP}/${NOMBRE}.dmp ($(du -h "${DIR_DATAPUMP}/${NOMBRE}.dmp" | cut -f1))"
