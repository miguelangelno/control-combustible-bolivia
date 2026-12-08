"""Traducción de errores de Oracle a respuestas HTTP.

Las reglas de negocio se validan en la base (paquetes y triggers) y se
informan con RAISE_APPLICATION_ERROR(-20xxx, 'mensaje en español'). Esta capa
convierte ese código en el estado HTTP adecuado y entrega el mensaje de
negocio al usuario. Cualquier otro error se registra en el log del servidor
y se responde con un mensaje genérico (no se filtran detalles internos).
"""
from __future__ import annotations

import logging
import re

import oracledb
from fastapi import Request
from fastapi.responses import JSONResponse

log = logging.getLogger("combustible.errores")

_PREFIJO = re.compile(r"^ORA-\d{5}:\s*")

# Códigos de negocio -> estado HTTP
_SESION_INVALIDA = {20080}
_NO_AUTORIZADO = {20081, 20009}
_NO_ENCONTRADO = {20073, 20083, 20001, 20013, 20021}
_CONFLICTO = {20072, 20084, 20034, 20035, 20042, 1}
_SIN_PRIVILEGIO = {942, 1031, 2004, 28000}
_NO_DISPONIBLE = {3113, 3114, 3135, 12514, 12541, 12170, 12537, 12547, 1033, 1034, 1089}


class ErrorAplicacion(Exception):
    """Error controlado de la capa de servicio."""

    def __init__(self, estado: int, mensaje: str, codigo: str = "ERROR"):
        super().__init__(mensaje)
        self.estado = estado
        self.mensaje = mensaje
        self.codigo = codigo


def mensaje_oracle(error: oracledb.DatabaseError) -> tuple[int, str]:
    detalle = error.args[0]
    codigo = getattr(detalle, "code", 0) or 0
    texto = getattr(detalle, "message", str(detalle)) or ""
    primera = texto.strip().splitlines()[0] if texto.strip() else ""
    return codigo, _PREFIJO.sub("", primera)


def respuesta_oracle(request: Request, error: oracledb.DatabaseError) -> JSONResponse:
    codigo, mensaje = mensaje_oracle(error)
    if 20000 <= codigo <= 20999:
        if codigo in _SESION_INVALIDA:
            estado = 401
        elif codigo in _NO_AUTORIZADO:
            estado = 403
        elif codigo in _NO_ENCONTRADO or mensaje.startswith("No existe"):
            estado = 404
        elif codigo in _CONFLICTO:
            estado = 409
        else:
            estado = 422
        return JSONResponse({"detalle": mensaje, "codigo": f"ORA-{codigo}"}, status_code=estado)
    if codigo == 1:
        return JSONResponse({"detalle": "El registro ya existe (valor duplicado).", "codigo": "DUPLICADO"},
                            status_code=409)
    if codigo == 2290:
        return JSONResponse({"detalle": "Los datos no cumplen una restricción de integridad: " + mensaje,
                             "codigo": "INTEGRIDAD"}, status_code=422)
    if codigo in (2291, 2292):
        return JSONResponse({"detalle": "La operación viola una relación entre registros (clave foránea).",
                             "codigo": "INTEGRIDAD"}, status_code=409)
    if codigo in _SIN_PRIVILEGIO:
        log.warning("Acceso denegado por la base de datos en %s: ORA-%05d", request.url.path, codigo)
        return JSONResponse({"detalle": "Operación no permitida.", "codigo": "DENEGADO"}, status_code=403)
    if codigo in _NO_DISPONIBLE or str(error).startswith("DPY-"):
        log.error("Base de datos no disponible: %s", error)
        return JSONResponse({"detalle": "La base de datos no está disponible. Intente nuevamente.",
                             "codigo": "BD_NO_DISPONIBLE"}, status_code=503)
    log.exception("Error de base de datos no controlado en %s", request.url.path, exc_info=error)
    return JSONResponse({"detalle": "Error interno al procesar la solicitud.", "codigo": "ERROR_INTERNO"},
                        status_code=500)


def respuesta_aplicacion(_: Request, error: ErrorAplicacion) -> JSONResponse:
    return JSONResponse({"detalle": error.mensaje, "codigo": error.codigo}, status_code=error.estado)
