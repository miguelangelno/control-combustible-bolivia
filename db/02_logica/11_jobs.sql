-- =====================================================================
--  02_logica/11_jobs.sql
--  Ejecutar como: COMBUSTIBLE
--  Tareas programadas (DBMS_SCHEDULER). Se crean DESHABILITADAS para que
--  no compitan con la carga inicial de datos; db/05_finalizar.sql las
--  habilita al terminar la instalación.
--    JOB_ANALISIS_ALERTAS : reevalúa las reglas de detección sobre los dos
--                           últimos días (cada hora).
--    JOB_REFRESCO_MV      : refresco de vistas materializadas, cada 15 min.
--    JOB_SUBVENCIONES     : asigna el cupo subvencionado del mes a los
--                           vehículos activos (día 1 de cada mes).
-- =====================================================================
SET DEFINE OFF
PROMPT >> Jobs del scheduler

DECLARE
    PROCEDURE eliminar_si_existe (p_job IN VARCHAR2) IS
    BEGIN
        DBMS_SCHEDULER.DROP_JOB(job_name => p_job, force => TRUE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -27475 THEN   -- ORA-27475: el job no existe
                RAISE;
            END IF;
    END eliminar_si_existe;
BEGIN
    eliminar_si_existe('JOB_ANALISIS_ALERTAS');
    eliminar_si_existe('JOB_REFRESCO_MV');
    eliminar_si_existe('JOB_SUBVENCIONES');

    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'JOB_ANALISIS_ALERTAS',
        job_type        => 'STORED_PROCEDURE',
        job_action      => 'PKG_ALERTAS.PR_EJECUTAR_ANALISIS_JOB',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=HOURLY; BYMINUTE=5',
        enabled         => FALSE,
        comments        => 'Detección periódica de comportamientos irregulares (todas las reglas activas).');
    DBMS_SCHEDULER.SET_ATTRIBUTE('JOB_ANALISIS_ALERTAS', 'logging_level', DBMS_SCHEDULER.LOGGING_RUNS);
    DBMS_SCHEDULER.SET_ATTRIBUTE('JOB_ANALISIS_ALERTAS', 'max_run_duration', INTERVAL '30' MINUTE);

    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'JOB_REFRESCO_MV',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN DBMS_MVIEW.REFRESH(''MV_VENTAS_DIARIAS,MV_CONSUMO_DIARIO_VEHICULO'', ''CC'', atomic_refresh => TRUE); END;',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=MINUTELY; INTERVAL=15',
        enabled         => FALSE,
        comments        => 'Refresco de vistas materializadas del dashboard.');
    DBMS_SCHEDULER.SET_ATTRIBUTE('JOB_REFRESCO_MV', 'logging_level', DBMS_SCHEDULER.LOGGING_FAILED_RUNS);

    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'JOB_SUBVENCIONES',
        job_type        => 'STORED_PROCEDURE',
        job_action      => 'PKG_GESTION.PR_GENERAR_SUBVENCIONES_JOB',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=MONTHLY; BYMONTHDAY=1; BYHOUR=0; BYMINUTE=10; BYSECOND=0',
        enabled         => FALSE,
        comments        => 'Asignación mensual del cupo de combustible subvencionado.');
    DBMS_SCHEDULER.SET_ATTRIBUTE('JOB_SUBVENCIONES', 'logging_level', DBMS_SCHEDULER.LOGGING_RUNS);
END;
/

SELECT job_name, enabled, state, repeat_interval
  FROM user_scheduler_jobs
 ORDER BY job_name;
