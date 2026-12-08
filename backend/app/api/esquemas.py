"""Esquemas de entrada de la API (validación temprana con mensajes claros).

Reflejan las restricciones CHECK, longitudes y triggers de la base; la base
vuelve a validar todo (defensa en profundidad), por lo que un cliente que
eluda la interfaz web tampoco puede guardar datos inválidos.
"""
from __future__ import annotations

from datetime import date, datetime, timedelta
from typing import Annotated, Any, Literal

from pydantic import AfterValidator, BaseModel, BeforeValidator, ConfigDict, Field, field_validator, model_validator

RE_CI = r"^[0-9]{5,10}(-[0-9A-Z]{1,3})?$"
RE_EMAIL = r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$"
RE_TELEFONO = r"^[0-9+]{7,15}$"
RE_PLACA = r"^([0-9]{3,4}[A-Z]{3}|[A-Z0-9-]{5,10})$"

Rol = Literal["ADMIN", "ANALISTA", "INSPECTOR_ANH", "OPERADOR_ESTACION"]
Combustible = Literal["GASOLINA", "DIESEL", "GAS"]
Dedo = Literal["PULGAR_DERECHO", "INDICE_DERECHO", "MEDIO_DERECHO",
               "PULGAR_IZQUIERDO", "INDICE_IZQUIERDO", "MEDIO_IZQUIERDO"]


def _mayusculas(valor: Any) -> Any:
    return valor.upper().replace(" ", "") if isinstance(valor, str) else valor


def _no_futura(valor: datetime | None) -> datetime | None:
    if valor is not None:
        valor = valor.replace(tzinfo=None)
        if valor > datetime.now() + timedelta(minutes=5):
            raise ValueError("la fecha no puede ser futura")
    return valor


Cedula = Annotated[str, BeforeValidator(_mayusculas), Field(pattern=RE_CI)]
Placa = Annotated[str, BeforeValidator(_mayusculas), Field(pattern=RE_PLACA)]
FechaPasada = Annotated[datetime | None, AfterValidator(_no_futura)]
Identificador = Annotated[int, Field(gt=0)]


class Entrada(BaseModel):
    """Base: rechaza campos desconocidos, recorta espacios y trata "" como nulo."""
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)

    @model_validator(mode="before")
    @classmethod
    def _vacios_a_nulo(cls, datos: Any) -> Any:
        if isinstance(datos, dict):
            return {k: (None if isinstance(v, str) and not v.strip() else v) for k, v in datos.items()}
        return datos


class EntradaClave(BaseModel):
    """Para contraseñas: no se recortan espacios (forman parte de la clave)."""
    model_config = ConfigDict(extra="forbid")


# ----------------------------------------------------------------------
# Autenticación y cuentas
# ----------------------------------------------------------------------
class Login(EntradaClave):
    username: str = Field(min_length=3, max_length=50)
    clave: str = Field(min_length=1, max_length=128)


class CambioClave(EntradaClave):
    actual: str = Field(min_length=1, max_length=128)
    nueva: str = Field(min_length=10, max_length=64)


class _DatosCuenta(Entrada):
    rol: Rol
    id_sucursal: Identificador | None = None

    @model_validator(mode="after")
    def _estacion_operador(self):
        if self.rol == "OPERADOR_ESTACION" and self.id_sucursal is None:
            raise ValueError("un operador de estación debe tener una estación asignada")
        if self.rol != "OPERADOR_ESTACION":
            self.id_sucursal = None
        return self


class UsuarioNuevo(_DatosCuenta):
    username: str = Field(min_length=3, max_length=50, pattern=r"^[a-z][a-z0-9._]{2,49}$")
    id_persona: Identificador

    @field_validator("username", mode="before")
    @classmethod
    def _minusculas(cls, v: Any) -> Any:
        return v.strip().lower() if isinstance(v, str) else v


class UsuarioEdicion(_DatosCuenta):
    activo: bool


# ----------------------------------------------------------------------
# Personas, huellas, vehículos y subvenciones
# ----------------------------------------------------------------------
class Persona(Entrada):
    ci: Cedula
    nombres: str = Field(min_length=2, max_length=100)
    apellidos: str = Field(min_length=2, max_length=100)
    fecha_nacimiento: date | None = None
    telefono: str | None = Field(None, pattern=RE_TELEFONO)
    correo: str | None = Field(None, max_length=120, pattern=RE_EMAIL)
    activa: bool = True

    @field_validator("fecha_nacimiento")
    @classmethod
    def _rango(cls, v: date | None) -> date | None:
        if v is not None and not date(1900, 1, 1) <= v <= date.today():
            raise ValueError("fecha de nacimiento fuera de rango")
        return v


class Huella(Entrada):
    dedo: Dedo


class Activacion(Entrada):
    activa: bool


class Vehiculo(Entrada):
    placa: Placa
    id_modelo: Identificador
    id_persona: Identificador
    nro_chasis: Annotated[str, BeforeValidator(_mayusculas), Field(pattern=r"^[A-Z0-9]{11,17}$")] | None = None
    color: str | None = Field(None, max_length=30)
    activo: bool = True


class Subvencion(Entrada):
    id_vehiculo: Identificador
    id_persona: Identificador
    periodo_inicio: date
    periodo_fin: date
    litros: float | None = Field(None, gt=0, le=100000)

    @model_validator(mode="after")
    def _periodo(self):
        if self.periodo_fin <= self.periodo_inicio:
            raise ValueError("el fin del periodo debe ser posterior al inicio")
        return self


