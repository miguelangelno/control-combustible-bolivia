#!/usr/bin/env bash
# =====================================================================
#  capturar_monitoreo.sh - Evidencia de monitoreo (sección 3.11):
#    A. infraestructura, consultando a Prometheus (última hora);
#    B. Oracle, con las vistas V$ (db/pruebas/monitoreo.sql).
#
#  Uso (en el host, con el perfil de monitoreo en ejecución):
#     bash scripts/capturar_monitoreo.sh > evidencias/monitoreo/mediciones.txt
#  Requiere curl y Python 3.
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1 PYTHONIOENCODING=utf-8

PUERTO="$(sed -n 's/^PROMETHEUS_PUERTO_LOCAL=//p' .env 2>/dev/null | tr -d '\r')"
PROM="http://127.0.0.1:${PUERTO:-9095}"
PY="$(command -v python3 >/dev/null 2>&1 && python3 -c '' >/dev/null 2>&1 && echo python3 || echo python)"

echo "Evidencia de monitoreo - $(date '+%Y-%m-%d %H:%M:%S')"
echo
echo "===== Objetivos de Prometheus ====="
curl -fsS --max-time 20 "$PROM/api/v1/targets?state=active" | "$PY" -c '
import json, sys
for t in json.load(sys.stdin)["data"]["activeTargets"]:
    print("  %-14s %s" % (t["labels"]["job"], t["health"]))
'

echo
echo "===== A. Infraestructura (última hora) ====="
printf '  %-44s %14s %14s %14s\n' "Medida" "actual" "promedio" "máximo"

medir() {   # $1 = nombre, $2 = unidad (pct|mb|kbs|num), $3 = expresión PromQL
    local fin inicio
    fin="$(date +%s)"; inicio=$((fin - 3600))
    curl -fsS --max-time 30 -G "$PROM/api/v1/query_range" --data-urlencode "query=$3" \
        --data-urlencode "start=$inicio" --data-urlencode "end=$fin" --data-urlencode "step=30" |
    "$PY" -c '
import json, sys
nombre, unidad = sys.argv[1], sys.argv[2]
factor, sufijo = {"pct": (1, "%"), "mb": (1 / 1048576, "MB"), "kbs": (1 / 1024, "KB/s"), "num": (1, "op/s")}[unidad]
series = json.load(sys.stdin)["data"]["result"]
if not series:
    print("  %-44s %14s" % (nombre, "sin datos"))
for s in sorted(series, key=lambda s: str(s["metric"])):
    v = [float(x) * factor for _, x in s["values"] if x not in ("NaN", "+Inf")]
    extra = " ".join(s["metric"].get(k, "") for k in ("device", "name")).strip()
    etiqueta = (nombre + " " + extra).strip()
    print("  %-44s %9.1f %-4s %9.1f %-4s %9.1f %-4s" % (etiqueta[:44], v[-1], sufijo, sum(v) / len(v), sufijo, max(v), sufijo))
' "$1" "$2"
}

medir "CPU del servidor" pct '100 * (1 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m])))'
medir "Memoria RAM usada" mb 'node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes'
medir "Memoria RAM total" mb 'node_memory_MemTotal_bytes'
medir "Almacenamiento usado" pct 'max by (device) (100 * (1 - node_filesystem_avail_bytes{fstype=~"ext4|xfs"} / node_filesystem_size_bytes{fstype=~"ext4|xfs"}))'
medir "Disco: lectura" kbs 'sum(rate(node_disk_read_bytes_total[1m]))'
medir "Disco: escritura" kbs 'sum(rate(node_disk_written_bytes_total[1m]))'
medir "E/S: lecturas por segundo" num 'sum(rate(node_disk_reads_completed_total[1m]))'
medir "E/S: escrituras por segundo" num 'sum(rate(node_disk_writes_completed_total[1m]))'
medir "Red: recepción" kbs 'sum(rate(node_network_receive_bytes_total{device!="lo"}[1m]))'
medir "Red: envío" kbs 'sum(rate(node_network_transmit_bytes_total{device!="lo"}[1m]))'
medir "CPU por contenedor" pct 'sum by (name) (rate(container_cpu_usage_seconds_total{name=~"tbd-.*"}[1m])) * 100'
medir "Memoria por contenedor" mb 'sum by (name) (container_memory_working_set_bytes{name=~"tbd-.*"})'

echo
echo "  En Docker Desktop las medidas del servidor corresponden a la máquina virtual"
echo "  que ejecuta los contenedores, no al equipo anfitrión."

echo
echo "===== B. Oracle Database ====="
docker compose exec -T -e NLS_LANG=AMERICAN_AMERICA.AL32UTF8 oracle sqlplus -s -L / as sysdba @/opt/proyecto/db/pruebas/monitoreo.sql
