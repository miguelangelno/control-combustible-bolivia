-- =====================================================================
--  00_admin/05_configuracion_pdb.sql
--  Ejecutar como: SYS (AS SYSDBA) dentro del PDB.
--  Zona horaria del planificador: la imagen prebuilt trae PST8PDT, lo que
--  hace que las fechas de los jobs se muestren con 4-5 h de diferencia
--  respecto de la hora local (America/La_Paz, UTC-4, sin horario de
--  verano). Las fechas de negocio usan SYSDATE, que ya sigue la variable
--  TZ del contenedor.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
PROMPT >> Zona horaria del planificador
BEGIN
    DBMS_SCHEDULER.SET_SCHEDULER_ATTRIBUTE('default_timezone', 'America/La_Paz');
END;
/
COLUMN value FORMAT A30
SELECT value FROM dba_scheduler_global_attribute WHERE attribute_name = 'DEFAULT_TIMEZONE';
SELECT TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS') AS hora_bd, SESSIONTIMEZONE AS zona_sesion FROM dual;
