-- =====================================================================
--  02_logica/10_pkg_reportes.sql
--  Ejecutar como: COMBUSTIBLE
--  Procedimientos analíticos:
--    * PR_ANALIZAR_HISTORIAL    historial de abastecimiento de un vehículo
--    * PR_REPORTE_ESTADISTICO   ventas, tendencia, ranking y comparación
--    * PR_REPORTE_ALERTAS       clasificación, gestión y reincidencia
--  Cada uno devuelve SYS_REFCURSOR (consumidos por la API/GUI) y tiene una
--  variante PR_IMPRIMIR_* que presenta el mismo resultado con DBMS_OUTPUT
--  (demostración en SQL*Plus) mediante un impresor genérico DBMS_SQL.
--  Solo las cargas APROBADAS cuentan como consumo.
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_REPORTES

CREATE OR REPLACE PACKAGE pkg_reportes AUTHID DEFINER AS

    PROCEDURE pr_analizar_historial (p_placa       IN  VARCHAR2,
                                     p_desde       IN  DATE,
                                     p_hasta       IN  DATE,
                                     p_resumen     OUT SYS_REFCURSOR,
                                     p_operaciones OUT SYS_REFCURSOR,
                                     p_alertas     OUT SYS_REFCURSOR);

    PROCEDURE pr_reporte_estadistico (p_desde       IN  DATE,
                                      p_hasta       IN  DATE,
                                      p_id_sucursal IN  NUMBER,
                                      p_ventas      OUT SYS_REFCURSOR,
                                      p_tendencia   OUT SYS_REFCURSOR,
                                      p_ranking     OUT SYS_REFCURSOR,
                                      p_comparacion OUT SYS_REFCURSOR);

    PROCEDURE pr_reporte_alertas (p_desde        IN  DATE,
                                  p_hasta        IN  DATE,
                                  p_por_tipo     OUT SYS_REFCURSOR,
                                  p_por_estado   OUT SYS_REFCURSOR,
                                  p_reincidentes OUT SYS_REFCURSOR,
                                  p_temporal     OUT SYS_REFCURSOR);

    -- Variantes de consola (SQL*Plus / SQLcl con SET SERVEROUTPUT ON)
    PROCEDURE pr_imprimir_historial  (p_placa IN VARCHAR2, p_desde IN DATE DEFAULT NULL, p_hasta IN DATE DEFAULT NULL);
    PROCEDURE pr_imprimir_estadistico(p_desde IN DATE, p_hasta IN DATE, p_id_sucursal IN NUMBER DEFAULT NULL);
    PROCEDURE pr_imprimir_alertas    (p_desde IN DATE, p_hasta IN DATE);

    -- Refresco de las vistas materializadas del dashboard
    PROCEDURE pr_refrescar_mv;
END pkg_reportes;
/

