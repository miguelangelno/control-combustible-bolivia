-- =====================================================================
--  db/consultas/01_ejemplos_plsql.sql
--  Demostración ejecutable de los diez objetos PL/SQL / SQL del enunciado
--  (sección 3.9) sobre los datos reales de la base. No deja cambios: las
--  escrituras de demostración se revierten con ROLLBACK.
--
--  Ejecutar (desde el host):
--     docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh 01_ejemplos_plsql.sql
-- =====================================================================
SET ECHO OFF VERIFY OFF FEEDBACK ON TAB OFF LINESIZE 160 PAGESIZE 60 TRIMSPOOL ON
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET SQLBLANKLINES ON DEFINE ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

COLUMN placa            FORMAT A10
COLUMN categoria        FORMAT A16
COLUMN sucursal         FORMAT A30
COLUMN descripcion      FORMAT A70
COLUMN valores_anteriores FORMAT A60
COLUMN valores_nuevos     FORMAT A60
COLUMN usuario_bd       FORMAT A26
COLUMN tabla_afectada   FORMAT A16
COLUMN color_antes      FORMAT A14
COLUMN color_despues    FORMAT A14
COLUMN propietario      FORMAT A32
COLUMN severidad        FORMAT A10
COLUMN riesgo           FORMAT A12
COLUMN tipo_combustible FORMAT A12
COLUMN placa NEW_VALUE v_placa
COLUMN id_vehiculo NEW_VALUE v_id

PROMPT
PROMPT ============ 1. Función: consumo acumulado de un vehículo ============
-- Se elige el vehículo con más litros de los últimos 30 días
SELECT v.id_vehiculo, v.placa,
       fn_consumo_acumulado(v.id_vehiculo, SYSDATE - 30, SYSDATE) AS litros_30d
  FROM vehiculo v
 WHERE v.id_vehiculo = (SELECT id_vehiculo FROM transaccion_carga
                         WHERE estado = 'APROBADA' AND id_vehiculo IS NOT NULL
                           AND fecha_hora >= CAST(SYSDATE - 30 AS TIMESTAMP)
                         GROUP BY id_vehiculo ORDER BY SUM(litros_total) DESC
                         FETCH FIRST 1 ROW ONLY);

PROMPT
PROMPT ============ 2. Procedimiento: análisis del historial ============
EXEC pkg_reportes.pr_imprimir_historial('&v_placa', SYSDATE - 30, SYSDATE)

PROMPT
PROMPT ============ 3. Procedimiento: alertas por exceso de consumo ============
-- PKG_ALERTAS evalúa todas las reglas, entre ellas CONSUMO_EXCESIVO, con el
-- umbral vigente en REGLA_NEGOCIO. Es idempotente: no duplica alertas.
DECLARE
    v_total NUMBER;
BEGIN
    pkg_alertas.pr_ejecutar_analisis(TRUNC(ADD_MONTHS(SYSDATE, -1), 'MM'), TRUNC(SYSDATE, 'MM'), v_total);
    DBMS_OUTPUT.PUT_LINE('Alertas nuevas generadas en el mes anterior: ' || v_total);
END;
/
SELECT severidad, COUNT(*) AS alertas FROM alerta_fraude
 WHERE tipo_alerta = 'CONSUMO_EXCESIVO' GROUP BY severidad ORDER BY alertas DESC;
SELECT descripcion FROM alerta_fraude WHERE tipo_alerta = 'CONSUMO_EXCESIVO'
 ORDER BY fecha_alerta DESC FETCH FIRST 3 ROWS ONLY;

PROMPT
PROMPT ============ 4. Trigger: registro automático de modificaciones ============
UPDATE vehiculo SET color = 'Demostración' WHERE id_vehiculo = &v_id;
SELECT tabla_afectada, operacion, usuario_bd,
       JSON_VALUE(valores_anteriores, '$.color') AS color_antes,
       JSON_VALUE(valores_nuevos, '$.color')     AS color_despues
  FROM auditoria_operacion
 WHERE tabla_afectada = 'vehiculo' AND id_registro = TO_CHAR(&v_id)
 ORDER BY id_auditoria DESC FETCH FIRST 1 ROW ONLY;
ROLLBACK;

PROMPT
PROMPT ============ 5. Función: diferencia entre consumo esperado y real ============
SELECT fn_consumo_esperado(&v_id, 30)                           AS esperado_30d,
       fn_consumo_acumulado(&v_id, SYSDATE - 30, SYSDATE)       AS real_30d,
       fn_diferencia_consumo(&v_id, SYSDATE - 30, SYSDATE)      AS diferencia_litros,
       fn_indice_consumo(&v_id, SYSDATE - 30, SYSDATE)          AS indice_real_esperado
  FROM dual;

