"""Alertas de comportamiento irregular: consulta, seguimiento y análisis."""
from __future__ import annotations

from datetime import date
from typing import Literal

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..errores import ErrorAplicacion
from ..repositorios import alertas as repo
from ..servicios.comun import normalizar_placa, periodo
from .dependencias import CONSULTA, CONTROL, Pagina, bd
from .esquemas import Analisis, Asignacion, CambioEstadoAlerta

router = APIRouter(prefix="/api/alertas", tags=["Alertas"])
consulta = seg.requiere_roles(*CONSULTA)
control = seg.requiere_roles(*CONTROL)

TipoAlerta = Literal["UBICACION_IMPOSIBLE", "FRECUENCIA_EXCEDIDA", "EXCEDE_CAPACIDAD_TANQUE",
                     "USO_BIDON_SOSPECHOSO", "CONSUMO_EXCESIVO", "CONCENTRACION_PROPIETARIO",
                     "DIFERENCIA_VOLUMETRICA", "VENTAS_INUSUALES_ESTACION"]


@router.get("", summary="Consultar alertas")
def listar(request: Request, desde: date | None = None, hasta: date | None = None,
           estado: Literal["ABIERTA", "EN_REVISION", "ATENDIDA", "DESCARTADA"] | None = None,
           severidad: Literal["BAJA", "MEDIA", "ALTA", "CRITICA"] | None = None, tipo: TipoAlerta | None = None,
           id_sucursal: int | None = Query(None, gt=0), placa: str | None = Query(None, max_length=12),
           orden: Literal["fecha_desc", "severidad", "antiguedad"] = "fecha_desc",
           pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(consulta)):
    inicio, fin = periodo(desde, hasta, dias_defecto=90, max_dias=731)
    filtros = {"desde": inicio, "hasta": fin, "estado": estado, "severidad": severidad, "tipo": tipo,
               "id_sucursal": id_sucursal, "placa": normalizar_placa(placa), "orden": orden}
    with bd(usuario, request, "alertas.listar") as cx:
        return pagina.respuesta(repo.listar(cx, filtros, pagina.tamano, pagina.desp))


@router.get("/resumen", summary="Alertas por estado")
def resumen(request: Request, usuario: seg.Usuario = Depends(consulta)):
    with bd(usuario, request, "alertas.resumen") as cx:
        return repo.resumen(cx)


@router.get("/{id_alerta}", summary="Detalle de la alerta y su seguimiento")
def obtener(id_alerta: int, request: Request, usuario: seg.Usuario = Depends(consulta)):
    with bd(usuario, request, "alertas.obtener") as cx:
        alerta = repo.obtener(cx, id_alerta, con_historial=usuario.rol in CONTROL)
    if not alerta:
        raise ErrorAplicacion(404, f"No existe la alerta {id_alerta}.", "NO_ENCONTRADO")
    return alerta


@router.post("/{id_alerta}/estado", summary="Cambiar el estado (cerrar exige resolución)")
def cambiar_estado(id_alerta: int, datos: CambioEstadoAlerta, request: Request,
                   usuario: seg.Usuario = Depends(control)):
    with bd(usuario, request, "alertas.estado") as cx:
        repo.cambiar_estado(cx, id_alerta, datos.estado, datos.resolucion)
    return {"mensaje": "Alerta actualizada."}


@router.post("/{id_alerta}/asignar", summary="Asignar un revisor")
def asignar(id_alerta: int, datos: Asignacion, request: Request, usuario: seg.Usuario = Depends(control)):
    with bd(usuario, request, "alertas.asignar") as cx:
        repo.asignar(cx, id_alerta, datos.id_usuario)
    return {"mensaje": "Revisor asignado."}


@router.post("/analisis", summary="Ejecutar todas las reglas sobre un periodo")
def analisis(datos: Analisis, request: Request, usuario: seg.Usuario = Depends(control)):
    inicio, fin = periodo(datos.desde, datos.hasta, max_dias=92)
    with bd(usuario, request, "alertas.analisis") as cx:
        total = repo.ejecutar_analisis(cx, inicio, fin)
    return {"nuevas": total, "mensaje": f"Análisis completado: {total} alertas nuevas."}
