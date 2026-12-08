-- =====================================================================
--  02_logica/07_pkg_cargas.sql
--  Ejecutar como: COMBUSTIBLE
--  API transaccional de las operaciones de campo: cargas en surtidor,
--  anulación, despachos de YPFB y mediciones de tanque. Cada procedimiento
--  es atómico (SAVEPOINT + COMMIT) y valida el rol del usuario final.
--
--  Reparto del precio de una carga:
--   1. Bidón .............................. todo internacional (CARGA_EN_BIDON)
--   2. Sin subvención en el periodo, o suspendida/baja
--                                           internacional (VEHICULO_SIN_SUBVENCION)
--   3. Quien carga no es el titular ....... internacional (NO_ES_TITULAR)
--   4. El titular supera MAX_VEHICULOS_SUBVENCIONADOS en el periodo
--                                           internacional (LIMITE_VEHICULOS_EXCEDIDO)
--   5. En otro caso: subvencionado hasta agotar el cupo y el resto
--      internacional (CUPO_AGOTADO)
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_CARGAS

CREATE OR REPLACE PACKAGE pkg_cargas AUTHID DEFINER AS
    -- Identificación biométrica simulada: huella activa de la persona (CI)
    FUNCTION fn_id_huella (p_ci IN VARCHAR2, p_dedo IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;

    -- Reparto subvencionado / internacional (sin registrar nada)
    PROCEDURE pr_cotizar (p_id_surtidor    IN  NUMBER,
                          p_ci             IN  VARCHAR2,
                          p_placa          IN  VARCHAR2,
                          p_litros         IN  NUMBER,
                          p_litros_subv    OUT NUMBER,
                          p_litros_intern  OUT NUMBER,
                          p_precio_subv    OUT NUMBER,
                          p_precio_intern  OUT NUMBER,
                          p_monto          OUT NUMBER,
                          p_motivo         OUT VARCHAR2);

    -- p_placa NULL = carga en bidón (requiere capacidad y cantidad)
    PROCEDURE pr_registrar_carga (p_id_surtidor      IN  NUMBER,
                                  p_ci               IN  VARCHAR2,
                                  p_dedo             IN  VARCHAR2,
                                  p_placa            IN  VARCHAR2,
                                  p_litros           IN  NUMBER,
                                  p_tanque_lleno     IN  NUMBER,
                                  p_capacidad_bidon  IN  NUMBER,
                                  p_cantidad_bidones IN  NUMBER,
                                  p_uso_declarado    IN  VARCHAR2,
                                  p_fecha_hora       IN  TIMESTAMP,
                                  p_id_transaccion   OUT NUMBER,
                                  p_estado           OUT VARCHAR2,
                                  p_alertas          OUT NUMBER,
                                  p_mensaje          OUT VARCHAR2);

    PROCEDURE pr_anular_carga (p_id_transaccion IN NUMBER, p_motivo IN VARCHAR2);

    PROCEDURE pr_registrar_despacho (p_id_sucursal    IN  NUMBER,
                                     p_id_planta      IN  NUMBER,
                                     p_tipo           IN  VARCHAR2,
                                     p_nro_lote       IN  VARCHAR2,
                                     p_litros         IN  NUMBER,
                                     p_placa_cisterna IN  VARCHAR2,
                                     p_fecha_hora     IN  TIMESTAMP,
                                     p_id_despacho    OUT NUMBER);

    PROCEDURE pr_registrar_medicion (p_id_tanque      IN  NUMBER,
                                     p_litros         IN  NUMBER,
                                     p_observaciones  IN  VARCHAR2,
                                     p_fecha_hora     IN  TIMESTAMP,
                                     p_id_medicion    OUT NUMBER,
                                     p_diferencia     OUT NUMBER,
                                     p_pct            OUT NUMBER,
                                     p_alertas        OUT NUMBER);
END pkg_cargas;
/

CREATE OR REPLACE PACKAGE BODY pkg_cargas AS

    FUNCTION fn_id_huella (p_ci IN VARCHAR2, p_dedo IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        pkg_contexto.pr_exigir_rol('ADMIN,OPERADOR_ESTACION');
        SELECT id_huella INTO v_id
          FROM (SELECT h.id_huella
                  FROM persona p
                  JOIN huella_digital h ON h.id_persona = p.id_persona
                 WHERE p.ci = UPPER(TRIM(p_ci)) AND p.activa = 1 AND h.activa = 1
                   AND (p_dedo IS NULL OR h.dedo = UPPER(p_dedo))
                 ORDER BY h.id_huella)
         WHERE ROWNUM = 1;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20013, 'No existe una huella activa para la cédula ' || TRIM(p_ci) || '.');
    END fn_id_huella;

    PROCEDURE buscar_vehiculo (p_placa IN VARCHAR2, p_id OUT NUMBER, p_capacidad OUT NUMBER) IS
    BEGIN
        SELECT v.id_vehiculo, m.capacidad_tanque_litros INTO p_id, p_capacidad
          FROM vehiculo v
          JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
         WHERE v.placa = UPPER(REPLACE(TRIM(p_placa), ' '));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20001, 'No existe un vehículo registrado con placa ' || p_placa || '.');
    END buscar_vehiculo;

    PROCEDURE repartir (p_id_vehiculo IN NUMBER, p_id_persona IN NUMBER, p_tipo IN VARCHAR2,
                        p_litros IN NUMBER, p_fecha IN TIMESTAMP,
                        p_id_subvencion OUT NUMBER, p_subv OUT NUMBER, p_intern OUT NUMBER,
                        p_motivo OUT VARCHAR2) IS
        v_s       subvencion_vehiculo%ROWTYPE;
        v_orden   NUMBER;
        v_maximo  NUMBER;
        v_disp    NUMBER;
    BEGIN
        p_id_subvencion := NULL;
        p_subv          := 0;
        p_intern        := p_litros;
        p_motivo        := NULL;
        IF p_id_vehiculo IS NULL THEN
            p_motivo := 'CARGA_EN_BIDON';
            RETURN;
        END IF;
        BEGIN
            SELECT * INTO v_s FROM subvencion_vehiculo
             WHERE id_vehiculo = p_id_vehiculo
               AND CAST(p_fecha AS DATE) >= periodo_inicio AND CAST(p_fecha AS DATE) < periodo_fin + 1
             ORDER BY periodo_inicio DESC
             FETCH FIRST 1 ROW ONLY;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_motivo := 'VEHICULO_SIN_SUBVENCION';
                RETURN;
        END;
        IF v_s.estado IN ('SUSPENDIDA', 'BAJA') THEN
            p_motivo := 'VEHICULO_SIN_SUBVENCION';
            RETURN;
        END IF;
        IF v_s.id_persona <> p_id_persona THEN
            p_motivo := 'NO_ES_TITULAR';
            RETURN;
        END IF;
        v_maximo := fn_regla('MAX_VEHICULOS_SUBVENCIONADOS', p_tipo, p_fecha);
        SELECT COUNT(*) INTO v_orden
          FROM subvencion_vehiculo
         WHERE id_persona = p_id_persona AND periodo_inicio = v_s.periodo_inicio
           AND estado IN ('VIGENTE', 'AGOTADA')
           AND (fecha_asignacion < v_s.fecha_asignacion
                OR (fecha_asignacion = v_s.fecha_asignacion AND id_subvencion <= v_s.id_subvencion));
        IF v_maximo IS NOT NULL AND v_orden > v_maximo THEN
            p_motivo := 'LIMITE_VEHICULOS_EXCEDIDO';
            RETURN;
        END IF;
        v_disp := GREATEST(v_s.litros_asignados - v_s.litros_consumidos, 0);
        p_subv   := LEAST(p_litros, v_disp);
        p_intern := p_litros - p_subv;
        IF p_subv > 0 THEN
            p_id_subvencion := v_s.id_subvencion;
        END IF;
        IF p_intern > 0 THEN
            p_motivo := 'CUPO_AGOTADO';
        END IF;
    END repartir;

    PROCEDURE datos_surtidor (p_id_surtidor IN NUMBER, p_sucursal OUT NUMBER, p_tipo OUT VARCHAR2) IS
    BEGIN
        SELECT id_sucursal, tipo_combustible INTO p_sucursal, p_tipo
          FROM surtidor WHERE id_surtidor = p_id_surtidor;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20005, 'No existe el surtidor ' || p_id_surtidor || '.');
    END datos_surtidor;

    PROCEDURE pr_cotizar (p_id_surtidor IN NUMBER, p_ci IN VARCHAR2, p_placa IN VARCHAR2, p_litros IN NUMBER,
                          p_litros_subv OUT NUMBER, p_litros_intern OUT NUMBER, p_precio_subv OUT NUMBER,
                          p_precio_intern OUT NUMBER, p_monto OUT NUMBER, p_motivo OUT VARCHAR2) IS
        v_suc NUMBER; v_tipo VARCHAR2(10); v_veh NUMBER; v_cap NUMBER; v_persona NUMBER; v_sub NUMBER;
    BEGIN
        pkg_contexto.pr_exigir_rol('ADMIN,OPERADOR_ESTACION');
        IF NVL(p_litros, 0) <= 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Los litros deben ser mayores a cero.');
        END IF;
        datos_surtidor(p_id_surtidor, v_suc, v_tipo);
        pkg_contexto.pr_exigir_sucursal(v_suc);
        SELECT id_persona INTO v_persona FROM huella_digital WHERE id_huella = fn_id_huella(p_ci);
        IF p_placa IS NOT NULL THEN
            buscar_vehiculo(p_placa, v_veh, v_cap);
        END IF;
        repartir(v_veh, v_persona, v_tipo, p_litros, SYSTIMESTAMP, v_sub, p_litros_subv, p_litros_intern, p_motivo);
        IF p_litros_subv > 0 THEN
            p_precio_subv := fn_precio_vigente(v_tipo, 'SUBVENCIONADO');
        END IF;
        IF p_litros_intern > 0 THEN
            p_precio_intern := fn_precio_vigente(v_tipo, 'INTERNACIONAL');
        END IF;
        p_monto := ROUND(p_litros_subv * NVL(p_precio_subv, 0) + p_litros_intern * NVL(p_precio_intern, 0), 2);
    END pr_cotizar;

    PROCEDURE pr_registrar_carga (p_id_surtidor IN NUMBER, p_ci IN VARCHAR2, p_dedo IN VARCHAR2,
                                  p_placa IN VARCHAR2, p_litros IN NUMBER, p_tanque_lleno IN NUMBER,
                                  p_capacidad_bidon IN NUMBER, p_cantidad_bidones IN NUMBER,
                                  p_uso_declarado IN VARCHAR2, p_fecha_hora IN TIMESTAMP,
                                  p_id_transaccion OUT NUMBER, p_estado OUT VARCHAR2,
                                  p_alertas OUT NUMBER, p_mensaje OUT VARCHAR2) IS
        v_suc     NUMBER; v_tipo VARCHAR2(10); v_tanque NUMBER; v_huella NUMBER; v_persona NUMBER;
        v_veh     NUMBER; v_cap NUMBER; v_sub NUMBER; v_subv NUMBER; v_intern NUMBER;
        v_motivo  VARCHAR2(30); v_saldo NUMBER; v_fecha TIMESTAMP := NVL(p_fecha_hora, SYSTIMESTAMP);
        v_litros  NUMBER := ROUND(p_litros, 2);
        v_tipo_carga VARCHAR2(10) := CASE WHEN p_placa IS NULL THEN 'BIDON' ELSE 'VEHICULO' END;
    BEGIN
        SAVEPOINT sp_carga;
        pkg_contexto.pr_exigir_rol('ADMIN,OPERADOR_ESTACION');
        IF NVL(v_litros, 0) <= 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Los litros deben ser mayores a cero.');
        END IF;
        IF v_tipo_carga = 'BIDON' AND (NVL(p_capacidad_bidon, 0) <= 0 OR NVL(p_cantidad_bidones, 0) <= 0) THEN
            RAISE_APPLICATION_ERROR(-20044, 'Indique la capacidad y la cantidad de bidones.');
        END IF;
        datos_surtidor(p_id_surtidor, v_suc, v_tipo);
        pkg_contexto.pr_exigir_sucursal(v_suc);

        -- Serializa los despachos del mismo tanque (evita vender dos veces el mismo saldo)
        BEGIN
            SELECT id_tanque INTO v_tanque FROM tanque_estacion
             WHERE id_sucursal = v_suc AND tipo_combustible = v_tipo AND activo = 1
               FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20005, 'La estación no tiene un tanque activo de ' || v_tipo || '.');
        END;

        v_huella := fn_id_huella(p_ci, p_dedo);
        SELECT id_persona INTO v_persona FROM huella_digital WHERE id_huella = v_huella;
        IF p_placa IS NOT NULL THEN
            buscar_vehiculo(p_placa, v_veh, v_cap);
        END IF;

        IF v_veh IS NOT NULL AND v_litros > v_cap * 1.1 THEN
            -- Pedido físicamente imposible: se registra como RECHAZADA (evidencia) y se alerta
            INSERT INTO transaccion_carga (id_surtidor, id_huella, id_vehiculo, tipo_carga, litros_total,
                        litros_internacionales, monto_total, tanque_lleno, estado, fecha_hora)
            VALUES (p_id_surtidor, v_huella, v_veh, v_tipo_carga, v_litros, v_litros, 0, 0, 'RECHAZADA', v_fecha)
            RETURNING id_transaccion INTO p_id_transaccion;
            pkg_alertas.pr_alertar_rechazo(p_id_transaccion, v_litros, v_cap);
            COMMIT;
            p_estado  := 'RECHAZADA';
            p_alertas := 1;
            p_mensaje := 'Carga RECHAZADA: ' || v_litros || ' L exceden la capacidad del tanque del vehículo (' ||
                         v_cap || ' L). Se generó una alerta.';
            RETURN;
        END IF;

        v_saldo := fn_saldo_tanque(v_tanque);
        IF v_litros > v_saldo THEN
            RAISE_APPLICATION_ERROR(-20004, 'Saldo insuficiente en el tanque de la estación (' ||
                                            GREATEST(v_saldo, 0) || ' L disponibles).');
        END IF;

        repartir(v_veh, v_persona, v_tipo, v_litros, v_fecha, v_sub, v_subv, v_intern, v_motivo);

        INSERT INTO transaccion_carga (id_surtidor, id_huella, id_vehiculo, id_subvencion, tipo_carga,
                    litros_total, litros_subvencionados, litros_internacionales, monto_total, tanque_lleno,
                    motivo_precio_internacional, estado, fecha_hora)
        VALUES (p_id_surtidor, v_huella, v_veh, v_sub, v_tipo_carga,
                    v_litros, v_subv, v_intern, 0, CASE WHEN v_veh IS NULL THEN 0 ELSE NVL(p_tanque_lleno, 0) END,
                    v_motivo, 'APROBADA', v_fecha)
        RETURNING id_transaccion INTO p_id_transaccion;

        IF v_tipo_carga = 'BIDON' THEN
            INSERT INTO carga_bidon (id_transaccion, capacidad_bidon_litros, cantidad_bidones, litros_cargados, uso_declarado)
            VALUES (p_id_transaccion, p_capacidad_bidon, p_cantidad_bidones, v_litros, TRIM(p_uso_declarado));
        END IF;

        p_alertas := pkg_alertas.fn_evaluar_transaccion(p_id_transaccion);
        COMMIT;
        p_estado  := 'APROBADA';
        p_mensaje := 'Carga ' || p_id_transaccion || ' aprobada: ' || v_subv || ' L subvencionados y ' || v_intern ||
                     ' L a precio internacional' ||
                     CASE WHEN v_motivo IS NOT NULL THEN ' (' || v_motivo || ')' END || '.' ||
                     CASE WHEN p_alertas > 0 THEN ' ATENCIÓN: ' || p_alertas || ' alerta(s) generada(s).' END;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_carga;
            RAISE;
    END pr_registrar_carga;

    PROCEDURE pr_anular_carga (p_id_transaccion IN NUMBER, p_motivo IN VARCHAR2) IS
        v_estado transaccion_carga.estado%TYPE;
        v_suc    NUMBER;
    BEGIN
        SAVEPOINT sp_anular;
        pkg_contexto.pr_exigir_rol('ADMIN,INSPECTOR_ANH');
        IF NVL(LENGTH(TRIM(p_motivo)), 0) < 10 THEN
            RAISE_APPLICATION_ERROR(-20043, 'El motivo de anulación es obligatorio (mínimo 10 caracteres).');
        END IF;
        BEGIN
            SELECT c.estado, s.id_sucursal INTO v_estado, v_suc
              FROM transaccion_carga c JOIN surtidor s ON s.id_surtidor = c.id_surtidor
             WHERE c.id_transaccion = p_id_transaccion
               FOR UPDATE OF c.estado;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20042, 'No existe la carga ' || p_id_transaccion || '.');
        END;
        IF v_estado <> 'APROBADA' THEN
            RAISE_APPLICATION_ERROR(-20042, 'Solo se anulan cargas aprobadas (estado actual: ' || v_estado || ').');
        END IF;
        pkg_auditoria.g_motivo := SUBSTR(TRIM(p_motivo), 1, 255);
        UPDATE transaccion_carga SET estado = 'ANULADA' WHERE id_transaccion = p_id_transaccion;
        pkg_auditoria.g_motivo := NULL;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            pkg_auditoria.g_motivo := NULL;
            ROLLBACK TO sp_anular;
            RAISE;
    END pr_anular_carga;

    PROCEDURE pr_registrar_despacho (p_id_sucursal IN NUMBER, p_id_planta IN NUMBER, p_tipo IN VARCHAR2,
                                     p_nro_lote IN VARCHAR2, p_litros IN NUMBER, p_placa_cisterna IN VARCHAR2,
                                     p_fecha_hora IN TIMESTAMP, p_id_despacho OUT NUMBER) IS
        v_tanque tanque_estacion%ROWTYPE;
        v_saldo  NUMBER;
        v_dup    NUMBER;
    BEGIN
        SAVEPOINT sp_despacho;
        pkg_contexto.pr_exigir_rol('ADMIN,OPERADOR_ESTACION');
        pkg_contexto.pr_exigir_sucursal(p_id_sucursal);
        BEGIN
            SELECT * INTO v_tanque FROM tanque_estacion
             WHERE id_sucursal = p_id_sucursal AND tipo_combustible = UPPER(p_tipo) AND activo = 1
               FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20005, 'La estación no tiene un tanque activo de ' || p_tipo || '.');
        END;
        v_saldo := fn_saldo_tanque(v_tanque.id_tanque);
        IF v_saldo + p_litros > v_tanque.capacidad_litros THEN
            RAISE_APPLICATION_ERROR(-20032, 'El despacho no cabe en el tanque (saldo ' || v_saldo ||
                                            ' L, capacidad ' || v_tanque.capacidad_litros || ' L).');
        END IF;
        -- Doble envío del mismo despacho (misma estación, lote y volumen en +/- 10 min)
        SELECT COUNT(*) INTO v_dup FROM despacho_ypfb
         WHERE id_sucursal = p_id_sucursal AND tipo_combustible = UPPER(p_tipo)
           AND nro_lote = UPPER(TRIM(p_nro_lote)) AND litros = ROUND(p_litros, 2)
           AND fecha_hora BETWEEN NVL(p_fecha_hora, SYSTIMESTAMP) - INTERVAL '10' MINUTE
                              AND NVL(p_fecha_hora, SYSTIMESTAMP) + INTERVAL '10' MINUTE;
        IF v_dup > 0 THEN
            RAISE_APPLICATION_ERROR(-20034, 'Ese despacho (estación, lote y volumen) ya fue registrado.');
        END IF;
        INSERT INTO despacho_ypfb (id_sucursal, id_planta, tipo_combustible, nro_lote, litros, placa_cisterna, fecha_hora)
        VALUES (p_id_sucursal, p_id_planta, UPPER(p_tipo), p_nro_lote, ROUND(p_litros, 2), p_placa_cisterna,
                NVL(p_fecha_hora, SYSTIMESTAMP))
        RETURNING id_despacho INTO p_id_despacho;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_despacho;
            RAISE;
    END pr_registrar_despacho;

    PROCEDURE pr_registrar_medicion (p_id_tanque IN NUMBER, p_litros IN NUMBER, p_observaciones IN VARCHAR2,
                                     p_fecha_hora IN TIMESTAMP, p_id_medicion OUT NUMBER,
                                     p_diferencia OUT NUMBER, p_pct OUT NUMBER, p_alertas OUT NUMBER) IS
        v_fecha TIMESTAMP := NVL(p_fecha_hora, SYSTIMESTAMP);
        v_dup   NUMBER;
    BEGIN
        SAVEPOINT sp_medicion;
        pkg_contexto.pr_exigir_rol('ADMIN,OPERADOR_ESTACION,INSPECTOR_ANH');
        SELECT COUNT(*) INTO v_dup FROM medicion_tanque WHERE id_tanque = p_id_tanque AND fecha_hora = v_fecha;
        IF v_dup > 0 THEN
            RAISE_APPLICATION_ERROR(-20035, 'Ya existe una medición de ese tanque en ese instante.');
        END IF;
        INSERT INTO medicion_tanque (id_tanque, litros_medidos, fecha_hora, observaciones)
        VALUES (p_id_tanque, ROUND(p_litros, 2), v_fecha, TRIM(p_observaciones))
        RETURNING id_medicion INTO p_id_medicion;
        SELECT diferencia_incremental, pct_capacidad INTO p_diferencia, p_pct
          FROM v_medicion_diferencia WHERE id_medicion = p_id_medicion;
        p_alertas := pkg_alertas.fn_evaluar_mediciones(CAST(v_fecha AS DATE) - 1/1440,
                                                       CAST(v_fecha AS DATE) + 1/1440, p_id_tanque);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_medicion;
            RAISE;
    END pr_registrar_medicion;

END pkg_cargas;
/
