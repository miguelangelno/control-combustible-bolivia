-- =====================================================================
--  02_logica/04_pkg_alertas.sql
--  Ejecutar como: COMBUSTIBLE
--  Motor de detección de comportamientos irregulares. Los umbrales se leen
--  de REGLA_NEGOCIO (versionados), de modo que cambiar una regla no exige
--  modificar código.
--
--  Tipo de alerta              Regla (REGLA_NEGOCIO)              Evaluación
--  UBICACION_IMPOSIBLE         VELOCIDAD_MAX_KMH                  al cargar
--  FRECUENCIA_EXCEDIDA         MAX_CARGAS_PERIODO +               al cargar
--                              VENTANA_HORAS_FRECUENCIA
--  EXCEDE_CAPACIDAD_TANQUE     MAX_TANQUES_24H                    al cargar
--  USO_BIDON_SOSPECHOSO        MAX_LITROS_BIDON_SEMANA            al cargar
--  CONCENTRACION_PROPIETARIO   MAX_VEHICULOS_PERSONA_SEMANA       al cargar
--  CONSUMO_EXCESIVO            UMBRAL_EXCESO_CONSUMO_PCT          periódica
--  DIFERENCIA_VOLUMETRICA      UMBRAL_DIFERENCIA_VOLUMETRICA_PCT  al medir / periódica
--  VENTAS_INUSUALES_ESTACION   UMBRAL_VENTAS_INUSUALES_PCT        periódica
--
--  Una misma conducta no genera alertas repetidas: antes de insertar se
--  comprueba que no exista otra del mismo tipo y sujeto en la ventana.
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_ALERTAS

CREATE OR REPLACE PACKAGE pkg_alertas AUTHID DEFINER AS
    -- Reglas que se evalúan en el momento del despacho
    FUNCTION fn_evaluar_transaccion (p_id_transaccion IN NUMBER) RETURN PLS_INTEGER;
    -- Regla de diferencia volumétrica para un tanque (o todos)
    FUNCTION fn_evaluar_mediciones (p_desde IN DATE, p_hasta IN DATE,
                                    p_id_tanque IN NUMBER DEFAULT NULL) RETURN PLS_INTEGER;
    -- Alerta puntual por una carga rechazada por exceder la capacidad
    PROCEDURE pr_alertar_rechazo (p_id_transaccion IN NUMBER, p_litros IN NUMBER, p_capacidad IN NUMBER);
    -- Análisis completo (todas las reglas) sobre un periodo
    PROCEDURE pr_ejecutar_analisis (p_desde IN DATE, p_hasta IN DATE, p_total OUT NUMBER);
    PROCEDURE pr_ejecutar_analisis_job;
    -- Seguimiento
    PROCEDURE pr_cambiar_estado (p_id_alerta IN NUMBER, p_estado IN VARCHAR2, p_resolucion IN VARCHAR2);
    PROCEDURE pr_asignar_revisor (p_id_alerta IN NUMBER, p_id_usuario IN NUMBER);
END pkg_alertas;
/

