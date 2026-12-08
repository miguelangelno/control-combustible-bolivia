-- =====================================================================
--  02_logica/09_pkg_seguridad.sql
--  Ejecutar como: COMBUSTIBLE
--  Seguridad de la APLICACIÓN (cuentas de USUARIO_SISTEMA):
--    * El hash (PBKDF2-SHA256, generado por la capa de negocio) no se expone
--      en vistas: se entrega una cuenta a la vez y solo si está habilitada.
--    * PASSWORD_HASH admite tres formas, sin alterar la tabla:
--        'SIN_CLAVE'        cuenta sembrada, aún sin contraseña
--        'temp:pbkdf2...'   contraseña temporal: debe cambiarse al ingresar
--        'pbkdf2...'        contraseña definitiva
--    * Bloqueo temporal tras N intentos fallidos (anti fuerza bruta).
--    * Todo inicio de sesión (éxito, fallo, bloqueo, cierre) queda en la
--      bitácora AUDITORIA_OPERACION con transacción autónoma: la evidencia
--      persiste aunque la transacción del llamador se revierta.
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_SEGURIDAD

CREATE OR REPLACE PACKAGE pkg_seguridad AUTHID DEFINER AS
    c_max_intentos    CONSTANT PLS_INTEGER := 5;
    c_minutos_bloqueo CONSTANT PLS_INTEGER := 15;

    -- Paso 1 del login. p_estado: OK | INEXISTENTE | BLOQUEADA | INACTIVA | SIN_CLAVE
    PROCEDURE pr_obtener_credencial (p_username        IN  VARCHAR2,
                                     p_ip              IN  VARCHAR2,
                                     p_agente          IN  VARCHAR2,
                                     p_id_usuario      OUT NUMBER,
                                     p_password_hash   OUT VARCHAR2,
                                     p_estado          OUT VARCHAR2,
                                     p_bloqueado_hasta OUT TIMESTAMP);
    -- Paso 2 (resultado de verificar el hash en la capa de negocio)
    PROCEDURE pr_login_exitoso (p_id_usuario IN NUMBER, p_ip IN VARCHAR2, p_agente IN VARCHAR2);
    PROCEDURE pr_login_fallido (p_id_usuario IN NUMBER, p_ip IN VARCHAR2, p_agente IN VARCHAR2,
                                p_bloqueada  OUT VARCHAR2);
    PROCEDURE pr_logout        (p_id_usuario IN NUMBER, p_ip IN VARCHAR2, p_agente IN VARCHAR2);

    -- Administración de cuentas (rol ADMIN). El hash recibido queda temporal.
    PROCEDURE pr_crear_usuario (p_username IN VARCHAR2, p_id_persona IN NUMBER, p_rol IN VARCHAR2,
                                p_id_sucursal IN NUMBER, p_password_hash IN VARCHAR2, p_id_usuario OUT NUMBER);
    PROCEDURE pr_actualizar_usuario (p_id_usuario IN NUMBER, p_rol IN VARCHAR2, p_id_sucursal IN NUMBER,
                                     p_activo IN NUMBER);
    PROCEDURE pr_restablecer_clave (p_id_usuario IN NUMBER, p_password_hash IN VARCHAR2);
    PROCEDURE pr_desbloquear       (p_id_usuario IN NUMBER);

    -- Cambio de la propia contraseña (usuario fijado en el contexto)
    PROCEDURE pr_cambiar_clave_propia (p_hash_actual_verificado IN VARCHAR2, p_password_hash_nuevo IN VARCHAR2);
    -- Contraseña inicial de las cuentas sembradas ('SIN_CLAVE' solamente)
    PROCEDURE pr_inicializar_clave (p_username IN VARCHAR2, p_password_hash IN VARCHAR2);
END pkg_seguridad;
/

