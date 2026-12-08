-- =====================================================================
--  02_logica/05_triggers.sql
--  Ejecutar como: COMBUSTIBLE
--  Reglas de integridad que un CHECK no puede expresar, mantenimiento del
--  cupo subvencionado, ciclos de estado e inmutabilidad de hechos.
--  PKG_AUDITORIA.G_CARGA_HISTORICA solo la activa el generador de datos de
--  prueba (el paquete no se concede a ningún rol).
-- =====================================================================
SET DEFINE OFF
PROMPT >> Triggers de validación

-- =====================================================================
-- TRANSACCION_CARGA
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_carga_validar
BEFORE INSERT ON transaccion_carga
FOR EACH ROW
DECLARE
    v_sur_activo  surtidor.activo%TYPE;
    v_sur_tipo    surtidor.tipo_combustible%TYPE;
    v_suc_activa  sucursal.activa%TYPE;
    v_id_sucursal sucursal.id_sucursal%TYPE;
    v_hue_activa  huella_digital.activa%TYPE;
    v_per_activa  persona.activa%TYPE;
    v_id_persona  persona.id_persona%TYPE;
    v_veh_activo  vehiculo.activo%TYPE;
    v_veh_tipo    modelo_vehiculo.tipo_combustible%TYPE;
    v_veh_placa   vehiculo.placa%TYPE;
    v_sub         subvencion_vehiculo%ROWTYPE;
    v_tanques     NUMBER;