class EstadoSubvencion(Entrada):
    estado: Literal["VIGENTE", "SUSPENDIDA", "BAJA"]


class GeneracionSubvenciones(Entrada):
    mes: date


# ----------------------------------------------------------------------
# Estaciones, tanques, despachos, mediciones e inspecciones
# ----------------------------------------------------------------------
class Estacion(Entrada):
    id_localidad: Identificador
    codigo_anh: str = Field(min_length=3, max_length=30, pattern=r"^[A-Za-z0-9-]+$")
    nombre: str = Field(min_length=3, max_length=120)
    empresa: str = Field(min_length=3, max_length=150)
    zona: str | None = Field(None, max_length=60)
    direccion: str | None = Field(None, max_length=200)
    latitud: float = Field(ge=-23.0, le=-9.5)
    longitud: float = Field(ge=-70.0, le=-57.0)
    activa: bool = True


class Surtidor(Entrada):
    id_sucursal: Identificador
    numero: int = Field(ge=1, le=99)
    tipo_combustible: Combustible
    activo: bool = True


class Tanque(Entrada):
    id_sucursal: Identificador
    tipo_combustible: Combustible
    capacidad_litros: float = Field(gt=0, le=1_000_000)
    stock_inicial_litros: float = Field(ge=0, le=1_000_000)
    activo: bool = True

    @model_validator(mode="after")
    def _stock(self):
        if self.stock_inicial_litros > self.capacidad_litros:
            raise ValueError("el stock inicial no puede superar la capacidad")
        return self


class Planta(Entrada):
    nombre: str = Field(min_length=3, max_length=100)
    ubicacion: str | None = Field(None, max_length=100)


class Despacho(Entrada):
    id_sucursal: Identificador
    id_planta: Identificador
    tipo_combustible: Combustible
    nro_lote: str | None = Field(None, min_length=3, max_length=40)
    litros: float = Field(gt=0, le=100_000)
    placa_cisterna: Placa | None = None
    fecha_hora: FechaPasada = None


class Medicion(Entrada):
    id_tanque: Identificador
    litros_medidos: float = Field(ge=0, le=1_000_000)
    observaciones: str | None = Field(None, max_length=255)
    fecha_hora: FechaPasada = None


class Inspeccion(Entrada):
    id_sucursal: Identificador
    inspector: str = Field(min_length=3, max_length=100)
    resultado: Literal["CONFORME", "OBSERVADA", "PRECINTADA"]
    observaciones: str | None = Field(None, max_length=4000)
    fecha_hora: FechaPasada = None


# ----------------------------------------------------------------------
# Cargas de combustible
# ----------------------------------------------------------------------
class Cotizacion(Entrada):
    id_surtidor: Identificador
    ci: Cedula
    placa: Placa | None = None             # sin placa = carga en bidón
    litros: float = Field(gt=0, le=5000)


class CargaNueva(Cotizacion):
    dedo: Dedo | None = None
    tanque_lleno: bool = False
    capacidad_bidon_litros: float | None = Field(None, gt=0, le=200)
    cantidad_bidones: int | None = Field(None, ge=1, le=100)
    uso_declarado: str | None = Field(None, max_length=100)
    fecha_hora: FechaPasada = None         # solo ADMIN (registro diferido)

    @model_validator(mode="after")
    def _bidon(self):
        if self.placa is None:
            if self.capacidad_bidon_litros is None or self.cantidad_bidones is None:
                raise ValueError("una carga en bidón requiere la capacidad y la cantidad de bidones")
            if self.litros > self.capacidad_bidon_litros * self.cantidad_bidones:
                raise ValueError("los litros superan la capacidad total de los bidones")
        else:
            self.capacidad_bidon_litros = self.cantidad_bidones = self.uso_declarado = None
        return self


class Anulacion(Entrada):
    motivo: str = Field(min_length=10, max_length=200)


# ----------------------------------------------------------------------
# Alertas, reclamos y parametrización
# ----------------------------------------------------------------------
class CambioEstadoAlerta(Entrada):
    estado: Literal["ABIERTA", "EN_REVISION", "ATENDIDA", "DESCARTADA"]
    resolucion: str | None = Field(None, min_length=5, max_length=255)

    @model_validator(mode="after")
    def _cierre(self):
        if self.estado in ("ATENDIDA", "DESCARTADA") and not self.resolucion:
            raise ValueError("para cerrar una alerta indique la resolución")
        return self


class Asignacion(Entrada):
    id_usuario: Identificador


class Analisis(Entrada):
    desde: date
    hasta: date


class Reclamo(Entrada):
    id_sucursal: Identificador
    id_despacho: Identificador | None = None
    ci: Cedula | None = None
    placa: Placa | None = None
    descripcion: str = Field(min_length=10, max_length=255)


class EstadoReclamo(Entrada):
    estado: Literal["EN_ANALISIS", "RESUELTO", "RECHAZADO"]


class Regla(Entrada):
    codigo: str = Field(min_length=3, max_length=50, pattern=r"^[A-Z0-9_]+$")
    tipo_combustible: Combustible | None = None
    valor: float = Field(ge=0, lt=10_000_000)
    descripcion: str | None = Field(None, max_length=255)


class Precio(Entrada):
    tipo_combustible: Combustible
    tipo_precio: Literal["SUBVENCIONADO", "INTERNACIONAL"]
    precio: float = Field(gt=0, le=1000)
    vigente_desde: datetime | None = None
