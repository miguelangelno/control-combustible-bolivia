-- =====================================================================
--  05_finalizar.sql
--  Ejecutar como: COMBUSTIBLE (por proxy: dba_admin[combustible])
--  Cierre del despliegue: recompila, verifica que no queden objetos
--  inválidos, habilita las tareas programadas y emite el resumen final.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 100 FEEDBACK OFF

PROMPT >> Recompilación del esquema
BEGIN
    DBMS_UTILITY.COMPILE_SCHEMA(schema => USER, compile_all => FALSE);
END;
/

PROMPT >> Objetos inválidos (debe estar vacío)
COLUMN object_name FORMAT A40
COLUMN object_type FORMAT A20
SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID' ORDER BY 2, 1;

DECLARE
    v_invalidos NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_invalidos FROM user_objects WHERE status <> 'VALID';
    IF v_invalidos > 0 THEN
        RAISE_APPLICATION_ERROR(-20000, v_invalidos || ' objeto(s) inválido(s): revise la instalación.');
    END IF;
END;
/

PROMPT >> Habilitando tareas programadas
BEGIN
    DBMS_SCHEDULER.ENABLE('JOB_ANALISIS_ALERTAS');
    DBMS_SCHEDULER.ENABLE('JOB_REFRESCO_MV');
    DBMS_SCHEDULER.ENABLE('JOB_SUBVENCIONES');
END;
/

COLUMN job_name        FORMAT A24
COLUMN state           FORMAT A10
COLUMN repeat_interval FORMAT A30
COLUMN next_run_date   FORMAT A36
SELECT job_name, enabled, state, repeat_interval, TO_CHAR(next_run_date) AS next_run_date
  FROM user_scheduler_jobs ORDER BY job_name;

PROMPT >> Inventario del esquema
SELECT object_type, COUNT(*) AS cantidad
  FROM user_objects
 WHERE object_name NOT LIKE 'SYS\_%' ESCAPE '\'
   AND object_type NOT IN ('LOB', 'INDEX PARTITION', 'TABLE PARTITION')
 GROUP BY object_type
 ORDER BY object_type;
SET FEEDBACK ON
PROMPT >> Despliegue finalizado