BEGIN
    IF :NEW.fecha_hora IS NULL THEN
        :NEW.fecha_hora := SYSTIMESTAMP;
    END IF;
    IF NOT pkg_auditoria.g_carga_historica THEN
        IF :NEW.fecha_hora > CAST(SYSDATE + 5/1440 AS TIMESTAMP) THEN
            RAISE_APPLICATION_ERROR(-20006, 'La fecha de la carga no puede ser futura.');
        END IF;
        IF :NEW.fecha_hora < CAST(SYSDATE - 2 AS TIMESTAMP) THEN
            RAISE_APPLICATION_ERROR(-20006, 'No se admiten registros con más de 48 h de antigüedad.');
        END IF;
        IF :NEW.estado = 'ANULADA' THEN
            RAISE_APPLICATION_ERROR(-20040, 'Una carga no puede registrarse ya anulada.');
        END IF;
    END IF;
    IF NVL(:NEW.litros_total, 0) <= 0 OR :NEW.litros_subvencionados < 0 OR :NEW.litros_internacionales < 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'Los litros deben ser mayores a cero.');
    END IF;

    BEGIN
        SELECT s.activo, s.tipo_combustible, e.activa, e.id_sucursal
          INTO v_sur_activo, v_sur_tipo, v_suc_activa, v_id_sucursal
          FROM surtidor s
          JOIN sucursal e ON e.id_sucursal = s.id_sucursal
         WHERE s.id_surtidor = :NEW.id_surtidor;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20005, 'No existe el surtidor ' || :NEW.id_surtidor || '.');
    END;
    IF v_sur_activo = 0 OR v_suc_activa = 0 THEN
        RAISE_APPLICATION_ERROR(-20005, 'El surtidor o la estación no están activos.');
    END IF;
    SELECT COUNT(*) INTO v_tanques FROM tanque_estacion
     WHERE id_sucursal = v_id_sucursal AND tipo_combustible = v_sur_tipo AND activo = 1;
    IF v_tanques = 0 THEN
        RAISE_APPLICATION_ERROR(-20005, 'La estación no tiene un tanque activo de ' || v_sur_tipo || '.');
    END IF;

    BEGIN
        SELECT h.activa, p.activa, p.id_persona
          INTO v_hue_activa, v_per_activa, v_id_persona
          FROM huella_digital h
          JOIN persona p ON p.id_persona = h.id_persona
         WHERE h.id_huella = :NEW.id_huella;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20008, 'No existe la huella ' || :NEW.id_huella || '.');
    END;
    IF v_hue_activa = 0 OR v_per_activa = 0 THEN
        RAISE_APPLICATION_ERROR(-20008, 'La huella o la persona que carga están inactivas.');
    END IF;

    IF :NEW.tipo_carga = 'BIDON' THEN
        IF :NEW.id_vehiculo IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20044, 'Una carga en bidón no se asocia a un vehículo.');
        END IF;
        IF :NEW.litros_subvencionados <> 0 OR :NEW.id_subvencion IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20045, 'El combustible en bidón se vende a precio internacional.');
        END IF;
    END IF;

    IF :NEW.id_vehiculo IS NOT NULL THEN
        BEGIN
            SELECT v.activo, m.tipo_combustible, v.placa
              INTO v_veh_activo, v_veh_tipo, v_veh_placa
              FROM vehiculo v
              JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
             WHERE v.id_vehiculo = :NEW.id_vehiculo;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20001, 'No existe el vehículo ' || :NEW.id_vehiculo || '.');
        END;
        IF v_veh_activo = 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'El vehículo ' || v_veh_placa || ' está inactivo.');
        END IF;
        IF v_veh_tipo <> v_sur_tipo THEN
            RAISE_APPLICATION_ERROR(-20002, 'El surtidor despacha ' || v_sur_tipo || ' y el vehículo ' ||
                                            v_veh_placa || ' usa ' || v_veh_tipo || '.');
        END IF;
    END IF;

    IF (:NEW.litros_subvencionados > 0 AND :NEW.id_subvencion IS NULL)
       OR (:NEW.litros_subvencionados = 0 AND :NEW.id_subvencion IS NOT NULL) THEN
        RAISE_APPLICATION_ERROR(-20046, 'La subvención se indica si, y solo si, hay litros subvencionados.');
    END IF;
    IF :NEW.id_subvencion IS NOT NULL THEN
        SELECT * INTO v_sub FROM subvencion_vehiculo WHERE id_subvencion = :NEW.id_subvencion;
        IF v_sub.id_vehiculo <> :NEW.id_vehiculo THEN
            RAISE_APPLICATION_ERROR(-20046, 'La subvención no corresponde al vehículo.');
        END IF;
        IF v_sub.id_persona <> v_id_persona THEN
            RAISE_APPLICATION_ERROR(-20046, 'Solo el titular de la subvención accede al precio subvencionado.');
        END IF;
        IF v_sub.estado <> 'VIGENTE'
           OR CAST(:NEW.fecha_hora AS DATE) < v_sub.periodo_inicio
           OR CAST(:NEW.fecha_hora AS DATE) >= v_sub.periodo_fin + 1 THEN
            RAISE_APPLICATION_ERROR(-20046, 'La subvención no está vigente en la fecha de la carga.');
        END IF;
        IF :NEW.litros_subvencionados > v_sub.litros_asignados - v_sub.litros_consumidos THEN
            RAISE_APPLICATION_ERROR(-20047, 'Los litros subvencionados superan el cupo disponible (' ||
                                            (v_sub.litros_asignados - v_sub.litros_consumidos) || ' L).');
        END IF;
    END IF;
    IF :NEW.estado = 'APROBADA' AND :NEW.litros_internacionales > 0 AND :NEW.motivo_precio_internacional IS NULL THEN
        RAISE_APPLICATION_ERROR(-20048, 'Debe indicarse el motivo del precio internacional.');
    END IF;

    -- Precios y monto los fija el sistema, nunca el cliente
    IF NOT pkg_auditoria.g_carga_historica THEN
        :NEW.precio_subvencionado := CASE WHEN :NEW.litros_subvencionados > 0
                                          THEN fn_precio_vigente(v_sur_tipo, 'SUBVENCIONADO', :NEW.fecha_hora) END;
        :NEW.precio_internacional := CASE WHEN :NEW.litros_internacionales > 0
                                          THEN fn_precio_vigente(v_sur_tipo, 'INTERNACIONAL', :NEW.fecha_hora) END;
        :NEW.monto_total := CASE WHEN :NEW.estado = 'RECHAZADA' THEN 0 ELSE
              ROUND(:NEW.litros_subvencionados * NVL(:NEW.precio_subvencionado, 0)
                  + :NEW.litros_internacionales * NVL(:NEW.precio_internacional, 0), 2) END;
    END IF;
END;
/

