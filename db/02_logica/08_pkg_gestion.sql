-- =====================================================================
--  02_logica/08_pkg_gestion.sql
--  Ejecutar como: COMBUSTIBLE
--  API de administración de maestros, subvenciones, parámetros, reclamos e
--  inspecciones.
--    * Autorización por rol de aplicación (PKG_CONTEXTO.PR_EXIGIR_ROL).
--    * Transacción propia por procedimiento (SAVEPOINT + COMMIT).
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_GESTION

CREATE OR REPLACE PACKAGE pkg_gestion AUTHID DEFINER AS
    PROCEDURE pr_guardar_persona (p_id_persona IN OUT NUMBER, p_ci IN VARCHAR2, p_nombres IN VARCHAR2,
                                  p_apellidos IN VARCHAR2, p_fecha_nacimiento IN DATE, p_telefono IN VARCHAR2,
                                  p_correo IN VARCHAR2, p_activa IN NUMBER);
    -- Plantilla biométrica SINTÉTICA generada en la base (no se capturan huellas reales)
    PROCEDURE pr_registrar_huella (p_id_persona IN NUMBER, p_dedo IN VARCHAR2, p_id_huella OUT NUMBER);
    PROCEDURE pr_estado_huella (p_id_huella IN NUMBER, p_activa IN NUMBER);

    PROCEDURE pr_guardar_vehiculo (p_id_vehiculo IN OUT NUMBER, p_id_modelo IN NUMBER, p_id_persona IN NUMBER,
                                   p_placa IN VARCHAR2, p_nro_chasis IN VARCHAR2, p_color IN VARCHAR2,
                                   p_activo IN NUMBER);

    -- Cupo subvencionado: p_litros NULL = valor de la regla LITROS_SUBVENCION
    PROCEDURE pr_asignar_subvencion (p_id_vehiculo IN NUMBER, p_id_persona IN NUMBER, p_periodo_inicio IN DATE,
                                     p_periodo_fin IN DATE, p_litros IN NUMBER, p_id_subvencion OUT NUMBER);
    PROCEDURE pr_estado_subvencion (p_id_subvencion IN NUMBER, p_estado IN VARCHAR2);
    -- Genera el cupo del mes a todos los vehículos activos que no lo tengan
    PROCEDURE pr_generar_subvenciones (p_mes IN DATE, p_creadas OUT NUMBER);
    PROCEDURE pr_generar_subvenciones_job;

    PROCEDURE pr_guardar_sucursal (p_id_sucursal IN OUT NUMBER, p_id_localidad IN NUMBER, p_codigo_anh IN VARCHAR2,
                                   p_nombre IN VARCHAR2, p_empresa IN VARCHAR2, p_zona IN VARCHAR2,
                                   p_direccion IN VARCHAR2, p_latitud IN NUMBER, p_longitud IN NUMBER,
                                   p_activa IN NUMBER);
    PROCEDURE pr_guardar_surtidor (p_id_surtidor IN OUT NUMBER, p_id_sucursal IN NUMBER, p_numero IN NUMBER,
                                   p_tipo IN VARCHAR2, p_activo IN NUMBER);
    PROCEDURE pr_guardar_tanque (p_id_tanque IN OUT NUMBER, p_id_sucursal IN NUMBER, p_tipo IN VARCHAR2,
                                 p_capacidad IN NUMBER, p_stock_inicial IN NUMBER, p_activo IN NUMBER);

    -- Reglas versionadas: cierra la vigencia actual y abre una nueva
    PROCEDURE pr_nueva_regla (p_codigo IN VARCHAR2, p_tipo IN VARCHAR2, p_valor IN NUMBER,
                              p_descripcion IN VARCHAR2, p_id_regla OUT NUMBER);
    PROCEDURE pr_activar_regla (p_id_regla IN NUMBER, p_activa IN NUMBER);
    PROCEDURE pr_actualizar_precio (p_tipo IN VARCHAR2, p_tipo_precio IN VARCHAR2, p_precio IN NUMBER,
                                    p_desde IN TIMESTAMP, p_id_precio OUT NUMBER);

    PROCEDURE pr_registrar_reclamo (p_id_sucursal IN NUMBER, p_id_despacho IN NUMBER, p_ci IN VARCHAR2,
                                    p_placa IN VARCHAR2, p_descripcion IN VARCHAR2, p_id_reclamo OUT NUMBER);
    PROCEDURE pr_estado_reclamo (p_id_reclamo IN NUMBER, p_estado IN VARCHAR2);

    PROCEDURE pr_registrar_inspeccion (p_id_sucursal IN NUMBER, p_inspector IN VARCHAR2, p_fecha_hora IN TIMESTAMP,
                                       p_resultado IN VARCHAR2, p_observaciones IN CLOB, p_id_inspeccion OUT NUMBER);
    PROCEDURE pr_guardar_planta (p_id_planta IN OUT NUMBER, p_nombre IN VARCHAR2, p_ubicacion IN VARCHAR2);
