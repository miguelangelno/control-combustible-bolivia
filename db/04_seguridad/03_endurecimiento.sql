-- =====================================================================
--  04_seguridad/03_endurecimiento.sql
--  Ejecutar como: SYS (AS SYSDBA) dentro del PDB.
--  Endurecimiento posterior al despliegue (CIS Oracle Database Benchmark
--  sección 5 "Access, Authorization and Privilege", ISO 27002:2022 8.2,
--  8.18, NIST CSF PR.AA / PR.PS).
--
--  1. Revoca EXECUTE a PUBLIC sobre paquetes que permiten salir de la base
--     (red, sistema de archivos), ejecutar SQL dinámico arbitrario o
--     programar tareas. Las cuentas que los necesitan los reciben de forma
--     explícita en 00_admin/03_usuarios_roles.sql.
--  2. Bloquea cuentas predefinidas que no se usan en operación.
--  3. Emite el informe de verificación (evidencia para la matriz).
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200

PROMPT >> 1. Revocación de EXECUTE a PUBLIC sobre paquetes de riesgo
DECLARE
    TYPE t_lista IS TABLE OF VARCHAR2(128);
    v_paquetes t_lista := t_lista(
        -- Red (CIS 5.1.1.1.x): exfiltración y escaneo desde la base
        'UTL_TCP', 'UTL_SMTP', 'UTL_MAIL', 'UTL_HTTP', 'UTL_INADDR', 'DBMS_LDAP', 'HTTPURITYPE',
        -- Sistema de archivos (CIS 5.1.1.2.x)
        'UTL_FILE', 'DBMS_ADVISOR', 'DBMS_LOB',
        -- Cifrado / aleatoriedad (CIS 5.1.1.3.x)
        'DBMS_CRYPTO', 'DBMS_OBFUSCATION_TOOLKIT', 'DBMS_RANDOM',
        -- Java (CIS 5.1.1.4.x)
        'DBMS_JAVA', 'DBMS_JAVA_TEST',
        -- Planificador (CIS 5.1.1.5.x)
        'DBMS_SCHEDULER', 'DBMS_JOB',
        -- SQL dinámico / inyección (CIS 5.1.1.6.x)
        'DBMS_SQL', 'DBMS_XMLGEN', 'DBMS_XMLQUERY', 'DBMS_XMLSTORE', 'DBMS_XMLSAVE',
        'DBMS_CREDENTIAL');
    v_n NUMBER;
BEGIN
    FOR i IN 1 .. v_paquetes.COUNT LOOP
        SELECT COUNT(*) INTO v_n
          FROM dba_tab_privs
         WHERE grantee = 'PUBLIC' AND owner = 'SYS'
           AND table_name = v_paquetes(i) AND privilege = 'EXECUTE';
        IF v_n > 0 THEN
            BEGIN
                EXECUTE IMMEDIATE 'REVOKE EXECUTE ON sys.' || v_paquetes(i) || ' FROM PUBLIC';
                DBMS_OUTPUT.PUT_LINE('   Revocado : ' || v_paquetes(i));
            EXCEPTION
                WHEN OTHERS THEN
                    DBMS_OUTPUT.PUT_LINE('   ATENCIÓN : ' || v_paquetes(i) || ' -> ' || SQLERRM);
            END;
        ELSE
            DBMS_OUTPUT.PUT_LINE('   Sin grant: ' || v_paquetes(i));
        END IF;
    END LOOP;
END;
/

PROMPT >> 2. Bloqueo de cuentas predefinidas no utilizadas en el PDB
-- SYSTEM y PDBADMIN no se usan: la administración se hace con la cuenta
-- nominal DBA_ADMIN (trazabilidad individual, CIS 4.x / ISO 27002 5.16).
ALTER USER system   ACCOUNT LOCK;
ALTER USER pdbadmin ACCOUNT LOCK;

PROMPT
PROMPT ===================== INFORME DE VERIFICACIÓN =====================
PROMPT >> Cuentas abiertas del PDB (solo deben figurar SYS, SYSRAC y las del proyecto)
COLUMN username       FORMAT A18
COLUMN account_status FORMAT A16
COLUMN profile        FORMAT A18
COLUMN autenticacion  FORMAT A14
SELECT username, account_status, profile, authentication_type AS autenticacion
  FROM dba_users
 WHERE account_status = 'OPEN'
 ORDER BY username;

