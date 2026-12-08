-- =====================================================================
--  04_seguridad/02_auditoria_unificada.sql
--  Ejecutar como: SEC_AUDITADMIN (rol AUDIT_ADMIN).
--  Separación de funciones: el DBA (DBA_ADMIN) NO administra la auditoría
--  y el administrador de auditoría NO tiene privilegios sobre los datos.
--
--  Cobertura exigida (enunciado, sección 3.10)        Política
--  ------------------------------------------------   -------------------------
--  Inicios y cierres de sesión                        POL_COMB_SESIONES
--  Intentos de autenticación fallidos                 POL_COMB_SESIONES (+ ORA_LOGIN_LOGOUT)
--  Inserciones / actualizaciones / eliminaciones      POL_COMB_DML_CRITICO
--  Cambios sobre tablas críticas (estructura)         POL_COMB_ESQUEMA_DDL
--  Modificaciones de usuarios y privilegios           ORA_ACCOUNT_MGMT, ORA_CIS_RECOMMENDATIONS
--  Actividades administrativas                        POL_COMB_ADMINISTRACION, POL_COMB_DBA,
--                                                     POL_COMB_PRIVILEGIOS_ANY
--  Accesos a información sensible                     POL_COMB_LECTURA_SENSIBLE
--  Intentos rechazados (privilegios, reglas)          POL_COMB_DENEGACIONES
--
--  Unified Auditing registra por SENTENCIA (no por fila), con usuario de
--  base de datos, usuario proxy, CLIENT_IDENTIFIER (usuario final de la
--  aplicación), objeto, acción, SQL y fecha. La bitácora (AUDSYS) es de
--  solo lectura: ni SYS puede modificarla con DML; solo se depura con
--  DBMS_AUDIT_MGMT, operación que a su vez queda auditada obligatoriamente.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET DEFINE OFF

