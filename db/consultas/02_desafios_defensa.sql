-- =====================================================================
--  db/consultas/02_desafios_defensa.sql
--  Guía de estudio para la defensa (sección 7 del enunciado): los diez
--  desafíos resueltos sobre el modelo, con las variables que el docente
--  podría cambiar declaradas al principio.
--
--  No deja cambios: los objetos temporales (prefijo DEF_) se eliminan y
--  las modificaciones de datos se revierten.
--
--  Ejecutar (desde el host):
--     docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh 02_desafios_defensa.sql
-- =====================================================================
SET ECHO OFF VERIFY OFF FEEDBACK ON TAB OFF LINESIZE 160 PAGESIZE 60 TRIMSPOOL ON
SET SERVEROUTPUT ON SIZE UNLIMITED FORMAT WRAPPED
SET SQLBLANKLINES ON DEFINE ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

-- Limpieza de restos de una ejecución interrumpida
BEGIN
    FOR o IN (SELECT object_type, object_name FROM user_objects
               WHERE object_name LIKE 'DEF\_%' ESCAPE '\'
                 AND object_type IN ('TRIGGER', 'PROCEDURE', 'VIEW')) LOOP
        EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
    END LOOP;
END;
/

DEFINE dias          = 30
DEFINE max_vehiculos = 3
DEFINE veces_tanque  = 2
DEFINE horas         = 24
DEFINE umbral_pct    = 50

COLUMN placa            FORMAT A10
COLUMN categoria        FORMAT A16
COLUMN propietario      FORMAT A32
COLUMN sucursal         FORMAT A30
COLUMN tipo_combustible FORMAT A12
COLUMN usuario_bd       FORMAT A26
COLUMN usuario_app      FORMAT A16
COLUMN operacion        FORMAT A9
COLUMN antes            FORMAT A10
COLUMN despues          FORMAT A10
COLUMN codigo           FORMAT A26
COLUMN descripcion      FORMAT A60

PROMPT
PROMPT === D1. Diez vehículos con mayor consumo en los últimos &dias días
-- Claves: solo cargas APROBADAS; los bidones no tienen vehículo
SELECT v.placa, c.nombre AS categoria, COUNT(*) AS cargas, SUM(t.litros_total) AS litros
  FROM transaccion_carga t
  JOIN vehiculo v           ON v.id_vehiculo = t.id_vehiculo
  JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
  JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria
 WHERE t.estado = 'APROBADA'
   AND t.fecha_hora >= CAST(SYSDATE - &dias AS TIMESTAMP)
 GROUP BY v.placa, c.nombre
 ORDER BY litros DESC
 FETCH FIRST 10 ROWS ONLY;

PROMPT
PROMPT === D2. Propietarios que usaron más de &max_vehiculos vehículos en una misma semana
-- El propietario se obtiene del vehículo (vehiculo.id_persona). Quien pone la
-- huella puede ser otra persona (transaccion_carga.id_huella -> huella_digital).
SELECT p.ci, p.nombres || ' ' || p.apellidos AS propietario, TRUNC(t.fecha_hora, 'IW') AS semana,
       COUNT(DISTINCT t.id_vehiculo) AS vehiculos, SUM(t.litros_total) AS litros
  FROM transaccion_carga t
  JOIN vehiculo v ON v.id_vehiculo = t.id_vehiculo
  JOIN persona p  ON p.id_persona = v.id_persona
 WHERE t.estado = 'APROBADA'
   AND t.fecha_hora >= CAST(SYSDATE - &dias AS TIMESTAMP)
 GROUP BY p.ci, p.nombres, p.apellidos, TRUNC(t.fecha_hora, 'IW')
HAVING COUNT(DISTINCT t.id_vehiculo) > &max_vehiculos
 ORDER BY vehiculos DESC, litros DESC
 FETCH FIRST 10 ROWS ONLY;

PROMPT
PROMPT === D3. Operaciones cuyo acumulado en &horas h supera &veces_tanque veces el tanque
-- Función analítica con ventana de rango temporal sobre cada vehículo
SELECT * FROM (
    SELECT t.id_transaccion, v.placa, t.fecha_hora, t.litros_total, m.capacidad_tanque_litros AS capacidad,
           SUM(t.litros_total) OVER (PARTITION BY t.id_vehiculo ORDER BY t.fecha_hora
               RANGE BETWEEN NUMTODSINTERVAL(&horas, 'HOUR') PRECEDING AND CURRENT ROW) AS acumulado
      FROM transaccion_carga t
      JOIN vehiculo v        ON v.id_vehiculo = t.id_vehiculo
      JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
     WHERE t.estado = 'APROBADA')
 WHERE acumulado > &veces_tanque * capacidad
 ORDER BY acumulado / capacidad DESC
 FETCH FIRST 10 ROWS ONLY;