PROMPT >> Cuentas con contraseña por defecto (debe estar vacío)
SELECT username FROM dba_users_with_defpwd
 WHERE username IN (SELECT username FROM dba_users WHERE account_status = 'OPEN');

PROMPT >> Paquetes de riesgo que aún conceden EXECUTE a PUBLIC (debe estar vacío)
COLUMN table_name FORMAT A28
SELECT table_name
  FROM dba_tab_privs
 WHERE grantee = 'PUBLIC' AND privilege = 'EXECUTE' AND owner = 'SYS'
   AND table_name IN ('UTL_TCP', 'UTL_SMTP', 'UTL_MAIL', 'UTL_HTTP', 'UTL_INADDR', 'DBMS_LDAP',
                      'HTTPURITYPE', 'UTL_FILE', 'DBMS_ADVISOR', 'DBMS_LOB', 'DBMS_CRYPTO',
                      'DBMS_RANDOM', 'DBMS_JAVA', 'DBMS_SCHEDULER', 'DBMS_JOB', 'DBMS_SQL',
                      'DBMS_XMLGEN', 'DBMS_XMLQUERY', 'DBMS_XMLSTORE', 'DBMS_CREDENTIAL');

PROMPT >> Privilegios de sistema de las cuentas y roles del proyecto
COLUMN grantee   FORMAT A18
COLUMN privilege FORMAT A30
SELECT grantee, privilege, admin_option
  FROM dba_sys_privs
 WHERE grantee IN ('COMBUSTIBLE', 'APP_COMBUSTIBLE', 'DASH_LECTOR', 'MON_MONITOR', 'AUD_LECTOR',
                   'OPE_ESTACION01', 'SEC_AUDITADMIN', 'DBA_ADMIN',
                   'R_OPERADOR', 'R_INSPECTOR', 'R_ANALISTA', 'R_AUDITOR', 'R_MONITOREO', 'R_APLICACION')
 ORDER BY grantee, privilege;

PROMPT >> Roles otorgados a las cuentas del proyecto
COLUMN granted_role FORMAT A22
SELECT grantee, granted_role, admin_option, default_role
  FROM dba_role_privs
 WHERE grantee IN ('COMBUSTIBLE', 'APP_COMBUSTIBLE', 'DASH_LECTOR', 'MON_MONITOR', 'AUD_LECTOR',
                   'OPE_ESTACION01', 'SEC_AUDITADMIN', 'DBA_ADMIN',
                   'R_OPERADOR', 'R_INSPECTOR', 'R_ANALISTA', 'R_AUDITOR', 'R_MONITOREO', 'R_APLICACION')
 ORDER BY grantee, granted_role;

PROMPT >> Ningún privilegio de escritura sobre tablas del esquema (debe estar vacío)
COLUMN objeto FORMAT A32
SELECT grantee, privilege, table_name AS objeto
  FROM dba_tab_privs
 WHERE owner = 'COMBUSTIBLE'
   AND privilege IN ('INSERT', 'UPDATE', 'DELETE', 'ALTER', 'INDEX', 'REFERENCES')
 ORDER BY grantee, table_name;

PROMPT >> Resumen de privilegios de objeto por rol
SELECT grantee, privilege, COUNT(*) AS objetos
  FROM dba_tab_privs
 WHERE owner = 'COMBUSTIBLE'
 GROUP BY grantee, privilege
 ORDER BY grantee, privilege;

PROMPT >> Accesos por proxy autorizados
COLUMN proxy  FORMAT A14
COLUMN client FORMAT A14
SELECT proxy, client, authentication FROM proxy_users ORDER BY proxy;

PROMPT >> Perfiles asignados y parámetros de contraseña
COLUMN resource_name FORMAT A26
COLUMN limit         FORMAT A32
SELECT profile, resource_name, limit
  FROM dba_profiles
 WHERE profile IN ('PF_COMB_PERSONAL', 'PF_COMB_SERVICIO')
   AND resource_type = 'PASSWORD'
 ORDER BY profile, resource_name;
