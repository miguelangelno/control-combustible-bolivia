"""Reclamos de calidad del combustible."""
from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..repositorios import reclamos as repo
from ..servicios.comun import estacion_efectiva, periodo
from .dependencias import CAMPO, CONTROL, TODOS, Pagina, bd
from .esquemas import EstadoReclamo, Reclamo

router = APIRouter(prefix="/api/reclamos", tags=["Reclamos de calidad"])


@router.get("", summary="Consultar reclamos (el operador ve solo su estación)")
def listar(request: Request, desde: date | None = None, hasta: date | None = None,
           estado: Literal["ABIERTO", "EN_ANALISIS", "RESUELTO", "RECHAZADO"] | None = None,
           id_sucursal: int | None = Query(None, gt=0), pagina: Pagina = Depends(),
           usuario: seg.Usuario = Depends(seg.requiere_roles(*TODOS))):
    inicio, fin = periodo(desde, hasta, dias_defecto=180, max_dias=731)
    filtros = {"desde": inicio, "hasta": fin, "estado": estado,
               "id_sucursal": estacion_efectiva(usuario, id_sucursal)}
    with bd(usuario, request, "reclamos.listar") as cx:
        return pagina.respuesta(repo.listar(cx, filtros, pagina.tamano, pagina.desp))


@router.post("", status_code=201, summary="Registrar un reclamo")
def registrar(datos: Reclamo, request: Request, usuario: seg.Usuario = Depends(seg.requiere_roles(*CAMPO))):
    estacion_efectiva(usuario, datos.id_sucursal)
    with bd(usuario, request, "reclamos.registrar") as cx:
        return {"id_reclamo": repo.registrar(cx, datos.model_dump())}


@router.post("/{id_reclamo}/estado", summary="Avanzar el estado del reclamo")
def cambiar_estado(id_reclamo: int, datos: EstadoReclamo, request: Request,
                   usuario: seg.Usuario = Depends(seg.requiere_roles(*CONTROL))):
    with bd(usuario, request, "reclamos.estado") as cx:
        repo.cambiar_estado(cx, id_reclamo, datos.estado)
    return {"mensaje": "Reclamo actualizado."}
