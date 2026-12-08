"""Usuarios del servicio y propietarios de vehículos (personas y huellas)."""
from __future__ import annotations

from typing import Literal

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..errores import ErrorAplicacion
from ..repositorios import personas as repo
from .dependencias import CONTROL, Pagina, bd, solo_admin
from .esquemas import Activacion, Huella, Persona

router = APIRouter(prefix="/api", tags=["Usuarios y propietarios"])
control = seg.requiere_roles(*CONTROL)


@router.get("/personas", summary="Buscar personas por nombre o cédula")
def listar(request: Request, texto: str | None = Query(None, max_length=80), activa: bool | None = None,
           solo_propietarios: bool = False, orden: Literal["nombre", "registro", "vehiculos"] = "nombre",
           pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(control)):
    filtros = {"texto": texto, "activa": None if activa is None else int(activa),
               "solo_propietarios": solo_propietarios, "orden": orden}
    with bd(usuario, request, "personas.listar") as cx:
        return pagina.respuesta(repo.listar(cx, filtros, pagina.tamano, pagina.desp))


@router.get("/personas/{id_persona}", summary="Ficha: huellas, vehículos, cupos y consumo")
def obtener(id_persona: int, request: Request, usuario: seg.Usuario = Depends(control)):
    with bd(usuario, request, "personas.obtener") as cx:
        persona = repo.obtener(cx, id_persona)
    if not persona:
        raise ErrorAplicacion(404, f"No existe la persona {id_persona}.", "NO_ENCONTRADO")
    return persona


def _datos(persona: Persona) -> dict:
    d = persona.model_dump()
    d["activa"] = int(d["activa"])
    return d


@router.post("/personas", status_code=201, summary="Registrar persona (ADMIN)")
def crear(datos: Persona, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "personas.crear") as cx:
        return {"id_persona": repo.guardar(cx, None, _datos(datos))}


@router.put("/personas/{id_persona}", summary="Actualizar persona (ADMIN)")
def actualizar(id_persona: int, datos: Persona, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    # Quien edita debe enviar los datos completos: el ADMIN los ve sin enmascarar
    with bd(usuario, request, "personas.actualizar") as cx:
        return {"id_persona": repo.guardar(cx, id_persona, _datos(datos))}


@router.post("/personas/{id_persona}/huellas", status_code=201,
             summary="Registrar huella (plantilla sintética generada en la base)")
def registrar_huella(id_persona: int, datos: Huella, request: Request,
                     usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "huellas.registrar") as cx:
        return {"id_huella": repo.registrar_huella(cx, id_persona, datos.dedo)}


@router.put("/huellas/{id_huella}", summary="Activar o desactivar una huella")
def estado_huella(id_huella: int, datos: Activacion, request: Request,
                  usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "huellas.estado") as cx:
        repo.estado_huella(cx, id_huella, int(datos.activa))
    return {"mensaje": "Huella actualizada."}
