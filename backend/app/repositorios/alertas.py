"""Alertas: consulta, seguimiento y análisis bajo demanda (PKG_ALERTAS)."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, consultar_uno
from .base import llamar, paginar, salida
from .operaciones import historial_auditoria

V = "combustible."
_SEVERIDAD = "CASE severidad WHEN 'CRITICA' THEN 1 WHEN 'ALTA' THEN 2 WHEN 'MEDIA' THEN 3 ELSE 4 END"
_ORDEN = {"fecha_desc": "fecha_alerta DESC, id_alerta DESC", "severidad": f"{_SEVERIDAD}, fecha_alerta DESC",
          "antiguedad": "fecha_alerta, id_alerta"}


def listar(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_alerta, fecha_alerta, fecha_revision, tipo_alerta, severidad, estado, descripcion,
                     id_transaccion, id_sucursal, sucursal, persona, id_vehiculo, placa, revisor, dias_gestion
                FROM {V}v_alerta_detalle
               WHERE fecha_alerta >= :desde AND fecha_alerta < :hasta
                 AND (:estado IS NULL OR estado = :estado)
                 AND (:severidad IS NULL OR severidad = :severidad)
                 AND (:tipo IS NULL OR tipo_alerta = :tipo)
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
                 AND (:placa IS NULL OR placa = :placa)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "estado", "severidad", "tipo", "id_sucursal", "placa")}
    return paginar(cx, sql, params, _ORDEN.get(f.get("orden") or "fecha_desc", _ORDEN["fecha_desc"]), limite, desp)


def obtener(cx: oracledb.Connection, id_alerta: int, con_historial: bool) -> dict[str, Any] | None:
    alerta = consultar_uno(cx, f"SELECT * FROM {V}v_alerta_detalle WHERE id_alerta = :id", {"id": id_alerta})
    if alerta and con_historial:
        alerta["seguimiento"] = historial_auditoria(cx, "alerta_fraude", id_alerta)
    return alerta


def resumen(cx: oracledb.Connection) -> list[dict[str, Any]]:
    return consultar(cx, f"""
        SELECT estado, COUNT(*) AS alertas,
               SUM(CASE WHEN severidad IN ('ALTA', 'CRITICA') THEN 1 ELSE 0 END) AS altas_criticas
          FROM {V}v_alerta_detalle GROUP BY estado ORDER BY alertas DESC""")


def cambiar_estado(cx: oracledb.Connection, id_alerta: int, estado: str, resolucion: str | None) -> None:
    llamar(cx, "pkg_alertas.pr_cambiar_estado", [id_alerta, estado, resolucion])


def asignar(cx: oracledb.Connection, id_alerta: int, id_usuario: int) -> None:
    llamar(cx, "pkg_alertas.pr_asignar_revisor", [id_alerta, id_usuario])


def ejecutar_analisis(cx: oracledb.Connection, desde, hasta) -> int:
    with cx.cursor() as cur:
        v_total = salida(cur)
        cur.callproc("combustible.pkg_alertas.pr_ejecutar_analisis", [desde, hasta, v_total])
        return int(v_total.getvalue() or 0)
