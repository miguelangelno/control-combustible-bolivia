"""Autenticación y cuentas de la aplicación (PKG_SEGURIDAD)."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar_uno
from .base import salida

PKG = "combustible.pkg_seguridad"


def obtener_credencial(cx: oracledb.Connection, username: str, ip: str, ua: str) -> dict[str, Any]:
    with cx.cursor() as cur:
        v_id, v_hash = salida(cur), salida(cur, oracledb.DB_TYPE_VARCHAR)
        v_estado, v_hasta = salida(cur, oracledb.DB_TYPE_VARCHAR), salida(cur, oracledb.DB_TYPE_TIMESTAMP)
        cur.callproc(f"{PKG}.pr_obtener_credencial", [username, ip, ua, v_id, v_hash, v_estado, v_hasta])
        id_usuario = v_id.getvalue()
        return {"id_usuario": int(id_usuario) if id_usuario is not None else None,
                "hash": v_hash.getvalue(), "estado": v_estado.getvalue(),
                "bloqueado_hasta": v_hasta.getvalue()}


def login_exitoso(cx: oracledb.Connection, id_usuario: int, ip: str, ua: str) -> None:
    with cx.cursor() as cur:
        cur.callproc(f"{PKG}.pr_login_exitoso", [id_usuario, ip, ua])


def login_fallido(cx: oracledb.Connection, id_usuario: int, ip: str, ua: str) -> bool:
    with cx.cursor() as cur:
        v_bloq = salida(cur, oracledb.DB_TYPE_VARCHAR)
        cur.callproc(f"{PKG}.pr_login_fallido", [id_usuario, ip, ua, v_bloq])
        return v_bloq.getvalue() == "S"


def logout(cx: oracledb.Connection, id_usuario: int, ip: str, ua: str) -> None:
    with cx.cursor() as cur:
        cur.callproc(f"{PKG}.pr_logout", [id_usuario, ip, ua])


def datos_usuario(cx: oracledb.Connection, id_usuario: int) -> dict[str, Any] | None:
    return consultar_uno(cx, """
        SELECT id_usuario, username, nombre_completo, correo, rol, id_sucursal, sucursal,
               debe_cambiar_clave, activo, ultimo_acceso
          FROM combustible.v_usuario_sistema
         WHERE id_usuario = :id""", {"id": id_usuario})


def cambiar_clave_propia(cx: oracledb.Connection, hash_actual: str, hash_nuevo: str) -> None:
    with cx.cursor() as cur:
        cur.callproc(f"{PKG}.pr_cambiar_clave_propia", [hash_actual, hash_nuevo])


def inicializar_clave(cx: oracledb.Connection, username: str, hash_clave: str) -> None:
    with cx.cursor() as cur:
        cur.callproc(f"{PKG}.pr_inicializar_clave", [username, hash_clave])