PROMPT
PROMPT === D4. Consumo diario esperado frente a real, por cilindrada (&dias días)
SELECT m.cilindrada_cc,
       COUNT(DISTINCT v.id_vehiculo) AS vehiculos,
       ROUND(AVG(c.consumo_esperado_litros_dia), 2) AS esperado_dia,
       ROUND(SUM(NVL(x.litros, 0)) / COUNT(*) / &dias, 2) AS real_dia,
       ROUND((SUM(NVL(x.litros, 0)) / NULLIF(SUM(c.consumo_esperado_litros_dia * &dias), 0) - 1) * 100, 1) AS diferencia_pct
  FROM vehiculo v
  JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
  JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria
  LEFT JOIN (SELECT id_vehiculo, SUM(litros_total) AS litros      -- agregar ANTES de unir
               FROM transaccion_carga
              WHERE estado = 'APROBADA' AND fecha_hora >= CAST(SYSDATE - &dias AS TIMESTAMP)
              GROUP BY id_vehiculo) x ON x.id_vehiculo = v.id_vehiculo
 WHERE v.activo = 1
 GROUP BY m.cilindrada_cc
 ORDER BY m.cilindrada_cc;

PROMPT
PROMPT === D5. Vista de balance de combustible por estación
-- Recibido y vendido se agregan por separado: unirlos directamente
-- multiplicaría filas (producto de despachos por cargas)
CREATE OR REPLACE VIEW def_balance_estacion AS
SELECT t.id_sucursal, s.nombre AS sucursal, t.tipo_combustible,
       t.stock_inicial_litros AS inicial,
       NVL(r.litros, 0) AS recibido,
       NVL(v.litros, 0) AS vendido,
       t.stock_inicial_litros + NVL(r.litros, 0) - NVL(v.litros, 0) AS saldo
  FROM tanque_estacion t
  JOIN sucursal s ON s.id_sucursal = t.id_sucursal
  LEFT JOIN (SELECT d.id_sucursal, d.tipo_combustible, SUM(d.litros) AS litros
               FROM despacho_ypfb d
               JOIN tanque_estacion k ON k.id_sucursal = d.id_sucursal AND k.tipo_combustible = d.tipo_combustible
                                     AND d.fecha_hora >= k.fecha_stock_inicial
              GROUP BY d.id_sucursal, d.tipo_combustible) r
         ON r.id_sucursal = t.id_sucursal AND r.tipo_combustible = t.tipo_combustible
  LEFT JOIN (SELECT u.id_sucursal, u.tipo_combustible, SUM(c.litros_total) AS litros
               FROM transaccion_carga c
               JOIN surtidor u        ON u.id_surtidor = c.id_surtidor
               JOIN tanque_estacion k ON k.id_sucursal = u.id_sucursal AND k.tipo_combustible = u.tipo_combustible
                                     AND c.fecha_hora >= k.fecha_stock_inicial
              WHERE c.estado = 'APROBADA'
              GROUP BY u.id_sucursal, u.tipo_combustible) v
         ON v.id_sucursal = t.id_sucursal AND v.tipo_combustible = t.tipo_combustible;

SELECT sucursal, tipo_combustible, inicial, recibido, vendido, saldo
  FROM def_balance_estacion ORDER BY saldo FETCH FIRST 6 ROWS ONLY;
-- Comprobación contra la vista del sistema: no debe haber diferencias
SELECT COUNT(*) AS tanques_con_saldo_distinto
  FROM def_balance_estacion a
  JOIN v_balance_tanque b ON b.id_sucursal = a.id_sucursal AND b.tipo_combustible = a.tipo_combustible
 WHERE ABS(a.saldo - b.saldo_estimado) > 0.01;
DROP VIEW def_balance_estacion;

PROMPT
PROMPT === D6. Procedimiento que genera alertas por exceso de consumo (umbral &umbral_pct %)
CREATE OR REPLACE PROCEDURE def_alertas_exceso (p_mes IN DATE, p_umbral_pct IN NUMBER, p_creadas OUT NUMBER)
IS
    v_ini DATE := TRUNC(p_mes, 'MM');
    v_fin DATE := ADD_MONTHS(TRUNC(p_mes, 'MM'), 1);
