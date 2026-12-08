"""Vehículos, verificación en surtidor y cupos subvencionados."""
from __future__ import annotations

from datetime import date, timedelta
from typing import Literal

from fastapi import APIRouter, Depends, Path, Query, Request

from .. import seguridad as seg
from ..errores import ErrorAplicacion
from ..repositorios import vehiculos as repo
from ..servicios.comun import normalizar_placa
from .dependencias import CAMPO, CONSULTA, Pagina, bd, solo_admin
from .esquemas import Combustible, EstadoSubvencion, GeneracionSubvenciones, Subvencion, Vehiculo

router = APIRouter(prefix="/api", tags=["Vehículos y subvenciones"])
consulta = seg.requiere_roles(*CONSULTA)


@router.get("/vehiculos", summary="Listar vehículos (propietario enmascarado según rol)")
def listar(request: Request, placa: str | None = Query(None, max_length=12),
           id_categoria: int | None = Query(None, gt=0), combustible: Combustible | None = None,
           activo: bool | None = None, id_propietario: int | None = Query(None, gt=0),
           pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(consulta)):
    filtros = {"placa": normalizar_placa(placa), "id_categoria": id_categoria, "combustible": combustible,
               "activo": None if activo is None else int(activo), "id_propietario": id_propietario}
    with bd(usuario, request, "vehiculos.listar") as cx:
        return pagina.respuesta(repo.listar(cx, filtros, pagina.tamano, pagina.desp))


@router.get("/vehiculos/verificar/{placa}", summary="Verificación en surtidor (sin datos personales)")
def verificar(request: Request, placa: str = Path(min_length=5, max_length=12),
              usuario: seg.Usuario = Depends(seg.requiere_roles(*CAMPO))):
    with bd(usuario, request, "vehiculos.verificar") as cx:
        vehiculo = repo.buscar_publico(cx, normalizar_placa(placa))
    if not vehiculo:
        raise ErrorAplicacion(404, f"No existe un vehículo registrado con placa {normalizar_placa(placa)}.",
                              "NO_ENCONTRADO")
    return vehiculo


@router.get("/vehiculos/{id_vehiculo}", summary="Ficha: consumo, cupos, cargas y alertas")
def obtener(id_vehiculo: int, request: Request, usuario: seg.Usuario = Depends(consulta)):
    with bd(usuario, request, "vehiculos.obtener") as cx:
        vehiculo = repo.obtener(cx, id_vehiculo)
    if not vehiculo:
        raise ErrorAplicacion(404, f"No existe el vehículo {id_vehiculo}.", "NO_ENCONTRADO")
    return vehiculo


def _datos(vehiculo: Vehiculo) -> dict:
    d = vehiculo.model_dump()
    d["activo"] = int(d["activo"])
    return d


@router.post("/vehiculos", status_code=201, summary="Registrar vehículo (ADMIN)")
def crear(datos: Vehiculo, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "vehiculos.crear") as cx:
        return {"id_vehiculo": repo.guardar(cx, None, _datos(datos))}


@router.put("/vehiculos/{id_vehiculo}", summary="Actualizar vehículo (ADMIN)")
def actualizar(id_vehiculo: int, datos: Vehiculo, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "vehiculos.actualizar") as cx:
        return {"id_vehiculo": repo.guardar(cx, id_vehiculo, _datos(datos))}


# ----------------------------------------------------------------------
# Subvenciones
# ----------------------------------------------------------------------
@router.get("/subvenciones", summary="Cupos subvencionados por periodo")
def subvenciones(request: Request, mes: date | None = None, placa: str | None = Query(None, max_length=12),
                 estado: Literal["VIGENTE", "AGOTADA", "SUSPENDIDA", "BAJA"] | None = None,
                 pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(consulta)):
    inicio = (mes or date.today()).replace(day=1)
    fin = (inicio + timedelta(days=32)).replace(day=1)
    filtros = {"desde": inicio, "hasta": fin, "placa": normalizar_placa(placa), "estado": estado}
    with bd(usuario, request, "subvenciones.listar") as cx:
        return pagina.respuesta(repo.subvenciones(cx, filtros, pagina.tamano, pagina.desp))


@router.post("/subvenciones", status_code=201, summary="Asignar un cupo (ADMIN)")
def asignar(datos: Subvencion, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "subvenciones.asignar") as cx:
        return {"id_subvencion": repo.asignar_subvencion(cx, datos.model_dump())}


@router.put("/subvenciones/{id_subvencion}", summary="Suspender, reactivar o dar de baja un cupo (ADMIN)")
def estado(id_subvencion: int, datos: EstadoSubvencion, request: Request,
           usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "subvenciones.estado") as cx:
        repo.estado_subvencion(cx, id_subvencion, datos.estado)
    return {"mensaje": "Subvención actualizada."}


@router.post("/subvenciones/generar", summary="Generar los cupos del mes a los vehículos sin cupo (ADMIN)")
def generar(datos: GeneracionSubvenciones, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "subvenciones.generar") as cx:
        creadas = repo.generar_subvenciones(cx, datos.mes.replace(day=1))
    return {"creadas": creadas, "mensaje": f"Se generaron {creadas} cupos."}
