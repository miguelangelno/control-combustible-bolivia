"""Consulta de auditoría (cuenta AUD_LECTOR: AUDIT_VIEWER + R_AUDITOR).

Tres fuentes complementarias, todas de solo lectura:
  * UNIFIED_AUDIT_TRAIL   - auditoría unificada del motor (sesiones, DML
                            crítico, DDL, privilegios, DBA, denegaciones).
  * V_AUDITORIA_OPERACION - bitácora funcional con valores anteriores y
                            nuevos (triggers de la aplicación).
  * V_ACCESO_USUARIO      - inicios de sesión de la aplicación web (eventos
                            registrados en esa misma bitácora).
"""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar
from .base import paginar

V = "combustible."

# Columnas expuestas de la auditoría unificada (el SQL completo se recorta)
_UAT = """SELECT CAST(event_timestamp AS DATE)              AS fecha_hora,
                 dbusername                                 AS usuario_bd,
                 dbproxy_username                           AS usuario_proxy,
                 client_identifier                          AS usuario_app,
                 userhost                                   AS equipo,
                 action_name                                AS accion,
                 object_schema                              AS esquema,
                 object_name                                AS objeto,
                 return_code                                AS codigo_retorno,
                 unified_audit_policies                     AS politicas,
                 system_privilege_used                      AS privilegio_usado,
                 client_program_name                        AS programa,
                 SUBSTR(sql_text, 1, 400)                   AS sql_texto
            FROM unified_audit_trail
           WHERE event_timestamp >= CAST(:desde AS TIMESTAMP)
             AND event_timestamp <  CAST(:hasta AS TIMESTAMP)
             AND (:usuario  IS NULL OR dbusername = UPPER(:usuario)
                                    OR dbproxy_username = UPPER(:usuario)
                                    OR UPPER(client_identifier) = UPPER(:usuario))
             AND (:accion   IS NULL OR action_name = UPPER(:accion))
             AND (:objeto   IS NULL OR object_name = UPPER(:objeto))
             AND (:politica IS NULL OR unified_audit_policies LIKE '%' || UPPER(:politica) || '%')
             AND (:fallidos = 0 OR return_code <> 0)"""

_ORDEN_UAT = {"fecha_desc": "event_timestamp DESC", "fecha_asc": "event_timestamp"}


