-- =====================================================================
--  00_admin/03_usuarios_roles.sql
--  Ejecutar como: SYS (AS SYSDBA) dentro del PDB.
--  Requiere las variables de sustitución (definidas por instalar.sh desde
--  el archivo .env, nunca escritas en el repositorio):
--     PWD_APP PWD_DASH PWD_MON PWD_AUD PWD_OPE PWD_SECADM PWD_DBA
--  COMBUSTIBLE es una cuenta "schema-only" (NO AUTHENTICATION, Oracle 18c+):
--  no tiene contraseña y nadie puede iniciar sesión directamente con ella.
--  El despliegue y el mantenimiento se hacen por PROXY desde DBA_ADMIN
--  ( dba_admin[combustible] ), de modo que la auditoría registra siempre a
--  la persona real (UNIFIED_AUDIT_TRAIL.DBPROXY_USERNAME).
--
--  Modelo de cuentas (separación de funciones / mínimo privilegio):
--  ┌──────────────────┬──────────┬──────────────────────────────────────────┐
--  │ Cuenta           │ Tipo     │ Responsabilidad                          │
--  ├──────────────────┼──────────┼──────────────────────────────────────────┤
--  │ COMBUSTIBLE      │ esquema  │ Dueña de los objetos. Sin contraseña     │
--  │                  │          │ (schema-only); acceso solo por proxy.    │
--  │ APP_COMBUSTIBLE  │ servicio │ Backend web: solo EXECUTE de paquetes y  │
--  │                  │          │ SELECT de vistas (R_APLICACION).         │
--  │ DASH_LECTOR      │ servicio │ Dashboard/reportes: solo lectura sin     │
--  │                  │          │ datos personales (R_ANALISTA).           │
--  │ MON_MONITOR      │ servicio │ Monitoreo: vistas V$ específicas.        │
--  │ AUD_LECTOR       │ servicio │ Consulta de auditoría (AUDIT_VIEWER).    │
--  │ OPE_ESTACION01   │ persona  │ Operador de estación (pruebas de acceso) │
--  │ SEC_AUDITADMIN   │ persona  │ Administra políticas de auditoría.       │
--  │ DBA_ADMIN        │ persona  │ DBA nominal (no se usa SYS/SYSTEM).      │
--  └──────────────────┴──────────┴──────────────────────────────────────────┘
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET VERIFY OFF
PROMPT >> Creando cuentas, roles y privilegios de sistema

DECLARE
    -- p_clave NULL => cuenta schema-only (NO AUTHENTICATION)
    PROCEDURE crear_usuario (p_usuario IN VARCHAR2,
                             p_clave   IN VARCHAR2,
                             p_perfil  IN VARCHAR2) IS
        v_n NUMBER;
    BEGIN
        IF p_clave IS NOT NULL AND LENGTH(p_clave) < 12 THEN
            RAISE_APPLICATION_ERROR(-20000, 'Contraseña de ' || p_usuario || ' ausente o demasiado corta.');
        END IF;
        SELECT COUNT(*) INTO v_n FROM dba_users WHERE username = p_usuario;
        IF v_n = 0 THEN
            EXECUTE IMMEDIATE 'CREATE USER ' || p_usuario ||
                              CASE WHEN p_clave IS NULL THEN ' NO AUTHENTICATION'
                                   ELSE ' IDENTIFIED BY "' || p_clave || '"' END ||
                              ' DEFAULT TABLESPACE TS_COMB_DATOS TEMPORARY TABLESPACE TEMP' ||
                              ' PROFILE ' || p_perfil;
            DBMS_OUTPUT.PUT_LINE('   Usuario creado: ' || p_usuario);
        ELSE
            -- Re-ejecución: no se reasigna la clave (evita violar PASSWORD_REUSE_MAX)
            EXECUTE IMMEDIATE 'ALTER USER ' || p_usuario || ' PROFILE ' || p_perfil;
            DBMS_OUTPUT.PUT_LINE('   Usuario existente (perfil actualizado): ' || p_usuario);
        END IF;
    END crear_usuario;

    PROCEDURE crear_rol (p_rol IN VARCHAR2) IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n FROM dba_roles WHERE role = p_rol;
        IF v_n = 0 THEN
            EXECUTE IMMEDIATE 'CREATE ROLE ' || p_rol;
            DBMS_OUTPUT.PUT_LINE('   Rol creado: ' || p_rol);
        END IF;
    END crear_rol;