-- Una carga es un hecho: no se borra y solo admite la transición a ANULADA
CREATE OR REPLACE TRIGGER trg_carga_inmutable
BEFORE UPDATE OR DELETE ON transaccion_carga
FOR EACH ROW
BEGIN
    IF DELETING THEN
        pkg_auditoria.pr_registrar_intento('transaccion_carga', :OLD.id_transaccion, 'DELETE',
                                           'Intento de eliminar una carga');
        RAISE_APPLICATION_ERROR(-20041, 'Las cargas no se eliminan: deben anularse con motivo.');
    END IF;
    IF NOT (:OLD.estado = 'APROBADA' AND :NEW.estado = 'ANULADA')
       OR :NEW.id_surtidor <> :OLD.id_surtidor OR :NEW.id_huella <> :OLD.id_huella
       OR NVL(:NEW.id_vehiculo, -1) <> NVL(:OLD.id_vehiculo, -1)
       OR NVL(:NEW.id_subvencion, -1) <> NVL(:OLD.id_subvencion, -1)
       OR :NEW.tipo_carga <> :OLD.tipo_carga OR :NEW.litros_total <> :OLD.litros_total
       OR :NEW.litros_subvencionados <> :OLD.litros_subvencionados
       OR :NEW.litros_internacionales <> :OLD.litros_internacionales
       OR NVL(:NEW.precio_subvencionado, -1) <> NVL(:OLD.precio_subvencionado, -1)
       OR NVL(:NEW.precio_internacional, -1) <> NVL(:OLD.precio_internacional, -1)
       OR :NEW.monto_total <> :OLD.monto_total OR :NEW.tanque_lleno <> :OLD.tanque_lleno
       OR :NEW.fecha_hora <> :OLD.fecha_hora THEN
        pkg_auditoria.pr_registrar_intento('transaccion_carga', :OLD.id_transaccion, 'UPDATE',
                                           'Intento de alterar una carga registrada');
        RAISE_APPLICATION_ERROR(-20041, 'Una carga registrada solo puede pasar de APROBADA a ANULADA.');
    END IF;
END;
/

-- Mantiene el contador desnormalizado de la subvención y su estado
CREATE OR REPLACE TRIGGER trg_carga_subvencion
AFTER INSERT OR UPDATE OF estado ON transaccion_carga
FOR EACH ROW
WHEN (NEW.id_subvencion IS NOT NULL)
DECLARE
    v_delta NUMBER := 0;
BEGIN
    IF INSERTING AND :NEW.estado = 'APROBADA' THEN
        v_delta := :NEW.litros_subvencionados;
    ELSIF UPDATING AND :OLD.estado = 'APROBADA' AND :NEW.estado = 'ANULADA' THEN
        v_delta := -:OLD.litros_subvencionados;
    END IF;
    IF v_delta <> 0 THEN
        UPDATE subvencion_vehiculo
           SET litros_consumidos = litros_consumidos + v_delta,
               estado = CASE
                          WHEN estado IN ('VIGENTE', 'AGOTADA') AND litros_consumidos + v_delta >= litros_asignados THEN 'AGOTADA'
                          WHEN estado = 'AGOTADA' THEN 'VIGENTE'
                          ELSE estado END,
               fecha_agotamiento = CASE WHEN litros_consumidos + v_delta >= litros_asignados
                                        THEN NVL(fecha_agotamiento, :NEW.fecha_hora) END
         WHERE id_subvencion = :NEW.id_subvencion;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_bidon_validar
BEFORE INSERT OR UPDATE ON carga_bidon
FOR EACH ROW
DECLARE
    v_tipo   transaccion_carga.tipo_carga%TYPE;
    v_litros transaccion_carga.litros_total%TYPE;
BEGIN
    SELECT tipo_carga, litros_total INTO v_tipo, v_litros
      FROM transaccion_carga WHERE id_transaccion = :NEW.id_transaccion;
    IF v_tipo <> 'BIDON' THEN
        RAISE_APPLICATION_ERROR(-20044, 'El detalle de bidón solo corresponde a cargas de tipo BIDON.');
    END IF;
    IF :NEW.capacidad_bidon_litros <= 0 OR :NEW.cantidad_bidones <= 0 OR :NEW.litros_cargados <= 0 THEN
        RAISE_APPLICATION_ERROR(-20044, 'Capacidad, cantidad y litros del bidón deben ser positivos.');
    END IF;
    IF :NEW.litros_cargados > :NEW.capacidad_bidon_litros * :NEW.cantidad_bidones THEN
        RAISE_APPLICATION_ERROR(-20044, 'Los litros cargados superan la capacidad de los bidones.');
    END IF;
    IF :NEW.litros_cargados <> v_litros THEN
        RAISE_APPLICATION_ERROR(-20044, 'Los litros del bidón deben coincidir con los de la transacción.');
    END IF;