BEGIN
    INSERT INTO alerta_fraude (id_vehiculo, tipo_alerta, severidad, descripcion, fecha_alerta)
    SELECT x.id_vehiculo, 'CONSUMO_EXCESIVO',
           fn_clasificar_severidad((x.litros / x.esperado - 1) * 100, p_umbral_pct),
           'DEFENSA: ' || ROUND(x.litros) || ' L frente a ' || ROUND(x.esperado) || ' L esperados',
           SYSTIMESTAMP
      FROM (SELECT t.id_vehiculo, SUM(t.litros_total) AS litros,
                   MAX(c.consumo_esperado_litros_dia) * (v_fin - v_ini) AS esperado
              FROM transaccion_carga t
              JOIN vehiculo v           ON v.id_vehiculo = t.id_vehiculo
              JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
              JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria
             WHERE t.estado = 'APROBADA' AND t.fecha_hora >= v_ini AND t.fecha_hora < v_fin
             GROUP BY t.id_vehiculo) x
     WHERE x.litros > x.esperado * (1 + p_umbral_pct / 100)
       AND NOT EXISTS (SELECT 1 FROM alerta_fraude a          -- no duplicar
                        WHERE a.id_vehiculo = x.id_vehiculo AND a.tipo_alerta = 'CONSUMO_EXCESIVO'
                          AND a.descripcion LIKE 'DEFENSA:%');
    p_creadas := SQL%ROWCOUNT;             -- el COMMIT lo decide quien llama
EXCEPTION
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20999, 'No se generaron alertas: ' || SQLERRM);
END;
/
SHOW ERRORS
DECLARE
    v_n NUMBER;
BEGIN
    def_alertas_exceso(ADD_MONTHS(SYSDATE, -1), &umbral_pct, v_n);
    DBMS_OUTPUT.PUT_LINE('Alertas generadas: ' || v_n);
    def_alertas_exceso(ADD_MONTHS(SYSDATE, -1), &umbral_pct, v_n);
    DBMS_OUTPUT.PUT_LINE('Segunda ejecución (no duplica): ' || v_n);
END;
/
ROLLBACK;
DROP PROCEDURE def_alertas_exceso;

PROMPT
PROMPT === D7. Trigger que audita modificaciones (ejemplo sobre PLANTA_YPFB)
CREATE OR REPLACE TRIGGER def_trg_planta
AFTER UPDATE OR DELETE ON planta_ypfb
FOR EACH ROW
DECLARE
    -- UPDATING / DELETING son predicados PL/SQL: no se usan dentro de SQL
    v_op    VARCHAR2(6) := CASE WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
    v_nuevo VARCHAR2(400);
BEGIN
    IF UPDATING THEN
        SELECT JSON_OBJECT('nombre' VALUE :NEW.nombre, 'ubicacion' VALUE :NEW.ubicacion)
          INTO v_nuevo FROM dual;
    END IF;
    INSERT INTO auditoria_operacion (tabla_afectada, id_registro, operacion, usuario_bd,
                                     valores_anteriores, valores_nuevos)
    VALUES ('planta_ypfb', :OLD.id_planta, v_op, SYS_CONTEXT('USERENV', 'SESSION_USER'),
            JSON_OBJECT('nombre' VALUE :OLD.nombre, 'ubicacion' VALUE :OLD.ubicacion), v_nuevo);
END;
/
SHOW ERRORS
UPDATE planta_ypfb SET ubicacion = 'Defensa' WHERE id_planta = (SELECT MIN(id_planta) FROM planta_ypfb);
SELECT operacion, usuario_bd, JSON_VALUE(valores_anteriores, '$.ubicacion') AS antes,
       JSON_VALUE(valores_nuevos, '$.ubicacion') AS despues
  FROM auditoria_operacion
 WHERE tabla_afectada = 'planta_ypfb' AND JSON_VALUE(valores_nuevos, '$.ubicacion') = 'Defensa';
ROLLBACK;
DROP TRIGGER def_trg_planta;

PROMPT
PROMPT === D8. ¿Quién modificó una operación determinada?
-- Se anula (sin confirmar) una carga y se consulta la bitácora funcional
COLUMN carga NEW_VALUE v_carga
SELECT MAX(id_transaccion) AS carga FROM transaccion_carga WHERE estado = 'APROBADA';
UPDATE transaccion_carga SET estado = 'ANULADA' WHERE id_transaccion = &v_carga;
SELECT fecha_hora, operacion, usuario_bd, usuario_app,
       JSON_VALUE(valores_anteriores, '$.estado') AS antes,
       JSON_VALUE(valores_nuevos, '$.estado')     AS despues
  FROM auditoria_operacion
 WHERE tabla_afectada = 'transaccion_carga' AND id_registro = TO_CHAR(&v_carga)
 ORDER BY id_auditoria;
ROLLBACK;
-- A nivel de motor (conectado como AUD_LECTOR):
--   SELECT event_timestamp, dbusername, dbproxy_username, client_identifier, action_name, sql_text
--     FROM unified_audit_trail
--    WHERE object_schema = 'COMBUSTIBLE' AND object_name = 'TRANSACCION_CARGA'
--    ORDER BY event_timestamp DESC FETCH FIRST 10 ROWS ONLY;

