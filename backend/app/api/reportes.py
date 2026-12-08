"""Reportes (PKG_REPORTES), catálogos y parametrización del sistema."""
from __future__ import annotations

from datetime import date

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..repositorios import catalogos as repo_catalogos
from ..repositorios import configuracion as repo_config
from ..repositorios import reportes as repo
from ..servicios.comun import estacion_efectiva, normalizar_placa, periodo
from .dependencias import CONSULTA, TODOS, Pagina, bd, solo_admin
from .esquemas import Activacion, Precio, Regla

router = APIRouter(prefix="/api", tags=["Reportes, catálogos y parámetros"])
consulta = seg.requiere_roles(*CONSULTA)
cualquiera = seg.requiere_roles(*TODOS)


# ----------------------------------------------------------------------
# Reportes
# ----------------------------------------------------------------------
@router.get("/reportes/historial", summary="Historial de consumo de un vehículo")
def historial(request: Request, placa: str = Query(min_length=5, max_length=12),
              desde: date | None = None, hasta: date | None = None, usuario: seg.Usuario = Depends(consulta)):
    inicio, fin = periodo(desde, hasta, dias_defecto=180, max_dias=731)
    with bd(usuario, request, "reportes.historial") as cx:
        return repo.historial(cx, normalizar_placa(placa), inicio, fin)


@router.get("/reportes/estadistico", summary="Ventas, tendencia, ranking y comparación de periodos")
def estadistico(request: Request, desde: date | None = None, hasta: date | None = None,
                id_sucursal: int | None = Query(None, gt=0), usuario: seg.Usuario = Depends(consulta)):
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=731)
    with bd(usuario, request, "reportes.estadistico") as cx:
        return repo.estadistico(cx, inicio, fin, id_sucursal)


@router.get("/reportes/alertas", summary="Alertas por regla, estado, reincidencia y patrón temporal")
def reporte_alertas(request: Request, desde: date | None = None, hasta: date | None = None,
                    usuario: seg.Usuario = Depends(consulta)):
    inicio, fin = periodo(desde, hasta, dias_defecto=90, max_dias=731)
    with bd(usuario, request, "reportes.alertas") as cx:
        return repo.alertas(cx, inicio, fin)


@router.post("/reportes/refrescar", summary="Refrescar las vistas materializadas del análisis")
def refrescar(request: Request, usuario: seg.Usuario = Depends(consulta)):
    with bd(usuario, request, "reportes.refrescar") as cx:
        repo.refrescar_mv(cx)
    return {"mensaje": "Vistas materializadas actualizadas."}


# ----------------------------------------------------------------------
# Catálogos (listas para formularios y filtros)
# ----------------------------------------------------------------------
@router.get("/catalogos", summary="Catálogos de referencia")
def catalogos(request: Request, usuario: seg.Usuario = Depends(cualquiera)):
    with bd(usuario, request, "catalogos") as cx:
        return repo_catalogos.todos(cx, estacion_efectiva(usuario, None))


@router.get("/catalogos/precios", summary="Historial y vigencia de precios")
def precios(request: Request, usuario: seg.Usuario = Depends(cualquiera)):
    with bd(usuario, request, "catalogos.precios") as cx:
        return repo_catalogos.precios(cx)


@router.get("/catalogos/reglas", summary="Reglas de negocio y su historial de versiones")
def reglas(request: Request, usuario: seg.Usuario = Depends(consulta)):
    with bd(usuario, request, "catalogos.reglas") as cx:
        return repo_catalogos.reglas(cx)


# ----------------------------------------------------------------------
# Parametrización (ADMIN)
# ----------------------------------------------------------------------
@router.post("/configuracion/reglas", status_code=201, summary="Nueva versión de una regla de negocio")
def nueva_regla(datos: Regla, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "config.regla") as cx:
        return {"id_regla": repo_config.nueva_regla(cx, datos.model_dump())}


@router.put("/configuracion/reglas/{id_regla}", summary="Activar o desactivar una regla")
def activar_regla(id_regla: int, datos: Activacion, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "config.regla") as cx:
        repo_config.activar_regla(cx, id_regla, int(datos.activa))
    return {"mensaje": "Regla actualizada."}


@router.post("/configuracion/precios", status_code=201, summary="Registrar un nuevo precio")
def actualizar_precio(datos: Precio, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "config.precio") as cx:
        return {"id_precio": repo_config.actualizar_precio(cx, datos.model_dump())}