CREATE OR REPLACE PACKAGE BODY pkg_seguridad AS

    PROCEDURE validar_hash (p_hash IN VARCHAR2) IS
    BEGIN
        IF p_hash IS NULL
           OR NOT REGEXP_LIKE(p_hash, '^pbkdf2_sha256\$[0-9]{6,7}\$[A-Za-z0-9+/=_-]{16,}\$[A-Za-z0-9+/=_-]{32,}$') THEN
            RAISE_APPLICATION_ERROR(-20082, 'Formato de hash de contraseña no admitido.');
        END IF;
    END validar_hash;

    PROCEDURE evento (p_id_usuario IN NUMBER, p_username IN VARCHAR2, p_evento IN VARCHAR2,
                      p_ip IN VARCHAR2, p_agente IN VARCHAR2, p_detalle IN VARCHAR2 DEFAULT NULL) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        v_json CLOB;
        v_user VARCHAR2(50) := SUBSTR(NVL(LOWER(TRIM(p_username)), '(vacío)'), 1, 50);
    BEGIN
        SELECT JSON_OBJECT('evento' VALUE p_evento, 'username' VALUE v_user, 'detalle' VALUE p_detalle,
                           'agente' VALUE SUBSTR(p_agente, 1, 250) RETURNING CLOB)
          INTO v_json FROM dual;
        INSERT INTO auditoria_operacion (tabla_afectada, id_registro, operacion, usuario_bd, usuario_app,
                                         terminal, valores_nuevos)
        VALUES ('usuario_sistema', NVL(TO_CHAR(p_id_usuario), '-'), 'UPDATE',
                SYS_CONTEXT('USERENV', 'SESSION_USER'), v_user, SUBSTR(p_ip, 1, 100), v_json);
        COMMIT;
    END evento;

    FUNCTION username_de (p_id_usuario IN NUMBER) RETURN VARCHAR2 IS
        v_user usuario_sistema.username%TYPE;
    BEGIN
        SELECT username INTO v_user FROM usuario_sistema WHERE id_usuario = p_id_usuario;
        RETURN v_user;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20083, 'La cuenta ' || p_id_usuario || ' no existe.');
    END username_de;

    FUNCTION buscar_rol (p_codigo IN VARCHAR2) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT id_rol INTO v_id FROM rol WHERE codigo = UPPER(TRIM(p_codigo));
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20083, 'El rol ' || p_codigo || ' no existe.');
    END buscar_rol;

    PROCEDURE pr_obtener_credencial (p_username IN VARCHAR2, p_ip IN VARCHAR2, p_agente IN VARCHAR2,
                                     p_id_usuario OUT NUMBER, p_password_hash OUT VARCHAR2,
                                     p_estado OUT VARCHAR2, p_bloqueado_hasta OUT TIMESTAMP) IS
        v_user   usuario_sistema.username%TYPE := SUBSTR(LOWER(TRIM(p_username)), 1, 50);
        v_hash   usuario_sistema.password_hash%TYPE;
        v_activo usuario_sistema.activo%TYPE;
    BEGIN
        p_password_hash := NULL;
        SELECT id_usuario, password_hash, activo, bloqueado_hasta
          INTO p_id_usuario, v_hash, v_activo, p_bloqueado_hasta
          FROM usuario_sistema
         WHERE username = v_user;
        IF v_activo <> 1 THEN
            p_estado := 'INACTIVA';
            evento(p_id_usuario, v_user, 'CUENTA_INACTIVA', p_ip, p_agente);
        ELSIF p_bloqueado_hasta > CAST(SYSTIMESTAMP AS TIMESTAMP) THEN
            p_estado := 'BLOQUEADA';
            evento(p_id_usuario, v_user, 'CUENTA_BLOQUEADA', p_ip, p_agente,
                   'Bloqueada hasta ' || TO_CHAR(p_bloqueado_hasta, 'DD/MM/YYYY HH24:MI'));
        ELSIF v_hash = 'SIN_CLAVE' THEN
            p_estado := 'SIN_CLAVE';
            evento(p_id_usuario, v_user, 'CUENTA_INACTIVA', p_ip, p_agente, 'Contraseña no inicializada');
        ELSE
            p_estado := 'OK';
            p_password_hash := v_hash;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_id_usuario := NULL;
            p_estado     := 'INEXISTENTE';
            evento(NULL, NVL(v_user, p_username), 'USUARIO_INEXISTENTE', p_ip, p_agente);
    END pr_obtener_credencial;

    PROCEDURE pr_login_exitoso (p_id_usuario IN NUMBER, p_ip IN VARCHAR2, p_agente IN VARCHAR2) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        v_user usuario_sistema.username%TYPE := username_de(p_id_usuario);
    BEGIN
        UPDATE usuario_sistema
           SET intentos_fallidos = 0, bloqueado_hasta = NULL, ultimo_acceso = SYSTIMESTAMP
         WHERE id_usuario = p_id_usuario;
        COMMIT;
        evento(p_id_usuario, v_user, 'EXITO', p_ip, p_agente);
    END pr_login_exitoso;

    PROCEDURE pr_login_fallido (p_id_usuario IN NUMBER, p_ip IN VARCHAR2, p_agente IN VARCHAR2,
                                p_bloqueada OUT VARCHAR2) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        v_user     usuario_sistema.username%TYPE := username_de(p_id_usuario);
        v_intentos usuario_sistema.intentos_fallidos%TYPE;
    BEGIN
        UPDATE usuario_sistema
           SET intentos_fallidos = LEAST(intentos_fallidos + 1, 99)
         WHERE id_usuario = p_id_usuario
        RETURNING intentos_fallidos INTO v_intentos;
        p_bloqueada := 'N';
        IF v_intentos >= c_max_intentos THEN
            UPDATE usuario_sistema
               SET bloqueado_hasta = SYSTIMESTAMP + NUMTODSINTERVAL(c_minutos_bloqueo, 'MINUTE'),
                   intentos_fallidos = 0
             WHERE id_usuario = p_id_usuario;
            p_bloqueada := 'S';
        END IF;
        COMMIT;
        evento(p_id_usuario, v_user, 'FALLO_CLAVE', p_ip, p_agente,
               CASE WHEN p_bloqueada = 'S' THEN 'Intento ' || v_intentos || ': cuenta bloqueada ' || c_minutos_bloqueo || ' min'
                    ELSE 'Intento ' || v_intentos || ' de ' || c_max_intentos END);
    END pr_login_fallido;

    PROCEDURE pr_logout (p_id_usuario IN NUMBER, p_ip IN VARCHAR2, p_agente IN VARCHAR2) IS
    BEGIN
        evento(p_id_usuario, username_de(p_id_usuario), 'CIERRE_SESION', p_ip, p_agente);
    END pr_logout;

    PROCEDURE pr_crear_usuario (p_username IN VARCHAR2, p_id_persona IN NUMBER, p_rol IN VARCHAR2,
                                p_id_sucursal IN NUMBER, p_password_hash IN VARCHAR2, p_id_usuario OUT NUMBER) IS
        v_rol    VARCHAR2(30) := UPPER(TRIM(p_rol));
        v_id_rol NUMBER;
        v_n      NUMBER;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        validar_hash(p_password_hash);
        SELECT COUNT(*) INTO v_n FROM persona WHERE id_persona = p_id_persona AND activa = 1;
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20073, 'No existe la persona activa ' || p_id_persona || '.');
        END IF;
        v_id_rol := buscar_rol(v_rol);
        INSERT INTO usuario_sistema (id_persona, id_rol, id_sucursal, username, password_hash)
        VALUES (p_id_persona, v_id_rol, CASE WHEN v_rol = 'OPERADOR_ESTACION' THEN p_id_sucursal END,
                p_username, 'temp:' || p_password_hash)
        RETURNING id_usuario INTO p_id_usuario;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK TO sp;
            RAISE_APPLICATION_ERROR(-20084, 'El nombre de usuario ya existe o la persona ya tiene una cuenta.');
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_crear_usuario;

    PROCEDURE pr_actualizar_usuario (p_id_usuario IN NUMBER, p_rol IN VARCHAR2, p_id_sucursal IN NUMBER,
                                     p_activo IN NUMBER) IS
        v_rol    VARCHAR2(30) := UPPER(TRIM(p_rol));
        v_actual VARCHAR2(30);
        v_id_rol NUMBER;
        v_n      NUMBER;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        BEGIN
            SELECT r.codigo INTO v_actual FROM usuario_sistema u JOIN rol r ON r.id_rol = u.id_rol
             WHERE u.id_usuario = p_id_usuario;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20083, 'La cuenta ' || p_id_usuario || ' no existe.');
        END;
        IF p_id_usuario = pkg_contexto.fn_id_usuario AND (v_rol <> v_actual OR p_activo = 0) THEN
            RAISE_APPLICATION_ERROR(-20085, 'Un administrador no puede quitarse su propio rol ni desactivar su cuenta.');
        END IF;
        IF v_actual = 'ADMIN' AND (v_rol <> 'ADMIN' OR p_activo = 0) THEN
            SELECT COUNT(*) INTO v_n FROM usuario_sistema u JOIN rol r ON r.id_rol = u.id_rol
             WHERE r.codigo = 'ADMIN' AND u.activo = 1 AND u.id_usuario <> p_id_usuario;
            IF v_n = 0 THEN
                RAISE_APPLICATION_ERROR(-20086, 'Debe quedar al menos un administrador activo.');
            END IF;
        END IF;
        v_id_rol := buscar_rol(v_rol);
        UPDATE usuario_sistema
           SET id_rol = v_id_rol,
               id_sucursal = CASE WHEN v_rol = 'OPERADOR_ESTACION' THEN p_id_sucursal END,
               activo = NVL(p_activo, activo)
         WHERE id_usuario = p_id_usuario;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_actualizar_usuario;

    PROCEDURE pr_restablecer_clave (p_id_usuario IN NUMBER, p_password_hash IN VARCHAR2) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        validar_hash(p_password_hash);
        UPDATE usuario_sistema
           SET password_hash = 'temp:' || p_password_hash, intentos_fallidos = 0, bloqueado_hasta = NULL
         WHERE id_usuario = p_id_usuario;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20083, 'La cuenta ' || p_id_usuario || ' no existe.');
        END IF;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_restablecer_clave;

    PROCEDURE pr_desbloquear (p_id_usuario IN NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        UPDATE usuario_sistema SET intentos_fallidos = 0, bloqueado_hasta = NULL WHERE id_usuario = p_id_usuario;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20083, 'La cuenta ' || p_id_usuario || ' no existe.');
        END IF;
        COMMIT;
        evento(p_id_usuario, username_de(p_id_usuario), 'DESBLOQUEO', pkg_contexto.fn_ip, NULL,
               'Desbloqueada por ' || pkg_contexto.fn_usuario);
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_desbloquear;

    -- La capa de negocio verifica la contraseña actual y envía el hash vigente
    -- que verificó: una sesión robada no basta para cambiar la contraseña.
    PROCEDURE pr_cambiar_clave_propia (p_hash_actual_verificado IN VARCHAR2, p_password_hash_nuevo IN VARCHAR2) IS
        v_id   NUMBER := pkg_contexto.fn_id_usuario;
        v_hash usuario_sistema.password_hash%TYPE;
    BEGIN
        SAVEPOINT sp;
        IF v_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20081, 'No hay un usuario autenticado en la sesión.');
        END IF;
        validar_hash(p_password_hash_nuevo);
        SELECT password_hash INTO v_hash FROM usuario_sistema WHERE id_usuario = v_id FOR UPDATE;
        IF v_hash = 'SIN_CLAVE' OR v_hash <> p_hash_actual_verificado THEN
            RAISE_APPLICATION_ERROR(-20087, 'La contraseña actual no es válida.');
        END IF;
        UPDATE usuario_sistema SET password_hash = p_password_hash_nuevo WHERE id_usuario = v_id;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_cambiar_clave_propia;

    PROCEDURE pr_inicializar_clave (p_username IN VARCHAR2, p_password_hash IN VARCHAR2) IS
    BEGIN
        SAVEPOINT sp;
        validar_hash(p_password_hash);
        UPDATE usuario_sistema SET password_hash = 'temp:' || p_password_hash
         WHERE username = LOWER(TRIM(p_username)) AND password_hash = 'SIN_CLAVE';
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20088, 'La cuenta no existe o ya tiene contraseña: use el restablecimiento.');
        END IF;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_inicializar_clave;

END pkg_seguridad;
/
