"""Reportes (PKG_REPORTES): historial de consumo, estadística y alertas."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import cursor_a_filas

PKG = "combustible.pkg_reportes"


def _ejecutar(cx: oracledb.Connection, proc: str, params: list, nombres: list[str]) -> dict[str, Any]:
    with cx.cursor() as cur:
        refs = [cur.var(oracledb.DB_TYPE_CURSOR) for _ in nombres]
        cur.callproc(f"{PKG}.{proc}", params + refs)
        return {n: cursor_a_filas(r.getvalue()) for n, r in zip(nombres, refs)}


def historial(cx: oracledb.Connection, placa: str, desde, hasta) -> dict[str, Any]:
    return _ejecutar(cx, "pr_analizar_historial", [placa, desde, hasta], ["resumen", "operaciones", "alertas"])


def estadistico(cx: oracledb.Connection, desde, hasta, id_sucursal: int | None) -> dict[str, Any]:
    return _ejecutar(cx, "pr_reporte_estadistico", [desde, hasta, id_sucursal],
                     ["ventas", "tendencia", "ranking", "comparacion"])


def alertas(cx: oracledb.Connection, desde, hasta) -> dict[str, Any]:
    return _ejecutar(cx, "pr_reporte_alertas", [desde, hasta], ["por_tipo", "por_estado", "reincidentes", "temporal"])


def refrescar_mv(cx: oracledb.Connection) -> None:
    with cx.cursor() as cur:
        cur.callproc(f"{PKG}.pr_refrescar_mv")
