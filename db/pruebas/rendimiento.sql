-- =====================================================================
--  db/pruebas/rendimiento.sql - Prueba obligatoria de rendimiento y
--  optimización (sección 3.11), reproducible.
--
--  Consulta elegida: resumen volumétrico de todas las estaciones (pantalla
--  "Estaciones" y tablero). El monitoreo la señaló como la sentencia de la
--  aplicación con más lecturas lógicas y más CPU.
--
--  Escenarios (sobre los mismos datos y devolviendo el mismo resultado):
--     1 ANTES        vista original: la regla de negocio se consulta con una
--                    función PL/SQL por cada medición; índice nuevo invisible
--     2 REESCRITURA  subconsulta escalar (la función se evalúa una vez)
--     3 + INDICE     además, índice cubriente IX_CARGA_BALANCE visible
--
--  Ejecutar (desde el host):
--     docker compose exec -T -e NLS_LANG=AMERICAN_AMERICA.AL32UTF8 oracle sqlplus -s -L / as sysdba @/opt/proyecto/db/pruebas/rendimiento.sql
--  Vacía la caché de buffers del PDB para medir la ejecución inicial.
--  Si se interrumpe: ALTER INDEX combustible.ix_carga_balance VISIBLE;
-- =====================================================================
SET ECHO OFF VERIFY OFF FEEDBACK OFF TAB OFF LINESIZE 180 PAGESIZE 1000 TRIMSPOOL ON
WHENEVER SQLERROR CONTINUE
ALTER SESSION SET CONTAINER = FREEPDB1;
SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET CURRENT_SCHEMA = combustible;

-- Definición ORIGINAL de la vista, creada temporalmente para comparar
CREATE OR REPLACE VIEW v_perf_balance_antes AS
WITH recibido AS (
    SELECT t.id_tanque, NVL(SUM(d.litros), 0) AS litros, MAX(d.fecha_hora) AS ultimo
      FROM tanque_estacion t
      LEFT JOIN despacho_ypfb d ON d.id_sucursal = t.id_sucursal AND d.tipo_combustible = t.tipo_combustible
                               AND d.fecha_hora >= t.fecha_stock_inicial
     GROUP BY t.id_tanque
), vendido AS (
    SELECT t.id_tanque,
           NVL(SUM(c.litros_total), 0) AS litros,
           NVL(SUM(CASE WHEN c.fecha_hora >= CAST(SYSDATE - 14 AS TIMESTAMP) THEN c.litros_total END), 0) AS litros_14d
      FROM tanque_estacion t
      LEFT JOIN surtidor s          ON s.id_sucursal = t.id_sucursal AND s.tipo_combustible = t.tipo_combustible
      LEFT JOIN transaccion_carga c ON c.id_surtidor = s.id_surtidor AND c.estado = 'APROBADA'
                                   AND c.fecha_hora >= t.fecha_stock_inicial
     GROUP BY t.id_tanque
), medicion AS (
    SELECT id_tanque,
           MAX(fecha_hora)     KEEP (DENSE_RANK LAST ORDER BY fecha_hora)        AS ultima_medicion,
           MAX(litros_medidos) KEEP (DENSE_RANK LAST ORDER BY fecha_hora)        AS ultimo_medido,
           MAX(diferencia_litros) KEEP (DENSE_RANK LAST ORDER BY fecha_hora)     AS diferencia_acumulada,
           SUM(CASE WHEN ABS(pct_capacidad) > fn_regla('UMBRAL_DIFERENCIA_VOLUMETRICA_PCT') THEN 1 ELSE 0 END) AS mediciones_fuera_rango
      FROM v_medicion_diferencia
     GROUP BY id_tanque
)
SELECT t.id_tanque, t.id_sucursal, e.codigo_anh, e.nombre AS sucursal, l.ciudad, l.departamento,
       t.tipo_combustible, t.capacidad_litros, t.stock_inicial_litros, t.activo,
       r.litros AS recibido_litros, r.ultimo AS ultimo_despacho,
       v.litros AS vendido_litros,
       ROUND(t.stock_inicial_litros + r.litros - v.litros, 2)                                  AS saldo_estimado,
       ROUND((t.stock_inicial_litros + r.litros - v.litros) * 100 / t.capacidad_litros, 1)     AS nivel_pct,
       ROUND(v.litros_14d / 14, 1)                                                             AS ritmo_diario,
       ROUND((t.stock_inicial_litros + r.litros - v.litros) / NULLIF(v.litros_14d / 14, 0), 1) AS autonomia_dias,
       m.ultima_medicion, m.ultimo_medido, m.diferencia_acumulada,
       ROUND(m.diferencia_acumulada * 100 / NULLIF(v.litros, 0), 3)                            AS diferencia_sobre_ventas_pct,
       NVL(m.mediciones_fuera_rango, 0)                                                        AS mediciones_fuera_rango
  FROM tanque_estacion t
  JOIN sucursal e  ON e.id_sucursal = t.id_sucursal
  JOIN localidad l ON l.id_localidad = e.id_localidad
  JOIN recibido r  ON r.id_tanque = t.id_tanque
  JOIN vendido v   ON v.id_tanque = t.id_tanque
  LEFT JOIN medicion m ON m.id_tanque = t.id_tanque;

