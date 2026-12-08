"""Pruebas de integración de la API contra la base de datos real.

Requieren el contenedor Oracle instalado (docker compose up -d oracle +
db/instalar.sh), la puerta de administración abierta
(docker compose --profile admin up -d acceso-bd) y los archivos de ./secrets. Crean cuentas de prueba propias
(no tocan las contraseñas de las cuentas existentes) y las desactivan al
terminar. Registran datos de prueba: ejecútelas sobre una base de desarrollo.

    cd backend && python -m pytest -q
"""
from __future__ import annotations

import os
import secrets
from pathlib import Path

import pytest

RAIZ = Path(__file__).resolve().parents[2]
SECRETOS = RAIZ / "secrets"

os.environ.setdefault("BD_DSN", "127.0.0.1:1530/FREEPDB1")
for variable, archivo in (("BD_CLAVE_APP_ARCHIVO", "pwd_app"), ("BD_CLAVE_DASH_ARCHIVO", "pwd_dash"),
                          ("BD_CLAVE_AUD_ARCHIVO", "pwd_aud"), ("JWT_SECRETO_ARCHIVO", "jwt_secreto")):
    os.environ.setdefault(variable, str(SECRETOS / archivo))
os.environ["COOKIE_SEGURA"] = "false"                 # TestClient usa http
os.environ["LOGIN_INTENTOS_IP_15MIN"] = "10000"

from fastapi.testclient import TestClient            # noqa: E402

from app.api.dependencias import clave_temporal      # noqa: E402
from app.db import consultar, escalar, sesion_app    # noqa: E402
from app.main import app                             # noqa: E402
from app.repositorios import personas, usuarios      # noqa: E402
from app.seguridad import generar_hash               # noqa: E402

CSRF = {"X-Requested-With": "XMLHttpRequest"}
ADMINISTRADOR = "admin"          # cuenta sembrada: solo se usa su contexto, no su contraseña


@pytest.fixture(scope="session")
def servidor():
    if not (SECRETOS / "pwd_app").exists():
        pytest.skip("No hay ./secrets: la base de datos de desarrollo no está preparada")
    with TestClient(app) as cliente:                 # crea y cierra los pools
        yield cliente


def _numero(digitos: int = 7) -> str:
    return str(10 ** (digitos - 1) + secrets.randbelow(9 * 10 ** (digitos - 1)))


class Fabrica:
    """Crea cuentas de prueba y clientes HTTP autenticados."""

    def __init__(self):
        self.creadas: list[tuple[int, str, int | None]] = []
        with sesion_app(ADMINISTRADOR, "127.0.0.1", "pruebas") as cx:
            self.sucursal = escalar(cx, "SELECT MIN(id_sucursal) FROM combustible.sucursal WHERE activa = 1")

    def cuenta(self, rol: str) -> dict:
        sucursal = self.sucursal if rol == "OPERADOR_ESTACION" else None
        username, clave = f"prueba.{secrets.token_hex(5)}", clave_temporal()
        with sesion_app(ADMINISTRADOR, "127.0.0.1", "pruebas") as cx:
            id_persona = personas.guardar(cx, None, {
                "ci": _numero(9), "nombres": "Cuenta", "apellidos": "De Prueba", "activa": 1})
            id_usuario = usuarios.crear(cx, {"username": username, "id_persona": id_persona, "rol": rol,
                                             "id_sucursal": sucursal}, generar_hash(clave))
        self.creadas.append((id_usuario, rol, sucursal))
        return {"id_usuario": id_usuario, "id_persona": id_persona, "username": username, "clave": clave,
                "id_sucursal": sucursal}

    def cliente(self, rol: str) -> TestClient:
        """Cliente con sesión iniciada y la contraseña temporal ya cambiada."""
        cuenta = self.cuenta(rol)
        cliente = TestClient(app, headers=CSRF)
        r = cliente.post("/api/auth/login", json={"username": cuenta["username"], "clave": cuenta["clave"]})
        assert r.status_code == 200, r.text
        nueva = clave_temporal()
        r = cliente.post("/api/auth/cambiar-clave", json={"actual": cuenta["clave"], "nueva": nueva})
        assert r.status_code == 200, r.text
        cliente.cuenta = {**cuenta, "clave": nueva}
        return cliente

    def limpiar(self) -> None:
        with sesion_app(ADMINISTRADOR, "127.0.0.1", "pruebas") as cx:
            for id_usuario, rol, sucursal in self.creadas:
                usuarios.actualizar(cx, id_usuario, {"rol": rol, "id_sucursal": sucursal, "activo": 0})


@pytest.fixture(scope="session")
def fabrica(servidor):
    f = Fabrica()
    yield f
    f.limpiar()


@pytest.fixture(scope="session")
def admin(fabrica):
    return fabrica.cliente("ADMIN")


@pytest.fixture(scope="session")
def analista(fabrica):
    return fabrica.cliente("ANALISTA")


@pytest.fixture(scope="session")
def inspector(fabrica):
    return fabrica.cliente("INSPECTOR_ANH")


@pytest.fixture(scope="session")
def operador(fabrica):
    return fabrica.cliente("OPERADOR_ESTACION")


@pytest.fixture(scope="session")
def vehiculo_de_prueba(admin):
    """Vehículo a gasolina activo con la cédula (sin enmascarar) de su propietario."""
    r = admin.get("/api/vehiculos", params={"combustible": "GASOLINA", "activo": True, "tamano": 50})
    assert r.status_code == 200, r.text
    return next(v for v in r.json()["filas"] if v["capacidad_tanque_litros"] >= 30)


@pytest.fixture(scope="session")
def surtidores(fabrica):
    """(surtidor de gasolina de la estación del operador, surtidor de otra estación)."""
    with sesion_app(ADMINISTRADOR, "127.0.0.1", "pruebas") as cx:
        filas = consultar(cx, """SELECT id_surtidor, id_sucursal FROM combustible.surtidor
                                  WHERE tipo_combustible = 'GASOLINA' AND activo = 1 ORDER BY id_surtidor""")
    propio = next(f for f in filas if f["id_sucursal"] == fabrica.sucursal)
    ajeno = next(f for f in filas if f["id_sucursal"] != fabrica.sucursal)
    return propio["id_surtidor"], ajeno["id_surtidor"]
