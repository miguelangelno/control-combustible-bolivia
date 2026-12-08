"""Casos de uso de autenticación y cuenta propia.

Flujo de inicio de sesión (la contraseña nunca llega a la base):
  1. Límite por IP (anti fuerza bruta distribuida sobre varias cuentas).
  2. PKG_SEGURIDAD.PR_OBTENER_CREDENCIAL devuelve el hash solo si la cuenta
     está habilitada; cualquier otro caso queda registrado en la bitácora.
  3. Verificación PBKDF2 en esta capa (tiempo constante, hash señuelo si la
     cuenta no existe, para no permitir enumerar usuarios).
  4. Éxito o fallo se registran en la base; 5 fallos bloquean 15 minutos.
"""
from __future__ import annotations

import logging
from typing import Any

import oracledb

from .. import seguridad as seg
from ..db import sesion_app
from ..errores import ErrorAplicacion
from ..repositorios import auth as repo

log = logging.getLogger("combustible.auth")

MENSAJE_GENERICO = ("Usuario o contraseña incorrectos, o la cuenta no está habilitada "
                    "(tras 5 intentos fallidos se bloquea 15 minutos).")


def _emitir(datos: dict[str, Any]) -> tuple[str, int]:
    return seg.emitir_token(int(datos["id_usuario"]), datos["username"], datos["nombre_completo"],
                            datos["rol"], datos["id_sucursal"], datos["debe_cambiar_clave"] == "S")


def iniciar_sesion(username: str, clave: str, ip: str, ua: str) -> tuple[dict[str, Any], str, int]:
    seg.registrar_intento_ip(ip)
    username = username.strip().lower()
    with sesion_app(None, ip, "login") as cx:
        cred = repo.obtener_credencial(cx, username, ip, ua)
        if cred["estado"] != "OK":
            seg.verificar_hash(clave, None)          # iguala el tiempo de respuesta
            raise ErrorAplicacion(401, MENSAJE_GENERICO, "CREDENCIALES")
        if not seg.verificar_hash(clave, cred["hash"]):
            if repo.login_fallido(cx, cred["id_usuario"], ip, ua):
                log.warning("Cuenta %s bloqueada por intentos fallidos desde %s", username, ip)
            raise ErrorAplicacion(401, MENSAJE_GENERICO, "CREDENCIALES")
        repo.login_exitoso(cx, cred["id_usuario"], ip, ua)
        datos = repo.datos_usuario(cx, cred["id_usuario"])
    token, exp = _emitir(datos)
    return _perfil(datos), token, exp


def _perfil(datos: dict[str, Any]) -> dict[str, Any]:
    return {"id_usuario": datos["id_usuario"], "username": datos["username"],
            "nombre_completo": datos["nombre_completo"], "rol": datos["rol"],
            "id_sucursal": datos["id_sucursal"], "estacion": datos["sucursal"],
            "debe_cambiar_clave": datos["debe_cambiar_clave"] == "S",
            "ultimo_acceso": datos["ultimo_acceso"]}


def perfil(usuario: seg.Usuario, ip: str) -> dict[str, Any]:
    with sesion_app(usuario.username, ip, "perfil") as cx:
        datos = repo.datos_usuario(cx, usuario.id)
    if not datos:
        raise ErrorAplicacion(401, "La cuenta ya no existe.", "NO_AUTENTICADO")
    return _perfil(datos)


def cambiar_clave(usuario: seg.Usuario, actual: str, nueva: str, ip: str, ua: str) -> tuple[str, int]:
    seg.validar_politica(nueva, usuario.username)
    if actual == nueva:
        raise ErrorAplicacion(422, "La nueva contraseña debe ser distinta de la actual.", "CLAVE_REPETIDA")
    with sesion_app(usuario.username, ip, "cambiar_clave") as cx:
        cred = repo.obtener_credencial(cx, usuario.username, ip, ua)
        if cred["estado"] != "OK":
            seg.revocar(usuario)
            raise ErrorAplicacion(401, "La cuenta no está habilitada. Inicie sesión nuevamente.", "NO_AUTENTICADO")
        if not seg.verificar_hash(actual, cred["hash"]):
            # Un intento fallido aquí cuenta igual que en el login: protege
            # frente a una sesión robada que intente adivinar la contraseña.
            if repo.login_fallido(cx, usuario.id, ip, ua):
                seg.revocar(usuario)
                raise ErrorAplicacion(401, "Cuenta bloqueada por intentos fallidos.", "BLOQUEADA")
            raise ErrorAplicacion(422, "La contraseña actual no es válida.", "CLAVE_ACTUAL")
        repo.cambiar_clave_propia(cx, cred["hash"], seg.generar_hash(nueva))
        datos = repo.datos_usuario(cx, usuario.id)
    seg.revocar(usuario)                         # la sesión anterior deja de valer
    seg.invalidar_cuenta(usuario.id)
    return _emitir(datos)


def cerrar_sesion(usuario: seg.Usuario, ip: str, ua: str) -> None:
    seg.revocar(usuario)
    try:
        with sesion_app(usuario.username, ip, "logout") as cx:
            repo.logout(cx, usuario.id, ip, ua)
    except oracledb.Error:
        log.warning("No se pudo registrar el cierre de sesión de %s", usuario.username)
