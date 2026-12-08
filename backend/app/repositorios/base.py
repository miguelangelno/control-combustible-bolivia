"""Utilidades comunes de los repositorios."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, escalar


def paginar(conexion: oracledb.Connection, sql_base: str, params: dict[str, Any],
            orden: str, limite: int, desplazamiento: int) -> dict[str, Any]:
    """Devuelve {total, filas} de una consulta base filtrada.

    `orden` proviene siempre de una lista blanca del repositorio (nunca del
    cliente), por lo que no hay riesgo de inyección SQL.
    """
    total = escalar(conexion, f"SELECT COUNT(*) FROM ({sql_base})", params)
    filas = consultar(conexion,
                      f"{sql_base} ORDER BY {orden} OFFSET :desp ROWS FETCH NEXT :lim ROWS ONLY",
                      {**params, "desp": desplazamiento, "lim": limite})
    return {"total": total, "filas": filas}


def salida(cursor: oracledb.Cursor, tipo=oracledb.DB_TYPE_NUMBER, valor: Any = None):
    """Variable de salida (o de entrada/salida si se indica `valor`)."""
    variable = cursor.var(tipo)
    if valor is not None:
        variable.setvalue(0, valor)
    return variable


def llamar(conexion: oracledb.Connection, procedimiento: str, parametros: list) -> None:
    with conexion.cursor() as cur:
        cur.callproc(f"combustible.{procedimiento}", parametros)


def llamar_con_id(conexion: oracledb.Connection, procedimiento: str, parametros: list,
                  id_actual: int | None = None, id_al_inicio: bool = False) -> int:
    """Invoca un procedimiento que devuelve un identificador (OUT o IN OUT)."""
    with conexion.cursor() as cur:
        v_id = salida(cur, valor=id_actual)
        args = [v_id, *parametros] if id_al_inicio else [*parametros, v_id]
        cur.callproc(f"combustible.{procedimiento}", args)
        return int(v_id.getvalue())
