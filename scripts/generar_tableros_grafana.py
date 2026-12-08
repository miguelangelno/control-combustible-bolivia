"""Genera los tableros de Grafana (JSON) a partir de una definición compacta.

    python scripts/generar_tableros_grafana.py
"""
import json
from pathlib import Path

DESTINO = Path(__file__).resolve().parents[1] / "docker" / "monitoreo" / "grafana" / "tableros"
FUENTE = {"type": "prometheus", "uid": "prometheus"}


def panel(titulo, consultas, tipo="timeseries", unidad="short", ancho=12, alto=8):
    objetivos = []
    for i, (expr, leyenda) in enumerate(consultas):
        o = {"refId": chr(65 + i), "expr": expr, "legendFormat": leyenda, "datasource": FUENTE}
        if tipo == "table":
            o.update({"format": "table", "instant": True})
        objetivos.append(o)
    p = {"title": titulo, "type": tipo, "datasource": FUENTE, "targets": objetivos,
         "fieldConfig": {"defaults": {"unit": unidad}, "overrides": []}, "options": {},
         "gridPos": {"w": ancho, "h": alto}}
    if tipo == "stat":
        # color neutro: sin umbrales por omisión (el rojo se reserva a problemas)
        p["fieldConfig"]["defaults"]["color"] = {"mode": "fixed", "fixedColor": "blue"}
    if tipo == "table":
        p["transformations"] = [{"id": "organize", "options": {"excludeByName": {
            "Time": True, "__name__": True, "instance": True, "job": True, "database": True}}}]
    return p


def tablero(uid, titulo, paneles):
    x = y = fila = 0
    for i, p in enumerate(paneles, start=1):
        g = p["gridPos"]
        if x + g["w"] > 24:
            x, y, fila = 0, y + fila, 0
        g.update({"x": x, "y": y})
        p["id"] = i
        x += g["w"]
        fila = max(fila, g["h"])
    doc = {"uid": uid, "title": titulo, "schemaVersion": 39, "tags": ["combustibles"],
           "time": {"from": "now-1h", "to": "now"}, "refresh": "30s", "panels": paneles}
    DESTINO.mkdir(parents=True, exist_ok=True)
    (DESTINO / f"{uid}.json").write_text(json.dumps(doc, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


tablero("infraestructura", "Infraestructura (servidor y contenedores)", [
    panel("CPU del servidor", [('100 * (1 - avg(rate(node_cpu_seconds_total{mode="idle"}[1m])))', "uso")], unidad="percent"),
    panel("Memoria RAM", [("node_memory_MemTotal_bytes - node_memory_MemAvailable_bytes", "usada"),
                          ("node_memory_MemTotal_bytes", "total")], unidad="bytes"),
    panel("Almacenamiento usado (por dispositivo)", [('max by (device) (100 * (1 - node_filesystem_avail_bytes{fstype=~"ext4|xfs"} / node_filesystem_size_bytes{fstype=~"ext4|xfs"}))', "{{device}}")], unidad="percent"),
    panel("Actividad de disco (bytes/s)", [("sum(rate(node_disk_read_bytes_total[1m]))", "lectura"),
                                           ("sum(rate(node_disk_written_bytes_total[1m]))", "escritura")], unidad="Bps"),
    panel("Operaciones de E/S por segundo", [("sum(rate(node_disk_reads_completed_total[1m]))", "lecturas"),
                                             ("sum(rate(node_disk_writes_completed_total[1m]))", "escrituras")], unidad="iops"),
    panel("Red del servidor", [('sum(rate(node_network_receive_bytes_total{device!="lo"}[1m]))', "recibido"),
                               ('sum(rate(node_network_transmit_bytes_total{device!="lo"}[1m]))', "enviado")], unidad="Bps"),
    panel("CPU por contenedor", [('sum by (name) (rate(container_cpu_usage_seconds_total{name=~"tbd-.*"}[1m])) * 100', "{{name}}")], unidad="percent"),
    panel("Memoria por contenedor", [('sum by (name) (container_memory_working_set_bytes{name=~"tbd-.*"})', "{{name}}")], unidad="bytes"),
])

tablero("oracle", "Oracle Database", [
    panel("Instancia abierta", [("max(oracledb_instancia_abierta)", "abierta")], tipo="stat", ancho=6, alto=5),
    panel("Tiempo activa", [("max(oracledb_instancia_segundos_activa)", "activa")], tipo="stat", unidad="s", ancho=6, alto=5),
    panel("Sesiones de usuario activas", [('sum(oracledb_sessions_value{type="USER",status="ACTIVE"})', "activas")], tipo="stat", ancho=6, alto=5),
    panel("Conexiones de usuario", [('sum(oracledb_sessions_value{type="USER"})', "conexiones")], tipo="stat", ancho=6, alto=5),
    panel("Conexiones concurrentes por cuenta", [("oracledb_conexiones_total", "{{usuario}}")]),
    panel("Procesos y sesiones frente al límite", [('oracledb_resource_current_utilization{resource_name=~"processes|sessions"}', "{{resource_name}}"),
                                                   ('oracledb_resource_limit_value{resource_name=~"processes|sessions"}', "límite {{resource_name}}")]),
    panel("Uso de tablespaces", [("oracledb_tablespace_used_percent", "{{tablespace}}")], tipo="bargauge", unidad="percent"),
    panel("Memoria de la instancia", [("oracledb_memoria_bytes", "{{area}}")], unidad="bytes"),
    panel("CPU y sesiones activas promedio", [('oracledb_sistema_valor{nombre=~"CPU Usage Per Sec|Average Active Sessions"}', "{{nombre}}")]),
    panel("Esperas por clase (s por segundo)", [("rate(oracledb_wait_time_time_waited_sec_total[2m])", "{{wait_class}}")], unidad="s"),
    panel("Lecturas y escrituras físicas (bytes/s)", [('rate(oracledb_activity_total{name=~"physical (read|write) total bytes"}[1m])', "{{name}}")], unidad="Bps"),
    panel("Transacciones y ejecuciones por segundo", [('rate(oracledb_activity_total{name=~"user commits|user rollbacks|execute count"}[1m])', "{{name}}")], unidad="ops"),
    panel("Principales eventos de espera (s acumulados)", [("topk(10, oracledb_evento_espera_segundos)", "")], tipo="table", ancho=24),
    panel("SQL con mayor tiempo total (s)", [("topk(10, oracledb_top_sql_segundos)", "")], tipo="table", ancho=24),
    panel("SQL con mayor consumo de CPU (s)", [("topk(10, oracledb_top_sql_cpu_segundos)", "")], tipo="table", ancho=24),
    panel("SQL que genera más carga (lecturas lógicas)", [("topk(10, oracledb_top_sql_lecturas_logicas)", "")], tipo="table", ancho=24),
    panel("SQL más lento por ejecución (ms)", [("topk(10, oracledb_top_sql_ms_por_ejecucion)", "")], tipo="table", ancho=24),
])
print("Tableros generados en", DESTINO)
