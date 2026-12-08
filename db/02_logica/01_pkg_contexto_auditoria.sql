-- =====================================================================
--  02_logica/01_pkg_contexto_auditoria.sql
--  Ejecutar como: COMBUSTIBLE
--  PKG_CONTEXTO : paquete de confianza del contexto CTX_COMBUSTIBLE. La
--    aplicación se conecta con una sola cuenta técnica; este paquete fija en
--    la sesión la identidad del USUARIO FINAL (usuario, rol, estación)
--    leyéndola de la base, para que triggers, vistas enmascaradas y Unified
--    Auditing (CLIENT_IDENTIFIER) sepan quién actúa.
--  PKG_AUDITORIA: registro centralizado en AUDITORIA_OPERACION.
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_CONTEXTO

CREATE OR REPLACE PACKAGE pkg_contexto AUTHID DEFINER AS
    c_contexto CONSTANT VARCHAR2(30) := 'CTX_COMBUSTIBLE';

    PROCEDURE pr_establecer (p_username IN VARCHAR2, p_ip IN VARCHAR2 DEFAULT NULL);
    PROCEDURE pr_limpiar;

    FUNCTION fn_usuario     RETURN VARCHAR2;
    FUNCTION fn_id_usuario  RETURN NUMBER;
    FUNCTION fn_id_persona  RETURN NUMBER;
    FUNCTION fn_rol         RETURN VARCHAR2;
    FUNCTION fn_id_sucursal RETURN NUMBER;
    FUNCTION fn_ip          RETURN VARCHAR2;
    -- 'S' si la sesión puede ver datos personales sin enmascarar
    FUNCTION fn_puede_ver_sensible RETURN VARCHAR2;
    -- Exige alguno de los roles de aplicación (lista separada por comas).
    -- El dueño del esquema (mantenimiento y jobs) queda exceptuado.
    PROCEDURE pr_exigir_rol (p_roles IN VARCHAR2);
    -- Un OPERADOR_ESTACION solo actúa sobre su propia estación
    PROCEDURE pr_exigir_sucursal (p_id_sucursal IN NUMBER);
END pkg_contexto;
/

CREATE OR REPLACE PACKAGE BODY pkg_contexto AS

    PROCEDURE pr_establecer (p_username IN VARCHAR2, p_ip IN VARCHAR2 DEFAULT NULL) IS
        v_user    usuario_sistema.username%TYPE := SUBSTR(LOWER(TRIM(p_username)), 1, 50);
        v_id      usuario_sistema.id_usuario%TYPE;
        v_persona usuario_sistema.id_persona%TYPE;
        v_suc     usuario_sistema.id_sucursal%TYPE;
        v_activo  usuario_sistema.activo%TYPE;
        v_rol     rol.codigo%TYPE;
    BEGIN
        SELECT u.id_usuario, u.id_persona, u.id_sucursal, u.activo, r.codigo
          INTO v_id, v_persona, v_suc, v_activo, v_rol
          FROM usuario_sistema u
          JOIN rol r ON r.id_rol = u.id_rol
         WHERE u.username = v_user;

        IF v_activo <> 1 THEN
            RAISE_APPLICATION_ERROR(-20080, 'La cuenta ' || v_user || ' está inactiva.');
        END IF;

        DBMS_SESSION.SET_CONTEXT(c_contexto, 'USUARIO',     v_user);
        DBMS_SESSION.SET_CONTEXT(c_contexto, 'ID_USUARIO',  TO_CHAR(v_id));
        DBMS_SESSION.SET_CONTEXT(c_contexto, 'ID_PERSONA',  TO_CHAR(v_persona));
        DBMS_SESSION.SET_CONTEXT(c_contexto, 'ROL',         v_rol);
        DBMS_SESSION.SET_CONTEXT(c_contexto, 'ID_SUCURSAL', TO_CHAR(v_suc));
        DBMS_SESSION.SET_CONTEXT(c_contexto, 'IP',          SUBSTR(p_ip, 1, 45));
        DBMS_SESSION.SET_IDENTIFIER(v_user);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20080, 'Usuario de aplicación inexistente: ' || v_user);
    END pr_establecer;

    PROCEDURE pr_limpiar IS
    BEGIN
        DBMS_SESSION.CLEAR_ALL_CONTEXT(c_contexto);
        DBMS_SESSION.CLEAR_IDENTIFIER;
    END pr_limpiar;

    FUNCTION fn_usuario RETURN VARCHAR2 IS
    BEGIN
        RETURN SYS_CONTEXT(c_contexto, 'USUARIO');
    END fn_usuario;

    FUNCTION fn_id_usuario RETURN NUMBER IS
    BEGIN
        RETURN TO_NUMBER(SYS_CONTEXT(c_contexto, 'ID_USUARIO'));
    END fn_id_usuario;

    FUNCTION fn_id_persona RETURN NUMBER IS
    BEGIN
        RETURN TO_NUMBER(SYS_CONTEXT(c_contexto, 'ID_PERSONA'));
    END fn_id_persona;

    FUNCTION fn_rol RETURN VARCHAR2 IS
    BEGIN
        RETURN SYS_CONTEXT(c_contexto, 'ROL');
    END fn_rol;

    FUNCTION fn_id_sucursal RETURN NUMBER IS
    BEGIN
        RETURN TO_NUMBER(SYS_CONTEXT(c_contexto, 'ID_SUCURSAL'));
    END fn_id_sucursal;

    FUNCTION fn_ip RETURN VARCHAR2 IS
    BEGIN
        RETURN NVL(SYS_CONTEXT(c_contexto, 'IP'), SYS_CONTEXT('USERENV', 'IP_ADDRESS'));
    END fn_ip;

    FUNCTION fn_puede_ver_sensible RETURN VARCHAR2 IS
    BEGIN
        IF SYS_CONTEXT('USERENV', 'SESSION_USER') = $$PLSQL_UNIT_OWNER
           OR SYS_CONTEXT(c_contexto, 'ROL') IN ('ADMIN', 'INSPECTOR_ANH') THEN
            RETURN 'S';
        END IF;
        RETURN 'N';
    END fn_puede_ver_sensible;

    PROCEDURE pr_exigir_rol (p_roles IN VARCHAR2) IS
        v_rol VARCHAR2(30) := SYS_CONTEXT(c_contexto, 'ROL');
    BEGIN
        IF SYS_CONTEXT('USERENV', 'SESSION_USER') = $$PLSQL_UNIT_OWNER THEN
            RETURN;
        END IF;
        IF v_rol IS NULL
           OR INSTR(',' || REPLACE(UPPER(p_roles), ' ') || ',', ',' || v_rol || ',') = 0 THEN
            RAISE_APPLICATION_ERROR(-20081,
                'Operación no autorizada para el rol ' || NVL(v_rol, '(sin identificar)') ||
                '. Requiere: ' || p_roles);
        END IF;
    END pr_exigir_rol;

    PROCEDURE pr_exigir_sucursal (p_id_sucursal IN NUMBER) IS
    BEGIN
        IF SYS_CONTEXT(c_contexto, 'ROL') = 'OPERADOR_ESTACION'
           AND NVL(TO_NUMBER(SYS_CONTEXT(c_contexto, 'ID_SUCURSAL')), -1) <> NVL(p_id_sucursal, -2) THEN
            RAISE_APPLICATION_ERROR(-20009, 'El operador solo puede actuar sobre su propia estación.');
        END IF;
    END pr_exigir_sucursal;