CREATE OR REPLACE PACKAGE BODY pkg_alertas AS

    -- Inserta la alerta si no hay otra del mismo tipo y sujeto en [p_ini, p_fin]
    FUNCTION insertar (p_tipo        IN VARCHAR2,
                       p_severidad   IN VARCHAR2,
                       p_fecha       IN TIMESTAMP,
                       p_ini         IN TIMESTAMP,
                       p_fin         IN TIMESTAMP,
                       p_descripcion IN VARCHAR2,
                       p_codigo      IN VARCHAR2,
                       p_combustible IN VARCHAR2 DEFAULT NULL,
                       p_transaccion IN NUMBER DEFAULT NULL,
                       p_sucursal    IN NUMBER DEFAULT NULL,
                       p_persona     IN NUMBER DEFAULT NULL,
                       p_vehiculo    IN NUMBER DEFAULT NULL,
                       p_distancia   IN NUMBER DEFAULT NULL,
                       p_minutos     IN NUMBER DEFAULT NULL) RETURN PLS_INTEGER IS
        v_existe NUMBER;
        v_regla  NUMBER := fn_id_regla(p_codigo, p_combustible, p_fecha);
    BEGIN
        SELECT COUNT(*) INTO v_existe
          FROM alerta_fraude
         WHERE tipo_alerta = p_tipo
           AND fecha_alerta BETWEEN p_ini AND p_fin
           AND ((p_vehiculo IS NOT NULL AND id_vehiculo = p_vehiculo)
             OR (p_vehiculo IS NULL AND p_persona IS NOT NULL AND id_persona = p_persona)
             OR (p_vehiculo IS NULL AND p_persona IS NULL AND id_sucursal = p_sucursal
                 AND (p_transaccion IS NULL OR id_transaccion = p_transaccion)))
           AND ROWNUM = 1;
        IF v_existe > 0 THEN
            RETURN 0;
        END IF;
        INSERT INTO alerta_fraude (id_transaccion, id_sucursal, id_persona, id_vehiculo, id_regla, tipo_alerta,
                                   severidad, descripcion, distancia_km, tiempo_transcurrido_min, fecha_alerta)
        VALUES (p_transaccion, p_sucursal, p_persona, p_vehiculo, v_regla, p_tipo, p_severidad,
                SUBSTR(p_descripcion, 1, 255), p_distancia, p_minutos, p_fecha);
        RETURN 1;
    END insertar;

    -- -----------------------------------------------------------------
    -- Vehículo en dos estaciones que no se pueden recorrer en ese tiempo
    FUNCTION ubicacion_imposible (p_desde IN TIMESTAMP, p_hasta IN TIMESTAMP, p_vehiculo IN NUMBER)
    RETURN PLS_INTEGER IS
        v_n   PLS_INTEGER := 0;
        v_max NUMBER := fn_regla('VELOCIDAD_MAX_KMH', NULL, p_hasta);
    BEGIN
        IF v_max IS NULL THEN RETURN 0; END IF;
        FOR r IN (
            SELECT * FROM (
                SELECT c.id_transaccion, c.id_vehiculo, c.fecha_hora, e.id_sucursal, e.nombre,
                       LAG(e.nombre)      OVER w AS nombre_ant,
                       LAG(e.id_sucursal) OVER w AS suc_ant,
                       LAG(c.fecha_hora)  OVER w AS fecha_ant,
                       fn_distancia_km(LAG(e.latitud) OVER w, LAG(e.longitud) OVER w, e.latitud, e.longitud) AS km
                  FROM transaccion_carga c
                  JOIN surtidor s ON s.id_surtidor = c.id_surtidor
                  JOIN sucursal e ON e.id_sucursal = s.id_sucursal
                 WHERE c.estado = 'APROBADA' AND c.id_vehiculo IS NOT NULL
                   AND c.fecha_hora >= p_desde - INTERVAL '2' DAY AND c.fecha_hora <= p_hasta
                   AND (p_vehiculo IS NULL OR c.id_vehiculo = p_vehiculo)
                WINDOW w AS (PARTITION BY c.id_vehiculo ORDER BY c.fecha_hora))
             WHERE fecha_hora >= p_desde AND suc_ant IS NOT NULL AND suc_ant <> id_sucursal AND km > 10
               AND km / GREATEST((CAST(fecha_hora AS DATE) - CAST(fecha_ant AS DATE)) * 24, 1/60) > v_max)
        LOOP
            DECLARE
                v_min NUMBER := ROUND((CAST(r.fecha_hora AS DATE) - CAST(r.fecha_ant AS DATE)) * 1440);
                v_vel NUMBER := r.km / GREATEST(v_min / 60, 1/60);
            BEGIN
                v_n := v_n + insertar('UBICACION_IMPOSIBLE', fn_clasificar_severidad(v_vel, v_max),
                        r.fecha_hora, r.fecha_hora - INTERVAL '6' HOUR, r.fecha_hora,
                        'Cargas en ' || r.nombre_ant || ' y ' || r.nombre || ' separadas ' || ROUND(r.km) ||
                        ' km en ' || v_min || ' min (' || ROUND(v_vel) || ' km/h)',
                        'VELOCIDAD_MAX_KMH', p_transaccion => r.id_transaccion, p_vehiculo => r.id_vehiculo,
                        p_distancia => r.km, p_minutos => v_min);
            END;
        END LOOP;
        RETURN v_n;
    END ubicacion_imposible;

    -- -----------------------------------------------------------------
    -- Demasiadas cargas, o demasiado volumen, en la ventana del vehículo
    FUNCTION frecuencia_y_capacidad (p_desde IN TIMESTAMP, p_hasta IN TIMESTAMP, p_vehiculo IN NUMBER)
    RETURN PLS_INTEGER IS
        v_n        PLS_INTEGER := 0;
        v_max      NUMBER := fn_regla('MAX_CARGAS_PERIODO', NULL, p_hasta);
        v_horas    NUMBER := fn_regla('VENTANA_HORAS_FRECUENCIA', NULL, p_hasta);
        v_tanques  NUMBER := fn_regla('MAX_TANQUES_24H', NULL, p_hasta);
    BEGIN
        FOR r IN (
            SELECT x.*, m.capacidad_tanque_litros AS capacidad
              FROM (SELECT c.id_transaccion, c.id_vehiculo, c.fecha_hora,
                           COUNT(*) OVER (PARTITION BY c.id_vehiculo ORDER BY c.fecha_hora
                                          RANGE BETWEEN NUMTODSINTERVAL(NVL(v_horas, 24), 'HOUR') PRECEDING
                                                    AND CURRENT ROW) AS cargas,
                           SUM(c.litros_total) OVER (PARTITION BY c.id_vehiculo ORDER BY c.fecha_hora
                                          RANGE BETWEEN INTERVAL '24' HOUR PRECEDING AND CURRENT ROW) AS litros_24h
                      FROM transaccion_carga c
                     WHERE c.estado = 'APROBADA' AND c.id_vehiculo IS NOT NULL
                       AND c.fecha_hora >= p_desde - NUMTODSINTERVAL(GREATEST(NVL(v_horas, 24), 24), 'HOUR')
                       AND c.fecha_hora <= p_hasta
                       AND (p_vehiculo IS NULL OR c.id_vehiculo = p_vehiculo)) x
              JOIN vehiculo v        ON v.id_vehiculo = x.id_vehiculo
              JOIN modelo_vehiculo m ON m.id_modelo = v.id_modelo
             WHERE x.fecha_hora >= p_desde
               AND (x.cargas > v_max OR x.litros_24h > v_tanques * m.capacidad_tanque_litros)
             ORDER BY x.fecha_hora)
        LOOP
            IF r.cargas > v_max THEN
                v_n := v_n + insertar('FRECUENCIA_EXCEDIDA', fn_clasificar_severidad(r.cargas, v_max),
                        r.fecha_hora, r.fecha_hora - NUMTODSINTERVAL(v_horas, 'HOUR'), r.fecha_hora,
                        r.cargas || ' cargas en ' || v_horas || ' h (máximo ' || v_max || ')',
                        'MAX_CARGAS_PERIODO', p_transaccion => r.id_transaccion, p_vehiculo => r.id_vehiculo);
            END IF;
            IF r.litros_24h > v_tanques * r.capacidad THEN
                v_n := v_n + insertar('EXCEDE_CAPACIDAD_TANQUE',
                        fn_clasificar_severidad(r.litros_24h, v_tanques * r.capacidad),
                        r.fecha_hora, r.fecha_hora - INTERVAL '24' HOUR, r.fecha_hora,
                        ROUND(r.litros_24h, 1) || ' L en 24 h; tanque de ' || r.capacidad || ' L (' ||
                        ROUND(r.litros_24h / r.capacidad, 1) || ' tanques, máximo ' || v_tanques || ')',
                        'MAX_TANQUES_24H', p_transaccion => r.id_transaccion, p_vehiculo => r.id_vehiculo);
            END IF;
        END LOOP;
        RETURN v_n;
    END frecuencia_y_capacidad;

    -- -----------------------------------------------------------------
    FUNCTION bidones (p_desde IN TIMESTAMP, p_hasta IN TIMESTAMP, p_persona IN NUMBER)
    RETURN PLS_INTEGER IS
        v_n   PLS_INTEGER := 0;
        v_max NUMBER := fn_regla('MAX_LITROS_BIDON_SEMANA', NULL, p_hasta);
    BEGIN
        IF v_max IS NULL THEN RETURN 0; END IF;
        FOR r IN (
            SELECT * FROM (
                SELECT c.id_transaccion, c.fecha_hora, h.id_persona,
                       SUM(c.litros_total) OVER (PARTITION BY h.id_persona ORDER BY c.fecha_hora
                                    RANGE BETWEEN INTERVAL '7' DAY PRECEDING AND CURRENT ROW) AS litros_7d
                  FROM transaccion_carga c
                  JOIN huella_digital h ON h.id_huella = c.id_huella
                 WHERE c.estado = 'APROBADA' AND c.tipo_carga = 'BIDON'
                   AND c.fecha_hora >= p_desde - INTERVAL '7' DAY AND c.fecha_hora <= p_hasta
                   AND (p_persona IS NULL OR h.id_persona = p_persona))
             WHERE fecha_hora >= p_desde AND litros_7d > v_max
             ORDER BY fecha_hora)
        LOOP
            v_n := v_n + insertar('USO_BIDON_SOSPECHOSO', fn_clasificar_severidad(r.litros_7d, v_max),
                    r.fecha_hora, r.fecha_hora - INTERVAL '7' DAY, r.fecha_hora,
                    ROUND(r.litros_7d) || ' L en bidones en 7 días (máximo ' || v_max || ' L)',
                    'MAX_LITROS_BIDON_SEMANA', p_transaccion => r.id_transaccion, p_persona => r.id_persona);
        END LOOP;
        RETURN v_n;
    END bidones;

    -- -----------------------------------------------------------------
    -- Una persona que carga en muchos vehículos distintos en la semana
    FUNCTION concentracion (p_desde IN TIMESTAMP, p_hasta IN TIMESTAMP, p_persona IN NUMBER)
    RETURN PLS_INTEGER IS
        v_n   PLS_INTEGER := 0;
        v_max NUMBER := fn_regla('MAX_VEHICULOS_PERSONA_SEMANA', NULL, p_hasta);
    BEGIN
        IF v_max IS NULL THEN RETURN 0; END IF;
        FOR r IN (
            SELECT h.id_persona, TRUNC(CAST(c.fecha_hora AS DATE), 'IW') AS semana,
                   COUNT(DISTINCT c.id_vehiculo) AS vehiculos, SUM(c.litros_total) AS litros,
                   MAX(c.fecha_hora) AS ultima
              FROM transaccion_carga c
              JOIN huella_digital h ON h.id_huella = c.id_huella
             WHERE c.estado = 'APROBADA' AND c.id_vehiculo IS NOT NULL
               AND c.fecha_hora >= CAST(TRUNC(CAST(p_desde AS DATE), 'IW') AS TIMESTAMP) AND c.fecha_hora <= p_hasta
               AND (p_persona IS NULL OR h.id_persona = p_persona)
             GROUP BY h.id_persona, TRUNC(CAST(c.fecha_hora AS DATE), 'IW')
            HAVING COUNT(DISTINCT c.id_vehiculo) > v_max)
        LOOP
            v_n := v_n + insertar('CONCENTRACION_PROPIETARIO', fn_clasificar_severidad(r.vehiculos, v_max),
                    r.ultima, CAST(r.semana AS TIMESTAMP), CAST(r.semana + 7 - 1/86400 AS TIMESTAMP),
                    'Cargó en ' || r.vehiculos || ' vehículos distintos en la semana del ' ||
                    TO_CHAR(r.semana, 'DD/MM/YYYY') || ' (' || ROUND(r.litros) || ' L; máximo ' || v_max || ')',
                    'MAX_VEHICULOS_PERSONA_SEMANA', p_persona => r.id_persona);
        END LOOP;
        RETURN v_n;
    END concentracion;

    -- -----------------------------------------------------------------
    -- Consumo mensual real muy superior al esperado de la categoría. Del mes
    -- en curso solo se evalúa cuando ya transcurrieron al menos 20 días.
    FUNCTION consumo_excesivo (p_desde IN DATE, p_hasta IN DATE) RETURN PLS_INTEGER IS
        v_n      PLS_INTEGER := 0;
        v_umbral NUMBER := fn_regla('UMBRAL_EXCESO_CONSUMO_PCT', NULL, CAST(p_hasta AS TIMESTAMP));
        v_mes    DATE := TRUNC(p_desde, 'MM');
        v_fin    DATE;
        v_dias   NUMBER;
    BEGIN
        IF v_umbral IS NULL THEN RETURN 0; END IF;
        WHILE v_mes < p_hasta LOOP
            v_fin  := LEAST(ADD_MONTHS(v_mes, 1), p_hasta);
            v_dias := v_fin - v_mes;
            IF v_dias >= 20 THEN
                FOR r IN (
                    SELECT c.id_vehiculo, SUM(c.litros_total) AS litros, MAX(c.fecha_hora) AS ultima,
                           MAX(cv.consumo_esperado_litros_dia) * v_dias AS esperado
                      FROM transaccion_carga c
                      JOIN vehiculo v            ON v.id_vehiculo = c.id_vehiculo
                      JOIN modelo_vehiculo m     ON m.id_modelo = v.id_modelo
                      JOIN categoria_vehiculo cv ON cv.id_categoria = m.id_categoria
                     WHERE c.estado = 'APROBADA'
                       AND c.fecha_hora >= CAST(v_mes AS TIMESTAMP) AND c.fecha_hora < CAST(v_fin AS TIMESTAMP)
                     GROUP BY c.id_vehiculo
                    HAVING SUM(c.litros_total) > MAX(cv.consumo_esperado_litros_dia) * v_dias * (1 + v_umbral / 100))
                LOOP
                    DECLARE
                        v_exceso NUMBER := (r.litros / r.esperado - 1) * 100;
                    BEGIN
                        v_n := v_n + insertar('CONSUMO_EXCESIVO', fn_clasificar_severidad(v_exceso, v_umbral),
                                r.ultima, CAST(v_mes AS TIMESTAMP), CAST(ADD_MONTHS(v_mes, 1) - 1/86400 AS TIMESTAMP),
                                'Consumo de ' || TO_CHAR(v_mes, 'MM/YYYY') || ': ' || ROUND(r.litros) ||
                                ' L frente a ' || ROUND(r.esperado) || ' L esperados (+' || ROUND(v_exceso) || ' %)',
                                'UMBRAL_EXCESO_CONSUMO_PCT', p_vehiculo => r.id_vehiculo);
                    END;
                END LOOP;
            END IF;
            v_mes := ADD_MONTHS(v_mes, 1);
        END LOOP;
        RETURN v_n;
    END consumo_excesivo;

    -- -----------------------------------------------------------------
    FUNCTION fn_evaluar_mediciones (p_desde IN DATE, p_hasta IN DATE, p_id_tanque IN NUMBER DEFAULT NULL)
    RETURN PLS_INTEGER IS
        v_n      PLS_INTEGER := 0;
        v_umbral NUMBER := fn_regla('UMBRAL_DIFERENCIA_VOLUMETRICA_PCT', NULL, CAST(p_hasta AS TIMESTAMP));
    BEGIN
        IF v_umbral IS NULL THEN RETURN 0; END IF;
        FOR r IN (SELECT * FROM v_medicion_diferencia
                   WHERE (p_id_tanque IS NULL OR id_tanque = p_id_tanque)
                     AND fecha_hora >= CAST(p_desde AS TIMESTAMP) AND fecha_hora <= CAST(p_hasta AS TIMESTAMP)
                     AND ABS(pct_capacidad) > v_umbral)
        LOOP
            v_n := v_n + insertar('DIFERENCIA_VOLUMETRICA', fn_clasificar_severidad(ABS(r.pct_capacidad), v_umbral),
                    r.fecha_hora, r.fecha_hora - INTERVAL '12' HOUR, r.fecha_hora + INTERVAL '12' HOUR,
                    'Tanque de ' || r.tipo_combustible || ': variación de ' || r.diferencia_incremental ||
                    ' L (' || r.pct_capacidad || ' % de la capacidad) respecto del saldo estimado',
                    'UMBRAL_DIFERENCIA_VOLUMETRICA_PCT', p_sucursal => r.id_sucursal);
        END LOOP;
        RETURN v_n;
    END fn_evaluar_mediciones;

    -- -----------------------------------------------------------------
    -- Ventas diarias muy superiores al historial de la propia estación: deben
    -- superar el porcentaje configurado, tres desviaciones estándar (carta de
    -- control) y un excedente mínimo en litros, para no alertar por la
    -- variación normal de las estaciones pequeñas.
    FUNCTION ventas_inusuales (p_desde IN DATE, p_hasta IN DATE) RETURN PLS_INTEGER IS
        v_n      PLS_INTEGER := 0;
        v_umbral NUMBER := fn_regla('UMBRAL_VENTAS_INUSUALES_PCT', NULL, CAST(p_hasta AS TIMESTAMP));
        v_minimo NUMBER := NVL(fn_regla('MIN_LITROS_VENTAS_INUSUALES', NULL, CAST(p_hasta AS TIMESTAMP)), 0);
    BEGIN
        IF v_umbral IS NULL THEN RETURN 0; END IF;
        FOR r IN (
            WITH diario AS (
                SELECT s.id_sucursal, TRUNC(CAST(c.fecha_hora AS DATE)) AS dia, SUM(c.litros_total) AS litros
                  FROM transaccion_carga c
                  JOIN surtidor s ON s.id_surtidor = c.id_surtidor
                 WHERE c.estado = 'APROBADA'
                   AND c.fecha_hora >= CAST(p_desde - 35 AS TIMESTAMP) AND c.fecha_hora < CAST(TRUNC(p_hasta) AS TIMESTAMP)
                 GROUP BY s.id_sucursal, TRUNC(CAST(c.fecha_hora AS DATE))
            ), base AS (
                SELECT id_sucursal, dia, litros,
                       AVG(litros)    OVER w AS promedio,
                       STDDEV(litros) OVER w AS desviacion,
                       COUNT(*)       OVER w AS dias
                  FROM diario
                WINDOW w AS (PARTITION BY id_sucursal ORDER BY dia ROWS BETWEEN 28 PRECEDING AND 1 PRECEDING)
            )
            SELECT * FROM base
             WHERE dia >= TRUNC(p_desde) AND dias >= 14
               AND litros > promedio * (1 + v_umbral / 100)
               AND litros - promedio >= GREATEST(3 * NVL(desviacion, 0), v_minimo))
        LOOP
            DECLARE
                v_pct NUMBER := (r.litros / r.promedio - 1) * 100;
            BEGIN
                v_n := v_n + insertar('VENTAS_INUSUALES_ESTACION', fn_clasificar_severidad(v_pct, v_umbral),
                        CAST(r.dia + 86399/86400 AS TIMESTAMP), CAST(r.dia - 6 AS TIMESTAMP),
                        CAST(r.dia + 86399/86400 AS TIMESTAMP),
                        'Ventas del ' || TO_CHAR(r.dia, 'DD/MM/YYYY') || ': ' || ROUND(r.litros) || ' L, +' ||
                        ROUND(v_pct) || ' % sobre el promedio de 28 días (' || ROUND(r.promedio) || ' L)',
                        'UMBRAL_VENTAS_INUSUALES_PCT', p_sucursal => r.id_sucursal);
            END;
        END LOOP;
        RETURN v_n;
    END ventas_inusuales;

    -- -----------------------------------------------------------------
    PROCEDURE pr_alertar_rechazo (p_id_transaccion IN NUMBER, p_litros IN NUMBER, p_capacidad IN NUMBER) IS
        v_veh   NUMBER;
        v_fecha TIMESTAMP;
        v_n     PLS_INTEGER;
    BEGIN
        SELECT id_vehiculo, fecha_hora INTO v_veh, v_fecha
          FROM transaccion_carga WHERE id_transaccion = p_id_transaccion;
        v_n := insertar('EXCEDE_CAPACIDAD_TANQUE', fn_clasificar_severidad(p_litros, p_capacidad),
                        v_fecha, v_fecha - INTERVAL '1' MINUTE, v_fecha,
                        'Carga rechazada: ' || p_litros || ' L solicitados para un tanque de ' || p_capacidad || ' L',
                        'MAX_TANQUES_24H', p_transaccion => p_id_transaccion, p_vehiculo => v_veh);
    END pr_alertar_rechazo;

    FUNCTION fn_evaluar_transaccion (p_id_transaccion IN NUMBER) RETURN PLS_INTEGER IS
        v_veh     NUMBER;
        v_persona NUMBER;
        v_tipo    VARCHAR2(10);
        v_fecha   TIMESTAMP;
        v_n       PLS_INTEGER := 0;
    BEGIN
        SELECT c.id_vehiculo, h.id_persona, c.tipo_carga, c.fecha_hora
          INTO v_veh, v_persona, v_tipo, v_fecha
          FROM transaccion_carga c
          JOIN huella_digital h ON h.id_huella = c.id_huella
         WHERE c.id_transaccion = p_id_transaccion;
        IF v_veh IS NOT NULL THEN
            v_n := ubicacion_imposible(v_fecha, v_fecha, v_veh)
                 + frecuencia_y_capacidad(v_fecha, v_fecha, v_veh)
                 + concentracion(v_fecha, v_fecha, v_persona);
        END IF;
        IF v_tipo = 'BIDON' THEN
            v_n := v_n + bidones(v_fecha, v_fecha, v_persona);
        END IF;
        RETURN v_n;
    END fn_evaluar_transaccion;

    PROCEDURE ejecutar (p_desde IN DATE, p_hasta IN DATE, p_total OUT NUMBER) IS
        v_d TIMESTAMP := CAST(p_desde AS TIMESTAMP);
        v_h TIMESTAMP := CAST(p_hasta AS TIMESTAMP);
        v_n PLS_INTEGER := 0;
    BEGIN
        IF p_desde IS NULL OR p_hasta IS NULL OR p_hasta <= p_desde THEN
            RAISE_APPLICATION_ERROR(-20006, 'Periodo de análisis inválido.');
        END IF;
        v_n := v_n + ubicacion_imposible(v_d, v_h, NULL);
        v_n := v_n + frecuencia_y_capacidad(v_d, v_h, NULL);
        v_n := v_n + bidones(v_d, v_h, NULL);
        v_n := v_n + concentracion(v_d, v_h, NULL);
        v_n := v_n + consumo_excesivo(p_desde, p_hasta);
        v_n := v_n + fn_evaluar_mediciones(p_desde, p_hasta);
        v_n := v_n + ventas_inusuales(p_desde, p_hasta);
        p_total := v_n;
    END ejecutar;

    PROCEDURE pr_ejecutar_analisis (p_desde IN DATE, p_hasta IN DATE, p_total OUT NUMBER) IS
    BEGIN
        SAVEPOINT sp_analisis;
        pkg_contexto.pr_exigir_rol('ADMIN,INSPECTOR_ANH');
        ejecutar(p_desde, p_hasta, p_total);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_analisis;
            RAISE;
    END pr_ejecutar_analisis;

    PROCEDURE pr_ejecutar_analisis_job IS
        v_total NUMBER;
    BEGIN
        ejecutar(SYSDATE - 2, SYSDATE, v_total);
        COMMIT;
    END pr_ejecutar_analisis_job;

    -- -----------------------------------------------------------------
    PROCEDURE pr_cambiar_estado (p_id_alerta IN NUMBER, p_estado IN VARCHAR2, p_resolucion IN VARCHAR2) IS
    BEGIN
        SAVEPOINT sp_estado;
        pkg_contexto.pr_exigir_rol('ADMIN,INSPECTOR_ANH');
        UPDATE alerta_fraude
           SET estado = UPPER(p_estado),
               resolucion = SUBSTR(TRIM(p_resolucion), 1, 255),
               id_usuario_revisor = NVL(pkg_contexto.fn_id_usuario, id_usuario_revisor)
         WHERE id_alerta = p_id_alerta;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20021, 'No existe la alerta ' || p_id_alerta || '.');
        END IF;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_estado;
            RAISE;
    END pr_cambiar_estado;

    PROCEDURE pr_asignar_revisor (p_id_alerta IN NUMBER, p_id_usuario IN NUMBER) IS
        v_rol rol.codigo%TYPE;
    BEGIN
        SAVEPOINT sp_asignar;
        pkg_contexto.pr_exigir_rol('ADMIN,INSPECTOR_ANH');
        BEGIN
            SELECT r.codigo INTO v_rol
              FROM usuario_sistema u JOIN rol r ON r.id_rol = u.id_rol
             WHERE u.id_usuario = p_id_usuario AND u.activo = 1;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20023, 'Usuario revisor inexistente o inactivo.');
        END;
        IF v_rol NOT IN ('ADMIN', 'INSPECTOR_ANH') THEN
            RAISE_APPLICATION_ERROR(-20023, 'Solo se asignan alertas a inspectores de la ANH o administradores.');
        END IF;
        UPDATE alerta_fraude
           SET id_usuario_revisor = p_id_usuario,
               estado = CASE estado WHEN 'ABIERTA' THEN 'EN_REVISION' ELSE estado END
         WHERE id_alerta = p_id_alerta AND estado IN ('ABIERTA', 'EN_REVISION');
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20022, 'La alerta no existe o ya está cerrada.');
        END IF;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK TO sp_asignar;
            RAISE;
    END pr_asignar_revisor;

END pkg_alertas;
/
