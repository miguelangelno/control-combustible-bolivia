"""Indicadores del dashboard gerencial (cuenta DASH_LECTOR, solo lectura).

Todas las cifras se calculan en Oracle sobre los datos almacenados. Parámetros
comunes (siempre por variables de enlace):
    :desde, :hasta      periodo [desde, hasta)
    :p_desde            inicio del periodo anterior de igual duración
    :dias               duración del periodo en días
    :id_sucursal        filtro opcional por estación
    :id_categoria       filtro opcional por categoría de vehículo
    :placa              filtro opcional por vehículo
"""
from __future__ import annotations

from typing import Any

import oracledb

from ..db import consultar, consultar_uno

V = "combustible."


def _p(params: dict[str, Any], *claves: str) -> dict[str, Any]:
    return {k: params.get(k) for k in claves}


# =====================================================================
# Integrante 1 - Consumo vehicular
# =====================================================================
_CONSUMO = ("desde", "hasta", "dias", "id_sucursal", "id_categoria", "placa")


def _consumo_base() -> str:
    """Vehículos activos con su consumo real y esperado en el periodo. El filtro
    de estación selecciona los vehículos que cargaron en ella (el consumo que
    se compara sigue siendo el total del vehículo)."""
    return f"""
        SELECT c.id_vehiculo, c.placa, c.id_categoria, c.categoria, c.cilindrada_cc, c.tipo_combustible,
               c.consumo_esperado_litros_dia * :dias AS esperado_l,
               NVL(p.litros, 0) AS real_l, NVL(p.cargas, 0) AS cargas
          FROM {V}v_consumo_esperado_real c
          LEFT JOIN (SELECT id_vehiculo, SUM(litros) AS litros, SUM(operaciones) AS cargas
                       FROM {V}mv_consumo_diario_vehiculo
                      WHERE dia >= :desde AND dia < :hasta
                      GROUP BY id_vehiculo) p ON p.id_vehiculo = c.id_vehiculo
         WHERE (:id_categoria IS NULL OR c.id_categoria = :id_categoria)
           AND (:placa IS NULL OR c.placa = :placa)
           AND (:id_sucursal IS NULL OR c.id_vehiculo IN
                (SELECT t.id_vehiculo
                   FROM {V}transaccion_carga t
                   JOIN {V}surtidor s ON s.id_surtidor = t.id_surtidor
                  WHERE s.id_sucursal = :id_sucursal AND t.estado = 'APROBADA'
                    AND t.fecha_hora >= :desde AND t.fecha_hora < :hasta
                    AND t.id_vehiculo IS NOT NULL))"""


