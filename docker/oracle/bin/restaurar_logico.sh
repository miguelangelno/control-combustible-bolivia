#!/usr/bin/env bash
# =====================================================================
#  restaurar_logico.sh - Importa un respaldo Data Pump en un esquema de
#  recuperación, SIN tocar los datos productivos.
#
#  Uso (desde el host):
#     docker compose exec oracle /opt/proyecto/bin/restaurar_logico.sh
#         [--archivo comb_AAAAMMDD_HHMMSS.dmp]   (por omisión, el último)
#         [--esquema COMB_REC] [--reemplazar]
#     docker compose exec oracle /opt/proyecto/bin/restaurar_logico.sh --eliminar
#
#  El esquema destino se crea sin autenticación (nadie puede conectarse
#  con él) y recibe solo tablas, índices y restricciones: no se importan
#  triggers ni jobs, para que la copia no ejecute procesos.
#  Con la copia disponible, el DBA compara y repone en producción solo
#  los registros perdidos (ver manual técnico, "Recuperación").
# =====================================================================
source "$(dirname "$0")/comun.sh"

ARCHIVO=""
DESTINO="COMB_REC"
REEMPLAZAR=0
ELIMINAR=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --archivo)    ARCHIVO="${2:?falta el nombre del archivo}"; shift 2 ;;
        --esquema)    DESTINO="${2:?falta el nombre del esquema}"; shift 2 ;;
        --reemplazar) REEMPLAZAR=1; shift ;;
        --eliminar)   ELIMINAR=1; shift ;;
        -h|--help)    sed -n '2,18p' "$0"; exit 0 ;;
        *) fallar "opción desconocida: $1" ;;
    esac
done
DESTINO="${DESTINO^^}"
# Salvaguarda: solo se admiten esquemas de recuperación (nunca el productivo)
[[ "$DESTINO" =~ ^COMB_REC[A-Z0-9_]{0,20}$ ]] || fallar "el esquema destino debe comenzar con COMB_REC"

existe() { valor_pdb "SELECT COUNT(*) FROM dba_users WHERE username = '${DESTINO}';"; }

eliminar_esquema() {
    sql_pdb <<SQL
DROP USER ${DESTINO} CASCADE;
SQL
    registrar "Esquema ${DESTINO} eliminado"
}

if [[ "$ELIMINAR" -eq 1 ]]; then
    if [[ "$(existe)" == "1" ]]; then eliminar_esquema; else registrar "El esquema ${DESTINO} no existe"; fi
    exit 0
fi

if [[ -z "$ARCHIVO" ]]; then
    ARCHIVO="$(cd "$DIR_DATAPUMP" && ls -1 comb_*.dmp 2>/dev/null | sort | tail -n 1)"
fi
[[ -n "$ARCHIVO" ]] || fallar "no hay respaldos en ${DIR_DATAPUMP}"
[[ "$ARCHIVO" =~ ^comb_[0-9_]+\.dmp$ ]] || fallar "nombre de archivo no válido: $ARCHIVO"
[[ -f "${DIR_DATAPUMP}/${ARCHIVO}" ]] || fallar "no existe ${DIR_DATAPUMP}/${ARCHIVO}"
BASE="${ARCHIVO%.dmp}"

registrar "Verificando la integridad de ${ARCHIVO}"
( cd "$DIR_DATAPUMP" && sha256sum --check --quiet "${BASE}.sha256" ) || fallar "la huella SHA-256 no coincide"

if [[ "$(existe)" == "1" ]]; then
    [[ "$REEMPLAZAR" -eq 1 ]] || fallar "el esquema ${DESTINO} ya existe (use --reemplazar)"
    eliminar_esquema
fi

sql_pdb <<SQL
CREATE USER ${DESTINO} NO AUTHENTICATION
    DEFAULT TABLESPACE ts_comb_datos
    QUOTA UNLIMITED ON ts_comb_datos
    QUOTA UNLIMITED ON ts_comb_idx
    QUOTA UNLIMITED ON ts_comb_aud;
SQL

LOG_IMP="${BASE}_imp_$(sello).log"
registrar "Importando ${ARCHIVO} en el esquema ${DESTINO}"
crear_parfile "directory=DIR_RESPALDO_COMB" \
              "dumpfile=${ARCHIVO}" \
              "logfile=${LOG_IMP}" \
              "schemas=${ESQUEMA}" \
              "remap_schema=${ESQUEMA}:${DESTINO}" \
              "include=TABLE" \
              "exclude=TRIGGER" \
              "exclude=GRANT" \
              "metrics=yes"
impdp parfile="$PARFILE_TEMPORAL" > /dev/null 2>&1 || {
    tail -n 30 "${DIR_DATAPUMP}/${LOG_IMP}" >&2 || true
    fallar "la importación falló"
}
registrar "$(tail -n 1 "${DIR_DATAPUMP}/${LOG_IMP}")"
registrar "Restauración correcta en ${DESTINO} (registro: ${DIR_DATAPUMP}/${LOG_IMP})"