PROMPT >> Retirando políticas previas del proyecto (re-ejecución idempotente)
DECLARE
    PROCEDURE ejecutar (p_sql IN VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE p_sql;
        DBMS_OUTPUT.PUT_LINE('   OK  ' || p_sql);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('   --  ' || p_sql || ' -> ' || SQLERRM);
    END;
BEGIN
    FOR p IN (SELECT DISTINCT policy_name, entity_name, enabled_option
                FROM audit_unified_enabled_policies
               WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\') LOOP
        ejecutar('NOAUDIT POLICY ' || p.policy_name ||
                 CASE WHEN p.enabled_option = 'BY USER' AND p.entity_name <> 'ALL USERS'
                      THEN ' BY ' || p.entity_name END);
    END LOOP;
    FOR p IN (SELECT DISTINCT policy_name
                FROM audit_unified_enabled_policies
               WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\') LOOP
        ejecutar('NOAUDIT POLICY ' || p.policy_name);
    END LOOP;
    FOR p IN (SELECT DISTINCT policy_name
                FROM audit_unified_policies
               WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\') LOOP
        ejecutar('DROP AUDIT POLICY ' || p.policy_name);
    END LOOP;
END;
/

PROMPT >> Bitácora unificada en tablespace dedicado TS_COMB_AUD
BEGIN
    DBMS_AUDIT_MGMT.SET_AUDIT_TRAIL_LOCATION(
        audit_trail_type           => DBMS_AUDIT_MGMT.AUDIT_TRAIL_UNIFIED,
        audit_trail_location_value => 'TS_COMB_AUD');
END;
/

PROMPT >> 1. Sesiones: inicios, cierres e intentos fallidos
CREATE AUDIT POLICY pol_comb_sesiones
    ACTIONS LOGON, LOGOFF;

PROMPT >> 2. DML sobre tablas críticas (inserción, actualización, eliminación)
CREATE AUDIT POLICY pol_comb_dml_critico
    ACTIONS INSERT ON combustible.transaccion_carga,
            UPDATE ON combustible.transaccion_carga,
            DELETE ON combustible.transaccion_carga,
            INSERT ON combustible.carga_bidon,
            UPDATE ON combustible.carga_bidon,
            DELETE ON combustible.carga_bidon,
            INSERT ON combustible.despacho_ypfb,
            UPDATE ON combustible.despacho_ypfb,
            DELETE ON combustible.despacho_ypfb,
            INSERT ON combustible.medicion_tanque,
            UPDATE ON combustible.medicion_tanque,
            DELETE ON combustible.medicion_tanque,
            INSERT ON combustible.tanque_estacion,
            UPDATE ON combustible.tanque_estacion,
            DELETE ON combustible.tanque_estacion,
            INSERT ON combustible.surtidor,
            UPDATE ON combustible.surtidor,
            DELETE ON combustible.surtidor,
            INSERT ON combustible.sucursal,
            UPDATE ON combustible.sucursal,
            DELETE ON combustible.sucursal,
            INSERT ON combustible.precio_combustible,
            UPDATE ON combustible.precio_combustible,
            DELETE ON combustible.precio_combustible,
            INSERT ON combustible.regla_negocio,
            UPDATE ON combustible.regla_negocio,
            DELETE ON combustible.regla_negocio,
            INSERT ON combustible.subvencion_vehiculo,
            UPDATE ON combustible.subvencion_vehiculo,
            DELETE ON combustible.subvencion_vehiculo,
            INSERT ON combustible.alerta_fraude,
            UPDATE ON combustible.alerta_fraude,
            DELETE ON combustible.alerta_fraude,
            INSERT ON combustible.vehiculo,
            UPDATE ON combustible.vehiculo,
            DELETE ON combustible.vehiculo,
            INSERT ON combustible.persona,
            UPDATE ON combustible.persona,
            DELETE ON combustible.persona,
            INSERT ON combustible.huella_digital,
            UPDATE ON combustible.huella_digital,
            DELETE ON combustible.huella_digital,
            INSERT ON combustible.usuario_sistema,
            UPDATE ON combustible.usuario_sistema,
            DELETE ON combustible.usuario_sistema,
            INSERT ON combustible.rol,
            UPDATE ON combustible.rol,
            DELETE ON combustible.rol,
            INSERT ON combustible.reclamo_calidad,
            UPDATE ON combustible.reclamo_calidad,
            DELETE ON combustible.reclamo_calidad,
            INSERT ON combustible.inspeccion_anh,
            UPDATE ON combustible.inspeccion_anh,
            DELETE ON combustible.inspeccion_anh,
            -- Bitácora de la aplicación: cualquier intento de alterarla
            UPDATE ON combustible.auditoria_operacion,
            DELETE ON combustible.auditoria_operacion;

PROMPT >> 3. Acceso a información sensible (datos personales y credenciales)
-- Se auditan las VISTAS que exponen documentos, contactos, huellas y
-- cuentas: son la única vía de lectura para las cuentas no DBA. El acceso
-- directo a tablas base por cuentas privilegiadas queda cubierto por
-- POL_COMB_PRIVILEGIOS_ANY y POL_COMB_DBA (evita registrar cada consulta
-- interna de los paquetes sobre PERSONA).
CREATE AUDIT POLICY pol_comb_lectura_sensible
    ACTIONS SELECT  ON combustible.v_persona_protegida,
            SELECT  ON combustible.v_huella,
            SELECT  ON combustible.v_subvencion_detalle,
            SELECT  ON combustible.v_usuario_sistema,
            EXECUTE ON combustible.pkg_seguridad;

PROMPT >> 4. Cambios de estructura (DDL) en cualquier esquema
CREATE AUDIT POLICY pol_comb_esquema_ddl
    ACTIONS CREATE TABLE, ALTER TABLE, DROP TABLE, TRUNCATE TABLE, RENAME,
            FLASHBACK TABLE, PURGE TABLE,
            CREATE VIEW, ALTER VIEW, DROP VIEW,
            CREATE INDEX, ALTER INDEX, DROP INDEX,
            CREATE SEQUENCE, ALTER SEQUENCE, DROP SEQUENCE,
            CREATE MATERIALIZED VIEW, ALTER MATERIALIZED VIEW, DROP MATERIALIZED VIEW,
            CREATE TYPE, DROP TYPE, CREATE CONTEXT, DROP CONTEXT;

PROMPT >> 5. Actividades administrativas de la base de datos y respaldos lógicos
CREATE AUDIT POLICY pol_comb_administracion
    ACTIONS ALTER DATABASE, ALTER PLUGGABLE DATABASE,
            CREATE TABLESPACE, ALTER TABLESPACE, DROP TABLESPACE,
            CREATE DIRECTORY, DROP DIRECTORY, ADMINISTER KEY MANAGEMENT
    ACTIONS COMPONENT = DATAPUMP EXPORT, IMPORT;

PROMPT >> 6. Uso de privilegios de sistema de alto impacto (ANY)
CREATE AUDIT POLICY pol_comb_privilegios_any
    PRIVILEGES SELECT ANY TABLE, READ ANY TABLE, INSERT ANY TABLE,
               UPDATE ANY TABLE, DELETE ANY TABLE, LOCK ANY TABLE,
               ALTER ANY TABLE, DROP ANY TABLE,
               EXECUTE ANY PROCEDURE, CREATE ANY PROCEDURE, ALTER ANY PROCEDURE,
               CREATE ANY TRIGGER, ALTER ANY TRIGGER, ADMINISTER DATABASE TRIGGER,
               CREATE ANY JOB, BECOME USER, EXEMPT ACCESS POLICY,
               EXEMPT REDACTION POLICY, GRANT ANY PRIVILEGE, GRANT ANY ROLE,
               GRANT ANY OBJECT PRIVILEGE;

PROMPT >> 7. Toda acción de primer nivel de la cuenta DBA nominal y del
PROMPT       esquema propietario (solo accesible por proxy: mantenimiento)
CREATE AUDIT POLICY pol_comb_dba
    ACTIONS ALL
    ONLY TOPLEVEL;

PROMPT >> 8. Intentos rechazados sobre objetos del proyecto
CREATE AUDIT POLICY pol_comb_denegaciones
    ACTIONS ALL ON combustible.transaccion_carga,
            ALL ON combustible.persona,
            ALL ON combustible.huella_digital,
            ALL ON combustible.vehiculo,
            ALL ON combustible.usuario_sistema,
            ALL ON combustible.rol,
            ALL ON combustible.alerta_fraude,
            ALL ON combustible.precio_combustible,
            ALL ON combustible.regla_negocio,
            ALL ON combustible.subvencion_vehiculo,
            ALL ON combustible.auditoria_operacion;

PROMPT >> Habilitando políticas
-- SYS queda fuera de la política de sesiones: el healthcheck del
-- contenedor se conecta como SYSDBA cada 30 s y generaría ruido. Las
-- acciones de SYS se registran por la auditoría obligatoria de SYSDBA.
AUDIT POLICY pol_comb_sesiones         EXCEPT sys;
AUDIT POLICY pol_comb_dml_critico;
AUDIT POLICY pol_comb_lectura_sensible;
AUDIT POLICY pol_comb_esquema_ddl;
AUDIT POLICY pol_comb_administracion;
AUDIT POLICY pol_comb_privilegios_any  EXCEPT sys;
AUDIT POLICY pol_comb_dba              BY dba_admin, combustible;
AUDIT POLICY pol_comb_denegaciones     WHENEVER NOT SUCCESSFUL;

PROMPT >> Políticas predefinidas de Oracle (CIS y gestión de cuentas)
DECLARE
    PROCEDURE habilitar (p_politica IN VARCHAR2) IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n
          FROM audit_unified_enabled_policies
         WHERE policy_name = p_politica
           AND entity_name = 'ALL USERS'
           AND success = 'YES' AND failure = 'YES';
        IF v_n = 0 THEN
            EXECUTE IMMEDIATE 'AUDIT POLICY ' || p_politica;
            DBMS_OUTPUT.PUT_LINE('   Habilitada: ' || p_politica);
        ELSE
            DBMS_OUTPUT.PUT_LINE('   Ya habilitada: ' || p_politica);
        END IF;
    END habilitar;
BEGIN
    habilitar('ORA_ACCOUNT_MGMT');          -- CREATE/ALTER/DROP USER, roles, GRANT/REVOKE
    habilitar('ORA_CIS_RECOMMENDATIONS');   -- conjunto recomendado por CIS
    habilitar('ORA_DATABASE_PARAMETER');    -- ALTER SYSTEM / ALTER DATABASE / CREATE SPFILE
END;
/

PROMPT >> Retención de la bitácora: 365 días (purga diaria automática)
DECLARE
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM dba_audit_mgmt_cleanup_jobs
     WHERE job_name = 'PURGA_AUDITORIA_COMB';
    IF v_n > 0 THEN
        DBMS_AUDIT_MGMT.DROP_PURGE_JOB(audit_trail_purge_name => 'PURGA_AUDITORIA_COMB');
    END IF;

    DBMS_AUDIT_MGMT.SET_LAST_ARCHIVE_TIMESTAMP(
        audit_trail_type  => DBMS_AUDIT_MGMT.AUDIT_TRAIL_UNIFIED,
        last_archive_time => SYSTIMESTAMP - INTERVAL '365' DAY);

    DBMS_AUDIT_MGMT.CREATE_PURGE_JOB(
        audit_trail_type           => DBMS_AUDIT_MGMT.AUDIT_TRAIL_UNIFIED,
        audit_trail_purge_interval => 24,
        audit_trail_purge_name     => 'PURGA_AUDITORIA_COMB',
        use_last_arch_timestamp    => TRUE);
END;
/

-- La purga solo elimina registros anteriores a la marca de "último
-- archivado". Este job desplaza la marca cada día a (hoy - 365 días).
BEGIN
    BEGIN
        DBMS_SCHEDULER.DROP_JOB('JOB_AUD_MARCA_RETENCION', force => TRUE);
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -27475 THEN RAISE; END IF;
    END;
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'JOB_AUD_MARCA_RETENCION',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN DBMS_AUDIT_MGMT.SET_LAST_ARCHIVE_TIMESTAMP(' ||
                           'audit_trail_type => DBMS_AUDIT_MGMT.AUDIT_TRAIL_UNIFIED, ' ||
                           'last_archive_time => SYSTIMESTAMP - INTERVAL ''365'' DAY); END;',
        start_date      => TRUNC(SYSTIMESTAMP) + INTERVAL '1' DAY + INTERVAL '30' MINUTE,
        repeat_interval => 'FREQ=DAILY;BYHOUR=0;BYMINUTE=30',
        enabled         => TRUE,
        comments        => 'Retención de 365 días de la bitácora de auditoría unificada');
END;
/

PROMPT >> Políticas habilitadas
SET LINESIZE 200 PAGESIZE 100
COLUMN policy_name    FORMAT A28
COLUMN enabled_option FORMAT A16
COLUMN entity_name    FORMAT A16
SELECT policy_name, enabled_option, entity_name, success, failure
  FROM audit_unified_enabled_policies
 WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\'
    OR policy_name IN ('ORA_ACCOUNT_MGMT', 'ORA_CIS_RECOMMENDATIONS',
                       'ORA_DATABASE_PARAMETER', 'ORA_LOGIN_LOGOUT')
 ORDER BY policy_name, entity_name;
