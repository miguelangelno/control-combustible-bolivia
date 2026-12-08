"""Parametrización: reglas de negocio y precios versionados (rol ADMIN)."""
from __future__ import annotations

from typing import Any

import oracledb

from .base import llamar, llamar_con_id


def nueva_regla(cx: oracledb.Connection, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_nueva_regla",
                         [d["codigo"], d.get("tipo_combustible"), d["valor"], d.get("descripcion")])


def activar_regla(cx: oracledb.Connection, id_regla: int, activa: int) -> None:
    llamar(cx, "pkg_gestion.pr_activar_regla", [id_regla, activa])


def actualizar_precio(cx: oracledb.Connection, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_actualizar_precio",
                         [d["tipo_combustible"], d["tipo_precio"], d["precio"], d.get("vigente_desde")])
