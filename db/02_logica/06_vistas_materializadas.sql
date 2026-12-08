-- =====================================================================
--  02_logica/06_vistas_materializadas.sql
--  Ejecutar como: COMBUSTIBLE
--  Agregados diarios precalculados para el dashboard: evitan recorrer la
--  tabla de operaciones en cada carga de gráfico de tendencias.
--  Refresco COMPLETE ON DEMAND, programado cada 15 min (JOB_REFRESCO_MV) y
--  disponible a demanda con PKG_REPORTES.PR_REFRESCAR_MV.
-- =====================================================================
SET DEFINE OFF
PROMPT >> Vistas materializadas

CREATE MATERIALIZED VIEW mv_ventas_diarias
    TABLESPACE ts_comb_datos
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
AS
SELECT TRUNC(CAST(c.fecha_hora AS DATE))  AS dia,
       s.id_sucursal,
       s.tipo_combustible,
       COUNT(*)                           AS operaciones,
       SUM(c.litros_total)                AS litros,
       SUM(c.litros_subvencionados)       AS litros_subvencionados,
       SUM(c.litros_internacionales)      AS litros_internacionales,
       SUM(c.monto_total)                 AS monto,
       COUNT(DISTINCT c.id_vehiculo)      AS vehiculos
  FROM transaccion_carga c
  JOIN surtidor s ON s.id_surtidor = c.id_surtidor
 WHERE c.estado = 'APROBADA'
 GROUP BY TRUNC(CAST(c.fecha_hora AS DATE)), s.id_sucursal, s.tipo_combustible;

CREATE INDEX ix_mv_ventas_dia ON mv_ventas_diarias (dia, id_sucursal) TABLESPACE ts_comb_idx;

CREATE MATERIALIZED VIEW mv_consumo_diario_vehiculo
    TABLESPACE ts_comb_datos
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
AS
SELECT TRUNC(CAST(fecha_hora AS DATE)) AS dia,
       id_vehiculo,
       COUNT(*)                        AS operaciones,
       SUM(litros_total)               AS litros
  FROM transaccion_carga
 WHERE estado = 'APROBADA' AND id_vehiculo IS NOT NULL
 GROUP BY TRUNC(CAST(fecha_hora AS DATE)), id_vehiculo;

CREATE INDEX ix_mv_consumo_veh ON mv_consumo_diario_vehiculo (id_vehiculo, dia) TABLESPACE ts_comb_idx;
CREATE INDEX ix_mv_consumo_dia ON mv_consumo_diario_vehiculo (dia) TABLESPACE ts_comb_idx;

COMMENT ON MATERIALIZED VIEW mv_ventas_diarias IS 'Ventas diarias por estación y combustible (dashboard: tendencias y rendimiento).';
COMMENT ON MATERIALIZED VIEW mv_consumo_diario_vehiculo IS 'Consumo diario por vehículo (dashboard: consumo real vs esperado).';
