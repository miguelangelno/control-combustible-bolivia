-- =====================================================================
--  03_datos/04_verificacion.sql
--  Ejecutar como: COMBUSTIBLE (o DBA_ADMIN con ALTER SESSION SET
--  CURRENT_SCHEMA = COMBUSTIBLE)
--  Verifica: (1) volumen mínimo exigido por el enunciado, (2) integridad
--  de cargas, cupos y control volumétrico y (3) distribución de alertas.
--  Termina con error si algún requisito o control no se cumple.
--  (La efectividad de las reglas sobre las anomalías sembradas la informa
--  el generador; la conformidad con el modelo, 05_verificacion_modelo.sql.)
-- =====================================================================
SET LINESIZE 200 PAGESIZE 200 FEEDBACK OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
COLUMN requisito   FORMAT A40
COLUMN estado      FORMAT A12
COLUMN tabla       FORMAT A28
COLUMN control     FORMAT A66
COLUMN tipo_alerta FORMAT A28

PROMPT
PROMPT === 1. Volumen de datos frente a los mínimos del enunciado
CREATE OR REPLACE VIEW v_tmp_requisitos AS
SELECT 'Usuarios del servicio (personas registradas)' AS requisito, 1000 AS minimo,
       (SELECT COUNT(*) FROM persona) AS obtenido FROM dual
UNION ALL
SELECT 'Vehículos registrados', 1500, (SELECT COUNT(*) FROM vehiculo) FROM dual
UNION ALL
SELECT 'Estaciones de servicio', 20, (SELECT COUNT(*) FROM sucursal) FROM dual
UNION ALL
SELECT 'Operaciones de abastecimiento', 50000, (SELECT COUNT(*) FROM transaccion_carga) FROM dual
UNION ALL
SELECT 'Meses de historia', 6,
       (SELECT ROUND(MONTHS_BETWEEN(CAST(MAX(fecha_hora) AS DATE), CAST(MIN(fecha_hora) AS DATE)), 1)
          FROM transaccion_carga) FROM dual;

SELECT requisito, minimo, obtenido,
       CASE WHEN obtenido >= minimo THEN 'CUMPLE' ELSE 'NO CUMPLE' END AS estado
  FROM v_tmp_requisitos;

PROMPT
PROMPT === Filas por tabla (las 23 del modelo)
SELECT 'persona' AS tabla, COUNT(*) AS filas FROM persona UNION ALL
SELECT 'huella_digital', COUNT(*) FROM huella_digital UNION ALL
SELECT 'rol', COUNT(*) FROM rol UNION ALL
SELECT 'usuario_sistema', COUNT(*) FROM usuario_sistema UNION ALL
SELECT 'categoria_vehiculo', COUNT(*) FROM categoria_vehiculo UNION ALL
SELECT 'modelo_vehiculo', COUNT(*) FROM modelo_vehiculo UNION ALL
SELECT 'vehiculo', COUNT(*) FROM vehiculo UNION ALL
SELECT 'regla_negocio', COUNT(*) FROM regla_negocio UNION ALL
SELECT 'precio_combustible', COUNT(*) FROM precio_combustible UNION ALL
SELECT 'subvencion_vehiculo', COUNT(*) FROM subvencion_vehiculo UNION ALL
SELECT 'localidad', COUNT(*) FROM localidad UNION ALL
SELECT 'sucursal', COUNT(*) FROM sucursal UNION ALL
SELECT 'surtidor', COUNT(*) FROM surtidor UNION ALL
SELECT 'tanque_estacion', COUNT(*) FROM tanque_estacion UNION ALL
SELECT 'medicion_tanque', COUNT(*) FROM medicion_tanque UNION ALL
SELECT 'planta_ypfb', COUNT(*) FROM planta_ypfb UNION ALL
SELECT 'despacho_ypfb', COUNT(*) FROM despacho_ypfb UNION ALL
SELECT 'inspeccion_anh', COUNT(*) FROM inspeccion_anh UNION ALL
SELECT 'reclamo_calidad', COUNT(*) FROM reclamo_calidad UNION ALL
SELECT 'transaccion_carga', COUNT(*) FROM transaccion_carga UNION ALL
SELECT 'carga_bidon', COUNT(*) FROM carga_bidon UNION ALL
SELECT 'alerta_fraude', COUNT(*) FROM alerta_fraude UNION ALL
SELECT 'auditoria_operacion', COUNT(*) FROM auditoria_operacion;

PROMPT
PROMPT === 2. Controles de integridad (todos deben dar 0)
CREATE OR REPLACE VIEW v_tmp_controles AS
SELECT 'Subvenciones cuyo consumo no coincide con sus cargas aprobadas' AS control,
       (SELECT COUNT(*) FROM subvencion_vehiculo s
         WHERE ABS(s.litros_consumidos - NVL((SELECT SUM(t.litros_subvencionados) FROM transaccion_carga t
                                               WHERE t.id_subvencion = s.id_subvencion AND t.estado = 'APROBADA'), 0)) > 0.005) AS fallos
  FROM dual
