"""Cuentas de la aplicación (USUARIO_SISTEMA, administradas por PKG_SEGURIDAD)."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar
from .base import llamar, llamar_con_id, paginar

V = "combustible."


def listar(cx: oracledb.Connection, texto: str | None, rol: str | None, activo: int | None,
           limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_usuario, username, id_persona, nombre_completo, correo, rol, id_sucursal, sucursal,
                     activo, intentos_fallidos, bloqueado_hasta, ultimo_acceso, fecha_creacion,
                     debe_cambiar_clave, tiene_clave
                FROM {V}v_usuario_sistema
               WHERE (:texto IS NULL OR username LIKE :patron OR UPPER(nombre_completo) LIKE UPPER(:patron))
                 AND (:rol IS NULL OR rol = :rol)
                 AND (:activo IS NULL OR activo = :activo)"""
    patron = f"%{texto.strip().lower()}%" if texto else None
    return paginar(cx, sql, {"texto": texto, "patron": patron, "rol": rol, "activo": activo},
                   "rol, username", limite, desp)


def revisores(cx: oracledb.Connection) -> list[dict[str, Any]]:
    return consultar(cx, f"""SELECT id_usuario, username, nombre_completo, rol FROM {V}v_usuario_sistema
                              WHERE rol IN ('ADMIN', 'INSPECTOR_ANH') AND activo = 1
                              ORDER BY rol, username""")


def crear(cx: oracledb.Connection, d: dict[str, Any], hash_clave: str) -> int:
    return llamar_con_id(cx, "pkg_seguridad.pr_crear_usuario",
                         [d["username"], d["id_persona"], d["rol"], d.get("id_sucursal"), hash_clave])


def actualizar(cx: oracledb.Connection, id_usuario: int, d: dict[str, Any]) -> None:
    llamar(cx, "pkg_seguridad.pr_actualizar_usuario", [id_usuario, d["rol"], d.get("id_sucursal"), d["activo"]])


def restablecer_clave(cx: oracledb.Connection, id_usuario: int, hash_clave: str) -> None:
    llamar(cx, "pkg_seguridad.pr_restablecer_clave", [id_usuario, hash_clave])


def desbloquear(cx: oracledb.Connection, id_usuario: int) -> None:
    llamar(cx, "pkg_seguridad.pr_desbloquear", [id_usuario])