def eventos_bd(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    params = {k: f.get(k) for k in ("desde", "hasta", "usuario", "accion", "objeto", "politica")}
    params["fallidos"] = 1 if f.get("solo_fallidos") else 0
    return paginar(cx, _UAT, params, _ORDEN_UAT.get(f.get("orden") or "", "event_timestamp DESC"), limite, desp)


def resumen_bd(cx: oracledb.Connection, desde, hasta) -> dict[str, Any]:
    """Resumen del periodo: por acción, por usuario, por política y fallos."""
    p = {"desde": desde, "hasta": hasta}
    filtro = "event_timestamp >= CAST(:desde AS TIMESTAMP) AND event_timestamp < CAST(:hasta AS TIMESTAMP)"
    return {
        "por_accion": consultar(cx, f"""
            SELECT action_name AS accion, COUNT(*) AS eventos,
                   SUM(CASE WHEN return_code <> 0 THEN 1 ELSE 0 END) AS fallidos
              FROM unified_audit_trail WHERE {filtro}
             GROUP BY action_name ORDER BY eventos DESC FETCH FIRST 15 ROWS ONLY""", p),
        "por_usuario": consultar(cx, f"""
            SELECT NVL(dbproxy_username || '[' || dbusername || ']', dbusername) AS usuario,
                   COUNT(*) AS eventos, SUM(CASE WHEN return_code <> 0 THEN 1 ELSE 0 END) AS fallidos,
                   MAX(CAST(event_timestamp AS DATE)) AS ultimo
              FROM unified_audit_trail WHERE {filtro}
             GROUP BY NVL(dbproxy_username || '[' || dbusername || ']', dbusername)
             ORDER BY eventos DESC FETCH FIRST 15 ROWS ONLY""", p),
        "fallos_login": consultar(cx, f"""
            SELECT TRUNC(CAST(event_timestamp AS DATE)) AS dia, dbusername AS usuario_bd,
                   userhost AS equipo, return_code AS codigo_retorno, COUNT(*) AS intentos
              FROM unified_audit_trail
             WHERE {filtro} AND action_name = 'LOGON' AND return_code <> 0
             GROUP BY TRUNC(CAST(event_timestamp AS DATE)), dbusername, userhost, return_code
             ORDER BY dia DESC, intentos DESC FETCH FIRST 50 ROWS ONLY""", p),
        "denegaciones": consultar(cx, f"""
            SELECT CAST(event_timestamp AS DATE) AS fecha_hora, dbusername AS usuario_bd,
                   client_identifier AS usuario_app, action_name AS accion,
                   object_schema || '.' || object_name AS objeto, return_code AS codigo_retorno
              FROM unified_audit_trail
             WHERE {filtro} AND return_code IN (1031, 942, 2004, 28000, 1017, 20009, 20081)
             ORDER BY event_timestamp DESC FETCH FIRST 50 ROWS ONLY""", p),
    }


def politicas(cx: oracledb.Connection) -> list[dict[str, Any]]:
    """Políticas de auditoría unificada habilitadas y su alcance."""
    return consultar(cx, """
        SELECT policy_name AS politica, enabled_option AS opcion, entity_name AS entidad,
               entity_type AS tipo_entidad, success AS exito, failure AS fallo
          FROM audit_unified_enabled_policies
         ORDER BY policy_name, entity_name""")


# ----------------------------------------------------------------------
# Bitácora funcional de la aplicación (AUDITORIA_OPERACION)
# ----------------------------------------------------------------------
_ORDEN_APP = {"fecha_desc": "fecha_hora DESC, id_auditoria DESC", "fecha_asc": "fecha_hora, id_auditoria"}


def bitacora_aplicacion(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT id_auditoria, fecha_hora, tabla_afectada, id_registro, operacion, usuario_bd, usuario_app,
                     terminal, valores_anteriores, valores_nuevos
                FROM {V}v_auditoria_operacion
               WHERE fecha_hora >= :desde AND fecha_hora < :hasta
                 AND (:tabla     IS NULL OR tabla_afectada = LOWER(:tabla))
                 AND (:operacion IS NULL OR operacion = :operacion)
                 AND (:usuario   IS NULL OR LOWER(usuario_app) = LOWER(:usuario)
                                         OR usuario_bd = UPPER(:usuario))
                 AND (:id_registro IS NULL OR id_registro = :id_registro)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "tabla", "operacion", "usuario", "id_registro")}
    return paginar(cx, sql, params, _ORDEN_APP.get(f.get("orden") or "", _ORDEN_APP["fecha_desc"]), limite, desp)


def accesos_aplicacion(cx: oracledb.Connection, f: dict[str, Any], limite: int, desp: int) -> dict[str, Any]:
    sql = f"""SELECT a.id_auditoria, a.fecha_hora, a.username_intentado, u.nombre_completo, u.rol,
                     a.ip_origen, a.resultado, a.detalle, SUBSTR(a.agente, 1, 120) AS agente
                FROM {V}v_acceso_usuario a
                LEFT JOIN {V}v_usuario_sistema u ON u.id_usuario = a.id_usuario
               WHERE a.fecha_hora >= :desde AND a.fecha_hora < :hasta
                 AND (:usuario   IS NULL OR a.username_intentado = LOWER(:usuario))
                 AND (:resultado IS NULL OR a.resultado = :resultado)
                 AND (:ip        IS NULL OR a.ip_origen = :ip)"""
    params = {k: f.get(k) for k in ("desde", "hasta", "usuario", "resultado", "ip")}
    return paginar(cx, sql, params, "a.fecha_hora DESC, a.id_auditoria DESC", limite, desp)


def resumen_accesos(cx: oracledb.Connection, desde, hasta) -> list[dict[str, Any]]:
    return consultar(cx, f"""
        SELECT resultado, SUM(intentos) AS intentos, SUM(cuentas_distintas) AS cuentas,
               MAX(ips_distintas) AS max_ips_dia
          FROM {V}v_resumen_accesos WHERE dia >= TRUNC(:desde) AND dia < :hasta
         GROUP BY resultado ORDER BY intentos DESC""", {"desde": desde, "hasta": hasta})
