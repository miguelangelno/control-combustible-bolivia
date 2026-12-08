"""Punto de entrada del servicio web (API REST) del sistema de abastecimiento.

Arquitectura por capas:
    api/          presentación HTTP (routers, validación de entrada, roles)
    servicios/    casos de uso (autenticación, periodos, alcance, dashboard)
    repositorios/ persistencia (SQL y llamadas a la API PL/SQL de Oracle)
    Oracle        reglas de negocio, integridad, auditoría y enmascaramiento
"""
from __future__ import annotations

import logging
import os
import time
from contextlib import asynccontextmanager

import oracledb
from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from . import __version__
from . import seguridad as seg
from .api import alertas, analitica, auth, estaciones, operaciones, personas, reclamos, reportes, usuarios, vehiculos
from .config import obtener_configuracion
from .db import cerrar_pools, escalar, estado_pools, iniciar_pools, sesion_lectura
from .errores import ErrorAplicacion, respuesta_aplicacion, respuesta_oracle

logging.basicConfig(level=os.getenv("LOG_NIVEL", "INFO"),
                    format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("combustible")


@asynccontextmanager
async def ciclo_de_vida(_: FastAPI):
    cfg = obtener_configuracion()
    for intento in range(1, 31):              # la base puede tardar en abrir tras un reinicio
        try:
            iniciar_pools(cfg)
            break
        except oracledb.Error as error:
            log.warning("Base de datos no disponible (intento %d/30): %s", intento, str(error).splitlines()[0])
            cerrar_pools()
            time.sleep(5)
    else:
        raise RuntimeError("No fue posible conectar con la base de datos")
    yield
    cerrar_pools()


docs = os.getenv("DOCS_HABILITADA", "false").lower() == "true"
app = FastAPI(title="Sistema de control y análisis del abastecimiento de combustibles",
              version=__version__, lifespan=ciclo_de_vida,
              docs_url="/api/docs" if docs else None, redoc_url=None,
              openapi_url="/api/openapi.json" if docs else None)


# ----------------------------------------------------------------------
# Manejo de errores
# ----------------------------------------------------------------------
_MENSAJES = {
    "missing": "es obligatorio",
    "string_too_short": "debe tener al menos {min_length} caracteres",
    "string_too_long": "debe tener como máximo {max_length} caracteres",
    "string_pattern_mismatch": "tiene un formato inválido",
    "literal_error": "debe ser uno de: {expected}",
    "greater_than": "debe ser mayor que {gt}",
    "greater_than_equal": "debe ser mayor o igual que {ge}",
    "less_than": "debe ser menor que {lt}",
    "less_than_equal": "debe ser menor o igual que {le}",
    "int_parsing": "debe ser un número entero",
    "float_parsing": "debe ser numérico",
    "date_parsing": "no es una fecha válida (AAAA-MM-DD)",
    "date_from_datetime_parsing": "no es una fecha válida (AAAA-MM-DD)",
    "datetime_parsing": "no es una fecha y hora válida",
    "datetime_from_date_parsing": "no es una fecha y hora válida",
    "bool_parsing": "debe ser verdadero o falso",
    "extra_forbidden": "no es un campo permitido",
    "json_invalid": "el cuerpo no es un JSON válido",
}


@app.exception_handler(RequestValidationError)
async def _validacion(_: Request, error: RequestValidationError):
    detalles = []
    for e in error.errors():
        campo = ".".join(str(p) for p in e.get("loc", ()) if p not in ("body", "query", "path"))
        plantilla = _MENSAJES.get(e.get("type", ""))
        if plantilla:
            try:
                mensaje = plantilla.format(**(e.get("ctx") or {}))
            except (KeyError, IndexError):
                mensaje = plantilla
        else:
            mensaje = str(e.get("msg", "valor inválido")).removeprefix("Value error, ")
        detalles.append({"campo": campo or "(general)", "mensaje": mensaje})
    resumen = "; ".join(f"{d['campo']}: {d['mensaje']}" for d in detalles[:4])
    return JSONResponse({"detalle": f"Datos inválidos — {resumen}", "codigo": "VALIDACION", "errores": detalles},
                        status_code=422)


@app.exception_handler(ErrorAplicacion)
async def _aplicacion(request: Request, error: ErrorAplicacion):
    return respuesta_aplicacion(request, error)


@app.exception_handler(oracledb.DatabaseError)
async def _oracle(request: Request, error: oracledb.DatabaseError):
    return respuesta_oracle(request, error)


@app.exception_handler(oracledb.Error)
async def _oracle_conexion(request: Request, error: oracledb.Error):
    log.error("Error de conexión con la base en %s: %s", request.url.path, error)
    return JSONResponse({"detalle": "La base de datos no está disponible. Intente nuevamente.",
                         "codigo": "BD_NO_DISPONIBLE"}, status_code=503)


@app.exception_handler(Exception)
async def _no_controlado(request: Request, error: Exception):
    log.exception("Error no controlado en %s", request.url.path, exc_info=error)
    return JSONResponse({"detalle": "Error interno al procesar la solicitud.", "codigo": "ERROR_INTERNO"},
                        status_code=500)


# ----------------------------------------------------------------------
# Cabeceras de seguridad y renovación deslizante de la sesión
# ----------------------------------------------------------------------
@app.middleware("http")
async def _cabeceras(request: Request, call_next):
    respuesta = await call_next(request)
    usuario = getattr(request.state, "usuario", None)
    if usuario is not None and not getattr(request.state, "sin_renovar", False) and respuesta.status_code < 400:
        seg.renovar_si_corresponde(usuario, respuesta)
    respuesta.headers["X-Content-Type-Options"] = "nosniff"
    respuesta.headers["X-Frame-Options"] = "DENY"
    respuesta.headers["Referrer-Policy"] = "no-referrer"
    respuesta.headers["Cache-Control"] = "no-store"
    respuesta.headers["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'"
    return respuesta


# ----------------------------------------------------------------------
# Salud del servicio (sin datos internos: lo consulta el balanceador)
# ----------------------------------------------------------------------
@app.get("/api/salud", tags=["Salud"], summary="Estado del servicio y de la base de datos")
def salud():
    try:
        with sesion_lectura("dash", "salud") as cx:
            escalar(cx, "SELECT 1 FROM dual")
        return {"estado": "ok", "bd": "ok", "version": __version__}
    except (oracledb.Error, KeyError):
        return JSONResponse({"estado": "degradado", "bd": "no disponible"}, status_code=503)


@app.get("/api/salud/detalle", tags=["Salud"], summary="Ocupación de los pools de conexión (ADMIN)")
def salud_detalle(request: Request):
    usuario = seg.usuario_actual(request)
    if usuario.rol != "ADMIN":
        raise ErrorAplicacion(403, "Solo el administrador consulta el detalle técnico.", "ROL")
    return {"pools": estado_pools(), "version": __version__}


for modulo in (auth, usuarios, personas, vehiculos, estaciones, operaciones, alertas, reclamos, reportes, analitica):
    app.include_router(modulo.router)
