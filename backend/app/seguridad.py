"""Seguridad de la aplicación: contraseñas, sesión y control de acceso.

* Contraseñas: PBKDF2-HMAC-SHA256 con 600 000 iteraciones y sal aleatoria de
  16 bytes (recomendación OWASP 2023+). Formato almacenado, validado también
  por la base (PKG_SEGURIDAD y TRG_USUARIO_VALIDAR):
      pbkdf2_sha256$<iteraciones>$<sal base64>$<hash base64>
  La base nunca recibe ni guarda la contraseña en claro.
* Sesión: JWT HS256 firmado, en cookie HttpOnly + SameSite=Strict (+Secure
  en producción). Expira por inactividad (renovación deslizante).
* CSRF: además de SameSite=Strict, toda petición que modifica estado debe
  traer la cabecera X-Requested-With (un formulario de otro sitio no puede
  enviarla sin CORS, que no está habilitado).
* Fuerza bruta: bloqueo por cuenta en la base (5 intentos / 15 min) y límite
  por IP en memoria.
* Vigencia: cada minuto como máximo se confirma en la base que la cuenta
  sigue ACTIVA, con el mismo rol/estación y sin restablecimiento pendiente;
  si un administrador la desactiva, cambia su rol o restablece su
  contraseña, la sesión deja de valer.

La lista de revocación, el límite por IP y la caché de vigencia viven en la
memoria del proceso: el servicio se ejecuta con un único proceso (uvicorn
sin --workers) y un pool de hilos.
"""
from __future__ import annotations

import base64
import hashlib
import hmac
import os
import re
import threading
import time
import uuid
from collections import deque
from dataclasses import dataclass

import jwt
from fastapi import Depends, Request

from .config import obtener_configuracion
from .errores import ErrorAplicacion

ITERACIONES = 600_000
COOKIE = "sesion_comb"
CABECERA_CSRF = "x-requested-with"
ROLES = ("ADMIN", "ANALISTA", "INSPECTOR_ANH", "OPERADOR_ESTACION")

# Hash de referencia para igualar el tiempo de respuesta cuando el usuario no
# existe (evita enumerar cuentas midiendo tiempos).
_HASH_SENUELO = None


# ----------------------------------------------------------------------
# Contraseñas
# ----------------------------------------------------------------------
def generar_hash(clave: str, iteraciones: int = ITERACIONES) -> str:
    sal = os.urandom(16)
    derivada = hashlib.pbkdf2_hmac("sha256", clave.encode("utf-8"), sal, iteraciones)
    return "pbkdf2_sha256${}${}${}".format(
        iteraciones, base64.b64encode(sal).decode(), base64.b64encode(derivada).decode())


def verificar_hash(clave: str, almacenado: str | None) -> bool:
    global _HASH_SENUELO
    if not almacenado:
        if _HASH_SENUELO is None:
            _HASH_SENUELO = generar_hash("senuelo-no-valido")
        almacenado = _HASH_SENUELO
        resultado_forzado = False
    else:
        resultado_forzado = True
    almacenado = almacenado.removeprefix("temp:")   # contraseña temporal: mismo algoritmo
    try:
        algoritmo, iteraciones, sal, esperado = almacenado.split("$")
        if algoritmo != "pbkdf2_sha256":
            return False
        calculado = hashlib.pbkdf2_hmac("sha256", clave.encode("utf-8"),
                                        base64.b64decode(sal), int(iteraciones))
        coincide = hmac.compare_digest(calculado, base64.b64decode(esperado))
        return coincide and resultado_forzado
    except (ValueError, TypeError):
        return False


_POLITICA = re.compile(r"^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{10,64}$")


def validar_politica(clave: str, usuario: str | None = None) -> None:
    """Política de contraseñas de la aplicación (ISO 27002:2022 5.17)."""
    if not _POLITICA.match(clave or ""):
        raise ErrorAplicacion(422, "La contraseña debe tener entre 10 y 64 caracteres e incluir "
                                   "mayúsculas, minúsculas, dígitos y al menos un símbolo.", "CLAVE_DEBIL")
    if usuario and usuario.lower() in clave.lower():
        raise ErrorAplicacion(422, "La contraseña no puede contener el nombre de usuario.", "CLAVE_DEBIL")


# ----------------------------------------------------------------------
# Sesión (JWT en cookie)
# ----------------------------------------------------------------------
@dataclass(frozen=True)
class Usuario:
    id: int
    username: str
    nombre: str
    rol: str
    id_sucursal: int | None
    debe_cambiar_clave: bool
    jti: str
    exp: int

    def tiene_rol(self, *roles: str) -> bool:
        return self.rol in roles


_revocados: dict[str, float] = {}
_candado = threading.Lock()


def emitir_token(id_usuario: int, username: str, nombre: str, rol: str,
                 id_sucursal: int | None, debe_cambiar: bool) -> tuple[str, int]:
    cfg = obtener_configuracion()
    ahora = int(time.time())
    exp = ahora + cfg.minutos_sesion * 60
    carga = {"sub": username, "uid": id_usuario, "nom": nombre, "rol": rol, "suc": id_sucursal,
             "cc": debe_cambiar, "iat": ahora, "exp": exp, "jti": uuid.uuid4().hex,
             "iss": "tbd-combustible"}
    return jwt.encode(carga, cfg.jwt_secreto, algorithm="HS256"), exp


