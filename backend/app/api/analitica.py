"""Dashboard gerencial (DASH_LECTOR) y consulta de auditoría (AUD_LECTOR)."""
from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..db import sesion_lectura
from ..repositorios import auditoria as repo_aud
from ..servicios import dashboard as servicio
from ..servicios.comun import periodo
from .dependencias import CONSULTA, CONTROL, Pagina

router = APIRouter(prefix="/api", tags=["Dashboard y auditoría"])

# La auditoría la consultan el administrador y el inspector de la ANH. Nadie
# puede modificarla: la cuenta AUD_LECTOR es de solo lectura y la bitácora
# rechaza UPDATE/DELETE incluso al dueño del esquema.
auditor = seg.requiere_roles(*CONTROL)


# ----------------------------------------------------------------------
# Dashboard
# ----------------------------------------------------------------------
@router.get("/dashboard", summary="Secciones e indicadores disponibles")
def secciones(usuario: seg.Usuario = Depends(seg.requiere_roles(*CONSULTA))):
    return [{"seccion": k, **v} for k, v in servicio.SECCIONES.items()]


@router.get("/dashboard/{seccion}", summary="Indicadores de una sección con filtros")
def seccion(seccion: Literal["consumo", "irregulares", "volumetrico", "operativo", "alertas", "calidad"],
            desde: date | None = None, hasta: date | None = None,
            id_sucursal: int | None = Query(None, gt=0), id_categoria: int | None = Query(None, gt=0),
            placa: str | None = Query(None, max_length=12),
            usuario: seg.Usuario = Depends(seg.requiere_roles(*CONSULTA))):
    p = servicio.parametros(desde, hasta, id_sucursal, id_categoria, placa)
    return servicio.seccion(seccion, p, usuario)


# ----------------------------------------------------------------------
# Auditoría
# ----------------------------------------------------------------------
@router.get("/auditoria/eventos", summary="Auditoría unificada de la base de datos")
def eventos(desde: date | None = None, hasta: date | None = None,
            usuario_bd: str | None = Query(None, alias="usuario", max_length=128),
            accion: str | None = Query(None, max_length=64), objeto: str | None = Query(None, max_length=128),
            politica: str | None = Query(None, max_length=128), solo_fallidos: bool = False,
            orden: Literal["fecha_desc", "fecha_asc"] = "fecha_desc",
            pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(auditor)):
    inicio, fin = periodo(desde, hasta, dias_defecto=7, max_dias=366)
    filtros = {"desde": inicio, "hasta": fin, "usuario": usuario_bd, "accion": accion, "objeto": objeto,
               "politica": politica, "solo_fallidos": solo_fallidos, "orden": orden}
    with sesion_lectura("aud", "auditoria.eventos", usuario.username) as cx:
        return pagina.respuesta(repo_aud.eventos_bd(cx, filtros, pagina.tamano, pagina.desp))


@router.get("/auditoria/resumen", summary="Resumen de auditoría: acciones, usuarios, fallos y denegaciones")
def resumen(desde: date | None = None, hasta: date | None = None, usuario: seg.Usuario = Depends(auditor)):
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=366)
    with sesion_lectura("aud", "auditoria.resumen", usuario.username) as cx:
        datos = repo_aud.resumen_bd(cx, inicio, fin)
        datos["accesos_aplicacion"] = repo_aud.resumen_accesos(cx, inicio, fin)
    return datos


@router.get("/auditoria/politicas", summary="Políticas de auditoría habilitadas")
def politicas(usuario: seg.Usuario = Depends(auditor)):
    with sesion_lectura("aud", "auditoria.politicas", usuario.username) as cx:
        return repo_aud.politicas(cx)


@router.get("/auditoria/bitacora", summary="Bitácora funcional (valores anteriores y nuevos)")
def bitacora(desde: date | None = None, hasta: date | None = None,
             tabla: str | None = Query(None, max_length=50), operacion: Literal["INSERT", "UPDATE", "DELETE"] | None = None,
             usuario_app: str | None = Query(None, alias="usuario", max_length=60),
             id_registro: int | None = Query(None, gt=0),
             pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(auditor)):
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=366)
    filtros = {"desde": inicio, "hasta": fin, "tabla": tabla, "operacion": operacion,
               "usuario": usuario_app, "id_registro": id_registro}
    with sesion_lectura("aud", "auditoria.bitacora", usuario.username) as cx:
        return pagina.respuesta(repo_aud.bitacora_aplicacion(cx, filtros, pagina.tamano, pagina.desp))


@router.get("/auditoria/accesos", summary="Inicios de sesión de la aplicación web")
def accesos(desde: date | None = None, hasta: date | None = None,
            usuario_app: str | None = Query(None, alias="usuario", max_length=60),
            resultado: str | None = Query(None, max_length=20, pattern=r"^[A-Z_]+$"),
            ip: str | None = Query(None, max_length=45),
            pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(auditor)):
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=366)
    filtros = {"desde": inicio, "hasta": fin, "usuario": usuario_app, "resultado": resultado, "ip": ip}
    with sesion_lectura("aud", "auditoria.accesos", usuario.username) as cx:
        return pagina.respuesta(repo_aud.accesos_aplicacion(cx, filtros, pagina.tamano, pagina.desp))