ALTER SYSTEM FLUSH SHARED_POOL;

DECLARE
    TYPE t_medida IS RECORD (nombre VARCHAR2(20), ms_inicial NUMBER, fisicas NUMBER, ms NUMBER,
                             cpu_ms NUMBER, logicas NUMBER, recursivas NUMBER, resultado VARCHAR2(100));
    TYPE t_lista IS TABLE OF t_medida INDEX BY PLS_INTEGER;
    m t_lista;
    c_repeticiones CONSTANT PLS_INTEGER := 20;
    TYPE t_texto IS TABLE OF VARCHAR2(4000);
    plan_antes  t_texto;
    plan_despues t_texto;
    v_ejec_regla NUMBER;

    FUNCTION estadistica (p_nombre IN VARCHAR2) RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT s.value INTO v
          FROM v$mystat s JOIN v$statname n ON n.statistic# = s.statistic#
         WHERE n.name = p_nombre;
        RETURN v;
    END;

    FUNCTION medir (p_nombre IN VARCHAR2, p_sql IN VARCHAR2) RETURN t_medida IS
        r t_medida;
        t NUMBER; f NUMBER; l NUMBER; rc NUMBER; cpu NUMBER;
    BEGIN
        r.nombre := p_nombre;
        EXECUTE IMMEDIATE 'ALTER SYSTEM FLUSH BUFFER_CACHE';
        f := estadistica('physical reads');
        t := DBMS_UTILITY.GET_TIME;
        EXECUTE IMMEDIATE p_sql INTO r.resultado;                 -- ejecución inicial (caché fría)
        r.ms_inicial := (DBMS_UTILITY.GET_TIME - t) * 10;
        r.fisicas    := estadistica('physical reads') - f;

        t := DBMS_UTILITY.GET_TIME;  l := estadistica('session logical reads');
        rc := estadistica('recursive calls');  cpu := estadistica('CPU used by this session');
        FOR i IN 1 .. c_repeticiones LOOP
            EXECUTE IMMEDIATE p_sql INTO r.resultado;
        END LOOP;
        r.ms         := ROUND((DBMS_UTILITY.GET_TIME - t) * 10 / c_repeticiones);
        r.cpu_ms     := ROUND((estadistica('CPU used by this session') - cpu) * 10 / c_repeticiones);
        r.logicas    := ROUND((estadistica('session logical reads') - l) / c_repeticiones);
        r.recursivas := ROUND((estadistica('recursive calls') - rc) / c_repeticiones);
        RETURN r;
    END;

    -- El plan se captura enseguida: cambiar la visibilidad del índice
    -- invalida los cursores y se perdería
    FUNCTION plan_de (p_marca IN VARCHAR2) RETURN t_texto IS
        r t_texto;
    BEGIN
        SELECT t.plan_table_output BULK COLLECT INTO r
          FROM (SELECT sql_id, child_number FROM v$sql
                 WHERE sql_text LIKE 'SELECT /*+ gather_plan_statistics */ /* ' || p_marca || ' */%'
                   AND ROWNUM = 1) s,
               TABLE(DBMS_XPLAN.DISPLAY_CURSOR(s.sql_id, s.child_number, 'ALLSTATS LAST +PREDICATE')) t;
        RETURN r;
    END;
