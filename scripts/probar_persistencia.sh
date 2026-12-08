#!/usr/bin/env bash
# =====================================================================
#  probar_persistencia.sh - Demuestra que la información se conserva al
#  DESTRUIR y volver a crear el contenedor Oracle (los datos viven en el
#  volumen tbd-combustible-oradata).
#
#  Uso (en el host, desde la raíz del proyecto):
#     bash scripts/probar_persistencia.sh
# =====================================================================
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."

fotografia() {
    docker compose exec -T oracle sqlplus -s -L / as sysdba <<'SQL' | sed '/^[[:space:]]*$/d'
WHENEVER SQLERROR EXIT FAILURE
SET HEADING OFF FEEDBACK OFF PAGESIZE 0 TRIMSPOOL ON
ALTER SESSION SET CONTAINER = FREEPDB1;
SET SERVEROUTPUT ON
DECLARE
    v_n NUMBER;
BEGIN
    FOR t IN (SELECT table_name FROM dba_tables
               WHERE owner = 'COMBUSTIBLE'
                 AND table_name NOT IN (SELECT mview_name FROM dba_mviews WHERE owner = 'COMBUSTIBLE')
               ORDER BY table_name) LOOP
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM combustible.' || t.table_name INTO v_n;
        DBMS_OUTPUT.PUT_LINE(t.table_name || ' ' || v_n);
    END LOOP;
    SELECT SUM(litros_total) INTO v_n FROM combustible.transaccion_carga;
    DBMS_OUTPUT.PUT_LINE('LITROS_TOTALES ' || v_n);
END;
/
EXIT
SQL
}

antes="$(mktemp)"; despues="$(mktemp)"
trap 'rm -f "$antes" "$despues"; docker compose start backend >/dev/null 2>&1 || true' EXIT

echo ">> Deteniendo la aplicación para congelar los datos"
docker compose stop backend >/dev/null
fotografia > "$antes"
# 23 tablas + total de litros: una fotografía incompleta invalida la prueba
[[ "$(wc -l < "$antes")" -eq 24 ]] || { echo "NO CONFORME: fotografía inicial incompleta" >&2; cat "$antes" >&2; exit 1; }
id_antes="$(docker inspect --format '{{.Id}}' tbd-oracle)"

echo ">> Eliminando y recreando el contenedor Oracle (el volumen se conserva)"
docker compose up -d --force-recreate --no-deps oracle >/dev/null
for _ in $(seq 1 90); do
    [[ "$(docker inspect --format '{{.State.Health.Status}}' tbd-oracle)" == "healthy" ]] && break
    sleep 5
done
[[ "$(docker inspect --format '{{.State.Health.Status}}' tbd-oracle)" == "healthy" ]] \
    || { echo "NO CONFORME: el contenedor no volvió a estar sano" >&2; exit 1; }
id_despues="$(docker inspect --format '{{.Id}}' tbd-oracle)"
fotografia > "$despues"

echo
printf '%-28s %15s %15s\n' "TABLA" "ANTES" "DESPUÉS"
join <(sort "$antes") <(sort "$despues") | awk '{printf "%-28s %15s %15s\n", $1, $2, $3}'
echo
echo "Contenedor anterior: ${id_antes:0:12}   contenedor nuevo: ${id_despues:0:12}"
if [[ "$id_antes" != "$id_despues" ]] && diff -q "$antes" "$despues" >/dev/null; then
    echo "CONFORME: contenedor recreado y datos idénticos (23 tablas + control de litros)."
else
    echo "NO CONFORME: se detectaron diferencias." >&2
    diff "$antes" "$despues" >&2 || true
    exit 1
fi
