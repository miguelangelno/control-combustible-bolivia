"""Estaciones (sucursales), surtidores, tanques, despachos, mediciones e
inspecciones: control volumétrico."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, consultar_uno, escalar
from .base import llamar_con_id, paginar, salida

V = "combustible."


def listar(cx: oracledb.Connection, id_sucursal: int | None) -> list[dict[str, Any]]:
    return consultar(cx, f"""
        SELECT s.id_sucursal, s.codigo_anh, s.nombre, s.empresa, s.zona, s.direccion, s.latitud, s.longitud,
               s.activa, l.id_localidad, l.ciudad, l.departamento,
               b.tanques, b.capacidad_litros, b.saldo_estimado, b.nivel_pct, b.autonomia_min_dias,
               b.diferencia_acumulada, b.mediciones_fuera_rango
          FROM {V}sucursal s
          JOIN {V}localidad l ON l.id_localidad = s.id_localidad
          LEFT JOIN (SELECT id_sucursal, COUNT(*) AS tanques, SUM(capacidad_litros) AS capacidad_litros,
                            SUM(saldo_estimado) AS saldo_estimado,
                            ROUND(SUM(saldo_estimado) * 100 / SUM(capacidad_litros), 1) AS nivel_pct,
                            MIN(autonomia_dias) AS autonomia_min_dias,
                            ROUND(SUM(diferencia_acumulada), 2) AS diferencia_acumulada,
                            SUM(mediciones_fuera_rango) AS mediciones_fuera_rango
                       FROM {V}v_balance_tanque
                      WHERE (:id IS NULL OR id_sucursal = :id)
                      GROUP BY id_sucursal) b ON b.id_sucursal = s.id_sucursal
         WHERE (:id IS NULL OR s.id_sucursal = :id)
         ORDER BY s.codigo_anh""", {"id": id_sucursal})


def obtener(cx: oracledb.Connection, id_sucursal: int) -> dict[str, Any] | None:
    p = {"id": id_sucursal}
    estacion = consultar_uno(cx, f"""
        SELECT s.*, l.ciudad, l.departamento FROM {V}sucursal s
          JOIN {V}localidad l ON l.id_localidad = s.id_localidad
         WHERE s.id_sucursal = :id""", p)
    if not estacion:
        return None
    estacion["tanques"] = consultar(cx, f"""
        SELECT id_tanque, tipo_combustible, capacidad_litros, stock_inicial_litros, activo, recibido_litros,
               ultimo_despacho, vendido_litros, saldo_estimado, nivel_pct, ritmo_diario, autonomia_dias,
               ultima_medicion, ultimo_medido, diferencia_acumulada, diferencia_sobre_ventas_pct,
               mediciones_fuera_rango
          FROM {V}v_balance_tanque WHERE id_sucursal = :id ORDER BY tipo_combustible""", p)
    estacion["surtidores"] = consultar(cx, f"""SELECT id_surtidor, numero, tipo_combustible, activo
                                                 FROM {V}surtidor WHERE id_sucursal = :id ORDER BY numero""", p)
    return estacion


def sucursal_de_tanque(cx: oracledb.Connection, id_tanque: int) -> int | None:
    return escalar(cx, f"SELECT id_sucursal FROM {V}tanque_estacion WHERE id_tanque = :id", {"id": id_tanque})


def sucursal_de_surtidor(cx: oracledb.Connection, id_surtidor: int) -> int | None:
    return escalar(cx, f"SELECT id_sucursal FROM {V}surtidor WHERE id_surtidor = :id", {"id": id_surtidor})


def despachos(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_despacho, fecha_hora, id_sucursal, sucursal, planta, tipo_combustible, nro_lote,
                     litros, placa_cisterna
                FROM {V}v_despacho_detalle
               WHERE fecha_hora >= :desde AND fecha_hora < :hasta
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
                 AND (:combustible IS NULL OR tipo_combustible = :combustible)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "id_sucursal", "combustible")}
    return paginar(cx, sql, params, "fecha_hora DESC, id_despacho DESC", limite, desp)


def mediciones(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_medicion, fecha_hora, id_tanque, id_sucursal, tipo_combustible, capacidad_litros,
                     litros_medidos, saldo_estimado, diferencia_litros, diferencia_incremental, pct_capacidad,
                     observaciones
                FROM {V}v_medicion_diferencia
               WHERE fecha_hora >= :desde AND fecha_hora < :hasta
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
                 AND (:combustible IS NULL OR tipo_combustible = :combustible)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "id_sucursal", "combustible")}
    return paginar(cx, sql, params, "fecha_hora DESC, id_medicion DESC", limite, desp)


def inspecciones(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_inspeccion, fecha_hora, id_sucursal, codigo_anh, sucursal, inspector, resultado,
                     SUBSTR(observaciones, 1, 1000) AS observaciones
                FROM {V}v_inspeccion_detalle
               WHERE fecha_hora >= :desde AND fecha_hora < :hasta
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
                 AND (:resultado IS NULL OR resultado = :resultado)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "id_sucursal", "resultado")}
    return paginar(cx, sql, params, "fecha_hora DESC, id_inspeccion DESC", limite, desp)


# ----------------------------------------------------------------------
# Escrituras (API PL/SQL)
# ----------------------------------------------------------------------
def guardar(cx: oracledb.Connection, id_sucursal: int | None, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_guardar_sucursal",
                         [d["id_localidad"], d["codigo_anh"], d["nombre"], d["empresa"], d.get("zona"),
                          d.get("direccion"), d["latitud"], d["longitud"], d["activa"]],
                         id_actual=id_sucursal, id_al_inicio=True)


def guardar_surtidor(cx: oracledb.Connection, id_surtidor: int | None, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_guardar_surtidor",
                         [d["id_sucursal"], d["numero"], d["tipo_combustible"], d["activo"]],
                         id_actual=id_surtidor, id_al_inicio=True)


def guardar_tanque(cx: oracledb.Connection, id_tanque: int | None, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_guardar_tanque",
                         [d["id_sucursal"], d["tipo_combustible"], d["capacidad_litros"],
                          d["stock_inicial_litros"], d["activo"]], id_actual=id_tanque, id_al_inicio=True)


def guardar_planta(cx: oracledb.Connection, id_planta: int | None, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_guardar_planta", [d["nombre"], d.get("ubicacion")],
                         id_actual=id_planta, id_al_inicio=True)


def registrar_despacho(cx: oracledb.Connection, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_cargas.pr_registrar_despacho",
                         [d["id_sucursal"], d["id_planta"], d["tipo_combustible"], d.get("nro_lote"),
                          d["litros"], d.get("placa_cisterna"), d.get("fecha_hora")])


def registrar_medicion(cx: oracledb.Connection, d: dict[str, Any]) -> dict[str, Any]:
    with cx.cursor() as cur:
        v_id, v_dif, v_pct, v_al = (salida(cur) for _ in range(4))
        cur.callproc("combustible.pkg_cargas.pr_registrar_medicion",
                     [d["id_tanque"], d["litros_medidos"], d.get("observaciones"), d.get("fecha_hora"),
                      v_id, v_dif, v_pct, v_al])
        return {"id_medicion": int(v_id.getvalue()), "diferencia_litros": v_dif.getvalue(),
                "diferencia_pct": v_pct.getvalue(), "alertas": int(v_al.getvalue() or 0)}


def registrar_inspeccion(cx: oracledb.Connection, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_registrar_inspeccion",
                         [d["id_sucursal"], d["inspector"], d.get("fecha_hora"), d["resultado"],
                          d.get("observaciones")])
