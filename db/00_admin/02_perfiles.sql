-- =====================================================================
--  00_admin/02_perfiles.sql
--  Ejecutar como: SYS (AS SYSDBA) dentro del PDB.
--  Propósito   : Políticas de contraseñas y límites de recursos.
--  Referencias : CIS Oracle Database Benchmark (sección 3 "Oracle Profile
--                Access Settings"), ISO/IEC 27002:2022 control 5.17
--                (información de autenticación) y 8.5 (autenticación segura).
--
--  PF_COMB_PERSONAL -> cuentas de personas (DBA, auditor, operador humano)
--  PF_COMB_SERVICIO -> cuentas técnicas usadas por la aplicación/monitoreo
--                      (sin IDLE_TIME para no romper el pool de conexiones;
--                       rotación anual documentada en el manual técnico).
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
PROMPT >> Creando perfiles de seguridad

DECLARE
    v_funcion VARCHAR2(128) := 'NULL';
    v_existe  NUMBER;

    PROCEDURE crear_o_alterar (p_perfil IN VARCHAR2, p_limites IN VARCHAR2) IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n FROM dba_profiles WHERE profile = p_perfil;
        IF v_n = 0 THEN
            EXECUTE IMMEDIATE 'CREATE PROFILE ' || p_perfil || ' LIMIT ' || p_limites;
            DBMS_OUTPUT.PUT_LINE('   Perfil creado: ' || p_perfil);
        ELSE
            EXECUTE IMMEDIATE 'ALTER PROFILE ' || p_perfil || ' LIMIT ' || p_limites;
            DBMS_OUTPUT.PUT_LINE('   Perfil actualizado: ' || p_perfil);
        END IF;
    END crear_o_alterar;
BEGIN
    -- Función de complejidad provista por Oracle (mín. 9 caracteres,
    -- 2 mayúsculas, 2 minúsculas, 2 dígitos, 2 especiales, distinta en 4
    -- caracteres de la anterior y sin contener el nombre de usuario).
    SELECT COUNT(*)
      INTO v_existe
      FROM dba_objects
     WHERE owner = 'SYS'
       AND object_name = 'ORA12C_STRONG_VERIFY_FUNCTION'
       AND object_type = 'FUNCTION'
       AND status = 'VALID';
    IF v_existe > 0 THEN
        v_funcion := 'ORA12C_STRONG_VERIFY_FUNCTION';
    END IF;
    DBMS_OUTPUT.PUT_LINE('   Función de verificación: ' || v_funcion);

    crear_o_alterar('PF_COMB_PERSONAL',
        'FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1/96 PASSWORD_LIFE_TIME 90 ' ||
        'PASSWORD_GRACE_TIME 7 PASSWORD_REUSE_TIME 365 PASSWORD_REUSE_MAX 12 ' ||
        'PASSWORD_VERIFY_FUNCTION ' || v_funcion || ' ' ||
        'SESSIONS_PER_USER 3 IDLE_TIME 30 CONNECT_TIME 600 INACTIVE_ACCOUNT_TIME 90');

    crear_o_alterar('PF_COMB_SERVICIO',
        'FAILED_LOGIN_ATTEMPTS 10 PASSWORD_LOCK_TIME 1/96 PASSWORD_LIFE_TIME 365 ' ||
        'PASSWORD_GRACE_TIME 30 PASSWORD_REUSE_TIME 365 PASSWORD_REUSE_MAX 12 ' ||
        'PASSWORD_VERIFY_FUNCTION ' || v_funcion || ' ' ||
        'SESSIONS_PER_USER 60');

    -- Endurecimiento del perfil DEFAULT (aplica a cuentas no asignadas).
    -- No se limita la reutilización: el entrypoint de la imagen oficial
    -- vuelve a fijar la clave de PDBADMIN (cuenta bloqueada) en cada
    -- arranque y fallaría con ORA-28007. Control compensatorio: PDBADMIN y
    -- SYSTEM quedan bloqueadas (04_seguridad/03_endurecimiento.sql).
    EXECUTE IMMEDIATE 'ALTER PROFILE DEFAULT LIMIT FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1';
    DBMS_OUTPUT.PUT_LINE('   Perfil DEFAULT endurecido');
END;
/
