"""Vehículos y cupos de combustible subvencionado."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, consultar_uno
from .base import llamar, llamar_con_id, paginar, salida

V = "combustible."


def listar(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_vehiculo, placa, marca, modelo, anio_modelo, color, categoria, tipo_combustible,
                     cilindrada_cc, capacidad_tanque_litros, activo, id_propietario, propietario, propietario_ci
                FROM {V}v_vehiculo_detalle
               WHERE (:placa IS NULL OR placa LIKE :placa || '%')
                 AND (:id_categoria IS NULL OR id_categoria = :id_categoria)
                 AND (:combustible IS NULL OR tipo_combustible = :combustible)
                 AND (:activo IS NULL OR activo = :activo)
                 AND (:id_propietario IS NULL OR id_propietario = :id_propietario)"""
    params = {k: f.get(k) for k in ("placa", "id_categoria", "combustible", "activo", "id_propietario")}
    return paginar(cx, sql, params, "placa", limite, desp)


def obtener(cx: oracledb.Connection, id_vehiculo: int) -> dict[str, Any] | None:
    p = {"id": id_vehiculo}
    vehiculo = consultar_uno(cx, f"SELECT * FROM {V}v_vehiculo_detalle WHERE id_vehiculo = :id", p)
    if not vehiculo:
        return None
    vehiculo["consumo"] = consultar_uno(cx, f"""
        SELECT esperado_30d, real_30d, diferencia_litros, indice_consumo, cargas_30d
          FROM {V}v_consumo_esperado_real WHERE id_vehiculo = :id""", p)
    vehiculo["subvenciones"] = consultar(cx, f"""
        SELECT id_subvencion, titular, titular_es_propietario, periodo_inicio, periodo_fin, litros_asignados,
               litros_consumidos, litros_disponibles, estado
          FROM {V}v_subvencion_detalle WHERE id_vehiculo = :id
         ORDER BY periodo_inicio DESC FETCH FIRST 12 ROWS ONLY""", p)
    vehiculo["cargas"] = consultar(cx, f"""
        SELECT id_transaccion, fecha_hora, sucursal, litros_total, litros_subvencionados,
               litros_internacionales, monto_total, estado
          FROM {V}v_transaccion_detalle WHERE id_vehiculo = :id
         ORDER BY fecha_hora DESC FETCH FIRST 20 ROWS ONLY""", p)
    vehiculo["alertas"] = consultar(cx, f"""
        SELECT id_alerta, fecha_alerta, tipo_alerta, severidad, estado, descripcion
          FROM {V}v_alerta_detalle WHERE id_vehiculo = :id
         ORDER BY fecha_alerta DESC FETCH FIRST 20 ROWS ONLY""", p)
    return vehiculo


def buscar_publico(cx: oracledb.Connection, placa: str) -> dict[str, Any] | None:
    return consultar_uno(cx, f"""
        SELECT id_vehiculo, placa, marca, modelo, categoria, tipo_combustible, capacidad_tanque_litros, activo
          FROM {V}v_vehiculo_publico WHERE placa = :placa""", {"placa": placa})


def guardar(cx: oracledb.Connection, id_vehiculo: int | None, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_guardar_vehiculo",
                         [d["id_modelo"], d["id_persona"], d["placa"], d.get("nro_chasis"), d.get("color"),
                          d["activo"]], id_actual=id_vehiculo, id_al_inicio=True)


# ----------------------------------------------------------------------
# Subvenciones
# ----------------------------------------------------------------------
def subvenciones(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_subvencion, id_vehiculo, placa, id_persona, titular, titular_es_propietario,
                     periodo_inicio, periodo_fin, litros_asignados, litros_consumidos, litros_disponibles,
                     estado, fecha_asignacion, fecha_agotamiento
                FROM {V}v_subvencion_detalle
               WHERE periodo_inicio >= :desde AND periodo_inicio < :hasta
                 AND (:placa IS NULL OR placa = :placa)
                 AND (:estado IS NULL OR estado = :estado)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "placa", "estado")}
    return paginar(cx, sql, params, "periodo_inicio DESC, placa", limite, desp)


def asignar_subvencion(cx: oracledb.Connection, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_asignar_subvencion",
                         [d["id_vehiculo"], d["id_persona"], d["periodo_inicio"], d["periodo_fin"], d.get("litros")])


def estado_subvencion(cx: oracledb.Connection, id_subvencion: int, estado: str) -> None:
    llamar(cx, "pkg_gestion.pr_estado_subvencion", [id_subvencion, estado])


def generar_subvenciones(cx: oracledb.Connection, mes) -> int:
    with cx.cursor() as cur:
        v_n = salida(cur)
        cur.callproc("combustible.pkg_gestion.pr_generar_subvenciones", [mes, v_n])
        return int(v_n.getvalue() or 0)