BEGIN
    EXECUTE IMMEDIATE 'ALTER INDEX combustible.ix_carga_balance INVISIBLE';
    m(1) := medir('1 ANTES', q'[SELECT /*+ gather_plan_statistics */ /* PERF_1 */
       COUNT(*) || ' estaciones | huella ' ||
       SUM(ORA_HASH(s.id_sucursal || '|' || b.tanques || '|' || b.saldo || '|' || b.autonomia || '|' || b.dif || '|' || b.fuera))
  FROM sucursal s
  LEFT JOIN (SELECT id_sucursal, COUNT(*) AS tanques, SUM(saldo_estimado) AS saldo,
                    MIN(autonomia_dias) AS autonomia, SUM(diferencia_acumulada) AS dif,
                    SUM(mediciones_fuera_rango) AS fuera
               FROM v_perf_balance_antes
              GROUP BY id_sucursal) b ON b.id_sucursal = s.id_sucursal]');
    plan_antes := plan_de('PERF_1');
    -- Sentencia interna de FN_REGLA: cuántas veces la ejecutó la versión original
    SELECT NVL(SUM(executions), 0) INTO v_ejec_regla FROM v$sql
     WHERE UPPER(sql_text) LIKE 'SELECT VALOR_NUMERICO FROM REGLA_NEGOCIO WHERE ID_REGLA%';
    m(2) := medir('2 REESCRITURA', q'[SELECT /*+ gather_plan_statistics */ /* PERF_2 */
       COUNT(*) || ' estaciones | huella ' ||
       SUM(ORA_HASH(s.id_sucursal || '|' || b.tanques || '|' || b.saldo || '|' || b.autonomia || '|' || b.dif || '|' || b.fuera))
  FROM sucursal s
  LEFT JOIN (SELECT id_sucursal, COUNT(*) AS tanques, SUM(saldo_estimado) AS saldo,
                    MIN(autonomia_dias) AS autonomia, SUM(diferencia_acumulada) AS dif,
                    SUM(mediciones_fuera_rango) AS fuera
               FROM v_balance_tanque
              GROUP BY id_sucursal) b ON b.id_sucursal = s.id_sucursal]');
    EXECUTE IMMEDIATE 'ALTER INDEX combustible.ix_carga_balance VISIBLE';
    m(3) := medir('3 + INDICE', q'[SELECT /*+ gather_plan_statistics */ /* PERF_3 */
       COUNT(*) || ' estaciones | huella ' ||
       SUM(ORA_HASH(s.id_sucursal || '|' || b.tanques || '|' || b.saldo || '|' || b.autonomia || '|' || b.dif || '|' || b.fuera))
  FROM sucursal s
  LEFT JOIN (SELECT id_sucursal, COUNT(*) AS tanques, SUM(saldo_estimado) AS saldo,
                    MIN(autonomia_dias) AS autonomia, SUM(diferencia_acumulada) AS dif,
                    SUM(mediciones_fuera_rango) AS fuera
               FROM v_balance_tanque
              GROUP BY id_sucursal) b ON b.id_sucursal = s.id_sucursal]');

    plan_despues := plan_de('PERF_3');

    DBMS_OUTPUT.PUT_LINE('PRUEBA DE RENDIMIENTO - ' || TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Tiempos en ms. Promedios de ' || c_repeticiones || ' ejecuciones con caché caliente.');
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE(RPAD('ESCENARIO', 16) || LPAD('INICIAL', 9) || LPAD('LECT.FIS', 10) || LPAD('PROMEDIO', 10) ||
                         LPAD('CPU', 7) || LPAD('LECT.LOG', 10) || LPAD('RECURSIVAS', 12) || '  RESULTADO');
    FOR i IN 1 .. 3 LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(m(i).nombre, 16) || LPAD(m(i).ms_inicial, 9) || LPAD(m(i).fisicas, 10) ||
                             LPAD(m(i).ms, 10) || LPAD(m(i).cpu_ms, 7) || LPAD(m(i).logicas, 10) ||
                             LPAD(m(i).recursivas, 12) || '  ' || m(i).resultado);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('Mejora total: tiempo ' || ROUND(m(1).ms / NULLIF(m(3).ms, 0), 1) || 'x, lecturas lógicas ' ||
                         ROUND(m(1).logicas / NULLIF(m(3).logicas, 0), 1) || 'x menos.');
    DBMS_OUTPUT.PUT_LINE('Resultado idéntico en los tres escenarios: ' ||
        CASE WHEN m(1).resultado = m(2).resultado AND m(2).resultado = m(3).resultado THEN 'SI (CONFORME)'
             ELSE 'NO (NO CONFORME)' END);
    DBMS_OUTPUT.PUT_LINE('Ejecuciones de la consulta interna de FN_REGLA tras ' || (c_repeticiones + 1) ||
                         ' ejecuciones de la versión original: ' || v_ejec_regla);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '================ PLAN DE EJECUCION REAL: 1 ANTES ================');
    FOR i IN 1 .. plan_antes.COUNT LOOP DBMS_OUTPUT.PUT_LINE(plan_antes(i)); END LOOP;
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '================ PLAN DE EJECUCION REAL: 3 OPTIMIZADA ================');
    FOR i IN 1 .. plan_despues.COUNT LOOP DBMS_OUTPUT.PUT_LINE(plan_despues(i)); END LOOP;
EXCEPTION
    WHEN OTHERS THEN
        EXECUTE IMMEDIATE 'ALTER INDEX combustible.ix_carga_balance VISIBLE';
        RAISE;
END;
/

PROMPT
PROMPT ================ COSTO DEL INDICE (almacenamiento) ================
COLUMN indice FORMAT A28
SELECT segment_name AS indice, ROUND(bytes / 1024 / 1024, 2) AS mb
  FROM dba_segments
 WHERE owner = 'COMBUSTIBLE' AND segment_name IN ('IX_CARGA_BALANCE', 'IX_CARGA_SURTIDOR_FECHA', 'TRANSACCION_CARGA')
 ORDER BY segment_name;

DROP VIEW combustible.v_perf_balance_antes;
ALTER INDEX combustible.ix_carga_balance VISIBLE;
EXIT
