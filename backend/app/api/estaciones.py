"""Estaciones de servicio, surtidores, tanques, despachos desde planta,
mediciones e inspecciones de la ANH."""
from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..errores import ErrorAplicacion
from ..repositorios import estaciones as repo
from ..servicios.comun import estacion_efectiva, periodo
from .dependencias import CAMPO, CONSULTA, CONTROL, SURTIDOR, TODOS, Pagina, bd, solo_admin
from .esquemas import Combustible, Despacho, Estacion, Inspeccion, Medicion, Planta, Surtidor, Tanque

router = APIRouter(prefix="/api", tags=["Estaciones y control volumétrico"])
cualquiera = seg.requiere_roles(*TODOS)


@router.get("/estaciones", summary="Estaciones con su balance volumétrico (el operador ve solo la suya)")
def listar(request: Request, usuario: seg.Usuario = Depends(cualquiera)):
    with bd(usuario, request, "estaciones.listar") as cx:
        return repo.listar(cx, estacion_efectiva(usuario, None))


@router.get("/estaciones/{id_sucursal}", summary="Detalle: tanques y surtidores")
def obtener(id_sucursal: int, request: Request, usuario: seg.Usuario = Depends(cualquiera)):
    estacion_efectiva(usuario, id_sucursal)
    with bd(usuario, request, "estaciones.obtener") as cx:
        estacion = repo.obtener(cx, id_sucursal)
    if not estacion:
        raise ErrorAplicacion(404, f"No existe la estación {id_sucursal}.", "NO_ENCONTRADO")
    return estacion


# ----------------------------------------------------------------------
# Datos maestros (ADMIN)
# ----------------------------------------------------------------------
def _entero(datos, campo: str) -> dict:
    d = datos.model_dump()
    d[campo] = int(d[campo])
    return d


@router.post("/estaciones", status_code=201, summary="Registrar estación")
def crear(datos: Estacion, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "estaciones.crear") as cx:
        return {"id_sucursal": repo.guardar(cx, None, _entero(datos, "activa"))}


@router.put("/estaciones/{id_sucursal}", summary="Actualizar estación")
def actualizar(id_sucursal: int, datos: Estacion, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "estaciones.actualizar") as cx:
        return {"id_sucursal": repo.guardar(cx, id_sucursal, _entero(datos, "activa"))}


@router.post("/surtidores", status_code=201, summary="Registrar surtidor")
def crear_surtidor(datos: Surtidor, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "surtidores.crear") as cx:
        return {"id_surtidor": repo.guardar_surtidor(cx, None, _entero(datos, "activo"))}


@router.put("/surtidores/{id_surtidor}", summary="Actualizar surtidor")
def actualizar_surtidor(id_surtidor: int, datos: Surtidor, request: Request,
                        usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "surtidores.actualizar") as cx:
        return {"id_surtidor": repo.guardar_surtidor(cx, id_surtidor, _entero(datos, "activo"))}


@router.post("/tanques", status_code=201, summary="Registrar tanque")
def crear_tanque(datos: Tanque, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "tanques.crear") as cx:
        return {"id_tanque": repo.guardar_tanque(cx, None, _entero(datos, "activo"))}


@router.put("/tanques/{id_tanque}", summary="Actualizar tanque")
def actualizar_tanque(id_tanque: int, datos: Tanque, request: Request,
                      usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "tanques.actualizar") as cx:
        return {"id_tanque": repo.guardar_tanque(cx, id_tanque, _entero(datos, "activo"))}


@router.post("/plantas", status_code=201, summary="Registrar planta de YPFB")
def crear_planta(datos: Planta, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "plantas.crear") as cx:
        return {"id_planta": repo.guardar_planta(cx, None, datos.model_dump())}


@router.put("/plantas/{id_planta}", summary="Actualizar planta de YPFB")
def actualizar_planta(id_planta: int, datos: Planta, request: Request,
                      usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "plantas.actualizar") as cx:
        return {"id_planta": repo.guardar_planta(cx, id_planta, datos.model_dump())}


