"""Cargas de combustible: consulta, cotización, registro y anulación."""
from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..errores import ErrorAplicacion
from ..repositorios import estaciones as repo_estaciones
from ..repositorios import operaciones as repo
from ..servicios.comun import estacion_efectiva, normalizar_placa, periodo
from .dependencias import CONTROL, SURTIDOR, TODOS, Pagina, bd
from .esquemas import Anulacion, CargaNueva, Combustible, Cotizacion

router = APIRouter(prefix="/api/operaciones", tags=["Cargas de combustible"])
cualquiera = seg.requiere_roles(*TODOS)
surtidor = seg.requiere_roles(*SURTIDOR)


@router.get("", summary="Consultar cargas (el operador ve solo su estación)")
def listar(request: Request, desde: date | None = None, hasta: date | None = None,
           id_sucursal: int | None = Query(None, gt=0), placa: str | None = Query(None, max_length=12),
           estado: Literal["APROBADA", "RECHAZADA", "ANULADA"] | None = None,
           combustible: Combustible | None = None, tipo_carga: Literal["VEHICULO", "BIDON"] | None = None,
           id_categoria: int | None = Query(None, gt=0),
           orden: Literal["fecha_desc", "fecha_asc", "litros_desc"] = "fecha_desc",
           pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(cualquiera)):
    inicio, fin = periodo(desde, hasta, dias_defecto=7, max_dias=366)
    filtros = {"desde": inicio, "hasta": fin, "id_sucursal": estacion_efectiva(usuario, id_sucursal),
               "placa": normalizar_placa(placa), "estado": estado, "combustible": combustible,
               "tipo_carga": tipo_carga, "id_categoria": id_categoria, "orden": orden}
    with bd(usuario, request, "operaciones.listar") as cx:
        return pagina.respuesta(repo.listar(cx, filtros, pagina.tamano, pagina.desp))


@router.get("/{id_transaccion}", summary="Detalle de la carga, sus alertas e historial")
def obtener(id_transaccion: int, request: Request, usuario: seg.Usuario = Depends(cualquiera)):
    with bd(usuario, request, "operaciones.obtener") as cx:
        carga = repo.obtener(cx, id_transaccion)
        if not carga:
            raise ErrorAplicacion(404, f"No existe la carga {id_transaccion}.", "NO_ENCONTRADO")
        estacion_efectiva(usuario, carga["id_sucursal"])
        if usuario.rol in CONTROL:
            carga["historial"] = repo.historial_auditoria(cx, "transaccion_carga", id_transaccion)
    return carga


def _verificar_surtidor(cx, usuario: seg.Usuario, id_surtidor: int) -> None:
    id_sucursal = repo_estaciones.sucursal_de_surtidor(cx, id_surtidor)
    if id_sucursal is None:
        raise ErrorAplicacion(404, f"No existe el surtidor {id_surtidor}.", "NO_ENCONTRADO")
    estacion_efectiva(usuario, id_sucursal)


@router.post("/cotizar", summary="Calcular el reparto subvencionado/internacional sin registrar")
def cotizar(datos: Cotizacion, request: Request, usuario: seg.Usuario = Depends(surtidor)):
    with bd(usuario, request, "operaciones.cotizar") as cx:
        _verificar_surtidor(cx, usuario, datos.id_surtidor)
        return repo.cotizar(cx, datos.model_dump())


@router.post("", status_code=201, summary="Registrar una carga (identificación por huella simulada)")
def registrar(datos: CargaNueva, request: Request, usuario: seg.Usuario = Depends(surtidor)):
    # El registro diferido (fecha distinta de la actual) queda reservado al administrador
    if datos.fecha_hora is not None and usuario.rol != "ADMIN":
        raise ErrorAplicacion(403, "El operador registra las cargas con la hora actual.", "FECHA")
    with bd(usuario, request, "operaciones.registrar") as cx:
        _verificar_surtidor(cx, usuario, datos.id_surtidor)
        return repo.registrar(cx, datos.model_dump())


@router.post("/{id_transaccion}/anular", summary="Anular una carga (con motivo)")
def anular(id_transaccion: int, datos: Anulacion, request: Request,
           usuario: seg.Usuario = Depends(seg.requiere_roles(*CONTROL))):
    with bd(usuario, request, "operaciones.anular") as cx:
        repo.anular(cx, id_transaccion, datos.motivo)
    return {"mensaje": f"Carga {id_transaccion} anulada."}