PROMPT
PROMPT === D9. Consulta de alto costo y optimización
-- Como DBA, identificar las sentencias de mayor costo:
--   SELECT sql_id, executions, ROUND(elapsed_time/1e6,2) AS seg, buffer_gets, SUBSTR(sql_text,1,80)
--     FROM v$sqlstats ORDER BY elapsed_time DESC FETCH FIRST 10 ROWS ONLY;
-- Plan: EXPLAIN PLAN FOR <consulta>;  SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
-- Prueba completa antes/después: db/pruebas/rendimiento.sql
-- La columna FECHA_HORA es TIMESTAMP: se compara con un TIMESTAMP sin zona.
EXPLAIN PLAN FOR
SELECT id_vehiculo, SUM(litros_total) FROM transaccion_carga
 WHERE id_vehiculo = 1 AND fecha_hora >= CAST(SYSDATE - 30 AS TIMESTAMP)
 GROUP BY id_vehiculo;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(format => 'BASIC +PREDICATE +COST'));
PROMPT --- Error 1: comparar con SYSTIMESTAMP (con zona) convierte la columna;
PROMPT --- la fecha deja de usarse como acceso del índice y pasa a ser filtro
EXPLAIN PLAN FOR
SELECT id_vehiculo, SUM(litros_total) FROM transaccion_carga
 WHERE id_vehiculo = 1 AND fecha_hora >= SYSTIMESTAMP - INTERVAL '30' DAY
 GROUP BY id_vehiculo;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(format => 'BASIC +PREDICATE +COST'));
PROMPT --- Error 2: aplicar una función a la columna indexada anula el índice
EXPLAIN PLAN FOR
SELECT id_vehiculo, SUM(litros_total) FROM transaccion_carga
 WHERE TO_CHAR(id_vehiculo) = '1' AND fecha_hora >= CAST(SYSDATE - 30 AS TIMESTAMP)
 GROUP BY id_vehiculo;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(format => 'BASIC +PREDICATE +COST'));
ROLLBACK;

PROMPT
PROMPT === D10. Modificar una regla de negocio sin comprometer la integridad
-- No se sobrescribe el valor: se cierra la vigencia y se inserta una versión
-- nueva. Las alertas antiguas siguen apuntando (id_regla) a la regla con la
-- que se generaron. Desde la aplicación: PKG_GESTION.PR_NUEVA_REGLA.
SELECT fn_regla('MAX_CARGAS_PERIODO') AS valor_vigente_antes FROM dual;
SAVEPOINT antes_de_la_regla;
UPDATE regla_negocio SET vigente_hasta = SYSTIMESTAMP
 WHERE codigo = 'MAX_CARGAS_PERIODO' AND tipo_combustible IS NULL AND activa = 1
   AND (vigente_hasta IS NULL OR vigente_hasta > CAST(SYSTIMESTAMP AS TIMESTAMP));
INSERT INTO regla_negocio (codigo, descripcion, tipo_combustible, valor_numerico, vigente_desde)
SELECT codigo, descripcion, tipo_combustible, valor_numerico + 1, SYSTIMESTAMP
  FROM regla_negocio
 WHERE codigo = 'MAX_CARGAS_PERIODO' AND tipo_combustible IS NULL
 ORDER BY vigente_desde DESC FETCH FIRST 1 ROW ONLY;
SELECT codigo, valor_numerico, vigente_desde, vigente_hasta
  FROM regla_negocio WHERE codigo = 'MAX_CARGAS_PERIODO' ORDER BY vigente_desde;
SELECT fn_regla('MAX_CARGAS_PERIODO') AS valor_vigente_despues FROM dual;
PROMPT --- El trigger impide dos versiones activas solapadas:
DECLARE
BEGIN
    INSERT INTO regla_negocio (codigo, descripcion, tipo_combustible, valor_numerico, vigente_desde)
    VALUES ('MAX_CARGAS_PERIODO', 'solapada', NULL, 9, SYSTIMESTAMP - INTERVAL '1' DAY);
    DBMS_OUTPUT.PUT_LINE('NO RECHAZADO (revisar)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(REGEXP_SUBSTR(SQLERRM, '[^' || CHR(10) || ']+'));
END;
/
ROLLBACK TO antes_de_la_regla;

PROMPT
PROMPT === Comprobación final: no quedan objetos ni datos de la práctica
SELECT (SELECT COUNT(*) FROM user_objects WHERE object_name LIKE 'DEF\_%' ESCAPE '\') AS objetos_temporales,
       (SELECT COUNT(*) FROM alerta_fraude WHERE descripcion LIKE 'DEFENSA:%') AS alertas_de_practica,
       fn_regla('MAX_CARGAS_PERIODO') AS regla_restaurada
  FROM dual;