END;
/

-- =====================================================================
-- PERSONAS, CUENTAS Y VEHICULOS
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_persona_validar
BEFORE INSERT OR UPDATE ON persona
FOR EACH ROW
BEGIN
    :NEW.ci        := UPPER(TRIM(:NEW.ci));
    :NEW.nombres   := TRIM(:NEW.nombres);
    :NEW.apellidos := TRIM(:NEW.apellidos);
    :NEW.correo    := LOWER(TRIM(:NEW.correo));
    IF NOT REGEXP_LIKE(:NEW.ci, '^[0-9]{5,10}(-[0-9A-Z]{1,3})?$') THEN
        RAISE_APPLICATION_ERROR(-20060, 'Cédula de identidad inválida (5 a 10 dígitos y complemento opcional).');
    END IF;
    IF :NEW.fecha_nacimiento IS NOT NULL
       AND (:NEW.fecha_nacimiento > SYSDATE OR :NEW.fecha_nacimiento < DATE '1900-01-01') THEN
        RAISE_APPLICATION_ERROR(-20061, 'Fecha de nacimiento fuera de rango.');
    END IF;
    IF :NEW.correo IS NOT NULL AND NOT REGEXP_LIKE(:NEW.correo, '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$') THEN
        RAISE_APPLICATION_ERROR(-20062, 'Correo electrónico inválido.');
    END IF;
    IF :NEW.telefono IS NOT NULL AND NOT REGEXP_LIKE(:NEW.telefono, '^[0-9+]{7,15}$') THEN
        RAISE_APPLICATION_ERROR(-20063, 'Teléfono inválido.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_usuario_validar
BEFORE INSERT OR UPDATE ON usuario_sistema
FOR EACH ROW
DECLARE
    v_rol rol.codigo%TYPE;
BEGIN
    :NEW.username := LOWER(TRIM(:NEW.username));
    IF NOT REGEXP_LIKE(:NEW.username, '^[a-z][a-z0-9._]{2,49}$') THEN
        RAISE_APPLICATION_ERROR(-20064, 'Nombre de usuario inválido (minúsculas, dígitos, punto o guion bajo).');
    END IF;
    IF :NEW.password_hash <> 'SIN_CLAVE'
       AND NOT REGEXP_LIKE(:NEW.password_hash,
                           '^(temp:)?pbkdf2_sha256\$[0-9]{6,7}\$[A-Za-z0-9+/=_-]{16,}\$[A-Za-z0-9+/=_-]{32,}$') THEN
        RAISE_APPLICATION_ERROR(-20082, 'Formato de hash de contraseña no admitido.');
    END IF;
    SELECT codigo INTO v_rol FROM rol WHERE id_rol = :NEW.id_rol;
    IF v_rol = 'OPERADOR_ESTACION' AND :NEW.id_sucursal IS NULL THEN
        RAISE_APPLICATION_ERROR(-20065, 'Un operador de estación requiere una estación asignada.');
    END IF;
    IF v_rol <> 'OPERADOR_ESTACION' AND :NEW.id_sucursal IS NOT NULL THEN
        RAISE_APPLICATION_ERROR(-20065, 'Solo el operador de estación tiene estación asignada.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_vehiculo_validar
BEFORE INSERT OR UPDATE ON vehiculo
FOR EACH ROW
BEGIN
    :NEW.placa      := UPPER(REPLACE(TRIM(:NEW.placa), ' '));
    :NEW.nro_chasis := UPPER(TRIM(:NEW.nro_chasis));
    IF NOT REGEXP_LIKE(:NEW.placa, '^([0-9]{3,4}[A-Z]{3}|[A-Z0-9-]{5,10})$') THEN
        RAISE_APPLICATION_ERROR(-20066, 'Placa inválida.');
    END IF;
    IF :NEW.nro_chasis IS NOT NULL AND NOT REGEXP_LIKE(:NEW.nro_chasis, '^[A-Z0-9]{11,17}$') THEN
        RAISE_APPLICATION_ERROR(-20067, 'Número de chasis inválido.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_subvencion_validar
BEFORE INSERT ON subvencion_vehiculo
FOR EACH ROW
DECLARE
    v_per persona.activa%TYPE;
    v_veh vehiculo.activo%TYPE;
BEGIN
    IF :NEW.litros_asignados <= 0 OR :NEW.litros_consumidos < 0 THEN
        RAISE_APPLICATION_ERROR(-20068, 'Los litros de la subvención deben ser positivos.');
    END IF;
    SELECT activa INTO v_per FROM persona WHERE id_persona = :NEW.id_persona;
    SELECT activo INTO v_veh FROM vehiculo WHERE id_vehiculo = :NEW.id_vehiculo;
    IF NOT pkg_auditoria.g_carga_historica AND (v_per = 0 OR v_veh = 0) THEN
        RAISE_APPLICATION_ERROR(-20068, 'La persona titular y el vehículo deben estar activos.');
    END IF;
END;
/

-- =====================================================================
-- ESTACIONES, TANQUES, MEDICIONES Y DESPACHOS
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_sucursal_validar
BEFORE INSERT OR UPDATE ON sucursal
FOR EACH ROW
BEGIN
    :NEW.codigo_anh := UPPER(TRIM(:NEW.codigo_anh));
    IF :NEW.latitud NOT BETWEEN -23 AND -9.5 OR :NEW.longitud NOT BETWEEN -70 AND -57 THEN
        RAISE_APPLICATION_ERROR(-20069, 'Las coordenadas están fuera del territorio boliviano.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_tanque_validar
BEFORE INSERT OR UPDATE ON tanque_estacion
FOR EACH ROW
BEGIN
    IF :NEW.capacidad_litros <= 0 OR :NEW.stock_inicial_litros < 0
       OR :NEW.stock_inicial_litros > :NEW.capacidad_litros THEN
        RAISE_APPLICATION_ERROR(-20070, 'Capacidad o existencia inicial del tanque inválidas.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_medicion_validar
BEFORE INSERT OR UPDATE ON medicion_tanque
FOR EACH ROW
DECLARE
    v_cap tanque_estacion.capacidad_litros%TYPE;
    v_suc tanque_estacion.id_sucursal%TYPE;
BEGIN
    IF UPDATING AND NOT pkg_auditoria.g_carga_historica THEN
        pkg_auditoria.pr_registrar_intento('medicion_tanque', :OLD.id_medicion, 'UPDATE',
                                           'Intento de alterar una medición');
        RAISE_APPLICATION_ERROR(-20033, 'Las mediciones no se modifican: registre una nueva.');
    END IF;
    SELECT capacidad_litros, id_sucursal INTO v_cap, v_suc FROM tanque_estacion WHERE id_tanque = :NEW.id_tanque;
    IF :NEW.litros_medidos < 0 OR :NEW.litros_medidos > v_cap THEN
        RAISE_APPLICATION_ERROR(-20031, 'La medición debe estar entre 0 y la capacidad del tanque (' || v_cap || ' L).');
    END IF;
    IF :NEW.fecha_hora > CAST(SYSDATE + 5/1440 AS TIMESTAMP) THEN
        RAISE_APPLICATION_ERROR(-20006, 'La fecha de la medición no puede ser futura.');
    END IF;
    pkg_contexto.pr_exigir_sucursal(v_suc);
    :NEW.id_usuario := NVL(:NEW.id_usuario, pkg_contexto.fn_id_usuario);
END;
/

CREATE OR REPLACE TRIGGER trg_despacho_validar
BEFORE INSERT ON despacho_ypfb
FOR EACH ROW
DECLARE
    v_cap tanque_estacion.capacidad_litros%TYPE;
BEGIN
    IF :NEW.litros <= 0 THEN
        RAISE_APPLICATION_ERROR(-20032, 'Los litros del despacho deben ser positivos.');
    END IF;
    IF :NEW.fecha_hora > CAST(SYSDATE + 5/1440 AS TIMESTAMP) THEN
        RAISE_APPLICATION_ERROR(-20006, 'La fecha del despacho no puede ser futura.');
    END IF;
    BEGIN
        SELECT capacidad_litros INTO v_cap FROM tanque_estacion
         WHERE id_sucursal = :NEW.id_sucursal AND tipo_combustible = :NEW.tipo_combustible AND activo = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20005, 'La estación no tiene un tanque activo de ' || :NEW.tipo_combustible || '.');
    END;
    IF :NEW.litros > v_cap THEN
        RAISE_APPLICATION_ERROR(-20032, 'El despacho supera la capacidad del tanque (' || v_cap || ' L).');
    END IF;
    pkg_contexto.pr_exigir_sucursal(:NEW.id_sucursal);
    :NEW.nro_lote       := UPPER(TRIM(:NEW.nro_lote));
    :NEW.placa_cisterna := UPPER(TRIM(:NEW.placa_cisterna));
END;
/

-- =====================================================================
-- RECLAMOS Y ALERTAS: ciclos de estado
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_reclamo_validar
BEFORE INSERT OR UPDATE ON reclamo_calidad
FOR EACH ROW
DECLARE
    v_suc despacho_ypfb.id_sucursal%TYPE;
BEGIN
    IF :NEW.id_despacho IS NOT NULL THEN
        SELECT id_sucursal INTO v_suc FROM despacho_ypfb WHERE id_despacho = :NEW.id_despacho;
        IF v_suc <> :NEW.id_sucursal THEN
            RAISE_APPLICATION_ERROR(-20077, 'El despacho indicado no corresponde a la estación del reclamo.');
        END IF;
    END IF;
    IF INSERTING THEN
        IF :NEW.fecha_reclamo > CAST(SYSDATE + 5/1440 AS TIMESTAMP) THEN
            RAISE_APPLICATION_ERROR(-20006, 'La fecha del reclamo no puede ser futura.');
        END IF;
    ELSIF :NEW.estado <> :OLD.estado THEN
        IF NOT ((:OLD.estado = 'ABIERTO' AND :NEW.estado IN ('EN_ANALISIS', 'RECHAZADO'))
             OR (:OLD.estado = 'EN_ANALISIS' AND :NEW.estado IN ('RESUELTO', 'RECHAZADO'))) THEN
            RAISE_APPLICATION_ERROR(-20078, 'Transición de reclamo no permitida: ' || :OLD.estado || ' -> ' || :NEW.estado || '.');
        END IF;
    END IF;
    IF :NEW.estado IN ('RESUELTO', 'RECHAZADO') THEN
        :NEW.fecha_resolucion := NVL(:NEW.fecha_resolucion, SYSTIMESTAMP);
    ELSE
        :NEW.fecha_resolucion := NULL;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_alerta_estado
BEFORE UPDATE ON alerta_fraude
FOR EACH ROW
BEGIN
    IF :NEW.tipo_alerta <> :OLD.tipo_alerta OR :NEW.fecha_alerta <> :OLD.fecha_alerta
       OR NVL(:NEW.id_transaccion, -1) <> NVL(:OLD.id_transaccion, -1)
       OR NVL(:NEW.id_vehiculo, -1) <> NVL(:OLD.id_vehiculo, -1)
       OR NVL(:NEW.id_persona, -1) <> NVL(:OLD.id_persona, -1)
       OR NVL(:NEW.id_sucursal, -1) <> NVL(:OLD.id_sucursal, -1) THEN
        RAISE_APPLICATION_ERROR(-20026, 'Los hechos de una alerta no se modifican; solo su seguimiento.');
    END IF;
    IF :NEW.estado <> :OLD.estado THEN
        IF NOT ((:OLD.estado = 'ABIERTA' AND :NEW.estado IN ('EN_REVISION', 'ATENDIDA', 'DESCARTADA'))
             OR (:OLD.estado = 'EN_REVISION' AND :NEW.estado IN ('ABIERTA', 'ATENDIDA', 'DESCARTADA'))) THEN
            RAISE_APPLICATION_ERROR(-20020, 'Transición de alerta no permitida: ' || :OLD.estado || ' -> ' || :NEW.estado || '.');
        END IF;
        IF :NEW.estado IN ('ATENDIDA', 'DESCARTADA') AND NVL(LENGTH(TRIM(:NEW.resolucion)), 0) < 5 THEN
            RAISE_APPLICATION_ERROR(-20027, 'Para cerrar una alerta indique la resolución (mínimo 5 caracteres).');
        END IF;
        IF NOT pkg_auditoria.g_carga_historica THEN
            :NEW.fecha_revision := SYSTIMESTAMP;
        END IF;
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_alerta_no_borrar
BEFORE DELETE ON alerta_fraude
FOR EACH ROW
BEGIN
    pkg_auditoria.pr_registrar_intento('alerta_fraude', :OLD.id_alerta, 'DELETE', 'Intento de eliminar una alerta');
    RAISE_APPLICATION_ERROR(-20028, 'Las alertas no se eliminan: se descartan con justificación.');
END;
/

-- =====================================================================
-- VIGENCIAS SIN SOLAPAMIENTO (trigger compuesto: evita la tabla mutante)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_precio_vigencia
FOR INSERT OR UPDATE ON precio_combustible
COMPOUND TRIGGER
    AFTER EACH ROW IS
    BEGIN
        IF :NEW.precio_unidad <= 0
           OR (:NEW.vigente_hasta IS NOT NULL AND :NEW.vigente_hasta <= :NEW.vigente_desde) THEN
            RAISE_APPLICATION_ERROR(-20012, 'Precio o vigencia inválidos.');
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n
          FROM precio_combustible a
          JOIN precio_combustible b
            ON a.tipo_combustible = b.tipo_combustible AND a.tipo_precio = b.tipo_precio
           AND a.id_precio < b.id_precio
           AND a.vigente_desde < NVL(b.vigente_hasta, TIMESTAMP '9999-12-31 00:00:00')
           AND b.vigente_desde < NVL(a.vigente_hasta, TIMESTAMP '9999-12-31 00:00:00');
        IF v_n > 0 THEN
            RAISE_APPLICATION_ERROR(-20011, 'Las vigencias de precio se solapan.');
        END IF;
    END AFTER STATEMENT;
END trg_precio_vigencia;
/

CREATE OR REPLACE TRIGGER trg_regla_vigencia
FOR INSERT OR UPDATE ON regla_negocio
COMPOUND TRIGGER
    AFTER EACH ROW IS
    BEGIN
        IF :NEW.valor_numerico <= 0
           OR (:NEW.vigente_hasta IS NOT NULL AND :NEW.vigente_hasta <= :NEW.vigente_desde) THEN
            RAISE_APPLICATION_ERROR(-20024, 'Valor o vigencia de la regla inválidos.');
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_n NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_n
          FROM regla_negocio a
          JOIN regla_negocio b
            ON a.codigo = b.codigo AND NVL(a.tipo_combustible, '*') = NVL(b.tipo_combustible, '*')
           AND a.id_regla < b.id_regla AND a.activa = 1 AND b.activa = 1
           AND a.vigente_desde < NVL(b.vigente_hasta, TIMESTAMP '9999-12-31 00:00:00')
           AND b.vigente_desde < NVL(a.vigente_hasta, TIMESTAMP '9999-12-31 00:00:00');
        IF v_n > 0 THEN
            RAISE_APPLICATION_ERROR(-20025, 'Las vigencias activas de la regla se solapan.');
        END IF;
    END AFTER STATEMENT;
END trg_regla_vigencia;
/

-- =====================================================================
-- BITÁCORA INMUTABLE (incluso para el dueño del esquema)
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_auditoria_inmutable
BEFORE UPDATE OR DELETE ON auditoria_operacion
FOR EACH ROW
BEGIN
    pkg_auditoria.pr_registrar_intento('auditoria_operacion', :OLD.id_auditoria,
                                       CASE WHEN DELETING THEN 'DELETE' ELSE 'UPDATE' END,
                                       'Intento de alterar la bitácora');
    RAISE_APPLICATION_ERROR(-20050, 'La bitácora de auditoría es inmutable.');
END;
/
