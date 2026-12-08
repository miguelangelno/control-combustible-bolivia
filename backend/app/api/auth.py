"""Autenticación: inicio y cierre de sesión, perfil y cambio de contraseña."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Request, Response

from .. import seguridad as seg
from ..errores import ErrorAplicacion
from ..servicios import auth as servicio
from .esquemas import CambioClave, Login

router = APIRouter(prefix="/api/auth", tags=["Autenticación"])


@router.post("/login", summary="Iniciar sesión")
def login(datos: Login, request: Request, response: Response):
    # Protección CSRF del propio login (evita forzar el inicio de sesión desde otro sitio)
    if not request.headers.get(seg.CABECERA_CSRF):
        raise ErrorAplicacion(403, "Solicitud rechazada (falta la cabecera anti-CSRF).", "CSRF")
    perfil, token, exp = servicio.iniciar_sesion(datos.username, datos.clave,
                                                 seg.ip_cliente(request), seg.agente(request))
    seg.fijar_cookie(response, token, exp)
    request.state.sin_renovar = True
    return {"usuario": perfil, "expira": exp}


@router.post("/logout", summary="Cerrar sesión")
def logout(request: Request, response: Response, usuario: seg.Usuario = Depends(seg.usuario_actual)):
    servicio.cerrar_sesion(usuario, seg.ip_cliente(request), seg.agente(request))
    seg.borrar_cookie(response)
    request.state.sin_renovar = True
    return {"mensaje": "Sesión cerrada."}


@router.get("/yo", summary="Perfil del usuario autenticado")
def yo(request: Request, usuario: seg.Usuario = Depends(seg.usuario_actual)):
    return {"usuario": servicio.perfil(usuario, seg.ip_cliente(request)), "expira": usuario.exp}


@router.post("/cambiar-clave", summary="Cambiar la contraseña propia")
def cambiar_clave(datos: CambioClave, request: Request, response: Response,
                  usuario: seg.Usuario = Depends(seg.usuario_actual)):
    token, exp = servicio.cambiar_clave(usuario, datos.actual, datos.nueva,
                                        seg.ip_cliente(request), seg.agente(request))
    seg.fijar_cookie(response, token, exp)
    request.state.sin_renovar = True
    return {"mensaje": "Contraseña actualizada.", "expira": exp}
