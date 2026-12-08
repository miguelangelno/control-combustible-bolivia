"""Administración de cuentas de la aplicación (rol ADMIN)."""
from __future__ import annotations

from fastapi import APIRouter, Depends, Query, Request

from .. import seguridad as seg
from ..repositorios import catalogos as repo_catalogos
from ..repositorios import usuarios as repo
from .dependencias import CONTROL, Pagina, bd, clave_temporal, solo_admin
from .esquemas import Rol, UsuarioEdicion, UsuarioNuevo

router = APIRouter(prefix="/api/usuarios", tags=["Usuarios del sistema"])


@router.get("", summary="Listar cuentas")
def listar(request: Request, texto: str | None = Query(None, max_length=60), rol: Rol | None = None,
           activo: bool | None = None, pagina: Pagina = Depends(), usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "usuarios.listar") as cx:
        return pagina.respuesta(repo.listar(cx, texto, rol, None if activo is None else int(activo),
                                            pagina.tamano, pagina.desp))


@router.get("/roles", summary="Roles de la aplicación")
def roles(request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "usuarios.roles") as cx:
        return repo_catalogos.roles(cx)


@router.get("/revisores", summary="Inspectores y administradores activos (para asignar alertas)")
def revisores(request: Request, usuario: seg.Usuario = Depends(seg.requiere_roles(*CONTROL))):
    with bd(usuario, request, "usuarios.revisores") as cx:
        return repo.revisores(cx)


@router.post("", status_code=201, summary="Crear cuenta (devuelve una contraseña temporal)")
def crear(datos: UsuarioNuevo, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    temporal = clave_temporal()
    with bd(usuario, request, "usuarios.crear") as cx:
        id_usuario = repo.crear(cx, datos.model_dump(), seg.generar_hash(temporal))
    return {"id_usuario": id_usuario, "clave_temporal": temporal,
            "mensaje": "Cuenta creada. Entregue la contraseña temporal por un canal seguro: "
                       "se solicitará cambiarla en el primer ingreso y no se volverá a mostrar."}


@router.put("/{id_usuario}", summary="Cambiar rol, estación o estado de una cuenta")
def actualizar(id_usuario: int, datos: UsuarioEdicion, request: Request,
               usuario: seg.Usuario = Depends(solo_admin)):
    d = datos.model_dump()
    d["activo"] = int(d["activo"])
    with bd(usuario, request, "usuarios.actualizar") as cx:
        repo.actualizar(cx, id_usuario, d)
    seg.invalidar_cuenta(id_usuario)
    return {"mensaje": "Cuenta actualizada."}


@router.post("/{id_usuario}/restablecer-clave", summary="Restablecer contraseña (temporal)")
def restablecer(id_usuario: int, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    temporal = clave_temporal()
    with bd(usuario, request, "usuarios.restablecer") as cx:
        repo.restablecer_clave(cx, id_usuario, seg.generar_hash(temporal))
    seg.invalidar_cuenta(id_usuario)
    return {"clave_temporal": temporal,
            "mensaje": "Contraseña restablecida. Deberá cambiarla en el siguiente ingreso."}


@router.post("/{id_usuario}/desbloquear", summary="Desbloquear cuenta")
def desbloquear(id_usuario: int, request: Request, usuario: seg.Usuario = Depends(solo_admin)):
    with bd(usuario, request, "usuarios.desbloquear") as cx:
        repo.desbloquear(cx, id_usuario)
    return {"mensaje": "Cuenta desbloqueada."}
