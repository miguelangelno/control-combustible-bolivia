"""Capa de persistencia: pools de conexiones a Oracle y utilidades de ejecución.

Tres pools, uno por cuenta de base de datos (mínimo privilegio):
  * app  -> APP_COMBUSTIBLE (R_APLICACION): API PL/SQL transaccional. Antes de
            cada uso se fija la identidad del usuario final con
            PKG_CONTEXTO.PR_ESTABLECER, de modo que triggers, vistas
            enmascaradas y Unified Auditing (CLIENT_IDENTIFIER) conozcan quién
            actúa; al devolver la conexión se limpia el contexto.
  * dash -> DASH_LECTOR (R_ANALISTA): solo lectura para el dashboard.
  * aud  -> AUD_LECTOR (AUDIT_VIEWER + R_AUDITOR): bitácoras de auditoría.
"""
from __future__ import annotations

import logging
from contextlib import contextmanager
from typing import Any, Iterator

import oracledb

from .config import Configuracion

log = logging.getLogger("combustible.db")

_pools: dict[str, oracledb.ConnectionPool] = {}

MODULO = "api-combustible"


def iniciar_pools(cfg: Configuracion) -> None:
    """Crea los pools. Los CLOB se reciben como texto (bitácoras JSON)."""
    oracledb.defaults.fetch_lobs = False
    comunes = dict(dsn=cfg.dsn, getmode=oracledb.POOL_GETMODE_TIMEDWAIT,
                   wait_timeout=10_000, timeout=300, ping_interval=60,
                   stmtcachesize=40)
    _pools["app"] = oracledb.create_pool(user=cfg.usuario_app, password=cfg.clave_app,
                                         min=2, max=cfg.pool_app_max, increment=1, **comunes)
    _pools["dash"] = oracledb.create_pool(user=cfg.usuario_dash, password=cfg.clave_dash,
                                          min=1, max=cfg.pool_lectura_max, increment=1, **comunes)
    _pools["aud"] = oracledb.create_pool(user=cfg.usuario_aud, password=cfg.clave_aud,
                                         min=1, max=cfg.pool_lectura_max, increment=1, **comunes)
    log.info("Pools de conexión creados contra %s", cfg.dsn)


def cerrar_pools() -> None:
    for nombre, pool in list(_pools.items()):
        try:
            pool.close(force=True)
        except oracledb.Error:
            log.warning("No se pudo cerrar el pool %s", nombre)
        _pools.pop(nombre, None)


def estado_pools() -> dict[str, dict[str, int]]:
    return {n: {"abiertas": p.opened, "ocupadas": p.busy, "maximo": p.max} for n, p in _pools.items()}


@contextmanager
def sesion_app(usuario: str | None, ip: str | None, accion: str = "") -> Iterator[oracledb.Connection]:
    """Conexión del pool de aplicación con la identidad del usuario final."""
    conexion = _pools["app"].acquire()
    try:
        conexion.module = MODULO
        conexion.action = accion[:60]
        if usuario:
            with conexion.cursor() as cur:
                cur.callproc("combustible.pkg_contexto.pr_establecer", [usuario, ip])
        yield conexion
    finally:
        _devolver(conexion)


def _devolver(conexion: oracledb.Connection) -> None:
    try:
        conexion.rollback()   # nunca queda una transacción abierta en el pool
        with conexion.cursor() as cur:
            cur.callproc("combustible.pkg_contexto.pr_limpiar")
        _pools["app"].release(conexion)
    except oracledb.Error:
        # Conexión dañada: se descarta en lugar de devolverla al pool
        _pools["app"].drop(conexion)


@contextmanager
def sesion_lectura(pool: str, accion: str = "", usuario: str | None = None) -> Iterator[oracledb.Connection]:
    """Conexión de solo lectura (dashboard o auditoría).

    CLIENT_IDENTIFIER lleva el usuario final: la auditoría unificada registra
    quién consultó aunque la cuenta de base de datos sea compartida.
    """
    conexion = _pools[pool].acquire()
    try:
        conexion.module = MODULO
        conexion.action = accion[:60]
        # Nunca se asigna "": el modo thin corta la sesión (DPY-4011). El valor fijo
        # evita además que la conexión conserve la identidad del usuario anterior.
        conexion.client_identifier = (usuario or "sistema")[:64]
        yield conexion
    finally:
        _pools[pool].release(conexion)


# ----------------------------------------------------------------------
# Utilidades de ejecución
# ----------------------------------------------------------------------
def _filas(cursor: oracledb.Cursor) -> list[dict[str, Any]]:
    columnas = [d[0].lower() for d in cursor.description]
    return [dict(zip(columnas, fila)) for fila in cursor.fetchall()]


def consultar(conexion: oracledb.Connection, sql: str, params: dict | None = None,
              maximo: int | None = None) -> list[dict[str, Any]]:
    with conexion.cursor() as cur:
        cur.arraysize = 500
        cur.execute(sql, params or {})
        if maximo:
            columnas = [d[0].lower() for d in cur.description]
            return [dict(zip(columnas, f)) for f in cur.fetchmany(maximo)]
        return _filas(cur)


def consultar_uno(conexion: oracledb.Connection, sql: str, params: dict | None = None) -> dict[str, Any] | None:
    filas = consultar(conexion, sql, params, maximo=1)
    return filas[0] if filas else None


def escalar(conexion: oracledb.Connection, sql: str, params: dict | None = None) -> Any:
    with conexion.cursor() as cur:
        cur.execute(sql, params or {})
        fila = cur.fetchone()
        return fila[0] if fila else None


def cursor_a_filas(ref: oracledb.Cursor | None) -> list[dict[str, Any]]:
    """Convierte un SYS_REFCURSOR devuelto por PL/SQL en lista de dicts."""
    if ref is None:
        return []
    try:
        return _filas(ref)
    finally:
        ref.close()
