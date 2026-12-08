"""Reglas transversales: periodos de consulta y alcance por estación."""
from __future__ import annotations

from datetime import date, datetime, time, timedelta

from ..errores import ErrorAplicacion
from ..seguridad import Usuario


def periodo(desde: date | None, hasta: date | None, dias_defecto: int = 30,
            max_dias: int = 731) -> tuple[datetime, datetime]:
    """Convierte un rango de fechas inclusivo [desde, hasta] en el intervalo
    semiabierto [desde 00:00, hasta+1 00:00) que usan todas las consultas."""
    fin = datetime.combine((hasta or date.today()) + timedelta(days=1), time.min)
    inicio = datetime.combine(desde, time.min) if desde else fin - timedelta(days=dias_defecto)
    if inicio >= fin:
        raise ErrorAplicacion(422, "La fecha inicial debe ser anterior o igual a la final.", "PERIODO")
    if (fin - inicio).days > max_dias:
        raise ErrorAplicacion(422, f"El periodo máximo de consulta es de {max_dias} días.", "PERIODO")
    return inicio, fin


def estacion_efectiva(usuario: Usuario, id_sucursal: int | None) -> int | None:
    """Un OPERADOR_ESTACION solo trabaja con su estación (la base lo exige además,
    -20009); el resto de los roles puede filtrar libremente."""
    if usuario.rol != "OPERADOR_ESTACION":
        return id_sucursal
    if usuario.id_sucursal is None:
        raise ErrorAplicacion(403, "Su cuenta de operador no tiene estación asignada.", "SIN_ESTACION")
    if id_sucursal is not None and id_sucursal != usuario.id_sucursal:
        raise ErrorAplicacion(403, "Solo puede operar sobre su propia estación.", "ESTACION")
    return usuario.id_sucursal


def normalizar_placa(placa: str | None) -> str | None:
    """Mismo criterio que la base: mayúsculas y sin espacios (los guiones de
    placas extranjeras se conservan)."""
    valor = (placa or "").upper().replace(" ", "")
    return valor or None