END pkg_gestion;
/

CREATE OR REPLACE PACKAGE BODY pkg_gestion AS

    PROCEDURE no_existe (p_entidad IN VARCHAR2, p_id IN NUMBER) IS
    BEGIN
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20073, 'No existe ' || p_entidad || ' ' || p_id || '.');
        END IF;
    END no_existe;

    PROCEDURE duplicado IS
    BEGIN
        RAISE_APPLICATION_ERROR(-20072, 'Ya existe un registro con esos datos únicos (CI, placa, chasis, código, número o periodo).');
    END duplicado;

    PROCEDURE pr_guardar_persona (p_id_persona IN OUT NUMBER, p_ci IN VARCHAR2, p_nombres IN VARCHAR2,
                                  p_apellidos IN VARCHAR2, p_fecha_nacimiento IN DATE, p_telefono IN VARCHAR2,
                                  p_correo IN VARCHAR2, p_activa IN NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF p_id_persona IS NULL THEN
            INSERT INTO persona (ci, nombres, apellidos, fecha_nacimiento, telefono, correo, activa)
            VALUES (p_ci, p_nombres, p_apellidos, p_fecha_nacimiento, p_telefono, p_correo, NVL(p_activa, 1))
            RETURNING id_persona INTO p_id_persona;
        ELSE
            UPDATE persona
               SET ci = p_ci, nombres = p_nombres, apellidos = p_apellidos, fecha_nacimiento = p_fecha_nacimiento,
                   telefono = p_telefono, correo = p_correo, activa = NVL(p_activa, activa)
             WHERE id_persona = p_id_persona;
            no_existe('la persona', p_id_persona);
        END IF;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_guardar_persona;

    PROCEDURE pr_registrar_huella (p_id_persona IN NUMBER, p_dedo IN VARCHAR2, p_id_huella OUT NUMBER) IS
        v_n NUMBER;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        SELECT COUNT(*) INTO v_n FROM persona WHERE id_persona = p_id_persona AND activa = 1;
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20073, 'No existe la persona activa ' || p_id_persona || '.');
        END IF;
        INSERT INTO huella_digital (id_persona, dedo, plantilla_cifrada)
        VALUES (p_id_persona, UPPER(p_dedo), TO_BLOB(STANDARD_HASH(SYS_GUID(), 'SHA512')))
        RETURNING id_huella INTO p_id_huella;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK TO sp;
            RAISE_APPLICATION_ERROR(-20072, 'Esa persona ya tiene registrado ese dedo.');
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_registrar_huella;

    PROCEDURE pr_estado_huella (p_id_huella IN NUMBER, p_activa IN NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        UPDATE huella_digital SET activa = p_activa WHERE id_huella = p_id_huella;
        no_existe('la huella', p_id_huella);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_estado_huella;

    PROCEDURE pr_guardar_vehiculo (p_id_vehiculo IN OUT NUMBER, p_id_modelo IN NUMBER, p_id_persona IN NUMBER,
                                   p_placa IN VARCHAR2, p_nro_chasis IN VARCHAR2, p_color IN VARCHAR2,
                                   p_activo IN NUMBER) IS
        v_n NUMBER;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        SELECT COUNT(*) INTO v_n FROM persona WHERE id_persona = p_id_persona AND activa = 1;
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20075, 'El propietario indicado no existe o está inactivo.');
        END IF;
        IF p_id_vehiculo IS NULL THEN
            INSERT INTO vehiculo (id_modelo, id_persona, placa, codigo_rfid, nro_chasis, color, activo)
            VALUES (p_id_modelo, p_id_persona, p_placa, 'RFID-' || RAWTOHEX(SYS_GUID()), p_nro_chasis,
                    p_color, NVL(p_activo, 1))
            RETURNING id_vehiculo INTO p_id_vehiculo;
        ELSE
            UPDATE vehiculo
               SET id_modelo = p_id_modelo, id_persona = p_id_persona, placa = p_placa,
                   nro_chasis = p_nro_chasis, color = p_color, activo = NVL(p_activo, activo)
             WHERE id_vehiculo = p_id_vehiculo;
            no_existe('el vehículo', p_id_vehiculo);
        END IF;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_guardar_vehiculo;

    PROCEDURE pr_asignar_subvencion (p_id_vehiculo IN NUMBER, p_id_persona IN NUMBER, p_periodo_inicio IN DATE,
                                     p_periodo_fin IN DATE, p_litros IN NUMBER, p_id_subvencion OUT NUMBER) IS
        v_tipo  VARCHAR2(10);
        v_regla NUMBER;
        v_lit   NUMBER := p_litros;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        BEGIN
            SELECT m.tipo_combustible INTO v_tipo
              FROM vehiculo v JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
             WHERE v.id_vehiculo = p_id_vehiculo;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20073, 'No existe el vehículo ' || p_id_vehiculo || '.');
        END;
        v_regla := fn_id_regla('LITROS_SUBVENCION', v_tipo, CAST(p_periodo_inicio AS TIMESTAMP) + INTERVAL '1' DAY);
        IF v_lit IS NULL THEN
            IF v_regla IS NULL THEN
                RAISE_APPLICATION_ERROR(-20024, 'No hay regla LITROS_SUBVENCION vigente para ' || v_tipo || '.');
            END IF;
            SELECT valor_numerico INTO v_lit FROM regla_negocio WHERE id_regla = v_regla;
        END IF;
        INSERT INTO subvencion_vehiculo (id_persona, id_vehiculo, id_regla, periodo_inicio, periodo_fin, litros_asignados)
        VALUES (p_id_persona, p_id_vehiculo, v_regla, TRUNC(p_periodo_inicio), TRUNC(p_periodo_fin), v_lit)
        RETURNING id_subvencion INTO p_id_subvencion;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            ROLLBACK TO sp;
            RAISE_APPLICATION_ERROR(-20072, 'El vehículo ya tiene subvención con ese inicio de periodo.');
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_asignar_subvencion;

    PROCEDURE pr_estado_subvencion (p_id_subvencion IN NUMBER, p_estado IN VARCHAR2) IS
        v_actual subvencion_vehiculo.estado%TYPE;
        v_nuevo  subvencion_vehiculo.estado%TYPE := UPPER(TRIM(p_estado));
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        BEGIN
            SELECT estado INTO v_actual FROM subvencion_vehiculo WHERE id_subvencion = p_id_subvencion FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20073, 'No existe la subvención ' || p_id_subvencion || '.');
        END;
        IF NOT ((v_actual IN ('VIGENTE', 'AGOTADA') AND v_nuevo IN ('SUSPENDIDA', 'BAJA'))
             OR (v_actual = 'SUSPENDIDA' AND v_nuevo IN ('VIGENTE', 'BAJA'))) THEN
            RAISE_APPLICATION_ERROR(-20079, 'Transición de subvención no permitida: ' || v_actual || ' -> ' || v_nuevo || '.');
        END IF;
        UPDATE subvencion_vehiculo
           SET estado = CASE WHEN v_nuevo = 'VIGENTE' AND litros_consumidos >= litros_asignados THEN 'AGOTADA' ELSE v_nuevo END
         WHERE id_subvencion = p_id_subvencion;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_estado_subvencion;

    PROCEDURE generar (p_mes IN DATE, p_creadas OUT NUMBER) IS
        v_ini DATE := TRUNC(p_mes, 'MM');
    BEGIN
        INSERT INTO subvencion_vehiculo (id_persona, id_vehiculo, id_regla, periodo_inicio, periodo_fin, litros_asignados)
        SELECT v.id_persona, v.id_vehiculo, r.id_regla, v_ini, LAST_DAY(v_ini), r.valor_numerico
          FROM vehiculo v
          JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
          JOIN persona p         ON p.id_persona = v.id_persona AND p.activa = 1
          JOIN regla_negocio r   ON r.id_regla = fn_id_regla('LITROS_SUBVENCION', m.tipo_combustible,
                                                             CAST(v_ini AS TIMESTAMP) + INTERVAL '1' DAY)
         WHERE v.activo = 1
           AND NOT EXISTS (SELECT 1 FROM subvencion_vehiculo s
                            WHERE s.id_vehiculo = v.id_vehiculo AND s.periodo_inicio = v_ini);
        p_creadas := SQL%ROWCOUNT;
    END generar;

    PROCEDURE pr_generar_subvenciones (p_mes IN DATE, p_creadas OUT NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF TRUNC(p_mes, 'MM') < TRUNC(SYSDATE, 'MM') OR TRUNC(p_mes, 'MM') > ADD_MONTHS(TRUNC(SYSDATE, 'MM'), 1) THEN
            RAISE_APPLICATION_ERROR(-20068, 'Solo se genera el cupo del mes en curso o del siguiente.');
        END IF;
        generar(p_mes, p_creadas);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_generar_subvenciones;

    PROCEDURE pr_generar_subvenciones_job IS
        v_n NUMBER;
    BEGIN
        generar(SYSDATE, v_n);
        COMMIT;
    END pr_generar_subvenciones_job;

    PROCEDURE pr_guardar_sucursal (p_id_sucursal IN OUT NUMBER, p_id_localidad IN NUMBER, p_codigo_anh IN VARCHAR2,
                                   p_nombre IN VARCHAR2, p_empresa IN VARCHAR2, p_zona IN VARCHAR2,
                                   p_direccion IN VARCHAR2, p_latitud IN NUMBER, p_longitud IN NUMBER,
                                   p_activa IN NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF p_id_sucursal IS NULL THEN
            INSERT INTO sucursal (id_localidad, codigo_anh, nombre, empresa, zona, direccion, latitud, longitud, activa)
            VALUES (p_id_localidad, p_codigo_anh, TRIM(p_nombre), TRIM(p_empresa), TRIM(p_zona), TRIM(p_direccion),
                    p_latitud, p_longitud, NVL(p_activa, 1))
            RETURNING id_sucursal INTO p_id_sucursal;
        ELSE
            UPDATE sucursal
               SET id_localidad = p_id_localidad, codigo_anh = p_codigo_anh, nombre = TRIM(p_nombre),
                   empresa = TRIM(p_empresa), zona = TRIM(p_zona), direccion = TRIM(p_direccion),
                   latitud = p_latitud, longitud = p_longitud, activa = NVL(p_activa, activa)
             WHERE id_sucursal = p_id_sucursal;
            no_existe('la estación', p_id_sucursal);
        END IF;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_guardar_sucursal;

    PROCEDURE pr_guardar_surtidor (p_id_surtidor IN OUT NUMBER, p_id_sucursal IN NUMBER, p_numero IN NUMBER,
                                   p_tipo IN VARCHAR2, p_activo IN NUMBER) IS
        v_n NUMBER;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        SELECT COUNT(*) INTO v_n FROM tanque_estacion
         WHERE id_sucursal = p_id_sucursal AND tipo_combustible = UPPER(p_tipo);
        IF v_n = 0 THEN
            RAISE_APPLICATION_ERROR(-20005, 'Primero registre el tanque de ' || p_tipo || ' de la estación.');
        END IF;
        IF p_id_surtidor IS NULL THEN
            INSERT INTO surtidor (id_sucursal, numero, tipo_combustible, activo)
            VALUES (p_id_sucursal, p_numero, UPPER(p_tipo), NVL(p_activo, 1))
            RETURNING id_surtidor INTO p_id_surtidor;
        ELSE
            -- El combustible de un surtidor con historial no cambia: alteraría las cargas pasadas
            SELECT COUNT(*) INTO v_n FROM transaccion_carga c
              JOIN surtidor s ON s.id_surtidor = c.id_surtidor
             WHERE s.id_surtidor = p_id_surtidor AND (s.tipo_combustible <> UPPER(p_tipo) OR s.id_sucursal <> p_id_sucursal)
               AND ROWNUM = 1;
            IF v_n > 0 THEN
                RAISE_APPLICATION_ERROR(-20076, 'El surtidor tiene cargas registradas: no cambia de estación ni de combustible.');
            END IF;
            UPDATE surtidor SET id_sucursal = p_id_sucursal, numero = p_numero, tipo_combustible = UPPER(p_tipo),
                                activo = NVL(p_activo, activo)
             WHERE id_surtidor = p_id_surtidor;
            no_existe('el surtidor', p_id_surtidor);
        END IF;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_guardar_surtidor;

    PROCEDURE pr_guardar_tanque (p_id_tanque IN OUT NUMBER, p_id_sucursal IN NUMBER, p_tipo IN VARCHAR2,
                                 p_capacidad IN NUMBER, p_stock_inicial IN NUMBER, p_activo IN NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF p_id_tanque IS NULL THEN
            INSERT INTO tanque_estacion (id_sucursal, tipo_combustible, capacidad_litros, stock_inicial_litros,
                                         fecha_stock_inicial, activo)
            VALUES (p_id_sucursal, UPPER(p_tipo), p_capacidad, p_stock_inicial, SYSTIMESTAMP, NVL(p_activo, 1))
            RETURNING id_tanque INTO p_id_tanque;
        ELSE
            -- La existencia inicial y su fecha son la base del saldo: no se reescriben
            UPDATE tanque_estacion
               SET capacidad_litros = p_capacidad, activo = NVL(p_activo, activo)
             WHERE id_tanque = p_id_tanque;
            no_existe('el tanque', p_id_tanque);
        END IF;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_guardar_tanque;

    PROCEDURE pr_nueva_regla (p_codigo IN VARCHAR2, p_tipo IN VARCHAR2, p_valor IN NUMBER,
                              p_descripcion IN VARCHAR2, p_id_regla OUT NUMBER) IS
        v_codigo regla_negocio.codigo%TYPE := UPPER(TRIM(p_codigo));
        v_tipo   regla_negocio.tipo_combustible%TYPE := UPPER(TRIM(p_tipo));
        v_desc   regla_negocio.descripcion%TYPE := TRIM(p_descripcion);
        v_ahora  TIMESTAMP := SYSTIMESTAMP;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF v_desc IS NULL THEN
            BEGIN
                SELECT descripcion INTO v_desc FROM regla_negocio
                 WHERE codigo = v_codigo ORDER BY vigente_desde DESC FETCH FIRST 1 ROW ONLY;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    RAISE_APPLICATION_ERROR(-20024, 'Indique la descripción de la regla nueva.');
            END;
        END IF;
        UPDATE regla_negocio
           SET vigente_hasta = v_ahora
         WHERE codigo = v_codigo AND NVL(tipo_combustible, '*') = NVL(v_tipo, '*')
           AND activa = 1 AND (vigente_hasta IS NULL OR vigente_hasta > v_ahora) AND vigente_desde < v_ahora;
        INSERT INTO regla_negocio (codigo, descripcion, tipo_combustible, valor_numerico, vigente_desde)
        VALUES (v_codigo, v_desc, v_tipo, p_valor, v_ahora)
        RETURNING id_regla INTO p_id_regla;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_nueva_regla;

    PROCEDURE pr_activar_regla (p_id_regla IN NUMBER, p_activa IN NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        UPDATE regla_negocio SET activa = p_activa WHERE id_regla = p_id_regla;
        no_existe('la regla', p_id_regla);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_activar_regla;

    PROCEDURE pr_actualizar_precio (p_tipo IN VARCHAR2, p_tipo_precio IN VARCHAR2, p_precio IN NUMBER,
                                    p_desde IN TIMESTAMP, p_id_precio OUT NUMBER) IS
        v_desde TIMESTAMP := NVL(p_desde, SYSTIMESTAMP);
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF NVL(p_precio, 0) <= 0 THEN
            RAISE_APPLICATION_ERROR(-20012, 'El precio debe ser mayor a cero.');
        END IF;
        IF v_desde < CAST(SYSDATE - 5/1440 AS TIMESTAMP) THEN
            RAISE_APPLICATION_ERROR(-20012, 'No se registran precios con vigencia retroactiva.');
        END IF;
        UPDATE precio_combustible
           SET vigente_hasta = v_desde
         WHERE tipo_combustible = UPPER(p_tipo) AND tipo_precio = UPPER(p_tipo_precio)
           AND vigente_desde < v_desde AND (vigente_hasta IS NULL OR vigente_hasta > v_desde);
        INSERT INTO precio_combustible (tipo_combustible, tipo_precio, precio_unidad, vigente_desde)
        VALUES (UPPER(p_tipo), UPPER(p_tipo_precio), p_precio, v_desde)
        RETURNING id_precio INTO p_id_precio;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_actualizar_precio;

    PROCEDURE pr_registrar_reclamo (p_id_sucursal IN NUMBER, p_id_despacho IN NUMBER, p_ci IN VARCHAR2,
                                    p_placa IN VARCHAR2, p_descripcion IN VARCHAR2, p_id_reclamo OUT NUMBER) IS
        v_persona NUMBER;
        v_veh     NUMBER;
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN,OPERADOR_ESTACION,INSPECTOR_ANH');
        pkg_contexto.pr_exigir_sucursal(p_id_sucursal);
        IF NVL(LENGTH(TRIM(p_descripcion)), 0) < 10 THEN
            RAISE_APPLICATION_ERROR(-20074, 'Describa el reclamo (mínimo 10 caracteres).');
        END IF;
        IF p_ci IS NOT NULL THEN
            BEGIN
                SELECT id_persona INTO v_persona FROM persona WHERE ci = UPPER(TRIM(p_ci));
            EXCEPTION
                WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20013, 'No existe una persona con cédula ' || p_ci || '.');
            END;
        END IF;
        IF p_placa IS NOT NULL THEN
            BEGIN
                SELECT id_vehiculo INTO v_veh FROM vehiculo WHERE placa = UPPER(REPLACE(TRIM(p_placa), ' '));
            EXCEPTION
                WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20001, 'No existe un vehículo con placa ' || p_placa || '.');
            END;
        END IF;
        INSERT INTO reclamo_calidad (id_sucursal, id_despacho, id_persona, id_vehiculo, descripcion)
        VALUES (p_id_sucursal, p_id_despacho, v_persona, v_veh, TRIM(p_descripcion))
        RETURNING id_reclamo INTO p_id_reclamo;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_registrar_reclamo;

    PROCEDURE pr_estado_reclamo (p_id_reclamo IN NUMBER, p_estado IN VARCHAR2) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN,INSPECTOR_ANH');
        UPDATE reclamo_calidad SET estado = UPPER(p_estado) WHERE id_reclamo = p_id_reclamo;
        no_existe('el reclamo', p_id_reclamo);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_estado_reclamo;

    PROCEDURE pr_registrar_inspeccion (p_id_sucursal IN NUMBER, p_inspector IN VARCHAR2, p_fecha_hora IN TIMESTAMP,
                                       p_resultado IN VARCHAR2, p_observaciones IN CLOB, p_id_inspeccion OUT NUMBER) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN,INSPECTOR_ANH');
        IF NVL(p_fecha_hora, SYSTIMESTAMP) > CAST(SYSDATE + 5/1440 AS TIMESTAMP) THEN
            RAISE_APPLICATION_ERROR(-20006, 'La fecha de la inspección no puede ser futura.');
        END IF;
        INSERT INTO inspeccion_anh (id_sucursal, inspector, fecha_hora, resultado, observaciones)
        VALUES (p_id_sucursal, TRIM(p_inspector), NVL(p_fecha_hora, SYSTIMESTAMP), UPPER(p_resultado), p_observaciones)
        RETURNING id_inspeccion INTO p_id_inspeccion;
        -- Una estación precintada deja de despachar hasta que se reactive
        IF UPPER(p_resultado) = 'PRECINTADA' THEN
            UPDATE sucursal SET activa = 0 WHERE id_sucursal = p_id_sucursal;
        END IF;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_registrar_inspeccion;

    PROCEDURE pr_guardar_planta (p_id_planta IN OUT NUMBER, p_nombre IN VARCHAR2, p_ubicacion IN VARCHAR2) IS
    BEGIN
        SAVEPOINT sp;
        pkg_contexto.pr_exigir_rol('ADMIN');
        IF p_id_planta IS NULL THEN
            INSERT INTO planta_ypfb (nombre, ubicacion) VALUES (TRIM(p_nombre), TRIM(p_ubicacion))
            RETURNING id_planta INTO p_id_planta;
        ELSE
            UPDATE planta_ypfb SET nombre = TRIM(p_nombre), ubicacion = TRIM(p_ubicacion) WHERE id_planta = p_id_planta;
            no_existe('la planta', p_id_planta);
        END IF;
        COMMIT;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN ROLLBACK TO sp; duplicado;
        WHEN OTHERS THEN ROLLBACK TO sp; RAISE;
    END pr_guardar_planta;

END pkg_gestion;
/
