-- =====================================================================
--  db/pruebas/monitoreo.sql - Fotografía del estado de Oracle con las
--  vistas dinámicas de rendimiento (sección 3.11, literal B).
--
--  Ejecutar (desde el host):
--     docker compose exec -T -e NLS_LANG=AMERICAN_AMERICA.AL32UTF8 oracle sqlplus -s -L / as sysdba @/opt/proyecto/db/pruebas/monitoreo.sql
--  Solo consulta; no modifica nada. Usa vistas V$ y DBA_ (no requiere los
--  paquetes de diagnóstico: AWR y ASH no están disponibles en Free).
-- =====================================================================
SET ECHO OFF VERIFY OFF FEEDBACK OFF TAB OFF LINESIZE 150 PAGESIZE 200 TRIMSPOOL ON
WHENEVER SQLERROR CONTINUE
ALTER SESSION SET CONTAINER = FREEPDB1;

COLUMN dato        FORMAT A34
COLUMN valor       FORMAT A60
COLUMN usuario     FORMAT A22
COLUMN estado      FORMAT A10
COLUMN tipo        FORMAT A12
COLUMN tablespace  FORMAT A18
COLUMN recurso     FORMAT A12
COLUMN clase       FORMAT A16
COLUMN evento      FORMAT A48
COLUMN metrica     FORMAT A44
COLUMN contador    FORMAT A38
COLUMN sql_id      FORMAT A14
COLUMN texto       FORMAT A62 TRUNCATED

PROMPT
PROMPT ===== 1. Estado de la instancia =====
SELECT 'Instancia' AS dato, instance_name || ' - ' || status || ' - ' || database_status AS valor FROM v$instance
UNION ALL SELECT 'Versión', banner_full FROM v$version WHERE ROWNUM = 1
UNION ALL SELECT 'Arranque', TO_CHAR(startup_time, 'DD/MM/YYYY HH24:MI') FROM v$instance
UNION ALL SELECT 'PDB y modo de apertura', name || ' - ' || open_mode FROM v$pdbs
UNION ALL SELECT 'Modo de registro', log_mode FROM v$database;

PROMPT
PROMPT ===== 2. Sesiones por estado y tipo =====
SELECT status AS estado, type AS tipo, COUNT(*) AS sesiones FROM v$session GROUP BY status, type ORDER BY 1, 2;

PROMPT
PROMPT ===== 3. Conexiones concurrentes por cuenta =====
SELECT username AS usuario, COUNT(*) AS conexiones,
       SUM(CASE status WHEN 'ACTIVE' THEN 1 ELSE 0 END) AS activas
  FROM v$session WHERE type = 'USER' AND username IS NOT NULL
 GROUP BY username ORDER BY conexiones DESC;

PROMPT
PROMPT ===== 4. Utilización de tablespaces =====
SELECT m.tablespace_name AS tablespace,
       ROUND(m.used_space * t.block_size / 1048576, 1)      AS usado_mb,
       ROUND(m.tablespace_size * t.block_size / 1048576, 1) AS maximo_mb,
       ROUND(m.used_percent, 2)                             AS usado_pct
  FROM dba_tablespace_usage_metrics m
  JOIN dba_tablespaces t ON t.tablespace_name = m.tablespace_name
 ORDER BY usado_pct DESC;

PROMPT
PROMPT ===== 5. Consumo de recursos =====
SELECT 'sessions' AS recurso, (SELECT COUNT(*) FROM v$session) AS uso,
       (SELECT TO_NUMBER(value) FROM v$parameter WHERE name = 'sessions') AS limite FROM dual
UNION ALL
SELECT 'processes', (SELECT COUNT(*) FROM v$process),
       (SELECT TO_NUMBER(value) FROM v$parameter WHERE name = 'processes') FROM dual;

SELECT 'SGA' AS dato, TO_CHAR(ROUND(SUM(value) / 1048576)) || ' MB' AS valor FROM v$sga
UNION ALL SELECT 'PGA asignada', TO_CHAR(ROUND(value / 1048576)) || ' MB' FROM v$pgastat WHERE name = 'total PGA allocated';

SELECT metric_name AS metrica, ROUND(MAX(value), 3) AS valor_actual, MAX(metric_unit) AS unidad
  FROM v$con_sysmetric
 WHERE metric_name IN ('CPU Usage Per Sec', 'Database CPU Time Ratio', 'Average Active Sessions',
                       'Buffer Cache Hit Ratio', 'SQL Service Response Time', 'User Transaction Per Sec')
 GROUP BY metric_name ORDER BY 1;

PROMPT
PROMPT ===== 6. Eventos de espera (sin los de inactividad) =====
SELECT wait_class AS clase, total_waits AS esperas, ROUND(time_waited / 100, 1) AS segundos
  FROM v$system_wait_class WHERE wait_class <> 'Idle' ORDER BY time_waited DESC;

SELECT event AS evento, wait_class AS clase, total_waits AS esperas, ROUND(time_waited_micro / 1e6, 1) AS segundos
  FROM v$system_event WHERE wait_class <> 'Idle' ORDER BY time_waited_micro DESC FETCH FIRST 10 ROWS ONLY;

PROMPT
PROMPT ===== 7. Operaciones de lectura y escritura (acumulado desde el arranque) =====
SELECT name AS contador, value AS total FROM v$sysstat
 WHERE name IN ('session logical reads', 'physical reads', 'physical writes',
                'physical read total bytes', 'physical write total bytes',
                'physical read total IO requests', 'physical write total IO requests',
                'user commits', 'user rollbacks', 'execute count')
 ORDER BY name;

PROMPT
PROMPT ===== 8. SQL de mayor consumo (CPU) =====
SELECT sql_id, ROUND(cpu_time / 1e6, 2) AS cpu_s, executions AS ejec, buffer_gets AS lect_logicas, sql_text AS texto
  FROM v$sqlstats ORDER BY cpu_time DESC FETCH FIRST 8 ROWS ONLY;

PROMPT
PROMPT ===== 9. SQL con mayor tiempo de ejecución (promedio por ejecución) =====
SELECT sql_id, ROUND(elapsed_time / 1000 / executions, 1) AS ms_por_ejec, executions AS ejec,
       ROUND(elapsed_time / 1e6, 2) AS total_s, sql_text AS texto
  FROM v$sqlstats WHERE executions > 0
 ORDER BY elapsed_time / executions DESC FETCH FIRST 8 ROWS ONLY;

PROMPT
PROMPT ===== 10. SQL que genera más carga (lecturas lógicas totales) =====
SELECT sql_id, buffer_gets AS lect_logicas, disk_reads AS lect_fisicas, executions AS ejec, sql_text AS texto
  FROM v$sqlstats ORDER BY buffer_gets DESC FETCH FIRST 8 ROWS ONLY;

PROMPT
PROMPT ===== 11. Sentencias de la aplicación con más lecturas lógicas =====
SELECT sql_id, buffer_gets AS lect_logicas, executions AS ejec,
       ROUND(elapsed_time / 1000 / GREATEST(executions, 1), 1) AS ms_por_ejec, sql_text AS texto
  FROM v$sql
 WHERE parsing_schema_name IN ('APP_COMBUSTIBLE', 'DASH_LECTOR', 'AUD_LECTOR', 'COMBUSTIBLE')
 ORDER BY buffer_gets DESC FETCH FIRST 8 ROWS ONLY;

EXIT
