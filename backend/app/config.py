"""Configuración de la aplicación.

Las contraseñas NO se leen de variables de entorno sino de archivos montados
como secretos de Docker (/run/secrets/*): no aparecen en `docker inspect`,
en el entorno de los procesos ni en los registros.
"""
from __future__ import annotations

import os
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path


def _leer_secreto(variable_archivo: str, variable_valor: str | None = None) -> str:
    """Lee un secreto desde el archivo indicado en `variable_archivo`.

    `variable_valor` solo se admite para pruebas locales explícitas.
    """
    ruta = os.getenv(variable_archivo)
    if ruta:
        contenido = Path(ruta).read_text(encoding="utf-8").strip()
        if not contenido:
            raise RuntimeError(f"El secreto {ruta} está vacío")
        return contenido
    if variable_valor and os.getenv(variable_valor):
        return os.environ[variable_valor]
    raise RuntimeError(f"Falta el secreto: defina {variable_archivo}")


def _bool(nombre: str, defecto: bool) -> bool:
    return os.getenv(nombre, str(defecto)).strip().lower() in {"1", "true", "si", "sí", "yes"}


@dataclass(frozen=True)
class Configuracion:
    dsn: str
    usuario_app: str
    clave_app: str
    usuario_dash: str
    clave_dash: str
    usuario_aud: str
    clave_aud: str
    jwt_secreto: str
    minutos_sesion: int
    cookie_segura: bool
    pool_app_max: int
    pool_lectura_max: int
    intentos_ip_ventana: int
    zona_horaria: str


@lru_cache
def obtener_configuracion() -> Configuracion:
    return Configuracion(
        dsn=os.getenv("BD_DSN", "oracle-bd:1521/FREEPDB1"),
        usuario_app=os.getenv("BD_USUARIO_APP", "app_combustible"),
        clave_app=_leer_secreto("BD_CLAVE_APP_ARCHIVO", "BD_CLAVE_APP"),
        usuario_dash=os.getenv("BD_USUARIO_DASH", "dash_lector"),
        clave_dash=_leer_secreto("BD_CLAVE_DASH_ARCHIVO", "BD_CLAVE_DASH"),
        usuario_aud=os.getenv("BD_USUARIO_AUD", "aud_lector"),
        clave_aud=_leer_secreto("BD_CLAVE_AUD_ARCHIVO", "BD_CLAVE_AUD"),
        jwt_secreto=_leer_secreto("JWT_SECRETO_ARCHIVO", "JWT_SECRETO"),
        minutos_sesion=int(os.getenv("SESION_MINUTOS", "30")),
        cookie_segura=_bool("COOKIE_SEGURA", True),
        pool_app_max=int(os.getenv("POOL_APP_MAX", "12")),
        pool_lectura_max=int(os.getenv("POOL_LECTURA_MAX", "6")),
        intentos_ip_ventana=int(os.getenv("LOGIN_INTENTOS_IP_15MIN", "30")),
        zona_horaria=os.getenv("TZ", "America/La_Paz"),
    )
