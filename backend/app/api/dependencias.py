"""Dependencias y utilidades compartidas por los routers."""
from __future__ import annotations

import secrets
import string
from contextlib import contextmanager
from typing import Any, Iterator

import oracledb
from fastapi import Query, Request

from ..db import sesion_app
from ..seguridad import ROLES, Usuario, ip_cliente, requiere_roles

# Matriz de roles de la aplicación (la base la vuelve a exigir en cada paquete)
TODOS = ROLES
ADMIN = ("ADMIN",)
SURTIDOR = ("ADMIN", "OPERADOR_ESTACION")                   # despachar y recibir combustible
CAMPO = ("ADMIN", "OPERADOR_ESTACION", "INSPECTOR_ANH")     # mediciones y reclamos
CONTROL = ("ADMIN", "INSPECTOR_ANH")                        # alertas, anulaciones, inspecciones, auditoría
CONSULTA = ("ADMIN", "ANALISTA", "INSPECTOR_ANH")           # consulta global, reportes y dashboard

solo_admin = requiere_roles(*ADMIN)


class Pagina:
    """Parámetros de paginación (?pagina=1&tamano=25)."""

    def __init__(self, pagina: int = Query(1, ge=1, le=100_000, description="Número de página"),
                 tamano: int = Query(25, ge=1, le=200, description="Filas por página")):
        self.pagina = pagina
        self.tamano = tamano
        self.desp = (pagina - 1) * tamano

    def respuesta(self, resultado: dict[str, Any]) -> dict[str, Any]:
        return {"total": resultado["total"], "pagina": self.pagina, "tamano": self.tamano,
                "filas": resultado["filas"]}


@contextmanager
def bd(usuario: Usuario, request: Request, accion: str) -> Iterator[oracledb.Connection]:
    """Conexión transaccional con la identidad del usuario final fijada."""
    with sesion_app(usuario.username, ip_cliente(request), accion) as cx:
        yield cx


def clave_temporal(longitud: int = 16) -> str:
    """Contraseña temporal aleatoria que cumple la política (se muestra una sola vez)."""
    simbolos = "-_.+=!@#%"
    grupos = [string.ascii_lowercase, string.ascii_uppercase, string.digits, simbolos]
    caracteres = [secrets.choice(g) for g in grupos]
    todos = "".join(grupos)
    caracteres += [secrets.choice(todos) for _ in range(longitud - len(caracteres))]
    secrets.SystemRandom().shuffle(caracteres)
    return "".join(caracteres)
