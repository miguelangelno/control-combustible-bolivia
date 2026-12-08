-- =====================================================================
--  02_logica/02_funciones.sql
--  Ejecutar como: COMBUSTIBLE
--  Funciones de cálculo reutilizables (reglas, precios, distancia, saldo
--  de tanques, consumo esperado y real, autonomía y riesgo).
-- =====================================================================
SET DEFINE OFF
PROMPT >> Funciones

-- Distancia en línea recta (fórmula de Haversine), en kilómetros
CREATE OR REPLACE FUNCTION fn_distancia_km (p_lat1 IN NUMBER, p_lon1 IN NUMBER,
                                            p_lat2 IN NUMBER, p_lon2 IN NUMBER)
RETURN NUMBER DETERMINISTIC AUTHID DEFINER IS
    c_pi CONSTANT NUMBER := ACOS(-1);
    v_a  NUMBER;
BEGIN
    IF p_lat1 IS NULL OR p_lon1 IS NULL OR p_lat2 IS NULL OR p_lon2 IS NULL THEN
        RETURN NULL;
    END IF;
    v_a := POWER(SIN((p_lat2 - p_lat1) * c_pi / 360), 2)
           + COS(p_lat1 * c_pi / 180) * COS(p_lat2 * c_pi / 180)
           * POWER(SIN((p_lon2 - p_lon1) * c_pi / 360), 2);
    RETURN ROUND(2 * 6371 * ASIN(LEAST(1, SQRT(v_a))), 2);
END fn_distancia_km;
/

-- Identificador de la regla vigente: primero la específica del combustible,
-- si no existe, la general (tipo_combustible NULL). NULL si no hay regla activa.
CREATE OR REPLACE FUNCTION fn_id_regla (p_codigo IN VARCHAR2,
                                        p_tipo_combustible IN VARCHAR2 DEFAULT NULL,
                                        p_fecha IN TIMESTAMP DEFAULT NULL)
RETURN NUMBER AUTHID DEFINER IS
    v_fecha TIMESTAMP := NVL(p_fecha, SYSTIMESTAMP);
    v_id    NUMBER;
BEGIN
    SELECT id_regla INTO v_id
      FROM (SELECT id_regla
              FROM regla_negocio
             WHERE codigo = p_codigo
               AND activa = 1
               AND (tipo_combustible = p_tipo_combustible OR tipo_combustible IS NULL)
               AND vigente_desde <= v_fecha
               AND (vigente_hasta IS NULL OR vigente_hasta > v_fecha)
             ORDER BY tipo_combustible NULLS LAST, vigente_desde DESC)
     WHERE ROWNUM = 1;
    RETURN v_id;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_id_regla;
/

CREATE OR REPLACE FUNCTION fn_regla (p_codigo IN VARCHAR2,
                                     p_tipo_combustible IN VARCHAR2 DEFAULT NULL,
                                     p_fecha IN TIMESTAMP DEFAULT NULL)
RETURN NUMBER AUTHID DEFINER IS
    v_id    NUMBER := fn_id_regla(p_codigo, p_tipo_combustible, p_fecha);
    v_valor NUMBER;
BEGIN
    IF v_id IS NULL THEN
        RETURN NULL;
    END IF;
    SELECT valor_numerico INTO v_valor FROM regla_negocio WHERE id_regla = v_id;
    RETURN v_valor;
END fn_regla;
/

CREATE OR REPLACE FUNCTION fn_precio_vigente (p_tipo_combustible IN VARCHAR2,
                                              p_tipo_precio      IN VARCHAR2,
                                              p_fecha            IN TIMESTAMP DEFAULT NULL)
RETURN NUMBER AUTHID DEFINER IS
    v_fecha  TIMESTAMP := NVL(p_fecha, SYSTIMESTAMP);
    v_precio precio_combustible.precio_unidad%TYPE;
BEGIN
    SELECT precio_unidad INTO v_precio
      FROM precio_combustible
     WHERE tipo_combustible = p_tipo_combustible
       AND tipo_precio = p_tipo_precio
       AND vigente_desde <= v_fecha
       AND (vigente_hasta IS NULL OR vigente_hasta > v_fecha);
    RETURN v_precio;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'No hay precio ' || p_tipo_precio || ' vigente para ' || p_tipo_combustible || '.');
END fn_precio_vigente;
/

-- Saldo estimado = stock inicial + despachos de YPFB - ventas aprobadas
CREATE OR REPLACE FUNCTION fn_saldo_tanque (p_id_tanque IN NUMBER, p_hasta IN TIMESTAMP DEFAULT NULL)
RETURN NUMBER AUTHID DEFINER IS
    v_hasta TIMESTAMP := NVL(p_hasta, SYSTIMESTAMP);
    v_t     tanque_estacion%ROWTYPE;
    v_rec   NUMBER;
    v_ven   NUMBER;
BEGIN
    SELECT * INTO v_t FROM tanque_estacion WHERE id_tanque = p_id_tanque;

    SELECT NVL(SUM(litros), 0) INTO v_rec
      FROM despacho_ypfb
     WHERE id_sucursal = v_t.id_sucursal AND tipo_combustible = v_t.tipo_combustible
       AND fecha_hora >= v_t.fecha_stock_inicial AND fecha_hora <= v_hasta;

    SELECT NVL(SUM(c.litros_total), 0) INTO v_ven
      FROM surtidor s
      JOIN transaccion_carga c ON c.id_surtidor = s.id_surtidor
     WHERE s.id_sucursal = v_t.id_sucursal AND s.tipo_combustible = v_t.tipo_combustible
       AND c.estado = 'APROBADA'
       AND c.fecha_hora >= v_t.fecha_stock_inicial AND c.fecha_hora <= v_hasta;

    RETURN ROUND(v_t.stock_inicial_litros + v_rec - v_ven, 2);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20005, 'No existe el tanque ' || p_id_tanque || '.');