CREATE OR REPLACE PACKAGE BODY pkg_reportes AS

    c_roles_consulta CONSTANT VARCHAR2(60) := 'ADMIN,ANALISTA,INSPECTOR_ANH';

    PROCEDURE validar_periodo (p_desde IN DATE, p_hasta IN DATE) IS
    BEGIN
        IF p_desde IS NULL OR p_hasta IS NULL OR p_hasta <= p_desde THEN
            RAISE_APPLICATION_ERROR(-20090, 'Periodo inválido: la fecha final debe ser posterior a la inicial.');
        END IF;
        IF p_hasta - p_desde > 731 THEN
            RAISE_APPLICATION_ERROR(-20090, 'El periodo máximo de un reporte es de 2 años.');
        END IF;
    END validar_periodo;

    -- -----------------------------------------------------------------
    -- Impresor genérico: convierte cualquier SYS_REFCURSOR a cursor
    -- DBMS_SQL, describe sus columnas y lo imprime en forma tabular o
    -- vertical (registro único).
    -- -----------------------------------------------------------------
    PROCEDURE imprimir (p_titulo    IN     VARCHAR2,
                        p_cursor    IN OUT SYS_REFCURSOR,
                        p_vertical  IN     BOOLEAN     DEFAULT FALSE,
                        p_max_filas IN     PLS_INTEGER DEFAULT 50) IS
        TYPE t_anchos IS TABLE OF PLS_INTEGER INDEX BY PLS_INTEGER;
        v_c      INTEGER;
        v_ncols  INTEGER;
        v_desc   DBMS_SQL.DESC_TAB2;
        v_valor  VARCHAR2(4000);
        v_linea  VARCHAR2(32767);
        v_filas  PLS_INTEGER := 0;
        v_total  PLS_INTEGER := 0;
        v_ancho  t_anchos;
        v_etiq   PLS_INTEGER := 0;
    BEGIN
        v_c := DBMS_SQL.TO_CURSOR_NUMBER(p_cursor);
        DBMS_SQL.DESCRIBE_COLUMNS2(v_c, v_ncols, v_desc);
        FOR i IN 1 .. v_ncols LOOP
            DBMS_SQL.DEFINE_COLUMN(v_c, i, v_valor, 4000);
            v_ancho(i) := LEAST(30, GREATEST(LENGTH(v_desc(i).col_name),
                                             CASE
                                                  WHEN v_desc(i).col_type = 2 THEN 12            -- NUMBER
                                                  WHEN v_desc(i).col_type IN (12, 180) THEN 18   -- DATE / TIMESTAMP
                                                  ELSE LEAST(v_desc(i).col_max_len, 26)
                                             END));
            v_etiq := GREATEST(v_etiq, LENGTH(v_desc(i).col_name));
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== ' || p_titulo || ' ' || RPAD('=', GREATEST(3, 70 - LENGTH(p_titulo)), '='));
        IF NOT p_vertical THEN
            v_linea := NULL;
            FOR i IN 1 .. v_ncols LOOP
                v_linea := v_linea || RPAD(LOWER(SUBSTR(v_desc(i).col_name, 1, v_ancho(i))), v_ancho(i)) || ' ';
            END LOOP;
            DBMS_OUTPUT.PUT_LINE(RTRIM(v_linea));
            v_linea := NULL;
            FOR i IN 1 .. v_ncols LOOP
                v_linea := v_linea || RPAD('-', v_ancho(i), '-') || ' ';
            END LOOP;
            DBMS_OUTPUT.PUT_LINE(RTRIM(v_linea));
        END IF;

        WHILE DBMS_SQL.FETCH_ROWS(v_c) > 0 LOOP
            v_total := v_total + 1;
            CONTINUE WHEN v_total > p_max_filas;
            v_filas := v_filas + 1;
            v_linea := NULL;
            FOR i IN 1 .. v_ncols LOOP
                DBMS_SQL.COLUMN_VALUE(v_c, i, v_valor);
                IF p_vertical THEN
                    DBMS_OUTPUT.PUT_LINE('  ' || RPAD(LOWER(v_desc(i).col_name), v_etiq) || ' : ' || NVL(v_valor, '-'));
                ELSIF v_desc(i).col_type = 2 THEN
                    v_linea := v_linea || LPAD(NVL(SUBSTR(v_valor, 1, v_ancho(i)), ' '), v_ancho(i)) || ' ';
                ELSE
                    v_linea := v_linea || RPAD(NVL(SUBSTR(v_valor, 1, v_ancho(i)), ' '), v_ancho(i)) || ' ';
                END IF;
            END LOOP;
            IF NOT p_vertical THEN
                DBMS_OUTPUT.PUT_LINE(RTRIM(v_linea));
            END IF;
        END LOOP;
        DBMS_SQL.CLOSE_CURSOR(v_c);

        IF v_total = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  (sin resultados)');
        ELSIF v_total > v_filas THEN
            DBMS_OUTPUT.PUT_LINE('  ... ' || v_filas || ' de ' || v_total || ' filas mostradas');
        ELSIF NOT p_vertical THEN
            DBMS_OUTPUT.PUT_LINE('  (' || v_total || ' filas)');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            IF v_c IS NOT NULL AND DBMS_SQL.IS_OPEN(v_c) THEN
                DBMS_SQL.CLOSE_CURSOR(v_c);
            END IF;
            RAISE;
    END imprimir;

    -- -----------------------------------------------------------------
    -- Historial de abastecimiento de un vehículo
    --   resumen     : consumo real vs esperado, índice, riesgo, máximo
    --                 acumulado en 24 h (ventana RANGE), intervalo medio y
    --                 cupo subvencionado vigente.
    --   operaciones : cada carga con tiempo y distancia respecto de la
    --                 anterior (LAG + Haversine) y acumulados.
    --   alertas     : alertas del vehículo en el periodo.
    -- -----------------------------------------------------------------
    PROCEDURE pr_analizar_historial (p_placa       IN  VARCHAR2,
                                     p_desde       IN  DATE,
                                     p_hasta       IN  DATE,
                                     p_resumen     OUT SYS_REFCURSOR,
                                     p_operaciones OUT SYS_REFCURSOR,
                                     p_alertas     OUT SYS_REFCURSOR) IS
        v_id     vehiculo.id_vehiculo%TYPE;
        v_desde  DATE := NVL(p_desde, ADD_MONTHS(TRUNC(SYSDATE), -6));
        v_hasta  DATE := NVL(p_hasta, SYSDATE);
        v_t_ini  TIMESTAMP;
        v_t_fin  TIMESTAMP;
        v_dias   NUMBER;
    BEGIN
        pkg_contexto.pr_exigir_rol(c_roles_consulta);
        validar_periodo(v_desde, v_hasta);
        v_dias  := ROUND(v_hasta - v_desde, 2);
        v_t_ini := CAST(v_desde AS TIMESTAMP);
        v_t_fin := CAST(v_hasta AS TIMESTAMP);

        BEGIN
            SELECT id_vehiculo INTO v_id FROM vehiculo WHERE placa = UPPER(REPLACE(TRIM(p_placa), ' '));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20001, 'No existe un vehículo con placa ' || p_placa || '.');
        END;

        OPEN p_resumen FOR
            SELECT vd.id_vehiculo, vd.placa, vd.marca || ' ' || vd.modelo AS vehiculo, vd.anio_modelo,
                   vd.categoria, vd.cilindrada_cc, vd.tipo_combustible, vd.activo,
                   vd.capacidad_tanque_litros,
                   CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN vd.propietario
                        ELSE pa.iniciales END                                      AS propietario,
                   v_desde AS desde, v_hasta AS hasta, v_dias AS dias_periodo,
                   s.operaciones, s.litros, s.litros_subvencionados, s.litros_internacionales, s.monto,
                   s.promedio_carga_litros, s.max_carga_litros, s.estaciones, s.personas_que_cargaron,
                   s.intervalo_promedio_horas,
                   s.max_24h_litros,
                   ROUND(s.max_24h_litros / vd.capacidad_tanque_litros, 2)         AS max_24h_en_tanques,
                   s.no_aprobadas,
                   vd.consumo_esperado_litros_dia,
                   fn_consumo_esperado(vd.id_vehiculo, v_dias)                      AS consumo_esperado_litros,
                   ROUND(s.litros - fn_consumo_esperado(vd.id_vehiculo, v_dias), 2) AS diferencia_litros,
                   fn_indice_consumo(vd.id_vehiculo, v_desde, v_hasta)              AS indice_consumo,
                   fn_nivel_riesgo_vehiculo(vd.id_vehiculo)                         AS nivel_riesgo_90d,
                   sv.litros_asignados   AS cupo_vigente_litros,
                   sv.litros_consumidos  AS cupo_consumido_litros,
                   sv.estado             AS cupo_estado
              FROM v_vehiculo_detalle vd
              JOIN v_persona_anonima pa ON pa.id_persona = vd.id_propietario
             CROSS JOIN (SELECT COUNT(CASE WHEN x.estado = 'APROBADA' THEN 1 END)                             AS operaciones,
                                NVL(SUM(CASE WHEN x.estado = 'APROBADA' THEN x.litros_total END), 0)           AS litros,
                                NVL(SUM(CASE WHEN x.estado = 'APROBADA' THEN x.litros_subvencionados END), 0)  AS litros_subvencionados,
                                NVL(SUM(CASE WHEN x.estado = 'APROBADA' THEN x.litros_internacionales END), 0) AS litros_internacionales,
                                NVL(SUM(CASE WHEN x.estado = 'APROBADA' THEN x.monto_total END), 0)            AS monto,
                                ROUND(AVG(CASE WHEN x.estado = 'APROBADA' THEN x.litros_total END), 2)         AS promedio_carga_litros,
                                MAX(CASE WHEN x.estado = 'APROBADA' THEN x.litros_total END)                   AS max_carga_litros,
                                COUNT(DISTINCT x.id_sucursal)                                                  AS estaciones,
                                COUNT(DISTINCT x.id_persona_carga)                                             AS personas_que_cargaron,
                                ROUND(AVG(x.horas_previa), 1)                                                  AS intervalo_promedio_horas,
                                MAX(x.acumulado_24h)                                                           AS max_24h_litros,
                                COUNT(CASE WHEN x.estado <> 'APROBADA' THEN 1 END)                             AS no_aprobadas
                           FROM (SELECT t.estado, t.litros_total, t.litros_subvencionados, t.litros_internacionales,
                                        t.monto_total, t.id_sucursal, t.id_persona_carga,
                                        (CAST(t.fecha_hora AS DATE)
                                          - LAG(CAST(t.fecha_hora AS DATE)) OVER (ORDER BY t.fecha_hora)) * 24 AS horas_previa,
                                        SUM(CASE WHEN t.estado = 'APROBADA' THEN t.litros_total ELSE 0 END)
                                            OVER (ORDER BY CAST(t.fecha_hora AS DATE)
                                                  RANGE BETWEEN 1 PRECEDING AND CURRENT ROW)                   AS acumulado_24h
                                   FROM v_transaccion_detalle t
                                  WHERE t.id_vehiculo = v_id
                                    AND t.fecha_hora >= v_t_ini
                                    AND t.fecha_hora <  v_t_fin) x) s
              LEFT JOIN (SELECT id_vehiculo, litros_asignados, litros_consumidos, estado
                           FROM subvencion_vehiculo
                          WHERE id_vehiculo = v_id
                            AND TRUNC(SYSDATE) BETWEEN periodo_inicio AND periodo_fin
                          ORDER BY periodo_inicio DESC
                          FETCH FIRST 1 ROW ONLY) sv ON sv.id_vehiculo = vd.id_vehiculo
             WHERE vd.id_vehiculo = v_id;

        OPEN p_operaciones FOR
            SELECT t.id_transaccion, t.fecha_hora, t.codigo_anh, t.sucursal, t.ciudad, t.departamento,
                   t.tipo_combustible, t.tipo_carga, t.litros_total, t.litros_subvencionados,
                   t.litros_internacionales, t.monto_total, t.motivo_precio_internacional,
                   t.tanque_lleno, t.estado, t.persona_carga,
                   ROUND((CAST(t.fecha_hora AS DATE)
                           - LAG(CAST(t.fecha_hora AS DATE)) OVER (ORDER BY t.fecha_hora, t.id_transaccion)) * 24, 2) AS horas_previa,
                   fn_distancia_km(LAG(t.latitud)  OVER (ORDER BY t.fecha_hora, t.id_transaccion),
                                   LAG(t.longitud) OVER (ORDER BY t.fecha_hora, t.id_transaccion),
                                   t.latitud, t.longitud)                                          AS km_previa,
                   SUM(CASE WHEN t.estado = 'APROBADA' THEN t.litros_total ELSE 0 END)
                       OVER (ORDER BY CAST(t.fecha_hora AS DATE) RANGE BETWEEN 1 PRECEDING AND CURRENT ROW) AS acumulado_24h,
                   SUM(CASE WHEN t.estado = 'APROBADA' THEN t.litros_total ELSE 0 END)
                       OVER (ORDER BY t.fecha_hora, t.id_transaccion ROWS UNBOUNDED PRECEDING)     AS acumulado_periodo,
                   (SELECT COUNT(*) FROM alerta_fraude a WHERE a.id_transaccion = t.id_transaccion) AS alertas
              FROM v_transaccion_detalle t
             WHERE t.id_vehiculo = v_id
               AND t.fecha_hora >= v_t_ini
               AND t.fecha_hora <  v_t_fin
             ORDER BY t.fecha_hora DESC, t.id_transaccion DESC;

        OPEN p_alertas FOR
            SELECT a.id_alerta, a.fecha_alerta, a.tipo_alerta, a.severidad, a.estado, a.sucursal,
                   a.regla_codigo, a.regla_valor, a.descripcion, a.distancia_km,
                   a.tiempo_transcurrido_min, a.resolucion
              FROM v_alerta_detalle a
             WHERE a.id_vehiculo = v_id
               AND a.fecha_alerta >= v_t_ini
               AND a.fecha_alerta <  v_t_fin
             ORDER BY a.fecha_alerta DESC;
    END pr_analizar_historial;

    -- -----------------------------------------------------------------
    -- Reporte estadístico del periodo
    -- -----------------------------------------------------------------
    PROCEDURE pr_reporte_estadistico (p_desde       IN  DATE,
                                      p_hasta       IN  DATE,
                                      p_id_sucursal IN  NUMBER,
                                      p_ventas      OUT SYS_REFCURSOR,
                                      p_tendencia   OUT SYS_REFCURSOR,
                                      p_ranking     OUT SYS_REFCURSOR,
                                      p_comparacion OUT SYS_REFCURSOR) IS
        v_dias  NUMBER;
        v_t_ini TIMESTAMP;
        v_t_fin TIMESTAMP;
        v_t_ant TIMESTAMP;
    BEGIN
        pkg_contexto.pr_exigir_rol(c_roles_consulta);
        validar_periodo(p_desde, p_hasta);
        v_dias  := p_hasta - p_desde;
        v_t_ini := CAST(p_desde AS TIMESTAMP);
        v_t_fin := CAST(p_hasta AS TIMESTAMP);
        v_t_ant := CAST(p_desde - v_dias AS TIMESTAMP);

        -- Ventas por estación y combustible con subtotales por departamento
        -- y total general (GROUPING SETS) y participación (RATIO_TO_REPORT).
        OPEN p_ventas FOR
            SELECT CASE WHEN GROUPING(l.departamento) = 1 THEN 'TOTAL'
                        WHEN GROUPING(e.codigo_anh) = 1 THEN 'SUBTOTAL'
                        ELSE 'DETALLE' END                              AS nivel,
                   l.departamento,
                   e.codigo_anh,
                   e.nombre                                             AS sucursal,
                   s.tipo_combustible,
                   COUNT(*)                                             AS operaciones,
                   ROUND(SUM(t.litros_total), 1)                        AS litros,
                   ROUND(SUM(t.litros_subvencionados), 1)               AS litros_subvencionados,
                   ROUND(SUM(t.litros_internacionales), 1)              AS litros_internacionales,
                   ROUND(SUM(t.monto_total), 2)                         AS monto,
                   COUNT(DISTINCT t.id_vehiculo)                        AS vehiculos,
                   ROUND(AVG(t.litros_total), 2)                        AS promedio_carga,
                   CASE WHEN GROUPING(e.codigo_anh) = 0 THEN
                        ROUND(100 * RATIO_TO_REPORT(SUM(t.litros_total))
                                    OVER (PARTITION BY GROUPING(e.codigo_anh)), 2) END AS participacion_pct,
                   CASE WHEN GROUPING(e.codigo_anh) = 0 THEN
                        RANK() OVER (PARTITION BY GROUPING(e.codigo_anh)
                                     ORDER BY SUM(t.litros_total) DESC) END            AS puesto
              FROM transaccion_carga t
              JOIN surtidor s  ON s.id_surtidor = t.id_surtidor
              JOIN sucursal e  ON e.id_sucursal = s.id_sucursal
              JOIN localidad l ON l.id_localidad = e.id_localidad
             WHERE t.estado = 'APROBADA'
               AND t.fecha_hora >= v_t_ini
               AND t.fecha_hora <  v_t_fin
               AND (p_id_sucursal IS NULL OR s.id_sucursal = p_id_sucursal)
             GROUP BY GROUPING SETS ((l.departamento, e.codigo_anh, e.nombre, s.tipo_combustible),
                                     (l.departamento), ())
             ORDER BY l.departamento NULLS LAST, GROUPING(e.codigo_anh), SUM(t.litros_total) DESC;

        -- Tendencia diaria: media móvil de 7 días y variación frente al mismo
        -- día de la semana anterior. Fuente: vista materializada. Las ventanas
        -- RANGE trabajan sobre fechas, no sobre filas: un día sin ventas no
        -- desplaza la comparación.
        OPEN p_tendencia FOR
            SELECT dia, operaciones, litros, litros_subvencionados, litros_internacionales, monto,
                   media_movil_7d, litros_semana_anterior,
                   ROUND(100 * (litros - litros_semana_anterior) / NULLIF(litros_semana_anterior, 0), 1) AS variacion_pct
              FROM (SELECT dia, operaciones, litros, litros_subvencionados, litros_internacionales, monto,
                           ROUND(AVG(litros) OVER (ORDER BY dia RANGE BETWEEN 6 PRECEDING AND CURRENT ROW), 1) AS media_movil_7d,
                           MAX(litros) OVER (ORDER BY dia RANGE BETWEEN 7 PRECEDING AND 7 PRECEDING)           AS litros_semana_anterior
                      FROM (SELECT dia,
                                   SUM(operaciones)                      AS operaciones,
                                   ROUND(SUM(litros), 1)                 AS litros,
                                   ROUND(SUM(litros_subvencionados), 1)  AS litros_subvencionados,
                                   ROUND(SUM(litros_internacionales), 1) AS litros_internacionales,
                                   ROUND(SUM(monto), 2)                  AS monto
                              FROM mv_ventas_diarias
                             WHERE dia >= TRUNC(p_desde)
                               AND dia <  p_hasta
                               AND (p_id_sucursal IS NULL OR id_sucursal = p_id_sucursal)
                             GROUP BY dia))
             ORDER BY dia;

        -- Ranking de vehículos por volumen, con índice de consumo y cuartil
        OPEN p_ranking FOR
            SELECT *
              FROM (SELECT vd.placa, vd.categoria, vd.cilindrada_cc,
                           COUNT(*)                                                    AS cargas,
                           ROUND(SUM(t.litros_total), 1)                               AS litros,
                           ROUND(SUM(t.litros_total)
                                 / NULLIF(vd.consumo_esperado_litros_dia * v_dias, 0), 2) AS indice_consumo,
                           DENSE_RANK() OVER (ORDER BY SUM(t.litros_total) DESC)       AS puesto,
                           NTILE(4)     OVER (ORDER BY SUM(t.litros_total) DESC)       AS cuartil
                      FROM transaccion_carga t
                      JOIN surtidor s            ON s.id_surtidor = t.id_surtidor
                      JOIN v_vehiculo_detalle vd ON vd.id_vehiculo = t.id_vehiculo
                     WHERE t.estado = 'APROBADA'
                       AND t.fecha_hora >= v_t_ini
                       AND t.fecha_hora <  v_t_fin
                       AND (p_id_sucursal IS NULL OR s.id_sucursal = p_id_sucursal)
                     GROUP BY vd.placa, vd.categoria, vd.cilindrada_cc, vd.consumo_esperado_litros_dia)
             WHERE puesto <= 20
             ORDER BY puesto, placa;

        -- Comparación con el periodo anterior de igual duración
        OPEN p_comparacion FOR
            SELECT s.tipo_combustible,
                   ROUND(NVL(SUM(CASE WHEN t.fecha_hora >= v_t_ini THEN t.litros_total END), 0), 1) AS litros_actual,
                   ROUND(NVL(SUM(CASE WHEN t.fecha_hora <  v_t_ini THEN t.litros_total END), 0), 1) AS litros_anterior,
                   COUNT(CASE WHEN t.fecha_hora >= v_t_ini THEN 1 END)                              AS operaciones_actual,
                   COUNT(CASE WHEN t.fecha_hora <  v_t_ini THEN 1 END)                              AS operaciones_anterior,
                   ROUND(NVL(SUM(CASE WHEN t.fecha_hora >= v_t_ini THEN t.monto_total END), 0), 2)  AS monto_actual,
                   ROUND(NVL(SUM(CASE WHEN t.fecha_hora <  v_t_ini THEN t.monto_total END), 0), 2)  AS monto_anterior,
                   ROUND(100 * (SUM(CASE WHEN t.fecha_hora >= v_t_ini THEN t.litros_total END)
                              - SUM(CASE WHEN t.fecha_hora <  v_t_ini THEN t.litros_total END))
                             / NULLIF(SUM(CASE WHEN t.fecha_hora < v_t_ini THEN t.litros_total END), 0), 2) AS variacion_pct
              FROM transaccion_carga t
              JOIN surtidor s ON s.id_surtidor = t.id_surtidor
             WHERE t.estado = 'APROBADA'
               AND t.fecha_hora >= v_t_ant
               AND t.fecha_hora <  v_t_fin
               AND (p_id_sucursal IS NULL OR s.id_sucursal = p_id_sucursal)
             GROUP BY s.tipo_combustible
             ORDER BY litros_actual DESC;
    END pr_reporte_estadistico;

    -- -----------------------------------------------------------------
    -- Reporte de alertas: clasificación (PIVOT), gestión, reincidencia y
    -- concentración temporal de operaciones sospechosas.
    -- -----------------------------------------------------------------
    PROCEDURE pr_reporte_alertas (p_desde        IN  DATE,
                                  p_hasta        IN  DATE,
                                  p_por_tipo     OUT SYS_REFCURSOR,
                                  p_por_estado   OUT SYS_REFCURSOR,
                                  p_reincidentes OUT SYS_REFCURSOR,
                                  p_temporal     OUT SYS_REFCURSOR) IS
        v_t_ini TIMESTAMP;
        v_t_fin TIMESTAMP;
    BEGIN
        pkg_contexto.pr_exigir_rol(c_roles_consulta);
        validar_periodo(p_desde, p_hasta);
        v_t_ini := CAST(p_desde AS TIMESTAMP);
        v_t_fin := CAST(p_hasta AS TIMESTAMP);

        OPEN p_por_tipo FOR
            SELECT tipo_alerta, baja, media, alta, critica,
                   baja + media + alta + critica AS total
              FROM (SELECT k.tipo AS tipo_alerta, a.severidad
                      FROM (VALUES ('UBICACION_IMPOSIBLE'), ('FRECUENCIA_EXCEDIDA'), ('EXCEDE_CAPACIDAD_TANQUE'),
                                   ('USO_BIDON_SOSPECHOSO'), ('CONSUMO_EXCESIVO'), ('CONCENTRACION_PROPIETARIO'),
                                   ('DIFERENCIA_VOLUMETRICA'), ('VENTAS_INUSUALES_ESTACION')) k (tipo)
                      LEFT JOIN alerta_fraude a ON a.tipo_alerta = k.tipo
                                               AND a.fecha_alerta >= v_t_ini
                                               AND a.fecha_alerta <  v_t_fin)
             PIVOT (COUNT(severidad) FOR severidad IN ('BAJA' AS baja, 'MEDIA' AS media,
                                                       'ALTA' AS alta, 'CRITICA' AS critica))
             ORDER BY total DESC, tipo_alerta;

        OPEN p_por_estado FOR
            SELECT estado,
                   COUNT(*)                                          AS alertas,
                   ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 2) AS porcentaje,
                   ROUND(AVG(CAST(NVL(fecha_revision, SYSTIMESTAMP) AS DATE)
                             - CAST(fecha_alerta AS DATE)), 2)       AS dias_promedio_gestion,
                   COUNT(CASE WHEN severidad IN ('ALTA', 'CRITICA') THEN 1 END) AS altas_criticas
              FROM alerta_fraude
             WHERE fecha_alerta >= v_t_ini
               AND fecha_alerta <  v_t_fin
             GROUP BY estado
             ORDER BY alertas DESC;

        -- Reincidentes: vehículos con alertas en 2 o más semanas distintas
        OPEN p_reincidentes FOR
            SELECT v.placa,
                   x.alertas, x.tipos_distintos, x.semanas, x.tipos, x.ultima_alerta,
                   fn_nivel_riesgo_vehiculo(v.id_vehiculo) AS nivel_riesgo_90d
              FROM (SELECT a.id_vehiculo,
                           COUNT(*)                                                    AS alertas,
                           COUNT(DISTINCT a.tipo_alerta)                               AS tipos_distintos,
                           COUNT(DISTINCT TRUNC(CAST(a.fecha_alerta AS DATE), 'IW'))   AS semanas,
                           LISTAGG(DISTINCT a.tipo_alerta, ', ')
                               WITHIN GROUP (ORDER BY a.tipo_alerta)                   AS tipos,
                           MAX(a.fecha_alerta)                                         AS ultima_alerta
                      FROM alerta_fraude a
                     WHERE a.id_vehiculo IS NOT NULL
                       AND a.fecha_alerta >= v_t_ini
                       AND a.fecha_alerta <  v_t_fin
                       AND a.estado <> 'DESCARTADA'
                     GROUP BY a.id_vehiculo
                    HAVING COUNT(DISTINCT TRUNC(CAST(a.fecha_alerta AS DATE), 'IW')) >= 2
                     ORDER BY COUNT(*) DESC, COUNT(DISTINCT TRUNC(CAST(a.fecha_alerta AS DATE), 'IW')) DESC
                     FETCH FIRST 25 ROWS ONLY) x
              JOIN vehiculo v ON v.id_vehiculo = x.id_vehiculo
             ORDER BY x.alertas DESC, x.semanas DESC, v.placa;

        -- Día de la semana x franja horaria de las cargas con alerta
        OPEN p_temporal FOR
            SELECT nro_dia,
                   DECODE(nro_dia, 1, 'Lunes', 2, 'Martes', 3, 'Miércoles', 4, 'Jueves',
                                   5, 'Viernes', 6, 'Sábado', 'Domingo')        AS dia,
                   COUNT(CASE WHEN hora <  6 THEN 1 END)              AS h00_06,
                   COUNT(CASE WHEN hora BETWEEN  6 AND 11 THEN 1 END) AS h06_12,
                   COUNT(CASE WHEN hora BETWEEN 12 AND 17 THEN 1 END) AS h12_18,
                   COUNT(CASE WHEN hora >= 18 THEN 1 END)             AS h18_24,
                   COUNT(*)                                           AS total
              FROM (SELECT TRUNC(CAST(t.fecha_hora AS DATE))
                             - TRUNC(CAST(t.fecha_hora AS DATE), 'IW') + 1 AS nro_dia,   -- 1 = lunes (ISO)
                           EXTRACT(HOUR FROM t.fecha_hora)                 AS hora
                      FROM transaccion_carga t
                     WHERE t.fecha_hora >= v_t_ini
                       AND t.fecha_hora <  v_t_fin
                       AND EXISTS (SELECT 1 FROM alerta_fraude a WHERE a.id_transaccion = t.id_transaccion))
             GROUP BY nro_dia
             ORDER BY nro_dia;
    END pr_reporte_alertas;

    -- -----------------------------------------------------------------
    -- Variantes de consola
    -- -----------------------------------------------------------------
    PROCEDURE pr_imprimir_historial (p_placa IN VARCHAR2, p_desde IN DATE DEFAULT NULL, p_hasta IN DATE DEFAULT NULL) IS
        c_res SYS_REFCURSOR;
        c_ops SYS_REFCURSOR;
        c_ale SYS_REFCURSOR;
    BEGIN
        pr_analizar_historial(p_placa, p_desde, p_hasta, c_res, c_ops, c_ale);
        imprimir('HISTORIAL DEL VEHÍCULO ' || UPPER(p_placa), c_res, TRUE);
        imprimir('CARGAS (más recientes primero)', c_ops, FALSE, 30);
        imprimir('ALERTAS DEL VEHÍCULO', c_ale, FALSE, 30);
    END pr_imprimir_historial;

    PROCEDURE pr_imprimir_estadistico (p_desde IN DATE, p_hasta IN DATE, p_id_sucursal IN NUMBER DEFAULT NULL) IS
        c1 SYS_REFCURSOR; c2 SYS_REFCURSOR; c3 SYS_REFCURSOR; c4 SYS_REFCURSOR;
    BEGIN
        pr_reporte_estadistico(p_desde, p_hasta, p_id_sucursal, c1, c2, c3, c4);
        imprimir('VENTAS POR ESTACIÓN Y COMBUSTIBLE', c1, FALSE, 120);
        imprimir('TENDENCIA DIARIA', c2, FALSE, 400);
        imprimir('TOP 20 VEHÍCULOS POR VOLUMEN', c3, FALSE, 25);
        imprimir('COMPARACIÓN CON EL PERIODO ANTERIOR', c4);
    END pr_imprimir_estadistico;

    PROCEDURE pr_imprimir_alertas (p_desde IN DATE, p_hasta IN DATE) IS
        c1 SYS_REFCURSOR; c2 SYS_REFCURSOR; c3 SYS_REFCURSOR; c4 SYS_REFCURSOR;
    BEGIN
        pr_reporte_alertas(p_desde, p_hasta, c1, c2, c3, c4);
        imprimir('ALERTAS POR TIPO Y SEVERIDAD', c1);
        imprimir('ALERTAS POR ESTADO DE GESTIÓN', c2);
        imprimir('VEHÍCULOS REINCIDENTES', c3, FALSE, 25);
        imprimir('CONCENTRACIÓN TEMPORAL DE CARGAS SOSPECHOSAS', c4);
    END pr_imprimir_alertas;

    -- -----------------------------------------------------------------
    PROCEDURE pr_refrescar_mv IS
    BEGIN
        pkg_contexto.pr_exigir_rol(c_roles_consulta);
        -- atomic_refresh => TRUE: el dashboard sigue leyendo datos durante el refresco
        DBMS_MVIEW.REFRESH(list => 'MV_VENTAS_DIARIAS,MV_CONSUMO_DIARIO_VEHICULO',
                           method => 'CC', atomic_refresh => TRUE);
    END pr_refrescar_mv;

END pkg_reportes;
/