BEGIN
    crear_usuario('COMBUSTIBLE',     NULL,           'PF_COMB_SERVICIO');
    crear_usuario('APP_COMBUSTIBLE', '&&PWD_APP',    'PF_COMB_SERVICIO');
    crear_usuario('DASH_LECTOR',     '&&PWD_DASH',   'PF_COMB_SERVICIO');
    crear_usuario('MON_MONITOR',     '&&PWD_MON',    'PF_COMB_SERVICIO');
    crear_usuario('AUD_LECTOR',      '&&PWD_AUD',    'PF_COMB_SERVICIO');
    crear_usuario('OPE_ESTACION01',  '&&PWD_OPE',    'PF_COMB_PERSONAL');
    crear_usuario('SEC_AUDITADMIN',  '&&PWD_SECADM', 'PF_COMB_PERSONAL');
    crear_usuario('DBA_ADMIN',       '&&PWD_DBA',    'PF_COMB_PERSONAL');

    -- Roles funcionales (los privilegios de objeto los otorga el dueño del esquema)
    crear_rol('R_OPERADOR');
    crear_rol('R_INSPECTOR');
    crear_rol('R_ANALISTA');
    crear_rol('R_AUDITOR');
    crear_rol('R_MONITOREO');
    crear_rol('R_APLICACION');
END;
/

PROMPT >> Cuotas y privilegios de sistema del esquema propietario
ALTER USER combustible QUOTA UNLIMITED ON ts_comb_datos;
ALTER USER combustible QUOTA UNLIMITED ON ts_comb_idx;
ALTER USER combustible QUOTA UNLIMITED ON ts_comb_aud;

-- Mínimo privilegio: solo lo necesario para crear sus propios objetos.
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE MATERIALIZED VIEW,
      CREATE SEQUENCE, CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE,
      CREATE JOB, CREATE SYNONYM
   TO combustible;
-- Paquetes del sistema usados por el esquema: se otorgan de forma explícita
-- porque 04_seguridad/03_endurecimiento.sql revoca su EXECUTE a PUBLIC.
GRANT EXECUTE ON sys.dbms_sql       TO combustible;
GRANT EXECUTE ON sys.dbms_random    TO combustible;
GRANT EXECUTE ON sys.dbms_scheduler TO combustible;
GRANT EXECUTE ON sys.dbms_lob       TO combustible;

-- Despliegue y mantenimiento por proxy (la cuenta no tiene contraseña)
ALTER USER combustible GRANT CONNECT THROUGH dba_admin;

PROMPT >> Jerarquía de roles y asignación a cuentas
-- R_APLICACION reúne las capacidades de operador de estación e inspector ANH
-- (el inspector no hereda las del operador: son funciones separadas)
GRANT r_operador   TO r_aplicacion;
GRANT r_inspector  TO r_aplicacion;
-- La aplicación también sirve los módulos de análisis y de auditoría
GRANT r_analista   TO r_aplicacion;
GRANT r_auditor    TO r_aplicacion;

GRANT CREATE SESSION TO app_combustible, dash_lector, mon_monitor, aud_lector,
                        ope_estacion01, sec_auditadmin, dba_admin;
GRANT r_aplicacion TO app_combustible;
GRANT r_analista   TO dash_lector;
GRANT r_monitoreo  TO mon_monitor;
GRANT r_auditor    TO aud_lector;
GRANT audit_viewer TO aud_lector;
GRANT r_operador   TO ope_estacion01;
GRANT audit_admin  TO sec_auditadmin;
-- Job de retención de la bitácora de auditoría (04_seguridad/02)
GRANT CREATE JOB   TO sec_auditadmin;
GRANT EXECUTE ON sys.dbms_scheduler TO sec_auditadmin;
GRANT dba          TO dba_admin;
ALTER USER app_combustible DEFAULT ROLE ALL;
ALTER USER dash_lector     DEFAULT ROLE ALL;
ALTER USER mon_monitor     DEFAULT ROLE ALL;
ALTER USER aud_lector      DEFAULT ROLE ALL;