END fn_saldo_tanque;
/

-- Autonomía en días: saldo / ritmo medio diario de ventas de los últimos N días
CREATE OR REPLACE FUNCTION fn_autonomia_tanque (p_id_tanque IN NUMBER, p_dias IN NUMBER DEFAULT 14)
RETURN NUMBER AUTHID DEFINER IS
    v_ritmo NUMBER;
BEGIN
    SELECT NVL(SUM(c.litros_total), 0) / GREATEST(p_dias, 1) INTO v_ritmo
      FROM tanque_estacion t
      JOIN surtidor s ON s.id_sucursal = t.id_sucursal AND s.tipo_combustible = t.tipo_combustible
      JOIN transaccion_carga c ON c.id_surtidor = s.id_surtidor
     WHERE t.id_tanque = p_id_tanque
       AND c.estado = 'APROBADA'
       AND c.fecha_hora >= CAST(SYSDATE - p_dias AS TIMESTAMP);
    IF v_ritmo <= 0 THEN
        RETURN NULL;
    END IF;
    RETURN ROUND(GREATEST(fn_saldo_tanque(p_id_tanque), 0) / v_ritmo, 2);
END fn_autonomia_tanque;
/

CREATE OR REPLACE FUNCTION fn_consumo_acumulado (p_id_vehiculo IN NUMBER, p_desde IN DATE, p_hasta IN DATE)
RETURN NUMBER AUTHID DEFINER IS
    v_total NUMBER;
BEGIN
    SELECT NVL(SUM(litros_total), 0) INTO v_total
      FROM transaccion_carga
     WHERE id_vehiculo = p_id_vehiculo AND estado = 'APROBADA'
       AND fecha_hora >= CAST(p_desde AS TIMESTAMP) AND fecha_hora < CAST(p_hasta AS TIMESTAMP);
    RETURN v_total;
END fn_consumo_acumulado;
/

CREATE OR REPLACE FUNCTION fn_consumo_esperado (p_id_vehiculo IN NUMBER, p_dias IN NUMBER)
RETURN NUMBER AUTHID DEFINER IS
    v_base NUMBER;
BEGIN
    SELECT cv.consumo_esperado_litros_dia INTO v_base
      FROM vehiculo v
      JOIN modelo_vehiculo m     ON m.id_modelo = v.id_modelo
      JOIN categoria_vehiculo cv ON cv.id_categoria = m.id_categoria
     WHERE v.id_vehiculo = p_id_vehiculo;
    RETURN ROUND(v_base * p_dias, 2);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'No existe el vehículo ' || p_id_vehiculo || '.');
END fn_consumo_esperado;
/

-- Índice real / esperado (1 = conforme; > 1,5 supera el umbral por defecto)
CREATE OR REPLACE FUNCTION fn_indice_consumo (p_id_vehiculo IN NUMBER, p_desde IN DATE, p_hasta IN DATE)
RETURN NUMBER AUTHID DEFINER IS
    v_esperado NUMBER := fn_consumo_esperado(p_id_vehiculo, GREATEST(p_hasta - p_desde, 1));
BEGIN
    IF v_esperado = 0 THEN
        RETURN NULL;
    END IF;
    RETURN ROUND(fn_consumo_acumulado(p_id_vehiculo, p_desde, p_hasta) / v_esperado, 3);
END fn_indice_consumo;
/

-- Diferencia en litros entre el consumo real y el esperado del periodo
-- (positiva = el vehículo adquirió más de lo que su categoría justifica)
CREATE OR REPLACE FUNCTION fn_diferencia_consumo (p_id_vehiculo IN NUMBER, p_desde IN DATE, p_hasta IN DATE)
RETURN NUMBER AUTHID DEFINER IS
BEGIN
    RETURN ROUND(fn_consumo_acumulado(p_id_vehiculo, p_desde, p_hasta)
                 - fn_consumo_esperado(p_id_vehiculo, GREATEST(p_hasta - p_desde, 1)), 2);
END fn_diferencia_consumo;
/

CREATE OR REPLACE FUNCTION fn_nivel_riesgo_vehiculo (p_id_vehiculo IN NUMBER)
RETURN VARCHAR2 AUTHID DEFINER IS
    v_puntos NUMBER;
BEGIN
    SELECT NVL(SUM(CASE severidad WHEN 'CRITICA' THEN 8 WHEN 'ALTA' THEN 4 WHEN 'MEDIA' THEN 2 ELSE 1 END), 0)
      INTO v_puntos
      FROM alerta_fraude
     WHERE id_vehiculo = p_id_vehiculo AND estado <> 'DESCARTADA'
       AND fecha_alerta >= CAST(SYSDATE - 90 AS TIMESTAMP);
    RETURN CASE WHEN v_puntos >= 12 THEN 'ALTO' WHEN v_puntos >= 4 THEN 'MEDIO'
                WHEN v_puntos > 0 THEN 'BAJO' ELSE 'SIN_RIESGO' END;
END fn_nivel_riesgo_vehiculo;
/

CREATE OR REPLACE FUNCTION fn_clasificar_severidad (p_valor IN NUMBER, p_umbral IN NUMBER)
RETURN VARCHAR2 DETERMINISTIC AUTHID DEFINER IS
    v_razon NUMBER := p_valor / NULLIF(p_umbral, 0);
BEGIN
    RETURN CASE WHEN v_razon >= 2.5 THEN 'CRITICA' WHEN v_razon >= 1.7 THEN 'ALTA'
                WHEN v_razon >= 1.2 THEN 'MEDIA' ELSE 'BAJA' END;
END fn_clasificar_severidad;
/
