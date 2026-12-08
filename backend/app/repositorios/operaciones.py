"""Cargas de combustible (TRANSACCION_CARGA): consulta, cotización, registro
y anulación mediante PKG_CARGAS."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, consultar_uno
from .base import llamar, paginar, salida

V = "combustible."
_ORDEN = {"fecha_desc": "fecha_hora DESC, id_transaccion DESC", "fecha_asc": "fecha_hora, id_transaccion",
          "litros_desc": "litros_total DESC, id_transaccion"}


def listar(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_transaccion, fecha_hora, tipo_carga, estado, sucursal, id_sucursal, surtidor_numero,
                     tipo_combustible, placa, categoria, persona_carga, litros_total, litros_subvencionados,
                     litros_internacionales, monto_total, motivo_precio_internacional
                FROM {V}v_transaccion_detalle
               WHERE fecha_hora >= :desde AND fecha_hora < :hasta
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
                 AND (:placa IS NULL OR placa = :placa)
                 AND (:estado IS NULL OR estado = :estado)
                 AND (:combustible IS NULL OR tipo_combustible = :combustible)
                 AND (:tipo_carga IS NULL OR tipo_carga = :tipo_carga)
                 AND (:id_categoria IS NULL OR id_categoria = :id_categoria)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "id_sucursal", "placa", "estado", "combustible",
                                    "tipo_carga", "id_categoria")}
    return paginar(cx, sql, params, _ORDEN.get(f.get("orden") or "fecha_desc", _ORDEN["fecha_desc"]), limite, desp)


def obtener(cx: oracledb.Connection, id_transaccion: int) -> dict[str, Any] | None:
    p = {"id": id_transaccion}
    carga = consultar_uno(cx, f"SELECT * FROM {V}v_transaccion_detalle WHERE id_transaccion = :id", p)
    if carga:
        carga["alertas"] = consultar(cx, f"""
            SELECT id_alerta, tipo_alerta, severidad, estado, descripcion
              FROM {V}v_alerta_detalle WHERE id_transaccion = :id ORDER BY id_alerta""", p)
    return carga


def historial_auditoria(cx: oracledb.Connection, tabla: str, id_registro: int) -> list[dict[str, Any]]:
    """Cambios registrados en la bitácora para un registro concreto."""
    return consultar(cx, f"""
        SELECT fecha_hora, operacion, usuario_app, usuario_bd, valores_anteriores, valores_nuevos
          FROM {V}v_auditoria_operacion
         WHERE tabla_afectada = :tabla AND id_registro = :id
         ORDER BY fecha_hora, id_auditoria""", {"tabla": tabla, "id": str(id_registro)})


def cotizar(cx: oracledb.Connection, d: dict[str, Any]) -> dict[str, Any]:
    with cx.cursor() as cur:
        v_subv, v_int, v_ps, v_pi, v_monto = (salida(cur) for _ in range(5))
        v_motivo = salida(cur, oracledb.DB_TYPE_VARCHAR)
        cur.callproc("combustible.pkg_cargas.pr_cotizar",
                     [d["id_surtidor"], d["ci"], d.get("placa"), d["litros"],
                      v_subv, v_int, v_ps, v_pi, v_monto, v_motivo])
        return {"litros_subvencionados": v_subv.getvalue(), "litros_internacionales": v_int.getvalue(),
                "precio_subvencionado": v_ps.getvalue(), "precio_internacional": v_pi.getvalue(),
                "monto_total": v_monto.getvalue(), "motivo_precio_internacional": v_motivo.getvalue()}


def registrar(cx: oracledb.Connection, d: dict[str, Any]) -> dict[str, Any]:
    with cx.cursor() as cur:
        v_id, v_alertas = salida(cur), salida(cur)
        v_estado, v_mensaje = salida(cur, oracledb.DB_TYPE_VARCHAR), salida(cur, oracledb.DB_TYPE_VARCHAR)
        cur.callproc("combustible.pkg_cargas.pr_registrar_carga", [
            d["id_surtidor"], d["ci"], d.get("dedo"), d.get("placa"), d["litros"],
            1 if d.get("tanque_lleno") else 0, d.get("capacidad_bidon_litros"), d.get("cantidad_bidones"),
            d.get("uso_declarado"), d.get("fecha_hora"), v_id, v_estado, v_alertas, v_mensaje])
        return {"id_transaccion": int(v_id.getvalue()), "estado": v_estado.getvalue(),
                "alertas": int(v_alertas.getvalue() or 0), "mensaje": v_mensaje.getvalue()}


def anular(cx: oracledb.Connection, id_transaccion: int, motivo: str) -> None:
    llamar(cx, "pkg_cargas.pr_anular_carga", [id_transaccion, motivo])
