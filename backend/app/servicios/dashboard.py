"""Dashboard gerencial: 18 indicadores en 6 secciones (3 por integrante).

Cada sección se calcula en una sola conexión de la cuenta DASH_LECTOR
(R_ANALISTA, solo lectura): aunque la aplicación fuese comprometida, desde
este módulo no es posible modificar datos ni ver datos personales sin
enmascarar.
"""
from __future__ import annotations

from datetime import date
from typing import Any

from ..db import sesion_lectura
from ..errores import ErrorAplicacion
from ..repositorios import dashboard as repo
from ..seguridad import Usuario
from .comun import normalizar_placa, periodo

SECCIONES: dict[str, dict[str, Any]] = {
    "consumo": {
        "integrante": 1, "titulo": "Consumo vehicular",
        "indicadores": ["consumo_excesivo", "consumo_por_cilindrada", "consumo_por_categoria"]},
    "irregulares": {
        "integrante": 2, "titulo": "Patrones de abastecimiento irregular",
        "indicadores": ["exceso_capacidad", "abastecimiento_cruzado", "concentracion_personas"]},
    "volumetrico": {
        "integrante": 3, "titulo": "Control volumétrico y disponibilidad",
        "indicadores": ["control_volumetrico", "autonomia", "incremento_ventas"]},
    "operativo": {
        "integrante": 4, "titulo": "Rendimiento operativo",
        "indicadores": ["kpis_operativos", "tendencia_volumen", "ranking_estaciones"]},
    "alertas": {
        "integrante": 5, "titulo": "Detección y gestión de alertas",
        "indicadores": ["alertas_por_tipo", "gestion_alertas", "patron_temporal"]},
    "calidad": {
        "integrante": 6, "titulo": "Calidad del combustible y seguridad de acceso",
        "indicadores": ["reclamos_calidad", "trazabilidad_lotes", "seguridad_accesos"]},
}


def parametros(desde: date | None, hasta: date | None, id_sucursal: int | None,
               id_categoria: int | None, placa: str | None) -> dict[str, Any]:
    inicio, fin = periodo(desde, hasta, dias_defecto=30, max_dias=366)
    duracion = fin - inicio
    return {"desde": inicio, "hasta": fin, "p_desde": inicio - duracion, "dias": duracion.days,
            "id_sucursal": id_sucursal, "id_categoria": id_categoria, "placa": normalizar_placa(placa)}


def seccion(nombre: str, p: dict[str, Any], usuario: Usuario) -> dict[str, Any]:
    definicion = SECCIONES.get(nombre)
    if definicion is None:
        raise ErrorAplicacion(404, f"Sección de dashboard desconocida: {nombre}", "SECCION")
    with sesion_lectura("dash", f"dashboard:{nombre}", usuario.username) as cx:
        datos = {ind: repo.INDICADORES[ind](cx, p) for ind in definicion["indicadores"]}
    return {"seccion": nombre, "titulo": definicion["titulo"], "integrante": definicion["integrante"],
            "periodo": {"desde": p["desde"], "hasta": p["hasta"], "anterior_desde": p["p_desde"],
                        "dias": p["dias"]},
            "indicadores": datos}