END pkg_contexto;
/

PROMPT >> PKG_AUDITORIA

CREATE OR REPLACE PACKAGE pkg_auditoria AUTHID DEFINER AS
    -- Estado de sesión que solo el dueño del esquema puede modificar (el
    -- paquete no se concede a ningún rol):
    g_carga_historica BOOLEAN := FALSE;       -- generador de datos de prueba
    g_motivo          VARCHAR2(255);          -- motivo de la anulación en curso

    -- Registro dentro de la transacción en curso (se confirma con ella)
    PROCEDURE pr_registrar (p_tabla     IN VARCHAR2,
                            p_id        IN VARCHAR2,
                            p_operacion IN VARCHAR2,
                            p_anterior  IN CLOB,
                            p_nuevo     IN CLOB);
    -- Registro autónomo: la evidencia persiste aunque la sentencia se revierta
    PROCEDURE pr_registrar_intento (p_tabla     IN VARCHAR2,
                                    p_id        IN VARCHAR2,
                                    p_operacion IN VARCHAR2,
                                    p_detalle   IN VARCHAR2);
END pkg_auditoria;
/

CREATE OR REPLACE PACKAGE BODY pkg_auditoria AS

    PROCEDURE pr_registrar (p_tabla     IN VARCHAR2,
                            p_id        IN VARCHAR2,
                            p_operacion IN VARCHAR2,
                            p_anterior  IN CLOB,
                            p_nuevo     IN CLOB) IS
    BEGIN
        INSERT INTO auditoria_operacion
              (tabla_afectada, id_registro, operacion, usuario_bd, usuario_app, terminal,
               fecha_hora, valores_anteriores, valores_nuevos)
        VALUES (LOWER(p_tabla), NVL(p_id, '-'), p_operacion,
                -- 'proxy[cuenta]' si se entró por proxy; si no, la cuenta
                -- (en Oracle NULL || texto no es NULL: hace falta el CASE)
                SUBSTR(CASE WHEN SYS_CONTEXT('USERENV', 'PROXY_USER') IS NULL
                            THEN SYS_CONTEXT('USERENV', 'SESSION_USER')
                            ELSE SYS_CONTEXT('USERENV', 'PROXY_USER') || '[' ||
                                 SYS_CONTEXT('USERENV', 'SESSION_USER') || ']'
                       END, 1, 60),
                SUBSTR(NVL(SYS_CONTEXT('CTX_COMBUSTIBLE', 'USUARIO'),
                           SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')), 1, 50),
                SUBSTR(NVL(SYS_CONTEXT('CTX_COMBUSTIBLE', 'IP'),
                           NVL(SYS_CONTEXT('USERENV', 'IP_ADDRESS'), SYS_CONTEXT('USERENV', 'HOST'))), 1, 100),
                SYSTIMESTAMP, p_anterior, p_nuevo);
    END pr_registrar;

    PROCEDURE pr_registrar_intento (p_tabla     IN VARCHAR2,
                                    p_id        IN VARCHAR2,
                                    p_operacion IN VARCHAR2,
                                    p_detalle   IN VARCHAR2) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        v_detalle CLOB;
    BEGIN
        SELECT JSON_OBJECT('intento_bloqueado' VALUE 'S', 'detalle' VALUE p_detalle RETURNING CLOB)
          INTO v_detalle FROM dual;
        pr_registrar(p_tabla, p_id, p_operacion, NULL, v_detalle);
        COMMIT;
    END pr_registrar_intento;

END pkg_auditoria;
/