def decodificar_token(token: str) -> Usuario | None:
    cfg = obtener_configuracion()
    try:
        c = jwt.decode(token, cfg.jwt_secreto, algorithms=["HS256"], issuer="tbd-combustible",
                       options={"require": ["exp", "iat", "sub", "jti"]})
    except jwt.PyJWTError:
        return None
    with _candado:
        if c["jti"] in _revocados:
            return None
    return Usuario(id=int(c["uid"]), username=c["sub"], nombre=c.get("nom", ""), rol=c["rol"],
                   id_sucursal=c.get("suc"), debe_cambiar_clave=bool(c.get("cc")),
                   jti=c["jti"], exp=int(c["exp"]))


def revocar(usuario: Usuario) -> None:
    ahora = time.time()
    with _candado:
        _revocados[usuario.jti] = usuario.exp
        for jti, exp in list(_revocados.items()):
            if exp < ahora:
                _revocados.pop(jti, None)


def fijar_cookie(respuesta, token: str, exp: int) -> None:
    cfg = obtener_configuracion()
    respuesta.set_cookie(COOKIE, token, max_age=max(0, exp - int(time.time())), httponly=True,
                         secure=cfg.cookie_segura, samesite="strict", path="/")


def renovar_si_corresponde(usuario: Usuario, respuesta) -> None:
    """Expiración deslizante: pasada la mitad de la vida del token se emite uno
    nuevo (la sesión expira tras `minutos_sesion` de inactividad)."""
    cfg = obtener_configuracion()
    if usuario.exp - time.time() < cfg.minutos_sesion * 30:
        token, exp = emitir_token(usuario.id, usuario.username, usuario.nombre, usuario.rol,
                                  usuario.id_sucursal, usuario.debe_cambiar_clave)
        fijar_cookie(respuesta, token, exp)


def borrar_cookie(respuesta) -> None:
    cfg = obtener_configuracion()
    respuesta.delete_cookie(COOKIE, path="/", httponly=True, secure=cfg.cookie_segura, samesite="strict")


# ----------------------------------------------------------------------
# Dependencias de FastAPI
# ----------------------------------------------------------------------
_RUTAS_CAMBIO_CLAVE = {"/api/auth/yo", "/api/auth/cambiar-clave", "/api/auth/logout"}


def ip_cliente(request: Request) -> str:
    return (request.client.host if request.client else "desconocida")[:45]


def agente(request: Request) -> str:
    return (request.headers.get("user-agent") or "")[:250]


_VIGENCIA_SEG = 60
_vigencia: dict[int, tuple[float, tuple]] = {}


def invalidar_cuenta(id_usuario: int) -> None:
    with _candado:
        _vigencia.pop(id_usuario, None)


def _cuenta_vigente(usuario: Usuario) -> bool:
    ahora = time.monotonic()
    with _candado:
        cache = _vigencia.get(usuario.id)
    if cache is None or ahora - cache[0] > _VIGENCIA_SEG:
        from .db import consultar_uno, sesion_app   # import diferido (evita ciclo)
        with sesion_app(None, None, "vigencia") as cx:
            fila = consultar_uno(cx, """SELECT activo, rol, id_sucursal, debe_cambiar_clave
                                          FROM combustible.v_cuenta_sesion
                                         WHERE id_usuario = :id""", {"id": usuario.id})
        datos = ((fila["activo"], fila["rol"], fila["id_sucursal"], fila["debe_cambiar_clave"] == "S")
                 if fila else (0, None, None, False))
        with _candado:
            _vigencia[usuario.id] = (ahora, datos)
    else:
        datos = cache[1]
    # Un restablecimiento de contraseña por el ADMIN también cierra las sesiones abiertas
    return datos == (1, usuario.rol, usuario.id_sucursal, usuario.debe_cambiar_clave)


def usuario_actual(request: Request) -> Usuario:
    token = request.cookies.get(COOKIE)
    usuario = decodificar_token(token) if token else None
    if usuario is None:
        raise ErrorAplicacion(401, "Sesión no iniciada o expirada.", "NO_AUTENTICADO")
    if not _cuenta_vigente(usuario):
        revocar(usuario)
        raise ErrorAplicacion(401, "Su cuenta fue modificada o desactivada. Inicie sesión nuevamente.",
                              "NO_AUTENTICADO")
    if request.method not in ("GET", "HEAD", "OPTIONS") and not request.headers.get(CABECERA_CSRF):
        raise ErrorAplicacion(403, "Solicitud rechazada (falta la cabecera anti-CSRF).", "CSRF")
    if usuario.debe_cambiar_clave and request.url.path not in _RUTAS_CAMBIO_CLAVE:
        raise ErrorAplicacion(403, "Debe cambiar su contraseña antes de continuar.", "CAMBIO_CLAVE_REQUERIDO")
    request.state.usuario = usuario
    return usuario


def requiere_roles(*roles: str):
    """Fábrica de dependencias: exige que el usuario tenga alguno de los roles."""
    def _verificar(usuario: Usuario = Depends(usuario_actual)) -> Usuario:
        if usuario.rol not in roles:
            raise ErrorAplicacion(403, f"Su rol ({usuario.rol}) no tiene acceso a esta función.", "ROL")
        return usuario
    return _verificar


# ----------------------------------------------------------------------
# Límite de intentos de inicio de sesión por IP (ventana deslizante 15 min)
# ----------------------------------------------------------------------
_intentos_ip: dict[str, deque] = {}


def registrar_intento_ip(ip: str) -> None:
    cfg = obtener_configuracion()
    ahora = time.time()
    with _candado:
        cola = _intentos_ip.setdefault(ip, deque())
        while cola and ahora - cola[0] > 900:
            cola.popleft()
        if len(cola) >= cfg.intentos_ip_ventana:
            raise ErrorAplicacion(429, "Demasiados intentos de inicio de sesión desde su dirección. "
                                       "Espere unos minutos.", "LIMITE_IP")
        cola.append(ahora)