PROMPT >> Privilegios de monitoreo (vistas dinámicas de rendimiento específicas)
GRANT SELECT ON sys.v_$instance            TO r_monitoreo;
GRANT SELECT ON sys.v_$database            TO r_monitoreo;
GRANT SELECT ON sys.v_$session             TO r_monitoreo;
GRANT SELECT ON sys.v_$process             TO r_monitoreo;
GRANT SELECT ON sys.v_$sql                 TO r_monitoreo;
GRANT SELECT ON sys.v_$sqlarea             TO r_monitoreo;
GRANT SELECT ON sys.v_$sqlstats            TO r_monitoreo;
GRANT SELECT ON sys.v_$sql_plan            TO r_monitoreo;
GRANT SELECT ON sys.v_$sql_plan_statistics_all TO r_monitoreo;
GRANT SELECT ON sys.v_$system_event        TO r_monitoreo;
GRANT SELECT ON sys.v_$system_wait_class   TO r_monitoreo;
GRANT SELECT ON sys.v_$waitclassmetric     TO r_monitoreo;
GRANT SELECT ON sys.v_$session_wait        TO r_monitoreo;
GRANT SELECT ON sys.v_$sysstat             TO r_monitoreo;
GRANT SELECT ON sys.v_$sesstat             TO r_monitoreo;
GRANT SELECT ON sys.v_$statname            TO r_monitoreo;
GRANT SELECT ON sys.v_$osstat              TO r_monitoreo;
GRANT SELECT ON sys.v_$sysmetric           TO r_monitoreo;
GRANT SELECT ON sys.v_$sysmetric_history   TO r_monitoreo;
GRANT SELECT ON sys.v_$con_sysmetric       TO r_monitoreo;
GRANT SELECT ON sys.v_$filestat            TO r_monitoreo;
GRANT SELECT ON sys.v_$tempstat            TO r_monitoreo;
GRANT SELECT ON sys.v_$datafile            TO r_monitoreo;
GRANT SELECT ON sys.v_$tablespace          TO r_monitoreo;
GRANT SELECT ON sys.v_$resource_limit      TO r_monitoreo;
GRANT SELECT ON sys.v_$sga                 TO r_monitoreo;
GRANT SELECT ON sys.v_$sgastat             TO r_monitoreo;
GRANT SELECT ON sys.v_$pgastat             TO r_monitoreo;
GRANT SELECT ON sys.v_$parameter           TO r_monitoreo;
GRANT SELECT ON sys.v_$version             TO r_monitoreo;
GRANT SELECT ON sys.v_$recovery_file_dest  TO r_monitoreo;
GRANT SELECT ON sys.v_$archived_log        TO r_monitoreo;
GRANT SELECT ON sys.v_$rman_backup_job_details TO r_monitoreo;
GRANT SELECT ON sys.dba_tablespace_usage_metrics TO r_monitoreo;
GRANT SELECT ON sys.dba_tablespaces        TO r_monitoreo;
GRANT SELECT ON sys.dba_data_files         TO r_monitoreo;
GRANT SELECT ON sys.dba_free_space         TO r_monitoreo;
GRANT SELECT ON sys.dba_segments           TO r_monitoreo;
GRANT SELECT ON sys.dba_scheduler_job_run_details TO r_monitoreo;

PROMPT >> Contexto de aplicación (solo modificable por el paquete de confianza)
CREATE OR REPLACE CONTEXT ctx_combustible USING combustible.pkg_contexto;

PROMPT >> Directorio de respaldos lógicos (Data Pump) en volumen persistente
CREATE OR REPLACE DIRECTORY dir_respaldo_comb AS '/opt/oracle/backup/datapump';
GRANT READ, WRITE ON DIRECTORY dir_respaldo_comb TO dba_admin;
