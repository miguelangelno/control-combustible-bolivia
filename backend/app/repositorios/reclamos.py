"""Reclamos de calidad del combustible."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import escalar
from .base import llamar, llamar_con_id, paginar

V = "combustible."


def listar(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_reclamo, fecha_reclamo, fecha_resolucion, estado, descripcion, id_sucursal, sucursal,
                     id_despacho, nro_lote, tipo_combustible, planta, persona, placa
                FROM {V}v_reclamo_detalle
               WHERE fecha_reclamo >= :desde AND fecha_reclamo < :hasta
                 AND (:estado IS NULL OR estado = :estado)
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "estado", "id_sucursal")}
    return paginar(cx, sql, params, "fecha_reclamo DESC, id_reclamo DESC", limite, desp)


def sucursal_de(cx: oracledb.Connection, id_reclamo: int) -> int | None:
    return escalar(cx, f"SELECT id_sucursal FROM {V}v_reclamo_detalle WHERE id_reclamo = :id", {"id": id_reclamo})


def registrar(cx: oracledb.Connection, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_registrar_reclamo",
                         [d["id_sucursal"], d.get("id_despacho"), d.get("ci"), d.get("placa"), d["descripcion"]])


def cambiar_estado(cx: oracledb.Connection, id_reclamo: int, estado: str) -> None:
    llamar(cx, "pkg_gestion.pr_estado_reclamo", [id_reclamo, estado])