def consumo_excesivo(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I1.1 Vehículos cuyo consumo real supera el esperado en más del umbral vigente."""
    params = _p(p, *_CONSUMO)
    umbral = consultar_uno(cx, f"""SELECT 1 + {V}fn_regla('UMBRAL_EXCESO_CONSUMO_PCT') / 100 AS indice
                                     FROM dual""")["indice"]
    base = _consumo_base()
    kpi = consultar_uno(cx, f"""
        SELECT COUNT(CASE WHEN cargas > 0 THEN 1 END)                                 AS vehiculos_activos,
               COUNT(CASE WHEN real_l > esperado_l * :umbral THEN 1 END)              AS vehiculos_exceso,
               ROUND(NVL(SUM(CASE WHEN real_l > esperado_l * :umbral THEN real_l - esperado_l END), 0)) AS litros_en_exceso
          FROM ({base})""", {**params, "umbral": umbral})
    kpi["umbral_indice"] = umbral
    detalle = consultar(cx, f"""
        SELECT id_vehiculo, placa, categoria, cilindrada_cc, tipo_combustible, cargas,
               ROUND(esperado_l, 1) AS esperado_l, ROUND(real_l, 1) AS real_l,
               ROUND(real_l / NULLIF(esperado_l, 0), 2) AS indice
          FROM ({base})
         WHERE real_l > esperado_l * :umbral
         ORDER BY indice DESC FETCH FIRST 15 ROWS ONLY""", {**params, "umbral": umbral})
    return {"kpi": kpi, "detalle": detalle}


def consumo_por_cilindrada(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I1.2 Consumo promedio diario real y esperado por rango de cilindrada."""
    return consultar(cx, f"""
        SELECT rango, MIN(orden) AS orden, COUNT(*) AS vehiculos,
               ROUND(AVG(real_l / :dias), 2)     AS real_l_dia,
               ROUND(AVG(esperado_l / :dias), 2) AS esperado_l_dia
          FROM (SELECT b.*,
                       CASE WHEN cilindrada_cc <= 1300 THEN 'Hasta 1300 cc'
                            WHEN cilindrada_cc <= 2000 THEN '1301 a 2000 cc'
                            WHEN cilindrada_cc <= 3000 THEN '2001 a 3000 cc'
                            WHEN cilindrada_cc <= 6000 THEN '3001 a 6000 cc'
                            ELSE 'Más de 6000 cc' END AS rango,
                       CASE WHEN cilindrada_cc <= 1300 THEN 1 WHEN cilindrada_cc <= 2000 THEN 2
                            WHEN cilindrada_cc <= 3000 THEN 3 WHEN cilindrada_cc <= 6000 THEN 4 ELSE 5 END AS orden
                  FROM ({_consumo_base()}) b
                 WHERE cargas > 0)
         GROUP BY rango
         ORDER BY orden""", _p(p, *_CONSUMO))


def consumo_por_categoria(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I1.3 Consumo estimado y real por categoría, comparado con el periodo anterior."""
    return consultar(cx, f"""
        SELECT b.categoria,
               COUNT(*)                                                           AS vehiculos,
               ROUND(SUM(b.esperado_l))                                           AS esperado_l,
               ROUND(SUM(b.real_l))                                               AS real_l,
               ROUND(SUM(b.real_l) - SUM(b.esperado_l))                           AS diferencia_l,
               ROUND(SUM(b.real_l) / NULLIF(SUM(b.esperado_l), 0), 3)             AS indice,
               ROUND(SUM(NVL(a.litros, 0)))                                       AS real_anterior_l,
               ROUND((SUM(b.real_l) - SUM(NVL(a.litros, 0))) * 100
                     / NULLIF(SUM(NVL(a.litros, 0)), 0), 1)                       AS variacion_pct
          FROM ({_consumo_base()}) b
          LEFT JOIN (SELECT id_vehiculo, SUM(litros) AS litros
                       FROM {V}mv_consumo_diario_vehiculo
                      WHERE dia >= :p_desde AND dia < :desde
                      GROUP BY id_vehiculo) a ON a.id_vehiculo = b.id_vehiculo
         GROUP BY b.categoria
         ORDER BY indice DESC NULLS LAST""", _p(p, *_CONSUMO, "p_desde"))


# =====================================================================
# Integrante 2 - Patrones de abastecimiento irregular
# =====================================================================
_FILTRO_ALERTA = """fecha_alerta >= :desde AND fecha_alerta < :hasta
               AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
               AND (:placa IS NULL OR placa = :placa)"""
_ALERTA = ("desde", "hasta", "id_sucursal", "placa")
_ABIERTAS = "SUM(CASE WHEN estado IN ('ABIERTA', 'EN_REVISION') THEN 1 ELSE 0 END)"


def _resumen_tipo(cx: oracledb.Connection, p: dict[str, Any], tipo: str) -> dict[str, Any]:
    params = {"tipo": tipo, **_p(p, *_ALERTA)}
    kpi = consultar_uno(cx, f"""
        SELECT COUNT(*) AS alertas, COUNT(DISTINCT id_vehiculo) AS vehiculos, NVL({_ABIERTAS}, 0) AS abiertas
          FROM {V}v_alerta_detalle WHERE tipo_alerta = :tipo AND {_FILTRO_ALERTA}""", params)
    serie = consultar(cx, f"""
        SELECT TRUNC(CAST(fecha_alerta AS DATE), 'IW') AS semana, COUNT(*) AS alertas
          FROM {V}v_alerta_detalle WHERE tipo_alerta = :tipo AND {_FILTRO_ALERTA}
         GROUP BY TRUNC(CAST(fecha_alerta AS DATE), 'IW') ORDER BY 1""", params)
    return {"kpi": kpi, "serie": serie}


def exceso_capacidad(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I2.1 Vehículos que piden o acumulan más combustible del que admite su tanque."""
    datos = _resumen_tipo(cx, p, "EXCEDE_CAPACIDAD_TANQUE")
    datos["kpi"]["cargas_rechazadas"] = consultar_uno(cx, f"""
        SELECT COUNT(*) AS n FROM {V}v_transaccion_detalle
         WHERE estado = 'RECHAZADA' AND fecha_hora >= :desde AND fecha_hora < :hasta
           AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
           AND (:placa IS NULL OR placa = :placa)""", _p(p, *_ALERTA))["n"]
    datos["detalle"] = consultar(cx, f"""
        SELECT id_alerta, fecha_alerta, placa, sucursal, severidad, estado, descripcion
          FROM {V}v_alerta_detalle WHERE tipo_alerta = 'EXCEDE_CAPACIDAD_TANQUE' AND {_FILTRO_ALERTA}
         ORDER BY CASE severidad WHEN 'CRITICA' THEN 1 WHEN 'ALTA' THEN 2 WHEN 'MEDIA' THEN 3 ELSE 4 END,
                  fecha_alerta DESC FETCH FIRST 10 ROWS ONLY""", _p(p, *_ALERTA))
    return datos


def abastecimiento_cruzado(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I2.2 Cargas en estaciones geográficamente incompatibles por distancia y tiempo."""
    datos = _resumen_tipo(cx, p, "UBICACION_IMPOSIBLE")
    datos["detalle"] = consultar(cx, f"""
        SELECT id_alerta, fecha_alerta, placa, sucursal, distancia_km, tiempo_transcurrido_min,
               ROUND(distancia_km / NULLIF(tiempo_transcurrido_min / 60, 0)) AS velocidad_kmh,
               regla_valor AS velocidad_maxima, estado
          FROM {V}v_alerta_detalle WHERE tipo_alerta = 'UBICACION_IMPOSIBLE' AND {_FILTRO_ALERTA}
         ORDER BY fecha_alerta DESC FETCH FIRST 12 ROWS ONLY""", _p(p, *_ALERTA))
    return datos


def concentracion_personas(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I2.3 Personas que cargan en varios vehículos y acumulan volúmenes elevados."""
    return consultar(cx, f"""
        SELECT t.id_persona_carga AS id_persona, t.persona_carga AS persona,
               COUNT(DISTINCT t.id_vehiculo) AS vehiculos, COUNT(*) AS cargas,
               ROUND(SUM(t.litros_total)) AS litros,
               ROUND(SUM(t.litros_subvencionados)) AS litros_subvencionados,
               COUNT(DISTINCT t.id_sucursal) AS estaciones,
               (SELECT COUNT(*) FROM {V}alerta_fraude a
                 WHERE a.id_persona = t.id_persona_carga AND a.tipo_alerta = 'CONCENTRACION_PROPIETARIO'
                   AND a.fecha_alerta >= :desde AND a.fecha_alerta < :hasta) AS alertas
          FROM {V}v_transaccion_detalle t
         WHERE t.estado = 'APROBADA' AND t.tipo_carga = 'VEHICULO'
           AND t.fecha_hora >= :desde AND t.fecha_hora < :hasta
           AND (:id_sucursal IS NULL OR t.id_sucursal = :id_sucursal)
           AND (:id_categoria IS NULL OR t.id_categoria = :id_categoria)
         GROUP BY t.id_persona_carga, t.persona_carga
        HAVING COUNT(DISTINCT t.id_vehiculo) >= 3
         ORDER BY litros DESC FETCH FIRST 10 ROWS ONLY""",
        _p(p, "desde", "hasta", "id_sucursal", "id_categoria"))


# =====================================================================
# Integrante 3 - Control volumétrico y disponibilidad
# =====================================================================
def control_volumetrico(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I3.1 Combustible recibido, vendido y diferencias medidas por estación en el periodo."""
    return consultar(cx, f"""
        WITH recibido AS (SELECT id_sucursal, SUM(litros) AS litros FROM {V}despacho_ypfb
                           WHERE fecha_hora >= :desde AND fecha_hora < :hasta GROUP BY id_sucursal),
             vendido AS (SELECT id_sucursal, SUM(litros) AS litros FROM {V}mv_ventas_diarias
                          WHERE dia >= :desde AND dia < :hasta GROUP BY id_sucursal),
             medido AS (SELECT id_sucursal, SUM(diferencia_incremental) AS litros, COUNT(*) AS mediciones,
                               SUM(CASE WHEN ABS(pct_capacidad) >
                                        -- subconsulta escalar: la función se evalúa una vez, no por fila
                                        (SELECT {V}fn_regla('UMBRAL_DIFERENCIA_VOLUMETRICA_PCT') FROM dual)
                                        THEN 1 ELSE 0 END) AS fuera
                          FROM {V}v_medicion_diferencia
                         WHERE fecha_hora >= :desde AND fecha_hora < :hasta GROUP BY id_sucursal),
             saldo AS (SELECT id_sucursal, SUM(saldo_estimado) AS litros FROM {V}v_balance_tanque
                        GROUP BY id_sucursal)
        SELECT s.id_sucursal, s.codigo_anh, s.nombre AS estacion,
               ROUND(NVL(r.litros, 0)) AS recibido_l, ROUND(NVL(v.litros, 0)) AS vendido_l,
               ROUND(sa.litros) AS saldo_estimado_l, ROUND(NVL(m.litros, 0), 1) AS diferencia_l,
               ROUND(m.litros * 100 / NULLIF(v.litros, 0), 3) AS diferencia_pct_ventas,
               NVL(m.mediciones, 0) AS mediciones, NVL(m.fuera, 0) AS mediciones_fuera_rango
          FROM {V}sucursal s
          LEFT JOIN recibido r ON r.id_sucursal = s.id_sucursal
          LEFT JOIN vendido v  ON v.id_sucursal = s.id_sucursal
          LEFT JOIN medido m   ON m.id_sucursal = s.id_sucursal
          LEFT JOIN saldo sa   ON sa.id_sucursal = s.id_sucursal
         WHERE (:id_sucursal IS NULL OR s.id_sucursal = :id_sucursal)
         ORDER BY diferencia_l, s.codigo_anh""", _p(p, "desde", "hasta", "id_sucursal"))


def autonomia(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I3.2 Autonomía estimada de cada tanque según existencias y ritmo de venta (14 días)."""
    detalle = consultar(cx, f"""
        SELECT id_sucursal, codigo_anh, sucursal, tipo_combustible, saldo_estimado, capacidad_litros,
               nivel_pct, ritmo_diario, autonomia_dias,
               CASE WHEN autonomia_dias < 2 OR nivel_pct < 15 THEN 'CRITICO'
                    WHEN autonomia_dias < 4 OR nivel_pct < 30 THEN 'ATENCION' ELSE 'NORMAL' END AS situacion
          FROM {V}v_balance_tanque
         WHERE activo = 1 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
         ORDER BY autonomia_dias NULLS LAST, nivel_pct""", _p(p, "id_sucursal"))
    resumen = {"criticos": sum(1 for d in detalle if d["situacion"] == "CRITICO"),
               "atencion": sum(1 for d in detalle if d["situacion"] == "ATENCION"),
               "tanques": len(detalle)}
    return {"kpi": resumen, "detalle": detalle}


def incremento_ventas(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I3.3 Estaciones con ventas inusuales respecto de su propio historial."""
    alertas = consultar(cx, f"""
        SELECT id_alerta, id_sucursal, sucursal, fecha_alerta, severidad, estado, descripcion
          FROM {V}v_alerta_detalle
         WHERE tipo_alerta = 'VENTAS_INUSUALES_ESTACION' AND fecha_alerta >= :desde AND fecha_alerta < :hasta
           AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
         ORDER BY fecha_alerta DESC""", _p(p, "desde", "hasta", "id_sucursal"))
    objetivo = p.get("id_sucursal") or (alertas[0]["id_sucursal"] if alertas else None)
    if objetivo is None:
        # Sin alertas en el periodo: se muestra la última estación que la regla marcó
        ultima = consultar_uno(cx, f"""SELECT id_sucursal FROM {V}v_alerta_detalle
                                        WHERE tipo_alerta = 'VENTAS_INUSUALES_ESTACION'
                                        ORDER BY fecha_alerta DESC FETCH FIRST 1 ROWS ONLY""")
        objetivo = ultima["id_sucursal"] if ultima else None
    serie, estacion = [], None
    if objetivo:
        serie = consultar(cx, f"""
            SELECT dia, litros,
                   ROUND(AVG(litros) OVER (ORDER BY dia RANGE BETWEEN INTERVAL '28' DAY PRECEDING
                                                          AND INTERVAL '1' DAY PRECEDING)) AS promedio_28d
              FROM (SELECT dia, ROUND(SUM(litros)) AS litros FROM {V}mv_ventas_diarias
                     WHERE id_sucursal = :id AND dia >= :desde - 28 AND dia < :hasta
                     GROUP BY dia)
             ORDER BY dia""", {"id": objetivo, **_p(p, "desde", "hasta")})
        serie = [f for f in serie if f["dia"] >= p["desde"]]
        estacion = consultar_uno(cx, f"""SELECT id_sucursal, codigo_anh, nombre FROM {V}sucursal
                                          WHERE id_sucursal = :id""", {"id": objetivo})
    return {"alertas": alertas, "estacion": estacion, "serie": serie}


# =====================================================================
# Integrante 4 - Rendimiento operativo
# =====================================================================
def kpis_operativos(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I4.1 KPIs del periodo y comparación con el periodo anterior de igual duración."""
    aprobada = "CASE WHEN estado = 'APROBADA' THEN"
    sql = f"""SELECT COUNT({aprobada} 1 END)                              AS operaciones,
                     ROUND(NVL(SUM({aprobada} litros_total END), 0))      AS litros,
                     ROUND(NVL(SUM({aprobada} monto_total END), 0))       AS monto,
                     COUNT(DISTINCT {aprobada} id_vehiculo END)           AS vehiculos,
                     ROUND(AVG({aprobada} litros_total END), 1)           AS litros_por_carga,
                     ROUND(SUM({aprobada} litros_internacionales END) * 100
                           / NULLIF(SUM({aprobada} litros_total END), 0), 1) AS pct_internacional,
                     COUNT(CASE WHEN estado <> 'APROBADA' THEN 1 END)     AS rechazadas_anuladas
                FROM {V}v_transaccion_detalle
               WHERE fecha_hora >= :ini AND fecha_hora < :fin
                 AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
                 AND (:id_categoria IS NULL OR id_categoria = :id_categoria)
                 AND (:placa IS NULL OR placa = :placa)"""
    filtros = _p(p, "id_sucursal", "id_categoria", "placa")
    actual = consultar_uno(cx, sql, {"ini": p["desde"], "fin": p["hasta"], **filtros})
    anterior = consultar_uno(cx, sql, {"ini": p["p_desde"], "fin": p["desde"], **filtros})
    return {"actual": actual, "anterior": anterior}


def tendencia_volumen(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I4.2 Volumen despachado por tipo de combustible a lo largo del periodo."""
    unidad = "IW" if p["dias"] > 62 else "DD"
    if p.get("id_categoria") or p.get("placa"):
        return consultar(cx, f"""
            SELECT TRUNC(CAST(fecha_hora AS DATE), '{unidad}') AS periodo, tipo_combustible,
                   ROUND(SUM(litros_total)) AS litros, COUNT(*) AS operaciones
              FROM {V}v_transaccion_detalle
             WHERE estado = 'APROBADA' AND fecha_hora >= :desde AND fecha_hora < :hasta
               AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
               AND (:id_categoria IS NULL OR id_categoria = :id_categoria)
               AND (:placa IS NULL OR placa = :placa)
             GROUP BY TRUNC(CAST(fecha_hora AS DATE), '{unidad}'), tipo_combustible
             ORDER BY 1, 2""", _p(p, "desde", "hasta", "id_sucursal", "id_categoria", "placa"))
    return consultar(cx, f"""
        SELECT TRUNC(dia, '{unidad}') AS periodo, tipo_combustible,
               ROUND(SUM(litros)) AS litros, SUM(operaciones) AS operaciones
          FROM {V}mv_ventas_diarias
         WHERE dia >= :desde AND dia < :hasta
           AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
         GROUP BY TRUNC(dia, '{unidad}'), tipo_combustible
         ORDER BY 1, 2""", _p(p, "desde", "hasta", "id_sucursal"))


def ranking_estaciones(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I4.3 Ranking de estaciones por volumen y variación frente al periodo anterior."""
    return consultar(cx, f"""
        WITH act AS (SELECT id_sucursal, SUM(litros) AS litros, SUM(monto) AS monto, SUM(operaciones) AS operaciones
                       FROM {V}mv_ventas_diarias WHERE dia >= :desde AND dia < :hasta GROUP BY id_sucursal),
             ant AS (SELECT id_sucursal, SUM(litros) AS litros
                       FROM {V}mv_ventas_diarias WHERE dia >= :p_desde AND dia < :desde GROUP BY id_sucursal),
             orden AS (
                SELECT RANK() OVER (ORDER BY a.litros DESC) AS puesto, s.id_sucursal, s.codigo_anh,
                       s.nombre AS estacion, ROUND(a.litros) AS litros, ROUND(a.monto) AS monto,
                       a.operaciones, ROUND(b.litros) AS litros_anterior,
                       ROUND((a.litros - b.litros) * 100 / NULLIF(b.litros, 0), 1) AS variacion_pct,
                       ROUND(RATIO_TO_REPORT(a.litros) OVER () * 100, 2) AS participacion_pct
                  FROM act a
                  JOIN {V}sucursal s ON s.id_sucursal = a.id_sucursal
                  LEFT JOIN ant b ON b.id_sucursal = a.id_sucursal)
        SELECT * FROM orden
         WHERE (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
         ORDER BY puesto""", _p(p, "desde", "hasta", "p_desde", "id_sucursal"))


# =====================================================================
# Integrante 5 - Detección y gestión de alertas
# =====================================================================
def alertas_por_tipo(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I5.1 Cantidad y severidad de las operaciones sospechosas por regla."""
    return consultar(cx, f"""
        SELECT tipo_alerta, severidad, COUNT(*) AS alertas
          FROM {V}v_alerta_detalle WHERE {_FILTRO_ALERTA}
         GROUP BY tipo_alerta, severidad
         ORDER BY tipo_alerta, severidad""", _p(p, *_ALERTA))


def gestion_alertas(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I5.2 Alertas abiertas, atendidas y descartadas, tiempo de gestión y reincidencia."""
    params = _p(p, *_ALERTA)
    por_estado = consultar(cx, f"""
        SELECT estado, COUNT(*) AS alertas, ROUND(AVG(dias_gestion), 1) AS dias_promedio
          FROM {V}v_alerta_detalle WHERE {_FILTRO_ALERTA}
         GROUP BY estado ORDER BY alertas DESC""", params)
    reincidentes = consultar(cx, f"""
        SELECT placa, COUNT(*) AS alertas, COUNT(DISTINCT tipo_alerta) AS tipos,
               {_ABIERTAS} AS abiertas, MAX(fecha_alerta) AS ultima
          FROM {V}v_alerta_detalle
         WHERE {_FILTRO_ALERTA} AND id_vehiculo IS NOT NULL
         GROUP BY placa HAVING COUNT(*) >= 2
         ORDER BY alertas DESC, tipos DESC, ultima DESC FETCH FIRST 10 ROWS ONLY""", params)
    total = consultar_uno(cx, f"""
        SELECT COUNT(*) AS vehiculos FROM (SELECT id_vehiculo FROM {V}v_alerta_detalle
                                            WHERE {_FILTRO_ALERTA} AND id_vehiculo IS NOT NULL
                                            GROUP BY id_vehiculo HAVING COUNT(*) >= 2)""", params)
    criticas = consultar(cx, f"""
        SELECT id_alerta, fecha_alerta, tipo_alerta, severidad, estado, placa, sucursal, dias_gestion
          FROM {V}v_alerta_detalle
         WHERE {_FILTRO_ALERTA} AND estado IN ('ABIERTA', 'EN_REVISION') AND severidad IN ('ALTA', 'CRITICA')
         ORDER BY CASE severidad WHEN 'CRITICA' THEN 1 ELSE 2 END, fecha_alerta
         FETCH FIRST 10 ROWS ONLY""", params)
    return {"por_estado": por_estado, "reincidentes": reincidentes,
            "vehiculos_reincidentes": total["vehiculos"], "criticas_pendientes": criticas}


def patron_temporal(cx: oracledb.Connection, p: dict[str, Any]) -> list[dict[str, Any]]:
    """I5.3 Días y horarios con mayor concentración de operaciones sospechosas."""
    dia = "TRUNC(CAST(fecha_alerta AS DATE)) - TRUNC(CAST(fecha_alerta AS DATE), 'IW') + 1"
    hora = "TO_NUMBER(TO_CHAR(fecha_alerta, 'HH24'))"
    return consultar(cx, f"""
        SELECT {dia} AS dia_semana, {hora} AS hora, COUNT(*) AS alertas
          FROM {V}v_alerta_detalle
         WHERE {_FILTRO_ALERTA} AND id_transaccion IS NOT NULL
         GROUP BY {dia}, {hora}
         ORDER BY 1, 2""", _p(p, *_ALERTA))


# =====================================================================
# Integrante 6 - Calidad del combustible y seguridad de acceso
# =====================================================================
_FILTRO_RECLAMO = """fecha_reclamo >= :desde AND fecha_reclamo < :hasta
               AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)"""
_PENDIENTES = "SUM(CASE WHEN estado IN ('ABIERTO', 'EN_ANALISIS') THEN 1 ELSE 0 END)"


def reclamos_calidad(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I6.1 Estaciones, estados y meses con mayor cantidad de reclamos."""
    params = _p(p, "desde", "hasta", "id_sucursal")
    kpi = consultar_uno(cx, f"""
        SELECT COUNT(*) AS reclamos, NVL({_PENDIENTES}, 0) AS pendientes,
               ROUND(AVG(CAST(fecha_resolucion AS DATE) - CAST(fecha_reclamo AS DATE)), 1) AS dias_resolucion
          FROM {V}v_reclamo_detalle WHERE {_FILTRO_RECLAMO}""", params)
    por_estacion = consultar(cx, f"""
        SELECT sucursal, COUNT(*) AS reclamos, {_PENDIENTES} AS pendientes
          FROM {V}v_reclamo_detalle WHERE {_FILTRO_RECLAMO}
         GROUP BY sucursal ORDER BY reclamos DESC, sucursal FETCH FIRST 10 ROWS ONLY""", params)
    por_estado = consultar(cx, f"""
        SELECT estado, COUNT(*) AS reclamos FROM {V}v_reclamo_detalle WHERE {_FILTRO_RECLAMO}
         GROUP BY estado ORDER BY reclamos DESC""", params)
    por_mes = consultar(cx, f"""
        SELECT TRUNC(CAST(fecha_reclamo AS DATE), 'MM') AS mes, COUNT(*) AS reclamos
          FROM {V}v_reclamo_detalle WHERE {_FILTRO_RECLAMO}
         GROUP BY TRUNC(CAST(fecha_reclamo AS DATE), 'MM') ORDER BY 1""", params)
    return {"kpi": kpi, "por_estacion": por_estacion, "por_estado": por_estado, "por_mes": por_mes}


def trazabilidad_lotes(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I6.2 Lotes y plantas de origen asociados a reclamos, e inspecciones ANH."""
    params = _p(p, "desde", "hasta", "id_sucursal")
    lotes = consultar(cx, f"""
        SELECT nro_lote, planta, tipo_combustible, COUNT(*) AS reclamos, {_PENDIENTES} AS pendientes,
               COUNT(DISTINCT id_sucursal) AS estaciones, MAX(fecha_despacho) AS fecha_despacho
          FROM {V}v_reclamo_detalle
         WHERE id_despacho IS NOT NULL AND {_FILTRO_RECLAMO}
         GROUP BY nro_lote, planta, tipo_combustible
         ORDER BY reclamos DESC, fecha_despacho DESC FETCH FIRST 10 ROWS ONLY""", params)
    plantas = consultar(cx, f"""
        SELECT planta, COUNT(*) AS reclamos FROM {V}v_reclamo_detalle
         WHERE id_despacho IS NOT NULL AND {_FILTRO_RECLAMO}
         GROUP BY planta ORDER BY reclamos DESC""", params)
    inspecciones = consultar(cx, f"""
        SELECT resultado, COUNT(*) AS inspecciones FROM {V}v_inspeccion_detalle
         WHERE fecha_hora >= :desde AND fecha_hora < :hasta
           AND (:id_sucursal IS NULL OR id_sucursal = :id_sucursal)
         GROUP BY resultado ORDER BY inspecciones DESC""", params)
    return {"lotes": lotes, "plantas": plantas, "inspecciones": inspecciones}


def seguridad_accesos(cx: oracledb.Connection, p: dict[str, Any]) -> dict[str, Any]:
    """I6.3 Inicios de sesión: éxitos, fallos, bloqueos y usuarios inexistentes."""
    params = _p(p, "desde", "hasta")
    serie = consultar(cx, f"""
        SELECT dia, resultado, intentos FROM {V}v_resumen_accesos
         WHERE dia >= :desde AND dia < :hasta ORDER BY dia, resultado""", params)
    totales = consultar(cx, f"""
        SELECT resultado, SUM(intentos) AS intentos, MAX(ips_distintas) AS max_ips_dia
          FROM {V}v_resumen_accesos WHERE dia >= :desde AND dia < :hasta
         GROUP BY resultado ORDER BY intentos DESC""", params)
    return {"serie": serie, "totales": totales}


INDICADORES = {
    "consumo_excesivo": consumo_excesivo,
    "consumo_por_cilindrada": consumo_por_cilindrada,
    "consumo_por_categoria": consumo_por_categoria,
    "exceso_capacidad": exceso_capacidad,
    "abastecimiento_cruzado": abastecimiento_cruzado,
    "concentracion_personas": concentracion_personas,
    "control_volumetrico": control_volumetrico,
    "autonomia": autonomia,
    "incremento_ventas": incremento_ventas,
    "kpis_operativos": kpis_operativos,
    "tendencia_volumen": tendencia_volumen,
    "ranking_estaciones": ranking_estaciones,
    "alertas_por_tipo": alertas_por_tipo,
    "gestion_alertas": gestion_alertas,
    "patron_temporal": patron_temporal,
    "reclamos_calidad": reclamos_calidad,
    "trazabilidad_lotes": trazabilidad_lotes,
    "seguridad_accesos": seguridad_accesos,
}