# ----------------------------------------------------------------------
# Despachos desde planta y mediciones de tanque
# ----------------------------------------------------------------------
@router.get("/despachos", summary="Combustible recibido desde plantas de YPFB")
def despachos(request: Request, desde: date | None = None, hasta: date | None = None,
              id_sucursal: int | None = Query(None, gt=0), combustible: Combustible | None = None,
              pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(cualquiera)):
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=366)
    filtros = {"desde": inicio, "hasta": fin, "combustible": combustible,
               "id_sucursal": estacion_efectiva(usuario, id_sucursal)}
    with bd(usuario, request, "despachos.listar") as cx:
        return pagina.respuesta(repo.despachos(cx, filtros, pagina.tamano, pagina.desp))


@router.post("/despachos", status_code=201, summary="Registrar la recepción de un despacho")
def registrar_despacho(datos: Despacho, request: Request,
                       usuario: seg.Usuario = Depends(seg.requiere_roles(*SURTIDOR))):
    estacion_efectiva(usuario, datos.id_sucursal)
    with bd(usuario, request, "despachos.registrar") as cx:
        return {"id_despacho": repo.registrar_despacho(cx, datos.model_dump())}


@router.get("/mediciones", summary="Mediciones físicas comparadas con el saldo estimado")
def mediciones(request: Request, desde: date | None = None, hasta: date | None = None,
               id_sucursal: int | None = Query(None, gt=0), combustible: Combustible | None = None,
               pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(cualquiera)):
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=366)
    filtros = {"desde": inicio, "hasta": fin, "combustible": combustible,
               "id_sucursal": estacion_efectiva(usuario, id_sucursal)}
    with bd(usuario, request, "mediciones.listar") as cx:
        return pagina.respuesta(repo.mediciones(cx, filtros, pagina.tamano, pagina.desp))


@router.post("/mediciones", status_code=201, summary="Registrar medición física de un tanque")
def registrar_medicion(datos: Medicion, request: Request,
                       usuario: seg.Usuario = Depends(seg.requiere_roles(*CAMPO))):
    with bd(usuario, request, "mediciones.registrar") as cx:
        id_sucursal = repo.sucursal_de_tanque(cx, datos.id_tanque)
        if id_sucursal is None:
            raise ErrorAplicacion(404, f"No existe el tanque {datos.id_tanque}.", "NO_ENCONTRADO")
        estacion_efectiva(usuario, id_sucursal)
        return repo.registrar_medicion(cx, datos.model_dump())


# ----------------------------------------------------------------------
# Inspecciones
# ----------------------------------------------------------------------
@router.get("/inspecciones", summary="Inspecciones de la ANH")
def inspecciones(request: Request, desde: date | None = None, hasta: date | None = None,
                 id_sucursal: int | None = Query(None, gt=0),
                 resultado: Literal["CONFORME", "OBSERVADA", "PRECINTADA"] | None = None,
                 pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(seg.requiere_roles(*CONSULTA))):
    inicio, fin = periodo(desde, hasta, dias_defecto=180, max_dias=731)
    filtros = {"desde": inicio, "hasta": fin, "id_sucursal": id_sucursal, "resultado": resultado}
    with bd(usuario, request, "inspecciones.listar") as cx:
        return pagina.respuesta(repo.inspecciones(cx, filtros, pagina.tamano, pagina.desp))


@router.post("/inspecciones", status_code=201, summary="Registrar inspección")
def registrar_inspeccion(datos: Inspeccion, request: Request,
                         usuario: seg.Usuario = Depends(seg.requiere_roles(*CONTROL))):
    with bd(usuario, request, "inspecciones.registrar") as cx:
        return {"id_inspeccion": repo.registrar_inspeccion(cx, datos.model_dump())}
