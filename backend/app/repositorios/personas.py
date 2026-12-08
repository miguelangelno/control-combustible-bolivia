"""Usuarios del servicio y propietarios: personas, huellas y su consumo.

Las lecturas usan vistas que enmascaran cédula, teléfono y correo según el
rol del usuario final fijado en el contexto de la sesión.
"""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, consultar_uno
from .base import llamar, llamar_con_id, paginar

V = "combustible."
_ORDEN = {"nombre": "apellidos, nombres, id_persona", "registro": "fecha_registro DESC, id_persona DESC",
          "vehiculos": "vehiculos DESC, id_persona"}


def listar(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    texto = (f.get("texto") or "").strip().upper() or None
    sql = f"""SELECT id_persona, ci, nombres, apellidos, nombre_completo, telefono, correo, activa,
                     fecha_registro, huellas, vehiculos
                FROM {V}v_persona_protegida
               WHERE (:texto IS NULL OR UPPER(nombre_completo) LIKE :patron OR ci LIKE :prefijo)
                 AND (:activa IS NULL OR activa = :activa)
                 AND (:propietarios = 0 OR vehiculos > 0)"""
    params = {"texto": texto, "patron": f"%{texto}%" if texto else None,
              "prefijo": f"{texto}%" if texto else None, "activa": f.get("activa"),
              "propietarios": 1 if f.get("solo_propietarios") else 0}
    return paginar(cx, sql, params, _ORDEN.get(f.get("orden") or "nombre", _ORDEN["nombre"]), limite, desp)


def obtener(cx: oracledb.Connection, id_persona: int) -> dict[str, Any] | None:
    p = {"id": id_persona}
    persona = consultar_uno(cx, f"SELECT * FROM {V}v_persona_protegida WHERE id_persona = :id", p)
    if not persona:
        return None
    persona["lista_huellas"] = consultar(cx, f"""SELECT id_huella, dedo, fecha_registro, activa
                                                   FROM {V}v_huella WHERE id_persona = :id ORDER BY id_huella""", p)
    persona["lista_vehiculos"] = consultar(cx, f"""
        SELECT id_vehiculo, placa, marca, modelo, categoria, tipo_combustible, activo
          FROM {V}v_vehiculo_detalle WHERE id_propietario = :id ORDER BY placa""", p)
    persona["subvenciones"] = consultar(cx, f"""
        SELECT id_subvencion, placa, periodo_inicio, periodo_fin, litros_asignados, litros_consumidos,
               litros_disponibles, estado, titular_es_propietario
          FROM {V}v_subvencion_detalle WHERE id_persona = :id
         ORDER BY periodo_inicio DESC, placa FETCH FIRST 36 ROWS ONLY""", p)
    persona["consumo"] = consultar_uno(cx, f"""
        SELECT vehiculos, operaciones, litros_total, litros_30d, monto_30d, ultima_carga
          FROM {V}v_consumo_propietario WHERE id_propietario = :id""", p)
    return persona


def guardar(cx: oracledb.Connection, id_persona: int | None, d: dict[str, Any]) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_guardar_persona",
                         [d["ci"], d["nombres"], d["apellidos"], d.get("fecha_nacimiento"), d.get("telefono"),
                          d.get("correo"), d["activa"]], id_actual=id_persona, id_al_inicio=True)


def registrar_huella(cx: oracledb.Connection, id_persona: int, dedo: str) -> int:
    return llamar_con_id(cx, "pkg_gestion.pr_registrar_huella", [id_persona, dedo])


def estado_huella(cx: oracledb.Connection, id_huella: int, activa: int) -> None:
    llamar(cx, "pkg_gestion.pr_estado_huella", [id_huella, activa])
