"""Catálogos de referencia (listas para formularios y filtros)."""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar

V = "combustible."

# Valores admitidos por las restricciones CHECK del modelo
ENUMERACIONES = {
    "tipos_combustible": ["GASOLINA", "DIESEL", "GAS"],
    "tipos_precio": ["SUBVENCIONADO", "INTERNACIONAL"],
    "dedos": ["PULGAR_DERECHO", "INDICE_DERECHO", "MEDIO_DERECHO",
              "PULGAR_IZQUIERDO", "INDICE_IZQUIERDO", "MEDIO_IZQUIERDO"],
    "tipos_alerta": ["UBICACION_IMPOSIBLE", "FRECUENCIA_EXCEDIDA", "EXCEDE_CAPACIDAD_TANQUE",
                     "USO_BIDON_SOSPECHOSO", "CONSUMO_EXCESIVO", "CONCENTRACION_PROPIETARIO",
                     "DIFERENCIA_VOLUMETRICA", "VENTAS_INUSUALES_ESTACION"],
    "severidades": ["BAJA", "MEDIA", "ALTA", "CRITICA"],
    "estados_alerta": ["ABIERTA", "EN_REVISION", "ATENDIDA", "DESCARTADA"],
    "estados_carga": ["APROBADA", "RECHAZADA", "ANULADA"],
    "estados_reclamo": ["ABIERTO", "EN_ANALISIS", "RESUELTO", "RECHAZADO"],
    "estados_subvencion": ["VIGENTE", "AGOTADA", "SUSPENDIDA", "BAJA"],
    "resultados_inspeccion": ["CONFORME", "OBSERVADA", "PRECINTADA"],
}


def todos(cx: oracledb.Connection, id_sucursal: int | None) -> dict[str, Any]:
    """`id_sucursal` limita estaciones y surtidores (operador de estación)."""
    p = {"suc": id_sucursal}
    return {
        **ENUMERACIONES,
        "localidades": consultar(cx, f"""SELECT id_localidad, departamento, ciudad FROM {V}localidad
                                          ORDER BY departamento, ciudad"""),
        "categorias": consultar(cx, f"""SELECT id_categoria, nombre, consumo_esperado_litros_dia
                                          FROM {V}categoria_vehiculo ORDER BY nombre"""),
        "modelos": consultar(cx, f"""SELECT m.id_modelo, m.marca, m.nombre, m.anio_modelo, m.cilindrada_cc,
                                            m.tipo_combustible, m.capacidad_tanque_litros, c.nombre AS categoria
                                       FROM {V}modelo_vehiculo m
                                       JOIN {V}categoria_vehiculo c ON c.id_categoria = m.id_categoria
                                      ORDER BY m.marca, m.nombre, m.anio_modelo"""),
        "estaciones": consultar(cx, f"""SELECT s.id_sucursal, s.codigo_anh, s.nombre, s.activa,
                                               l.ciudad, l.departamento
                                          FROM {V}sucursal s JOIN {V}localidad l ON l.id_localidad = s.id_localidad
                                         WHERE (:suc IS NULL OR s.id_sucursal = :suc)
                                         ORDER BY s.codigo_anh""", p),
        "surtidores": consultar(cx, f"""SELECT id_surtidor, id_sucursal, numero, tipo_combustible, activo
                                          FROM {V}surtidor
                                         WHERE (:suc IS NULL OR id_sucursal = :suc)
                                         ORDER BY id_sucursal, numero""", p),
        "plantas": consultar(cx, f"SELECT id_planta, nombre, ubicacion FROM {V}planta_ypfb ORDER BY nombre"),
    }


def precios(cx: oracledb.Connection) -> list[dict[str, Any]]:
    return consultar(cx, f"""
        SELECT id_precio, tipo_combustible, tipo_precio, precio_unidad, vigente_desde, vigente_hasta,
               CASE WHEN vigente_desde <= CAST(SYSTIMESTAMP AS TIMESTAMP)
                     AND (vigente_hasta IS NULL OR vigente_hasta > CAST(SYSTIMESTAMP AS TIMESTAMP))
                    THEN 'S' ELSE 'N' END AS vigente
          FROM {V}precio_combustible
         ORDER BY tipo_combustible, tipo_precio, vigente_desde DESC""")


def reglas(cx: oracledb.Connection) -> list[dict[str, Any]]:
    return consultar(cx, f"""
        SELECT id_regla, codigo, descripcion, tipo_combustible, valor_numerico, vigente_desde, vigente_hasta, activa
          FROM {V}regla_negocio
         ORDER BY codigo, tipo_combustible NULLS FIRST, vigente_desde DESC""")


def roles(cx: oracledb.Connection) -> list[dict[str, Any]]:
    return consultar(cx, f"SELECT codigo, descripcion FROM {V}rol ORDER BY id_rol")
