-- =====================================================================
--  SISTEMA DE CONTROL Y ANÁLISIS DEL ABASTECIMIENTO DE COMBUSTIBLES
--  00_admin/00_desinstalar.sql
--  Ejecutar como: SYS (AS SYSDBA) dentro del PDB.
--  Propósito   : Eliminar TODOS los objetos del proyecto para permitir la
--                reconstrucción completa desde cero (requisito 3.4).
--  NOTA        : Los tablespaces y la bitácora de Unified Auditing se
--                conservan: 01_tablespaces.sql los reutiliza y la evidencia
--                de auditoría no debe destruirse al reconstruir.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
PROMPT >> Desinstalando objetos del proyecto (si existen)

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
    -- 1. Políticas de auditoría unificada del proyecto
    -- (una política habilitada BY usuario solo se deshabilita indicándolo)
    FOR p IN (SELECT DISTINCT policy_name,
                     CASE WHEN enabled_option = 'BY USER' AND entity_name <> 'ALL USERS'
                          THEN ' BY ' || entity_name END AS por
                FROM audit_unified_enabled_policies
               WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\') LOOP
        ejecutar('NOAUDIT POLICY ' || p.policy_name || p.por);
    END LOOP;
    FOR p IN (SELECT DISTINCT policy_name
                FROM audit_unified_policies
               WHERE policy_name LIKE 'POL\_COMB\_%' ESCAPE '\') LOOP
        ejecutar('DROP AUDIT POLICY ' || p.policy_name);
    END LOOP;

    -- 2. Sesiones abiertas de las cuentas del proyecto
    FOR s IN (SELECT sid, serial#
                FROM v$session
               WHERE username IN ('COMBUSTIBLE', 'APP_COMBUSTIBLE', 'DASH_LECTOR',
                                  'MON_MONITOR', 'AUD_LECTOR', 'OPE_ESTACION01',
                                  'SEC_AUDITADMIN', 'DBA_ADMIN')) LOOP
        ejecutar('ALTER SYSTEM KILL SESSION ''' || s.sid || ',' || s.serial# || ''' IMMEDIATE');
    END LOOP;

    -- 3. Cuentas de usuario (CASCADE elimina objetos, jobs y vistas materializadas)
    FOR u IN (SELECT username
                FROM dba_users
               WHERE username IN ('APP_COMBUSTIBLE', 'DASH_LECTOR', 'MON_MONITOR',
                                  'AUD_LECTOR', 'OPE_ESTACION01', 'SEC_AUDITADMIN',
                                  'DBA_ADMIN', 'COMBUSTIBLE')) LOOP
        ejecutar('DROP USER ' || u.username || ' CASCADE');
    END LOOP;

    -- 4. Roles
    FOR r IN (SELECT role
                FROM dba_roles
               WHERE role IN ('R_OPERADOR', 'R_SUPERVISOR', 'R_INSPECTOR', 'R_ANALISTA',
                              'R_AUDITOR', 'R_MONITOREO', 'R_APLICACION')) LOOP
        ejecutar('DROP ROLE ' || r.role);
    END LOOP;

    -- 5. Contexto de aplicación y directorio de respaldos
    ejecutar('DROP CONTEXT CTX_COMBUSTIBLE');
    ejecutar('DROP DIRECTORY DIR_RESPALDO_COMB');

    -- 6. Perfiles
    FOR p IN (SELECT DISTINCT profile
                FROM dba_profiles
               WHERE profile IN ('PF_COMB_PERSONAL', 'PF_COMB_SERVICIO')) LOOP
        ejecutar('DROP PROFILE ' || p.profile || ' CASCADE');
    END LOOP;
END;
/
PROMPT >> Desinstalación finalizada