PROMPT
PROMPT ============ 6. Vista: consumo consolidado por propietario ============
SELECT p.nombres || ' ' || p.apellidos AS propietario, c.vehiculos, c.operaciones,
       c.litros_30d, c.monto_30d,
       RANK() OVER (ORDER BY c.litros_30d DESC) AS puesto
  FROM v_consumo_propietario c
  JOIN persona p ON p.id_persona = c.id_propietario
 ORDER BY c.litros_30d DESC FETCH FIRST 5 ROWS ONLY;

PROMPT
PROMPT ============ 7. Vista: estaciones con diferencias volumétricas ============
SELECT sucursal, tipo_combustible, saldo_estimado, ultimo_medido,
       diferencia_acumulada, diferencia_sobre_ventas_pct AS pct_sobre_ventas, mediciones_fuera_rango
  FROM v_balance_tanque
 WHERE mediciones_fuera_rango > 0
 ORDER BY ABS(diferencia_acumulada) DESC FETCH FIRST 8 ROWS ONLY;

PROMPT
PROMPT ============ 8. Procedimiento: reporte estadístico ============
EXEC pkg_reportes.pr_imprimir_estadistico(TRUNC(SYSDATE) - 30, TRUNC(SYSDATE))

PROMPT
PROMPT ============ 9. Mecanismos que impiden operaciones inconsistentes ============
DECLARE
    PROCEDURE debe_rechazar (p_caso IN VARCHAR2, p_sql IN VARCHAR2) IS
    BEGIN
        SAVEPOINT sp_caso;
        EXECUTE IMMEDIATE p_sql;
        ROLLBACK TO sp_caso;
        DBMS_OUTPUT.PUT_LINE('NO RECHAZADO (revisar): ' || p_caso);
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_caso;
            DBMS_OUTPUT.PUT_LINE(RPAD(p_caso, 48) || '-> ' || SUBSTR(REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+'), 1, 100));
    END;
BEGIN
    debe_rechazar('Alterar los litros de una carga (trigger)',
        'UPDATE transaccion_carga SET litros_total = litros_total + 10 WHERE ROWNUM = 1');
    debe_rechazar('Eliminar una carga (trigger)',
        'DELETE FROM transaccion_carga WHERE ROWNUM = 1');
    debe_rechazar('Litros que no cuadran (CHECK)',
        'INSERT INTO transaccion_carga (id_surtidor, id_huella, id_vehiculo, litros_total, ' ||
        'litros_subvencionados, litros_internacionales, monto_total, motivo_precio_internacional) ' ||
        'SELECT id_surtidor, id_huella, id_vehiculo, 20, 0, 5, 10, ''NO_ES_TITULAR'' FROM transaccion_carga ' ||
        'WHERE tipo_carga = ''VEHICULO'' AND ROWNUM = 1');
    debe_rechazar('Vehículo de un propietario inexistente (FK)',
        'UPDATE vehiculo SET id_persona = -1 WHERE ROWNUM = 1');
    debe_rechazar('Placa duplicada (UNIQUE)',
        'UPDATE vehiculo SET placa = (SELECT MIN(placa) FROM vehiculo) ' ||
        'WHERE placa = (SELECT MAX(placa) FROM vehiculo)');
    debe_rechazar('Reabrir una alerta cerrada (trigger de estados)',
        'UPDATE alerta_fraude SET estado = ''ABIERTA'' WHERE estado = ''ATENDIDA'' AND ROWNUM = 1');
END;
/
ROLLBACK;

PROMPT
PROMPT ============ 10. Funciones de clasificación de alertas ============
SELECT valor, 100 AS umbral, fn_clasificar_severidad(valor, 100) AS severidad
  FROM (SELECT 105 AS valor FROM dual UNION ALL SELECT 130 FROM dual UNION ALL
        SELECT 180 FROM dual UNION ALL SELECT 300 FROM dual)
 ORDER BY valor;
SELECT fn_nivel_riesgo_vehiculo(id_vehiculo) AS riesgo, COUNT(*) AS vehiculos
  FROM vehiculo GROUP BY fn_nivel_riesgo_vehiculo(id_vehiculo) ORDER BY vehiculos DESC;

PROMPT
PROMPT ============ Otras capacidades: HAVING, ventanas y vista materializada ============
-- Estaciones cuyo volumen de la última semana creció más del 5 % (LAG)
SELECT * FROM (
    SELECT id_sucursal, semana, litros,
           ROUND((litros / NULLIF(LAG(litros) OVER (PARTITION BY id_sucursal ORDER BY semana), 0) - 1) * 100, 1) AS variacion_pct
      FROM (SELECT id_sucursal, TRUNC(dia, 'IW') AS semana, SUM(litros) AS litros
              FROM mv_ventas_diarias
             WHERE dia >= TRUNC(SYSDATE, 'IW') - 14 AND dia < TRUNC(SYSDATE, 'IW')
             GROUP BY id_sucursal, TRUNC(dia, 'IW')
            HAVING SUM(litros) > 0))
 WHERE variacion_pct > 5
 ORDER BY variacion_pct DESC FETCH FIRST 5 ROWS ONLY;

PROMPT
PROMPT Fin de la demostración (sin cambios pendientes).