UNION ALL
SELECT 'Cargas cuyo combustible difiere del que usa el vehículo',
       (SELECT COUNT(*) FROM transaccion_carga t
          JOIN surtidor s        ON s.id_surtidor = t.id_surtidor
          JOIN vehiculo v        ON v.id_vehiculo = t.id_vehiculo
          JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
         WHERE m.tipo_combustible <> s.tipo_combustible) FROM dual
UNION ALL
SELECT 'Cargas aprobadas con monto distinto de litros x precio',
       (SELECT COUNT(*) FROM transaccion_carga
         WHERE estado = 'APROBADA'
           AND ABS(monto_total - (litros_subvencionados * NVL(precio_subvencionado, 0)
                                + litros_internacionales * NVL(precio_internacional, 0))) > 0.01) FROM dual
UNION ALL
SELECT 'Cargas subvencionadas a quien no es titular del cupo',
       (SELECT COUNT(*) FROM transaccion_carga t
          JOIN huella_digital h      ON h.id_huella = t.id_huella
          JOIN subvencion_vehiculo s ON s.id_subvencion = t.id_subvencion
         WHERE s.id_persona <> h.id_persona OR s.id_vehiculo <> t.id_vehiculo) FROM dual
UNION ALL
SELECT 'Cargas en bidón sin detalle, o detalle con litros distintos',
       (SELECT COUNT(*) FROM transaccion_carga t
          LEFT JOIN carga_bidon b ON b.id_transaccion = t.id_transaccion
         WHERE t.tipo_carga = 'BIDON' AND (b.id_carga_bidon IS NULL OR b.litros_cargados <> t.litros_total)) FROM dual
UNION ALL
SELECT 'Tanques con saldo estimado negativo o mayor que su capacidad',
       (SELECT COUNT(*) FROM v_balance_tanque
         WHERE saldo_estimado < 0 OR saldo_estimado > capacidad_litros) FROM dual
UNION ALL
SELECT 'Vistas materializadas que no cuadran con las cargas aprobadas',
       (SELECT CASE WHEN ABS((SELECT SUM(litros) FROM mv_ventas_diarias)
                           - (SELECT SUM(litros_total) FROM transaccion_carga WHERE estado = 'APROBADA')) > 0.01
                    THEN 1 ELSE 0 END FROM dual) FROM dual
UNION ALL
SELECT 'Cargas con fecha futura',
       (SELECT COUNT(*) FROM transaccion_carga WHERE fecha_hora > CAST(SYSDATE AS TIMESTAMP)) FROM dual;

SELECT control, fallos, CASE WHEN fallos = 0 THEN 'CONFORME' ELSE 'REVISAR' END AS estado FROM v_tmp_controles;

PROMPT
PROMPT === 3. Alertas por tipo y estado de gestión
SELECT tipo_alerta,
       COUNT(*)                                          AS total,
       COUNT(CASE WHEN estado = 'ABIERTA' THEN 1 END)     AS abiertas,
       COUNT(CASE WHEN estado = 'EN_REVISION' THEN 1 END) AS en_revision,
       COUNT(CASE WHEN estado = 'ATENDIDA' THEN 1 END)    AS atendidas,
       COUNT(CASE WHEN estado = 'DESCARTADA' THEN 1 END)  AS descartadas
  FROM alerta_fraude
 GROUP BY tipo_alerta
 ORDER BY tipo_alerta;

PROMPT
PROMPT === Motivos de venta a precio internacional
SELECT NVL(motivo_precio_internacional, '(totalmente subvencionada)') AS motivo, COUNT(*) AS cargas,
       ROUND(SUM(litros_total)) AS litros
  FROM transaccion_carga WHERE estado = 'APROBADA'
 GROUP BY motivo_precio_internacional ORDER BY cargas DESC;

DECLARE
    v_req  NUMBER;
    v_ctl  NUMBER;
    v_tipo NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_req FROM v_tmp_requisitos WHERE obtenido < minimo;
    SELECT COUNT(*) INTO v_ctl FROM v_tmp_controles WHERE fallos <> 0;
    SELECT COUNT(DISTINCT tipo_alerta) INTO v_tipo FROM alerta_fraude;
    IF v_req + v_ctl > 0 OR v_tipo < 8 THEN
        RAISE_APPLICATION_ERROR(-20000, 'Verificación fallida: ' || v_req || ' requisito(s), ' || v_ctl ||
                                        ' control(es) y ' || (8 - v_tipo) || ' tipo(s) de alerta sin casos.');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Verificación de datos CONFORME.');
END;
/
DROP VIEW v_tmp_requisitos;
DROP VIEW v_tmp_controles;
SET FEEDBACK ON
