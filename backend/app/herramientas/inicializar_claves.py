"""Asigna la contraseña inicial a las cuentas sembradas sin clave.

Los datos de catálogo crean las cuentas con PASSWORD_HASH = 'SIN_CLAVE': ninguna
contraseña viaja en el repositorio. Este comando genera una contraseña temporal
aleatoria para cada cuenta pendiente, guarda en la base solo su hash PBKDF2 y
escribe el listado (CSV) en la salida estándar. Cada cuenta debe cambiarla en
su primer ingreso.

    docker compose exec -T backend python -m app.herramientas.inicializar_claves \\
        > secrets/claves_iniciales.csv

Opciones:
    nombres de usuario   inicializa solo esas cuentas (por defecto, todas las pendientes)

El archivo resultante es un secreto: queda en ./secrets (excluido de Git); debe
entregarse por un canal seguro y borrarse después.
"""
from __future__ import annotations

import sys

from ..api.dependencias import clave_temporal
from ..config import obtener_configuracion
from ..db import cerrar_pools, consultar, iniciar_pools, sesion_app
from ..repositorios import auth as repo
from ..seguridad import generar_hash


def inicializar(usuarios: list[str] | None = None) -> list[tuple[str, str, str]]:
    """Devuelve (usuario, rol, contraseña temporal) de las cuentas inicializadas.
    Requiere los pools de conexión ya creados."""
    with sesion_app(None, "local", "inicializar_claves") as cx:
        pendientes = consultar(cx, """SELECT username, rol FROM combustible.v_usuario_sistema
                                       WHERE tiene_clave = 'N' AND activo = 1
                                       ORDER BY rol, username""")
        resultado = []
        for cuenta in pendientes:
            if usuarios and cuenta["username"] not in usuarios:
                continue
            clave = clave_temporal()
            repo.inicializar_clave(cx, cuenta["username"], generar_hash(clave))
            resultado.append((cuenta["username"], cuenta["rol"], clave))
    return resultado


def main() -> int:
    iniciar_pools(obtener_configuracion())
    try:
        creadas = inicializar([u.strip().lower() for u in sys.argv[1:]] or None)
    finally:
        cerrar_pools()
    if not creadas:
        print("No hay cuentas pendientes de inicializar.", file=sys.stderr)
        return 0
    print("usuario,rol,clave_temporal")
    for usuario, rol, clave in creadas:
        print(f"{usuario},{rol},{clave}")
    print(f"{len(creadas)} cuentas inicializadas. Cambie cada contraseña en el primer ingreso.", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
