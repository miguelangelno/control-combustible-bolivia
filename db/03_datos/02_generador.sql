-- =====================================================================
--  03_datos/02_generador.sql
--  Ejecutar como: COMBUSTIBLE
--  Generador de datos SINTÉTICOS (ningún dato personal real):
--    * personas, huellas, flota vehicular y cupos subvencionados;
--    * comportamiento normal de abastecimiento coherente con el consumo
--      esperado de cada categoría de vehículo;
--    * anomalías SEMBRADAS que el motor de reglas debe detectar; al final
--      se mide cuántas se detectaron (prueba de efectividad);
--    * carga cronológica que pasa por los triggers de validación: despachos
--      cuando el tanque baja del 30 %, medición diaria de cierre, reparto
--      del cupo subvencionado;
--    * análisis histórico de alertas, simulación de su gestión, reclamos e
--      inspecciones.
--  No crea tablas auxiliares: el plan de eventos y los escenarios viven en
--  colecciones PL/SQL (el modelo se mantiene en sus 23 tablas).
--  Reproducible: la misma semilla produce los mismos datos (relativos a
--  SYSDATE).
-- =====================================================================
SET DEFINE OFF
PROMPT >> PKG_GENERADOR

CREATE OR REPLACE PACKAGE pkg_generador AUTHID DEFINER AS
    PROCEDURE pr_ejecutar (p_semilla   IN NUMBER      DEFAULT 20261,
                           p_personas  IN PLS_INTEGER DEFAULT 1300,
                           p_vehiculos IN PLS_INTEGER DEFAULT 1650);
END pkg_generador;
/

CREATE OR REPLACE PACKAGE BODY pkg_generador AS

    -- =================================================================
    -- Tipos y estado
    -- =================================================================
    TYPE t_textos   IS TABLE OF VARCHAR2(200);
    TYPE t_nums     IS TABLE OF NUMBER;
    TYPE t_num_idx  IS TABLE OF NUMBER       INDEX BY PLS_INTEGER;
    TYPE t_num_str  IS TABLE OF NUMBER       INDEX BY VARCHAR2(60);
    TYPE t_nums_str IS TABLE OF t_nums       INDEX BY VARCHAR2(60);

    TYPE r_estacion IS RECORD (codigo VARCHAR2(30), departamento VARCHAR2(30), id_localidad NUMBER,
                               lat NUMBER, lon NUMBER, id_operador NUMBER);
    TYPE t_estaciones IS TABLE OF r_estacion INDEX BY PLS_INTEGER;

    TYPE r_tanque IS RECORD (id_sucursal NUMBER, tipo VARCHAR2(10), capacidad NUMBER,
                             stock NUMBER, perdida NUMBER);
    TYPE t_tanques IS TABLE OF r_tanque INDEX BY PLS_INTEGER;

    TYPE r_vehiculo IS RECORD (categoria VARCHAR2(40), tipo VARCHAR2(10), capacidad NUMBER, esperado NUMBER,
                               factor NUMBER, id_localidad NUMBER, dueno NUMBER, conductor NUMBER,
                               alterno NUMBER, titular NUMBER, exceso_ini DATE, exceso_fin DATE,
                               exceso_factor NUMBER);
    TYPE t_vehiculos IS TABLE OF r_vehiculo INDEX BY PLS_INTEGER;

    TYPE r_cupo IS RECORD (id NUMBER, titular NUMBER, asignados NUMBER, consumidos NUMBER,
                           estado VARCHAR2(12), orden NUMBER);
    TYPE t_cupos IS TABLE OF r_cupo INDEX BY VARCHAR2(30);

    -- tipo: C carga normal, A carga anulada, R rechazada, B bidón
    TYPE r_evento IS RECORD (tipo CHAR(1), fecha DATE, id_vehiculo NUMBER, persona NUMBER,
                             id_sucursal NUMBER, combustible VARCHAR2(10), litros NUMBER,
                             lleno NUMBER, bidon_cap NUMBER, bidon_n NUMBER, uso VARCHAR2(100));
    TYPE t_eventos IS TABLE OF r_evento INDEX BY VARCHAR2(24);

    TYPE r_escenario IS RECORD (tipo VARCHAR2(30), id_vehiculo NUMBER, persona NUMBER, id_sucursal NUMBER,
                                desde DATE, hasta DATE);
    TYPE t_escenarios IS TABLE OF r_escenario INDEX BY PLS_INTEGER;

    TYPE r_muestra IS RECORD (id_sucursal NUMBER, combustible VARCHAR2(10), fecha DATE,
                              id_vehiculo NUMBER, persona NUMBER);
    TYPE t_muestras IS TABLE OF r_muestra INDEX BY PLS_INTEGER;

    TYPE r_precio IS RECORD (tipo VARCHAR2(10), clase VARCHAR2(15), valor NUMBER, desde DATE, hasta DATE);
    TYPE t_precios IS TABLE OF r_precio INDEX BY PLS_INTEGER;

    g_inicio     DATE;
    g_fin        DATE;
    g_t0         PLS_INTEGER;
    g_seq        PLS_INTEGER := 0;
    g_placa_n    PLS_INTEGER := 0;

    g_est        t_estaciones;
    g_tan        t_tanques;
    g_tanque_de  t_num_str;      -- 'sucursal|combustible' -> id_tanque
    g_resto      t_num_idx;      -- id_tanque -> litros que aún falta vender en la historia
    g_objetivo   t_num_idx;      -- id_tanque con escasez simulada -> nivel final (fracción)
    g_surtidores t_nums_str;     -- 'sucursal|combustible' -> surtidores
    g_cercanas   t_nums_str;     -- 'localidad|combustible' -> estaciones habituales
    g_con_tipo   t_nums_str;     -- combustible -> estaciones que lo venden
    g_loc_lat    t_num_idx;
    g_loc_lon    t_num_idx;
    g_loc_id     t_num_str;      -- ciudad -> id_localidad
    g_modelos    t_nums_str;     -- categoría -> modelos
    g_mod_tipo   t_textos := t_textos();
    g_mod_tipo_i t_num_str;      -- id_modelo -> índice en g_mod_tipo
    g_mod_cap    t_num_idx;
    g_mod_marca  t_num_str;      -- id_modelo -> índice en g_marcas
    g_marcas     t_textos := t_textos();
    g_mod_anio   t_num_idx;
    g_cat_base   t_num_str;      -- categoría -> consumo esperado L/día
    g_precios    t_precios;

    g_personas   t_num_idx;      -- nro -> id_persona
    g_loc_pers   t_num_idx;      -- id_persona -> id_localidad
    g_huella     t_num_idx;      -- id_persona -> id_huella
    g_veh        t_vehiculos;
    g_cupo       t_cupos;        -- 'vehiculo|YYYYMM'
    g_ev         t_eventos;
    g_esc        t_escenarios;
    g_fuga       t_num_str;      -- 'tanque|YYYYMMDD' -> fracción perdida
    g_muestra    t_muestras;
    g_ventas_est t_num_idx;      -- id_sucursal -> litros planificados

    g_n_cargas   PLS_INTEGER := 0;
    g_n_desp     PLS_INTEGER := 0;
    g_n_med      PLS_INTEGER := 0;

    -- =================================================================
    -- Utilidades
    -- =================================================================
    PROCEDURE log (p_msg IN VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(LPAD(TO_CHAR((DBMS_UTILITY.GET_TIME - g_t0) / 100, 'FM99990.0'), 7) || ' s  ' || p_msg);
    END log;

    FUNCTION rnd (p_a IN NUMBER, p_b IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN DBMS_RANDOM.VALUE(p_a, p_b);
    END rnd;

    FUNCTION rint (p_a IN PLS_INTEGER, p_b IN PLS_INTEGER) RETURN PLS_INTEGER IS
    BEGIN
        RETURN LEAST(p_b, TRUNC(DBMS_RANDOM.VALUE(p_a, p_b + 1)));
    END rint;

    FUNCTION prob (p_p IN NUMBER) RETURN BOOLEAN IS
    BEGIN
        RETURN DBMS_RANDOM.VALUE < p_p;
    END prob;

    FUNCTION elegir (p_l IN t_textos) RETURN VARCHAR2 IS
    BEGIN
        RETURN p_l(rint(1, p_l.COUNT));
    END elegir;

    FUNCTION uno (p_l IN t_nums) RETURN NUMBER IS
    BEGIN
        RETURN p_l(rint(1, p_l.COUNT));
    END uno;

    FUNCTION sin_acentos (p_t IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRANSLATE(p_t, 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun');
    END sin_acentos;

    -- Hora del día con picos de demanda (07-09, 12-14, 17-20)
    FUNCTION hora_ponderada RETURN NUMBER IS
        c_pesos CONSTANT t_nums := t_nums(0.4,0.2,0.2,0.2,0.4,1.2,3.5,6.5,7.5,6.0,5.0,5.0,
                                          6.0,6.0,5.0,5.0,6.0,7.0,7.5,6.5,4.5,3.0,2.0,1.0);
        v_total NUMBER := 0;
        v_r     NUMBER;
        v_acum  NUMBER := 0;
    BEGIN
        FOR i IN 1 .. c_pesos.COUNT LOOP
            v_total := v_total + c_pesos(i);
        END LOOP;
        v_r := DBMS_RANDOM.VALUE(0, v_total);
        FOR i IN 1 .. c_pesos.COUNT LOOP
            v_acum := v_acum + c_pesos(i);
            IF v_r < v_acum THEN
                RETURN (i - 1) / 24 + TRUNC(DBMS_RANDOM.VALUE(0, 60)) / 1440;
            END IF;
        END LOOP;
        RETURN 0.5;
    END hora_ponderada;

    FUNCTION distancia_est (p_e1 IN NUMBER, p_e2 IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN fn_distancia_km(g_est(p_e1).lat, g_est(p_e1).lon, g_est(p_e2).lat, g_est(p_e2).lon);
    END distancia_est;

    FUNCTION estacion_habitual (p_localidad IN NUMBER, p_tipo IN VARCHAR2) RETURN NUMBER IS
        v_l t_nums := g_cercanas(p_localidad || '|' || p_tipo);
        v_r NUMBER := DBMS_RANDOM.VALUE;
    BEGIN
        IF v_l.COUNT = 1 THEN
            RETURN v_l(1);
        ELSIF v_l.COUNT = 2 THEN
            RETURN CASE WHEN v_r < 0.7 THEN v_l(1) ELSE v_l(2) END;
        END IF;
        RETURN CASE WHEN v_r < 0.6 THEN v_l(1) WHEN v_r < 0.85 THEN v_l(2) ELSE v_l(3) END;
    END estacion_habitual;

    -- Estación de otra ciudad dentro de un rango de distancia
    FUNCTION estacion_lejana (p_base IN NUMBER, p_tipo IN VARCHAR2, p_min IN NUMBER, p_max IN NUMBER)
    RETURN NUMBER IS
        v_l t_nums := g_con_tipo(p_tipo);
        v_e NUMBER;
    BEGIN
        FOR i IN 1 .. 40 LOOP
            v_e := uno(v_l);
            IF g_est(v_e).id_localidad <> g_est(p_base).id_localidad
               AND distancia_est(p_base, v_e) BETWEEN p_min AND p_max THEN
                RETURN v_e;
            END IF;
        END LOOP;
        RETURN NULL;
    END estacion_lejana;

    FUNCTION precio_de (p_tipo IN VARCHAR2, p_clase IN VARCHAR2, p_fecha IN DATE) RETURN NUMBER IS
    BEGIN
        FOR i IN 1 .. g_precios.COUNT LOOP
            IF g_precios(i).tipo = p_tipo AND g_precios(i).clase = p_clase
               AND p_fecha >= g_precios(i).desde
               AND (g_precios(i).hasta IS NULL OR p_fecha < g_precios(i).hasta) THEN
                RETURN g_precios(i).valor;
            END IF;
        END LOOP;
        RAISE_APPLICATION_ERROR(-20010, 'Sin precio ' || p_clase || ' para ' || p_tipo);
    END precio_de;

    PROCEDURE escenario (p_tipo IN VARCHAR2, p_desde IN DATE, p_hasta IN DATE, p_veh IN NUMBER DEFAULT NULL,
                         p_persona IN NUMBER DEFAULT NULL, p_sucursal IN NUMBER DEFAULT NULL) IS
        n PLS_INTEGER := g_esc.COUNT + 1;
    BEGIN
        g_esc(n).tipo        := p_tipo;
        g_esc(n).desde       := p_desde;
        g_esc(n).hasta       := p_hasta;
        g_esc(n).id_vehiculo := p_veh;
        g_esc(n).persona     := p_persona;
        g_esc(n).id_sucursal := p_sucursal;
    END escenario;

    PROCEDURE evento (p_tipo IN CHAR, p_fecha IN DATE, p_veh IN NUMBER, p_persona IN NUMBER,
                      p_sucursal IN NUMBER, p_combustible IN VARCHAR2, p_litros IN NUMBER,
                      p_lleno IN NUMBER DEFAULT 0, p_bidon_cap IN NUMBER DEFAULT NULL,
                      p_bidon_n IN NUMBER DEFAULT NULL, p_uso IN VARCHAR2 DEFAULT NULL) IS
        v_fecha DATE := TRUNC(p_fecha, 'MI');
        v_k     VARCHAR2(24);
    BEGIN
        IF v_fecha < g_inicio OR v_fecha >= g_fin OR p_sucursal IS NULL THEN
            RETURN;
        END IF;
        g_seq := g_seq + 1;
        v_k   := TO_CHAR(v_fecha, 'YYYYMMDDHH24MISS') || LPAD(g_seq, 8, '0');
        g_ev(v_k).tipo        := p_tipo;
        g_ev(v_k).fecha       := v_fecha;
        g_ev(v_k).id_vehiculo := p_veh;
        g_ev(v_k).persona     := p_persona;
        g_ev(v_k).id_sucursal := p_sucursal;
        g_ev(v_k).combustible := p_combustible;
        g_ev(v_k).litros      := ROUND(p_litros, 2);
        g_ev(v_k).lleno       := p_lleno;
        g_ev(v_k).bidon_cap   := p_bidon_cap;
        g_ev(v_k).bidon_n     := p_bidon_n;
        g_ev(v_k).uso         := p_uso;
        IF p_tipo IN ('C', 'B') THEN
            g_ventas_est(p_sucursal) := CASE WHEN g_ventas_est.EXISTS(p_sucursal)
                                             THEN g_ventas_est(p_sucursal) ELSE 0 END + p_litros;
        END IF;
    END evento;

    PROCEDURE bidon (p_fecha IN DATE, p_persona IN NUMBER, p_sucursal IN NUMBER, p_combustible IN VARCHAR2,
                     p_litros IN NUMBER, p_uso IN VARCHAR2) IS
        v_cap NUMBER := CASE WHEN p_litros <= 20 THEN 20 ELSE 60 END;
    BEGIN
        evento('B', p_fecha, NULL, p_persona, p_sucursal, p_combustible, p_litros, 0,
               v_cap, CEIL(p_litros / v_cap), p_uso);
    END bidon;

    -- =================================================================
    -- Cachés de catálogos
    -- =================================================================
    PROCEDURE cargar_cache IS
        v_l t_nums;
    BEGIN
        FOR r IN (SELECT s.id_sucursal, s.codigo_anh, l.departamento, s.id_localidad, s.latitud, s.longitud,
                         (SELECT MIN(u.id_usuario) FROM usuario_sistema u WHERE u.id_sucursal = s.id_sucursal) AS operador
                    FROM sucursal s JOIN localidad l ON l.id_localidad = s.id_localidad) LOOP
            g_est(r.id_sucursal).codigo       := r.codigo_anh;
            g_est(r.id_sucursal).departamento := r.departamento;
            g_est(r.id_sucursal).id_localidad := r.id_localidad;
            g_est(r.id_sucursal).lat          := r.latitud;
            g_est(r.id_sucursal).lon          := r.longitud;
            g_est(r.id_sucursal).id_operador  := r.operador;
        END LOOP;
        FOR r IN (SELECT id_tanque, id_sucursal, tipo_combustible, capacidad_litros, stock_inicial_litros
                    FROM tanque_estacion) LOOP
            g_tan(r.id_tanque).id_sucursal := r.id_sucursal;
            g_tan(r.id_tanque).tipo        := r.tipo_combustible;
            g_tan(r.id_tanque).capacidad   := r.capacidad_litros;
            g_tan(r.id_tanque).stock       := r.stock_inicial_litros;
            g_tan(r.id_tanque).perdida     := 0;
            g_tanque_de(r.id_sucursal || '|' || r.tipo_combustible) := r.id_tanque;
            SELECT id_surtidor BULK COLLECT INTO v_l FROM surtidor
             WHERE id_sucursal = r.id_sucursal AND tipo_combustible = r.tipo_combustible ORDER BY numero;
            g_surtidores(r.id_sucursal || '|' || r.tipo_combustible) := v_l;
        END LOOP;
        FOR t IN (SELECT DISTINCT tipo_combustible AS tipo FROM tanque_estacion) LOOP
            SELECT id_sucursal BULK COLLECT INTO v_l FROM tanque_estacion
             WHERE tipo_combustible = t.tipo ORDER BY id_sucursal;
            g_con_tipo(t.tipo) := v_l;
        END LOOP;
        -- Localidades (centroide de sus estaciones) y estaciones habituales:
        -- hasta tres de la misma ciudad; si no hay, la más cercana
        FOR m IN (SELECT l.id_localidad, l.ciudad, AVG(s.latitud) AS lat, AVG(s.longitud) AS lon
                    FROM localidad l JOIN sucursal s ON s.id_localidad = l.id_localidad
                   GROUP BY l.id_localidad, l.ciudad) LOOP
            g_loc_lat(m.id_localidad) := m.lat;
            g_loc_lon(m.id_localidad) := m.lon;
            g_loc_id(m.ciudad)        := m.id_localidad;
            FOR t IN (SELECT DISTINCT tipo_combustible AS tipo FROM tanque_estacion) LOOP
                v_l := t_nums();
                FOR e IN (SELECT s.id_sucursal, s.id_localidad,
                                 fn_distancia_km(m.lat, m.lon, s.latitud, s.longitud) AS km
                            FROM tanque_estacion k JOIN sucursal s ON s.id_sucursal = k.id_sucursal
                           WHERE k.tipo_combustible = t.tipo
                           ORDER BY CASE WHEN s.id_localidad = m.id_localidad THEN 0 ELSE 1 END, 3, 1
                           FETCH FIRST 3 ROWS ONLY) LOOP
                    IF v_l.COUNT = 0 OR e.id_localidad = m.id_localidad THEN
                        v_l.EXTEND;
                        v_l(v_l.COUNT) := e.id_sucursal;
                    END IF;
                END LOOP;
                g_cercanas(m.id_localidad || '|' || t.tipo) := v_l;
            END LOOP;
        END LOOP;
        FOR c IN (SELECT id_categoria, nombre, consumo_esperado_litros_dia FROM categoria_vehiculo) LOOP
            g_cat_base(c.nombre) := c.consumo_esperado_litros_dia;
            SELECT id_modelo BULK COLLECT INTO v_l FROM modelo_vehiculo
             WHERE id_categoria = c.id_categoria ORDER BY id_modelo;
            g_modelos(c.nombre) := v_l;
        END LOOP;
        FOR r IN (SELECT id_modelo, marca, tipo_combustible, capacidad_tanque_litros, anio_modelo
                    FROM modelo_vehiculo ORDER BY id_modelo) LOOP
            g_mod_tipo.EXTEND;
            g_mod_tipo(g_mod_tipo.COUNT)  := r.tipo_combustible;
            g_mod_tipo_i(r.id_modelo)     := g_mod_tipo.COUNT;
            g_marcas.EXTEND;
            g_marcas(g_marcas.COUNT)      := r.marca;
            g_mod_marca(r.id_modelo)      := g_marcas.COUNT;
            g_mod_cap(r.id_modelo)        := r.capacidad_tanque_litros;
            g_mod_anio(r.id_modelo)       := r.anio_modelo;
        END LOOP;
        FOR r IN (SELECT ROWNUM AS n, tipo_combustible, tipo_precio, precio_unidad,
                         CAST(vigente_desde AS DATE) AS desde, CAST(vigente_hasta AS DATE) AS hasta
                    FROM precio_combustible) LOOP
            g_precios(r.n).tipo  := r.tipo_combustible;
            g_precios(r.n).clase := r.tipo_precio;
            g_precios(r.n).valor := r.precio_unidad;
            g_precios(r.n).desde := r.desde;
            g_precios(r.n).hasta := r.hasta;
        END LOOP;
    END cargar_cache;

    -- =================================================================
    -- 1. Personas y huellas
    -- =================================================================
    PROCEDURE generar_personas (p_personas IN PLS_INTEGER) IS
        c_nom_m  CONSTANT t_textos := t_textos('Juan','José','Carlos','Luis','Jorge','Mario','Miguel','Pedro','Fernando',
            'Roberto','Marco','Víctor','Raúl','Édgar','Freddy','Rolando','Gonzalo','Álvaro','Diego','Daniel','Andrés',
            'Sergio','Rodrigo','Javier','René','Hugo','Wilson','Ramiro','Óscar','Alejandro');
        c_nom_f  CONSTANT t_textos := t_textos('María','Ana','Carmen','Rosa','Patricia','Silvia','Lucía','Gabriela',
            'Verónica','Claudia','Sandra','Mónica','Elizabeth','Ximena','Daniela','Paola','Carla','Andrea','Roxana',
            'Lourdes','Fabiola','Mariela','Jhenny','Wendy','Cecilia','Natalia','Valeria','Sofía','Inés','Teresa');
        c_apell  CONSTANT t_textos := t_textos('Mamani','Quispe','Choque','Condori','Flores','Gutiérrez','Rodríguez',
            'Fernández','López','Vargas','Rojas','Torrez','Gonzales','Pérez','Martínez','García','Sánchez','Ramírez',
            'Cruz','Morales','Mendoza','Vásquez','Herrera','Castro','Romero','Suárez','Aguilar','Salazar','Ríos',
            'Villarroel','Arce','Ortiz','Camacho','Paz','Soliz','Huanca','Apaza','Ticona','Limachi','Callisaya');
        c_ciudad CONSTANT t_textos := t_textos('Santa Cruz de la Sierra','La Paz','El Alto','Cochabamba','Quillacollo',
            'Sacaba','Villa Tunari','Montero','Oruro','Sucre','Tarija','Potosí','Trinidad','Yacuiba','Villazón',
            'Desaguadero','Puerto Suárez','Riberalta','Cobija');
        c_pesos  CONSTANT t_nums := t_nums(22,11,11,15,5,4,1.5,3,5,4,4,3.5,2,1.5,1,1,0.8,0.8,0.8);
        v_total  NUMBER := 0;
        v_r      NUMBER;
        v_acum   NUMBER;
        v_loc    NUMBER;
        v_hombre BOOLEAN;
        v_nom    persona.nombres%TYPE;
        v_ape    persona.apellidos%TYPE;
        v_ap1    VARCHAR2(40);
        v_ci     persona.ci%TYPE;
        v_tel    persona.telefono%TYPE;
        v_mail   persona.correo%TYPE;
        v_nac    DATE;
        v_reg    TIMESTAMP;
        v_id     NUMBER;
        v_huella NUMBER;
    BEGIN
        FOR i IN 1 .. c_pesos.COUNT LOOP
            v_total := v_total + c_pesos(i);
        END LOOP;
        FOR i IN 1 .. p_personas LOOP
            v_r    := rnd(0, v_total);
            v_acum := 0;
            v_loc  := g_loc_id('Cochabamba');
            FOR k IN 1 .. c_pesos.COUNT LOOP
                v_acum := v_acum + c_pesos(k);
                IF v_r < v_acum THEN
                    v_loc := g_loc_id(c_ciudad(k));
                    EXIT;
                END IF;
            END LOOP;
            v_hombre := prob(0.55);
            v_nom := CASE WHEN v_hombre THEN elegir(c_nom_m) ELSE elegir(c_nom_f) END;
            IF prob(0.25) THEN
                v_nom := v_nom || ' ' || CASE WHEN v_hombre THEN elegir(c_nom_m) ELSE elegir(c_nom_f) END;
            END IF;
            v_ap1 := elegir(c_apell);
            v_ape := v_ap1 || ' ' || elegir(c_apell);
            v_ci  := TO_CHAR(3000000 + i * 53 + rint(0, 52));
            IF prob(0.03) THEN
                v_ci := v_ci || '-' || rint(1, 9) || CHR(65 + rint(0, 25));
            END IF;
            v_tel  := CASE WHEN prob(0.92) THEN CASE WHEN prob(0.6) THEN '7' ELSE '6' END || LPAD(rint(0, 9999999), 7, '0') END;
            v_mail := CASE WHEN prob(0.7) THEN LOWER(sin_acentos(REGEXP_SUBSTR(v_nom, '^\S+') || '.' || v_ap1)) ||
                                               i || '@example.com' END;
            v_nac  := TRUNC(SYSDATE - rnd(19 * 365, 72 * 365));
            v_reg  := CAST(TRUNC(g_inicio - rnd(20, 900)) + rnd(0.35, 0.75) AS TIMESTAMP);

            INSERT INTO persona (ci, nombres, apellidos, fecha_nacimiento, telefono, correo, fecha_registro)
            VALUES (v_ci, v_nom, v_ape, v_nac, v_tel, v_mail, v_reg)
            RETURNING id_persona INTO v_id;
            g_personas(i)    := v_id;
            g_loc_pers(v_id) := v_loc;

            -- Plantillas biométricas SINTÉTICAS (no se capturan huellas reales)
            INSERT INTO huella_digital (id_persona, dedo, plantilla_cifrada, fecha_registro)
            VALUES (v_id, 'INDICE_DERECHO', TO_BLOB(STANDARD_HASH(SYS_GUID(), 'SHA512')), v_reg)
            RETURNING id_huella INTO v_huella;
            g_huella(v_id) := v_huella;
            IF prob(0.2) THEN
                INSERT INTO huella_digital (id_persona, dedo, plantilla_cifrada, fecha_registro)
                VALUES (v_id, 'PULGAR_DERECHO', TO_BLOB(STANDARD_HASH(SYS_GUID(), 'SHA512')), v_reg);
            END IF;
        END LOOP;
        log('Personas: ' || p_personas || ' (con huella registrada)');
    END generar_personas;

    -- =================================================================
    -- 2. Flota
    -- =================================================================
    FUNCTION placa_nueva RETURN VARCHAR2 IS
        k PLS_INTEGER;
    BEGIN
        g_placa_n := g_placa_n + 1;
        k := g_placa_n + 1500;
        RETURN TO_CHAR(rint(1000, 5999)) ||
               CHR(66 + MOD(TRUNC(k / 576), 24)) || CHR(66 + MOD(TRUNC(k / 24), 24)) || CHR(66 + MOD(k, 24));
    END placa_nueva;

    FUNCTION crear_vehiculo (p_dueno IN NUMBER, p_categoria IN VARCHAR2, p_conductor IN NUMBER) RETURN NUMBER IS
        c_colores CONSTANT t_textos := t_textos('Blanco','Negro','Plata','Gris','Rojo','Azul','Verde','Beige','Guindo','Amarillo');
        v_loc     NUMBER := g_loc_pers(p_dueno);
        v_mod     NUMBER;
        v_tipo    VARCHAR2(10);
        v_placa   vehiculo.placa%TYPE;
        v_color   vehiculo.color%TYPE;
        v_chasis  vehiculo.nro_chasis%TYPE;
        v_id      NUMBER;
    BEGIN
        -- Gas natural solo donde la propia ciudad tiene estación que lo venda
        LOOP
            v_mod  := uno(g_modelos(p_categoria));
            v_tipo := g_mod_tipo(g_mod_tipo_i(v_mod));
            EXIT WHEN v_tipo <> 'GAS'
                   OR g_est(g_cercanas(v_loc || '|GAS')(1)).id_localidad = v_loc;
        END LOOP;
        v_placa  := placa_nueva;
        v_color  := elegir(c_colores);
        v_chasis := UPPER(SUBSTR(REGEXP_REPLACE(sin_acentos(g_marcas(g_mod_marca(v_mod))), '[^A-Za-z]', ''), 1, 3)) ||
                    TO_CHAR(g_mod_anio(v_mod)) || LPAD(g_placa_n, 10, '0');
        INSERT INTO vehiculo (id_modelo, id_persona, placa, codigo_rfid, nro_chasis, color)
        VALUES (v_mod, p_dueno, v_placa, 'RFID-' || RAWTOHEX(SYS_GUID()), v_chasis, v_color)
        RETURNING id_vehiculo INTO v_id;

        g_veh(v_id).categoria    := p_categoria;
        g_veh(v_id).tipo         := v_tipo;
        g_veh(v_id).capacidad    := g_mod_cap(v_mod);
        g_veh(v_id).esperado     := g_cat_base(p_categoria);
        g_veh(v_id).factor       := rnd(0.55, 1.05);
        g_veh(v_id).id_localidad := v_loc;
        g_veh(v_id).dueno        := p_dueno;
        g_veh(v_id).conductor    := p_conductor;
        g_veh(v_id).titular      := p_dueno;
        RETURN v_id;
    END crear_vehiculo;

    FUNCTION categoria_particular RETURN VARCHAR2 IS
        v_r NUMBER := DBMS_RANDOM.VALUE;
    BEGIN
        RETURN CASE WHEN v_r < 0.43 THEN 'AUTOMOVIL' WHEN v_r < 0.63 THEN 'VAGONETA' WHEN v_r < 0.76 THEN 'CAMIONETA'
                    WHEN v_r < 0.88 THEN 'MOTO' WHEN v_r < 0.95 THEN 'MINIBUS' ELSE 'CAMION' END;
    END categoria_particular;

    PROCEDURE generar_flota (p_vehiculos IN PLS_INTEGER) IS
        -- Flotas: un dueño, conductores distintos del dueño
        c_cat    CONSTANT t_textos := t_textos('MINIBUS','MINIBUS','MINIBUS','MINIBUS','MICRO','MICRO','CAMION',
                                               'CAMION','CAMION','TRAILER','TRAILER','CAMIONETA','CAMIONETA','AUTOMOVIL');
        c_cant   CONSTANT t_nums   := t_nums(10, 9, 8, 9, 6, 5, 8, 7, 6, 5, 4, 7, 5, 6);
        v_total  PLS_INTEGER := 0;
        v_k      PLS_INTEGER := 0;       -- vehículos de flota (para repartir conductores)
        v_id     NUMBER;
        v_duenos PLS_INTEGER := LEAST(1086, g_personas.COUNT - 214);
        v_dueno  NUMBER;
        v_cond   NUMBER;
        v_alt    PLS_INTEGER := 0;
        c_base_conductor CONSTANT PLS_INTEGER := 14;
    BEGIN
        -- Los últimos 200 registros de persona son conductores asalariados
        FOR f IN 1 .. c_cat.COUNT LOOP
            v_dueno := g_personas(f);
            FOR i IN 1 .. c_cant(f) LOOP
                v_k    := v_k + 1;
                v_cond := g_personas(g_personas.COUNT - 200 + TRUNC((v_k + 1) / 2));     -- máximo 2 por conductor
                v_id   := crear_vehiculo(v_dueno, c_cat(f), v_cond);
                g_veh(v_id).id_localidad := g_loc_pers(v_dueno);
                IF f IN (12, 14) THEN
                    -- Dueños que a veces cargan ellos mismos en su flota (titulares
                    -- con más vehículos que el límite de la subvención)
                    g_veh(v_id).alterno := v_dueno;
                ELSIF prob(0.3) THEN
                    g_veh(v_id).alterno := g_personas(g_personas.COUNT - 100 + MOD(v_k, 95));
                END IF;
                -- En la mitad de las flotas el titular del cupo es el conductor;
                -- en el resto, el dueño (aplica el límite de vehículos por titular)
                IF MOD(f, 2) = 1 THEN
                    g_veh(v_id).titular := v_cond;
                END IF;
                v_total := v_total + 1;
            END LOOP;
        END LOOP;
        log('Vehículos de flota: ' || v_total);

        -- Particulares: el dueño conduce; los primeros dueños tienen dos vehículos
        v_k := 0;
        WHILE v_total < p_vehiculos LOOP
            v_dueno := g_personas(c_base_conductor + 1 + MOD(v_k, v_duenos - c_base_conductor));
            v_id    := crear_vehiculo(v_dueno, categoria_particular, v_dueno);
            IF v_alt < 40 AND prob(0.05) THEN
                v_alt := v_alt + 1;
                g_veh(v_id).alterno := g_personas(g_personas.COUNT - 150 + v_alt);
            END IF;
            v_k     := v_k + 1;
            v_total := v_total + 1;
        END LOOP;
        log('Vehículos en total: ' || v_total);
    END generar_flota;

    -- =================================================================
    -- 3. Cupos subvencionados mensuales
    -- =================================================================
    PROCEDURE generar_cupos IS
        v_mes     DATE := TRUNC(g_inicio, 'MM');
        v_fin_mes DATE;
        v_v       PLS_INTEGER;
        v_orden   t_num_idx;
        v_regla   NUMBER;
        v_litros  NUMBER;
        v_estado  VARCHAR2(12);
        v_titular NUMBER;
        v_tipo    VARCHAR2(10);
        v_id      NUMBER;
        v_k       VARCHAR2(30);
        v_asig    TIMESTAMP;
        v_total   PLS_INTEGER := 0;
        v_sin     t_num_idx;       -- vehículos que no solicitaron el beneficio
    BEGIN
        v_v := g_veh.FIRST;
        WHILE v_v IS NOT NULL LOOP
            IF prob(0.08) THEN
                v_sin(v_v) := 1;
            END IF;
            v_v := g_veh.NEXT(v_v);
        END LOOP;

        WHILE v_mes <= TRUNC(SYSDATE, 'MM') LOOP
            v_orden.DELETE;
            v_fin_mes := LAST_DAY(v_mes);
            v_asig    := CAST(v_mes AS TIMESTAMP);
            v_v       := g_veh.FIRST;
            WHILE v_v IS NOT NULL LOOP
                IF NOT v_sin.EXISTS(v_v) THEN
                    v_tipo    := g_veh(v_v).tipo;
                    v_titular := g_veh(v_v).titular;
                    v_regla   := fn_id_regla('LITROS_SUBVENCION', v_tipo, v_asig + INTERVAL '1' DAY);
                    SELECT valor_numerico INTO v_litros FROM regla_negocio WHERE id_regla = v_regla;
                    v_estado  := CASE WHEN prob(0.012) THEN 'SUSPENDIDA' ELSE 'VIGENTE' END;
                    INSERT INTO subvencion_vehiculo (id_persona, id_vehiculo, id_regla, periodo_inicio, periodo_fin,
                                                     litros_asignados, estado, fecha_asignacion)
                    VALUES (v_titular, v_v, v_regla, v_mes, v_fin_mes, v_litros, v_estado, v_asig)
                    RETURNING id_subvencion INTO v_id;
                    v_k := v_v || '|' || TO_CHAR(v_mes, 'YYYYMM');
                    g_cupo(v_k).id         := v_id;
                    g_cupo(v_k).titular    := v_titular;
                    g_cupo(v_k).asignados  := v_litros;
                    g_cupo(v_k).consumidos := 0;
                    g_cupo(v_k).estado     := v_estado;
                    IF v_estado = 'VIGENTE' THEN
                        v_orden(v_titular) := CASE WHEN v_orden.EXISTS(v_titular) THEN v_orden(v_titular) ELSE 0 END + 1;
                        g_cupo(v_k).orden  := v_orden(v_titular);
                    END IF;
                    v_total := v_total + 1;
                END IF;
                v_v := g_veh.NEXT(v_v);
            END LOOP;
            v_mes := ADD_MONTHS(v_mes, 1);
        END LOOP;
        log('Cupos subvencionados mensuales: ' || v_total);
    END generar_cupos;

    -- =================================================================
    -- 4. Plan de abastecimiento: comportamiento normal y anomalías
    -- =================================================================
    -- Vehículo elegido al azar entre ciertas categorías (sin gas ni uso previo)
    FUNCTION vehiculo_para_escenario (p_usados IN OUT NOCOPY t_num_idx, p_categorias IN VARCHAR2) RETURN NUMBER IS
        v_v NUMBER;
    BEGIN
        LOOP
            v_v := g_veh.FIRST + rint(0, g_veh.COUNT - 1);
            EXIT WHEN g_veh.EXISTS(v_v)
                  AND NOT p_usados.EXISTS(v_v)
                  AND g_veh(v_v).tipo <> 'GAS'
                  AND INSTR(',' || p_categorias || ',', ',' || g_veh(v_v).categoria || ',') > 0;
        END LOOP;
        p_usados(v_v) := 1;
        RETURN v_v;
    END vehiculo_para_escenario;

    PROCEDURE planificar_normal IS
        v_v      PLS_INTEGER := g_veh.FIRST;
        v_x      r_vehiculo;
        v_diario NUMBER;
        v_llenado NUMBER;
        v_t      DATE;
        v_f      DATE;
        v_vol    NUMBER;
        v_suc    NUMBER;
        v_prev_s NUMBER;
        v_prev_f DATE;
        v_espera NUMBER;
        v_pers   NUMBER;
        v_tipo   CHAR(1);
    BEGIN
        WHILE v_v IS NOT NULL LOOP
            v_x       := g_veh(v_v);
            v_llenado := v_x.capacidad * rnd(0.55, 0.8);
            v_diario  := v_x.esperado * v_x.factor;
            v_t       := g_inicio + rnd(0, v_llenado / v_diario);
            v_prev_s  := NULL;
            v_prev_f  := NULL;
            WHILE v_t < g_fin LOOP
                v_diario := v_x.esperado * v_x.factor;
                IF v_x.exceso_factor IS NOT NULL AND v_t >= v_x.exceso_ini AND v_t < v_x.exceso_fin THEN
                    v_diario := v_x.esperado * v_x.exceso_factor;
                END IF;
                v_vol := LEAST(v_llenado * rnd(0.85, 1.15), v_x.capacidad * 0.97);
                v_suc := estacion_habitual(v_x.id_localidad, v_x.tipo);
                IF v_x.categoria <> 'MOTO' AND prob(0.012) THEN
                    v_suc := NVL(estacion_lejana(v_suc, v_x.tipo, 40, 600), v_suc);
                END IF;
                v_f := TRUNC(v_t) + hora_ponderada;
                IF v_prev_f IS NOT NULL THEN
                    v_espera := 11 / 24;
                    IF g_est(v_suc).id_localidad <> g_est(v_prev_s).id_localidad THEN
                        v_espera := GREATEST(v_espera, distancia_est(v_prev_s, v_suc) / 55 / 24 + 2 / 24);
                    END IF;
                    IF v_f < v_prev_f + v_espera THEN
                        v_f := v_prev_f + v_espera + rnd(0, 3) / 24;
                    END IF;
                END IF;
                v_pers := CASE WHEN v_x.alterno IS NOT NULL AND prob(0.12) THEN v_x.alterno ELSE v_x.conductor END;
                v_tipo := CASE WHEN prob(0.003) THEN 'A' ELSE 'C' END;
                evento(v_tipo, v_f, v_v, v_pers, v_suc, v_x.tipo, v_vol, CASE WHEN prob(0.4) THEN 1 ELSE 0 END);
                v_prev_f := v_f;
                v_prev_s := v_suc;
                v_t      := GREATEST(v_t + v_vol / v_diario * rnd(0.85, 1.18), v_f + 0.3);
            END LOOP;
            v_v := g_veh.NEXT(v_v);
        END LOOP;
    END planificar_normal;

    PROCEDURE planificar_anomalias IS
        c_livianos CONSTANT VARCHAR2(60) := 'AUTOMOVIL,VAGONETA,CAMIONETA';
        v_usados  t_num_idx;
        v_v       NUMBER;
        v_x       r_vehiculo;
        v_d       DATE;
        v_suc     NUMBER;
        v_lejos   NUMBER;
        v_pers    NUMBER;
        v_loc     NUMBER;
        v_tipo    VARCHAR2(10);
        v_otro    NUMBER;
        v_n       PLS_INTEGER;
        v_hechos  t_num_str;
        v_mes0    DATE;
        v_meses   PLS_INTEGER := TRUNC(MONTHS_BETWEEN(TRUNC(SYSDATE, 'MM'), TRUNC(g_inicio, 'MM')));
        v_tanque  PLS_INTEGER;
        v_prom    NUMBER;
        v_resto   NUMBER;
        v_vol     NUMBER;
        v_base    PLS_INTEGER := g_personas.COUNT - 200;
        v_dias    NUMBER := TRUNC(g_fin) - g_inicio;
    BEGIN
        -- (a) Consumo excesivo: 32 vehículos durante dos meses completos
        FOR i IN 1 .. 32 LOOP
            v_v    := vehiculo_para_escenario(v_usados, c_livianos);
            v_mes0 := ADD_MONTHS(TRUNC(g_inicio, 'MM'), rint(0, v_meses - 2));
            g_veh(v_v).exceso_ini    := v_mes0;
            g_veh(v_v).exceso_fin    := ADD_MONTHS(v_mes0, 2);
            g_veh(v_v).exceso_factor := rnd(2.1, 2.7);
            g_veh(v_v).alterno       := NULL;
            escenario('CONSUMO_EXCESIVO', v_mes0, ADD_MONTHS(v_mes0, 2), p_veh => v_v);
        END LOOP;

        planificar_normal;

        -- (b) Acopio: cinco cargas casi a tanque lleno en menos de 15 horas
        FOR i IN 1 .. 22 LOOP
            v_v := vehiculo_para_escenario(v_usados, c_livianos);
            v_x := g_veh(v_v);
            FOR e IN 1 .. 2 LOOP
                v_d := g_inicio + (e - 1) * TRUNC(v_dias / 2) + rint(8, TRUNC(v_dias / 2) - 4) + 6 / 24 + rnd(0, 1) / 24;
                FOR k IN 0 .. 4 LOOP
                    evento('C', v_d + k * 3.4 / 24, v_v, v_x.conductor,
                           estacion_habitual(v_x.id_localidad, v_x.tipo), v_x.tipo, v_x.capacidad * rnd(0.7, 0.92), 1);
                END LOOP;
                escenario('FRECUENCIA_EXCEDIDA', v_d, v_d + 1, p_veh => v_v);
                escenario('EXCEDE_CAPACIDAD_TANQUE', v_d, v_d + 1, p_veh => v_v);
            END LOOP;
        END LOOP;

        -- (c) Placa clonada: dos ciudades distantes con una hora de diferencia
        FOR i IN 1 .. 24 LOOP
            v_v := vehiculo_para_escenario(v_usados, c_livianos || ',MINIBUS');
            v_x := g_veh(v_v);
            v_d := g_inicio + rint(10, TRUNC(v_dias) - 3) + rint(9, 17) / 24;
            v_suc   := estacion_habitual(v_x.id_localidad, v_x.tipo);
            v_lejos := estacion_lejana(v_suc, v_x.tipo, 180, 2000);
            evento('C', v_d, v_v, v_x.conductor, v_suc, v_x.tipo, v_x.capacidad * rnd(0.3, 0.5), 0);
            evento('C', v_d + rnd(35, 70) / 1440, v_v, v_x.conductor, v_lejos, v_x.tipo, v_x.capacidad * rnd(0.4, 0.6), 0);
            escenario('UBICACION_IMPOSIBLE', v_d - 1, v_d + 1, p_veh => v_v);
        END LOOP;

        -- (d) Acaparamiento en bidones: más de 120 L por persona en pocos días
        FOR i IN 1 .. 18 LOOP
            v_pers := g_personas(900 + i * 9);
            v_loc  := g_loc_pers(v_pers);
            v_tipo := CASE WHEN MOD(i, 3) = 0 THEN 'DIESEL' ELSE 'GASOLINA' END;
            FOR e IN 1 .. 2 LOOP
                v_d := g_inicio + (e - 1) * TRUNC(v_dias / 2) + rint(5, TRUNC(v_dias / 2) - 8) + 8 / 24;
                FOR k IN 0 .. 3 LOOP
                    bidon(v_d + k * 1.2 + rnd(0, 4) / 24, v_pers, estacion_habitual(v_loc, v_tipo), v_tipo,
                          rnd(70, 110), 'Uso agrícola');
                END LOOP;
                escenario('USO_BIDON_SOSPECHOSO', v_d, v_d + 6, p_persona => v_pers);
            END LOOP;
        END LOOP;

        -- (e) Una persona cargando en muchos vehículos ajenos en la misma semana
        FOR i IN 1 .. 12 LOOP
            v_pers := g_personas(700 + i * 11);
            v_loc  := g_loc_pers(v_pers);
            FOR e IN 1 .. 2 LOOP
                v_d := TRUNC(g_inicio + (e - 1) * TRUNC(v_dias / 2) + rint(8, TRUNC(v_dias / 2) - 10), 'IW');
                v_n := 0;
                v_hechos.DELETE;
                FOR intento IN 1 .. 4000 LOOP
                    v_otro := g_veh.FIRST + rint(0, g_veh.COUNT - 1);
                    IF g_veh(v_otro).id_localidad = v_loc AND g_veh(v_otro).dueno <> v_pers
                       AND g_veh(v_otro).categoria <> 'MOTO' AND NOT v_usados.EXISTS(v_otro)
                       AND NOT v_hechos.EXISTS(TO_CHAR(v_otro)) THEN
                        v_hechos(TO_CHAR(v_otro)) := 1;
                        evento('C', v_d + v_n + rint(8, 19) / 24 + rnd(0, 59) / 1440, v_otro, v_pers,
                               estacion_habitual(v_loc, g_veh(v_otro).tipo), g_veh(v_otro).tipo, rnd(8, 15), 0);
                        v_n := v_n + 1;
                        EXIT WHEN v_n = 6;
                    END IF;
                END LOOP;
                IF v_n >= 5 THEN
                    escenario('CONCENTRACION_PROPIETARIO', v_d, v_d + 7, p_persona => v_pers);
                END IF;
            END LOOP;
        END LOOP;

        -- (f) Compras en bidón normales (dispersas entre muchas personas)
        FOR i IN 1 .. 700 LOOP
            v_pers := g_personas(15 + MOD(i * 7, 660));
            v_tipo := CASE WHEN prob(0.35) THEN 'DIESEL' ELSE 'GASOLINA' END;
            bidon(g_inicio + rnd(0, v_dias), v_pers, estacion_habitual(g_loc_pers(v_pers), v_tipo), v_tipo,
                  rnd(8, 40), CASE rint(1, 3) WHEN 1 THEN 'Generador eléctrico' WHEN 2 THEN 'Maquinaria menor'
                                                ELSE 'Uso doméstico' END);
        END LOOP;

        -- (g) Pedidos que exceden la capacidad del tanque (se rechazan)
        FOR i IN 1 .. 45 LOOP
            v_v := g_veh.FIRST + rint(0, g_veh.COUNT - 1);
            v_x := g_veh(v_v);
            v_d := g_inicio + rnd(2, v_dias - 2);
            evento('R', v_d, v_v, v_x.conductor, estacion_habitual(v_x.id_localidad, v_x.tipo), v_x.tipo,
                   v_x.capacidad * rnd(1.35, 1.9), 0);
            escenario('EXCEDE_CAPACIDAD_TANQUE', v_d - 1, v_d + 1, p_veh => v_v);
        END LOOP;

        -- (h) Venta diaria inusual: muchos compradores en bidón el mismo día
        FOR i IN 1 .. 10 LOOP
            v_suc  := g_con_tipo('GASOLINA')(MOD(i * 7, g_con_tipo('GASOLINA').COUNT) + 1);
            v_d    := g_inicio + 40 + (i - 1) * TRUNC((v_dias - 45) / 10);
            v_prom := g_ventas_est(v_suc) / v_dias;
            v_resto := GREATEST(v_prom * 2.8, 1500);
            v_n := 0;
            WHILE v_resto > 0 AND v_n < 90 LOOP
                v_n    := v_n + 1;
                v_vol  := rnd(85, 110);
                v_pers := g_personas(v_base - 330 + MOD(i * 97 + v_n, 330));
                bidon(v_d + rnd(6.5, 21) / 24, v_pers, v_suc, 'GASOLINA', v_vol, 'Acopio no declarado');
                v_resto := v_resto - v_vol;
            END LOOP;
            escenario('VENTAS_INUSUALES_ESTACION', v_d, v_d + 1, p_sucursal => v_suc);
        END LOOP;

        -- (i) Faltantes en tanque (fuga o venta no registrada)
        FOR i IN 1 .. 6 LOOP
            v_tanque := g_tan.FIRST + MOD(i * 11, g_tan.COUNT);
            FOR e IN 1 .. 4 LOOP
                v_d := g_inicio + (e - 1) * TRUNC(v_dias / 4) + rint(3, TRUNC(v_dias / 4) - 3);
                g_fuga(v_tanque || '|' || TO_CHAR(v_d, 'YYYYMMDD')) := rnd(0.018, 0.032);
                escenario('DIFERENCIA_VOLUMETRICA', v_d, v_d + 1, p_sucursal => g_tan(v_tanque).id_sucursal);
            END LOOP;
        END LOOP;
        log('Eventos planificados: ' || g_ev.COUNT || ' | escenarios anómalos sembrados: ' || g_esc.COUNT);
    END planificar_anomalias;

    -- =================================================================
    -- 5. Carga cronológica
    -- =================================================================
    -- Litros a recibir. En los tanques con escasez simulada las últimas
    -- recepciones se dimensionan para que el periodo termine cerca del nivel
    -- objetivo (abastecimiento restringido desde planta).
    FUNCTION litros_a_recibir (p_tanque IN PLS_INTEGER) RETURN NUMBER IS
        v_normal NUMBER := ROUND(g_tan(p_tanque).capacidad * 0.92 - g_tan(p_tanque).stock, -2);
        v_falta  NUMBER;
    BEGIN
        IF NOT g_objetivo.EXISTS(p_tanque) THEN
            RETURN v_normal;
        END IF;
        v_falta := g_resto(p_tanque) + g_objetivo(p_tanque) * g_tan(p_tanque).capacidad - g_tan(p_tanque).stock;
        IF v_falta <= v_normal THEN
            RETURN ROUND(v_falta, -2);
        ELSIF v_falta <= 2 * v_normal THEN
            RETURN ROUND(v_falta / 2, -2);
        END IF;
        RETURN v_normal;
    END litros_a_recibir;

    PROCEDURE despachar (p_tanque IN PLS_INTEGER, p_fecha IN DATE) IS
        v_litros NUMBER;
        v_planta NUMBER;
        v_suc    NUMBER := g_tan(p_tanque).id_sucursal;
        v_tipo   VARCHAR2(10) := g_tan(p_tanque).tipo;
        v_fecha  TIMESTAMP := CAST(GREATEST(p_fecha - rnd(30, 150) / 1440, TRUNC(p_fecha), g_inicio) AS TIMESTAMP);
        v_nombre planta_ypfb.nombre%TYPE;
        v_lote   despacho_ypfb.nro_lote%TYPE;
        v_cist   despacho_ypfb.placa_cisterna%TYPE;
    BEGIN
        v_litros := litros_a_recibir(p_tanque);
        IF v_litros <= 0 THEN
            RETURN;
        END IF;
        v_nombre := CASE g_est(v_suc).departamento
                        WHEN 'Cochabamba' THEN 'Planta Valle Hermoso'
                        WHEN 'La Paz'     THEN 'Planta Senkata'
                        WHEN 'Tarija'     THEN 'Planta Villamontes'
                        WHEN 'Oruro'      THEN 'Planta Oruro'
                        WHEN 'Potosí'     THEN 'Planta Oruro'
                        WHEN 'Chuquisaca' THEN 'Planta Oruro'
                        ELSE 'Planta Palmasola' END;
        SELECT id_planta INTO v_planta FROM planta_ypfb WHERE nombre = v_nombre;
        v_lote := 'LT-' || TO_CHAR(p_fecha, 'YYYYMM') || '-' || v_planta || '-' || LPAD(rint(1, 60), 3, '0');
        v_cist := TO_CHAR(rint(2000, 5999)) || 'CST';
        INSERT INTO despacho_ypfb (id_sucursal, id_planta, tipo_combustible, nro_lote, litros, placa_cisterna, fecha_hora)
        VALUES (v_suc, v_planta, v_tipo, v_lote, v_litros, v_cist, v_fecha);
        g_tan(p_tanque).stock := g_tan(p_tanque).stock + v_litros;
        g_n_desp := g_n_desp + 1;
    END despachar;

    PROCEDURE medir (p_dia IN DATE) IS
        v_k     PLS_INTEGER := g_tan.FIRST;
        v_clave VARCHAR2(60);
        v_valor NUMBER;
        v_cap   NUMBER;
        v_user  NUMBER;
        v_fecha TIMESTAMP := CAST(p_dia + 86399 / 86400 AS TIMESTAMP);
        v_obs   medicion_tanque.observaciones%TYPE;
    BEGIN
        WHILE v_k IS NOT NULL LOOP
            v_clave := v_k || '|' || TO_CHAR(p_dia, 'YYYYMMDD');
            v_cap   := g_tan(v_k).capacidad;
            v_obs   := NULL;
            IF g_fuga.EXISTS(v_clave) THEN
                g_tan(v_k).perdida := g_tan(v_k).perdida + g_fuga(v_clave) * v_cap;
                v_obs := 'Cierre diario: varillado por debajo de lo esperado';
            END IF;
            v_valor := ROUND(LEAST(v_cap, GREATEST(0, g_tan(v_k).stock - g_tan(v_k).perdida
                                                      + rnd(-0.0012, 0.0012) * v_cap)), 2);
            v_user  := g_est(g_tan(v_k).id_sucursal).id_operador;
            INSERT INTO medicion_tanque (id_tanque, id_usuario, litros_medidos, fecha_hora, observaciones)
            VALUES (v_k, v_user, v_valor, v_fecha, v_obs);
            g_n_med := g_n_med + 1;
            v_k := g_tan.NEXT(v_k);
        END LOOP;
    END medir;

    PROCEDURE cargar_evento (p_e IN r_evento) IS
        v_tanque PLS_INTEGER := g_tanque_de(p_e.id_sucursal || '|' || p_e.combustible);
        v_surt   NUMBER := uno(g_surtidores(p_e.id_sucursal || '|' || p_e.combustible));
        v_huella NUMBER := g_huella(p_e.persona);
        v_fecha  TIMESTAMP := CAST(p_e.fecha AS TIMESTAMP);
        v_estado VARCHAR2(10) := CASE p_e.tipo WHEN 'A' THEN 'ANULADA' WHEN 'R' THEN 'RECHAZADA' ELSE 'APROBADA' END;
        v_clase  VARCHAR2(10) := CASE p_e.tipo WHEN 'B' THEN 'BIDON' ELSE 'VEHICULO' END;
        v_k      VARCHAR2(30);
        v_c      r_cupo;
        v_subv   NUMBER := 0;
        v_intern NUMBER := p_e.litros;
        v_id_sub NUMBER;
        v_motivo VARCHAR2(30);
        v_ps     NUMBER;
        v_pi     NUMBER;
        v_monto  NUMBER := 0;
        v_id     NUMBER;
        v_n      PLS_INTEGER;
        v_maximo NUMBER := 3;
    BEGIN
        IF p_e.tipo IN ('C', 'B') AND g_tan(v_tanque).stock - p_e.litros < g_tan(v_tanque).capacidad * 0.3 THEN
            despachar(v_tanque, p_e.fecha);
        END IF;

        IF p_e.tipo = 'B' THEN
            v_motivo := 'CARGA_EN_BIDON';
        ELSIF p_e.tipo IN ('C', 'A') THEN
            -- Mismo reparto que PKG_CARGAS (aquí en memoria, por volumen)
            v_k := p_e.id_vehiculo || '|' || TO_CHAR(p_e.fecha, 'YYYYMM');
            IF NOT g_cupo.EXISTS(v_k) THEN
                v_motivo := 'VEHICULO_SIN_SUBVENCION';
            ELSE
                v_c := g_cupo(v_k);
                IF v_c.estado = 'SUSPENDIDA' THEN
                    v_motivo := 'VEHICULO_SIN_SUBVENCION';
                ELSIF v_c.titular <> p_e.persona THEN
                    v_motivo := 'NO_ES_TITULAR';
                ELSIF v_c.orden > v_maximo THEN
                    v_motivo := 'LIMITE_VEHICULOS_EXCEDIDO';
                ELSE
                    v_subv   := ROUND(LEAST(p_e.litros, GREATEST(v_c.asignados - v_c.consumidos, 0)), 2);
                    v_intern := p_e.litros - v_subv;
                    IF v_subv > 0 THEN
                        v_id_sub := v_c.id;
                        IF p_e.tipo = 'C' THEN
                            g_cupo(v_k).consumidos := v_c.consumidos + v_subv;
                        END IF;
                    END IF;
                    IF v_intern > 0 THEN
                        v_motivo := 'CUPO_AGOTADO';
                    END IF;
                END IF;
            END IF;
        END IF;

        IF p_e.tipo <> 'R' THEN
            IF v_subv > 0 THEN
                v_ps := precio_de(p_e.combustible, 'SUBVENCIONADO', p_e.fecha);
            END IF;
            IF v_intern > 0 THEN
                v_pi := precio_de(p_e.combustible, 'INTERNACIONAL', p_e.fecha);
            END IF;
            v_monto := ROUND(v_subv * NVL(v_ps, 0) + v_intern * NVL(v_pi, 0), 2);
        END IF;

        INSERT INTO transaccion_carga (id_surtidor, id_huella, id_vehiculo, id_subvencion, tipo_carga, litros_total,
                    litros_subvencionados, litros_internacionales, precio_subvencionado, precio_internacional,
                    monto_total, tanque_lleno, motivo_precio_internacional, estado, fecha_hora)
        VALUES (v_surt, v_huella, p_e.id_vehiculo, v_id_sub, v_clase, p_e.litros, v_subv, v_intern, v_ps, v_pi,
                    v_monto, p_e.lleno, v_motivo, v_estado, v_fecha)
        RETURNING id_transaccion INTO v_id;
        g_n_cargas := g_n_cargas + 1;

        IF p_e.tipo = 'B' THEN
            INSERT INTO carga_bidon (id_transaccion, capacidad_bidon_litros, cantidad_bidones, litros_cargados, uso_declarado)
            VALUES (v_id, p_e.bidon_cap, p_e.bidon_n, p_e.litros, p_e.uso);
        END IF;
        IF p_e.tipo IN ('C', 'B') THEN
            g_tan(v_tanque).stock := g_tan(v_tanque).stock - p_e.litros;
            g_resto(v_tanque)     := g_resto(v_tanque) - p_e.litros;
        ELSIF p_e.tipo = 'R' THEN
            pkg_alertas.pr_alertar_rechazo(v_id, p_e.litros, g_veh(p_e.id_vehiculo).capacidad);
        END IF;

        IF p_e.tipo = 'C' AND MOD(g_n_cargas, 560) = 0 THEN
            v_n := g_muestra.COUNT + 1;
            g_muestra(v_n).id_sucursal := p_e.id_sucursal;
            g_muestra(v_n).combustible := p_e.combustible;
            g_muestra(v_n).fecha       := p_e.fecha;
            g_muestra(v_n).id_vehiculo := p_e.id_vehiculo;
            g_muestra(v_n).persona     := p_e.persona;
        END IF;
    END cargar_evento;

    -- Calcula lo que venderá cada tanque y elige, entre los de mayor rotación,
    -- los que terminarán el periodo con poca existencia (situaciones críticas
    -- para el indicador de autonomía).
    PROCEDURE preparar_escasez IS
        TYPE t_niveles IS TABLE OF NUMBER;
        c_niveles CONSTANT t_niveles := t_niveles(0.035, 0.22, 0.07, 0.26, 0.11, 0.18, 0.05);
        v_k     VARCHAR2(24) := g_ev.FIRST;
        v_t     PLS_INTEGER;
        v_mayor PLS_INTEGER;
    BEGIN
        v_t := g_tan.FIRST;
        WHILE v_t IS NOT NULL LOOP
            g_resto(v_t) := 0;
            v_t := g_tan.NEXT(v_t);
        END LOOP;
        WHILE v_k IS NOT NULL LOOP
            IF g_ev(v_k).tipo IN ('C', 'B') THEN
                v_t := g_tanque_de(g_ev(v_k).id_sucursal || '|' || g_ev(v_k).combustible);
                g_resto(v_t) := g_resto(v_t) + g_ev(v_k).litros;
            END IF;
            v_k := g_ev.NEXT(v_k);
        END LOOP;
        FOR i IN 1 .. c_niveles.COUNT LOOP
            v_mayor := NULL;
            v_t := g_tan.FIRST;
            WHILE v_t IS NOT NULL LOOP
                IF NOT g_objetivo.EXISTS(v_t)
                   AND (v_mayor IS NULL OR g_resto(v_t) / g_tan(v_t).capacidad
                                           > g_resto(v_mayor) / g_tan(v_mayor).capacidad) THEN
                    v_mayor := v_t;
                END IF;
                v_t := g_tan.NEXT(v_t);
            END LOOP;
            g_objetivo(v_mayor) := c_niveles(i);
        END LOOP;
    END preparar_escasez;

    PROCEDURE cargar_historia IS
        v_k   VARCHAR2(24) := g_ev.FIRST;
        v_dia DATE := TRUNC(g_inicio);
    BEGIN
        preparar_escasez;
        WHILE v_k IS NOT NULL LOOP
            WHILE v_dia < TRUNC(g_ev(v_k).fecha) LOOP
                medir(v_dia);
                v_dia := v_dia + 1;
            END LOOP;
            cargar_evento(g_ev(v_k));
            IF MOD(g_n_cargas, 20000) = 0 THEN
                COMMIT;
                log('  ... ' || g_n_cargas || ' cargas (' || TO_CHAR(g_ev(v_k).fecha, 'DD/MM/YYYY') || ')');
            END IF;
            v_k := g_ev.NEXT(v_k);
        END LOOP;
        WHILE v_dia < TRUNC(g_fin) LOOP
            medir(v_dia);
            v_dia := v_dia + 1;
        END LOOP;
        COMMIT;
        log('Cargas: ' || g_n_cargas || ' | despachos YPFB: ' || g_n_desp || ' | mediciones: ' || g_n_med);
    END cargar_historia;

    -- =================================================================
    -- 6. Efectividad de la detección
    -- =================================================================
    PROCEDURE evaluar_deteccion IS
        TYPE t_cont IS TABLE OF PLS_INTEGER INDEX BY VARCHAR2(30);
        v_total t_cont;
        v_ok    t_cont;
        v_n     PLS_INTEGER;
        v_t     VARCHAR2(30);
        v_e     r_escenario;
        v_ini   TIMESTAMP;
        v_fin   TIMESTAMP;
        v_sum   PLS_INTEGER := 0;
        v_sok   PLS_INTEGER := 0;
    BEGIN
        FOR i IN 1 .. g_esc.COUNT LOOP
            v_e   := g_esc(i);
            v_ini := CAST(v_e.desde AS TIMESTAMP);
            v_fin := CAST(v_e.hasta + 1 AS TIMESTAMP);
            SELECT COUNT(*) INTO v_n
              FROM alerta_fraude a
             WHERE a.tipo_alerta = v_e.tipo
               AND a.fecha_alerta >= v_ini AND a.fecha_alerta < v_fin
               AND (v_e.id_vehiculo IS NULL OR a.id_vehiculo = v_e.id_vehiculo)
               AND (v_e.persona IS NULL OR a.id_persona = v_e.persona)
               AND (v_e.id_sucursal IS NULL OR a.id_sucursal = v_e.id_sucursal)
               AND ROWNUM = 1;
            IF NOT v_total.EXISTS(v_e.tipo) THEN
                v_total(v_e.tipo) := 0;
                v_ok(v_e.tipo)    := 0;
            END IF;
            v_total(v_e.tipo) := v_total(v_e.tipo) + 1;
            v_ok(v_e.tipo)    := v_ok(v_e.tipo) + v_n;
        END LOOP;
        DBMS_OUTPUT.PUT_LINE(CHR(10) || 'EFECTIVIDAD DE LA DETECCIÓN (anomalías sembradas)');
        DBMS_OUTPUT.PUT_LINE(RPAD('tipo de alerta', 30) || ' sembradas detectadas      %');
        v_t := v_total.FIRST;
        WHILE v_t IS NOT NULL LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(v_t, 30) || LPAD(v_total(v_t), 10) || LPAD(v_ok(v_t), 11) ||
                                 LPAD(TO_CHAR(100 * v_ok(v_t) / v_total(v_t), 'FM990.0'), 7));
            v_sum := v_sum + v_total(v_t);
            v_sok := v_sok + v_ok(v_t);
            v_t   := v_total.NEXT(v_t);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 30) || LPAD(v_sum, 10) || LPAD(v_sok, 11) ||
                             LPAD(TO_CHAR(100 * v_sok / v_sum, 'FM990.0'), 7) || CHR(10));
        IF v_sok < v_sum * 0.9 THEN
            RAISE_APPLICATION_ERROR(-20000, 'El motor de reglas detectó menos del 90 % de las anomalías sembradas.');
        END IF;
    END evaluar_deteccion;

    -- =================================================================
    -- 7. Gestión de alertas, reclamos e inspecciones
    -- =================================================================
    PROCEDURE simular_gestion IS
        v_inspectores t_nums;
        v_estado      VARCHAR2(12);
        v_res         alerta_fraude.resolucion%TYPE;
        v_rev         NUMBER;
        v_fecha       TIMESTAMP;
        v_r           NUMBER;
        v_n           PLS_INTEGER := 0;
    BEGIN
        SELECT u.id_usuario BULK COLLECT INTO v_inspectores
          FROM usuario_sistema u JOIN rol r ON r.id_rol = u.id_rol
         WHERE r.codigo = 'INSPECTOR_ANH' ORDER BY u.id_usuario;
        FOR a IN (SELECT id_alerta, tipo_alerta, fecha_alerta, CAST(fecha_alerta AS DATE) AS fecha
                    FROM alerta_fraude ORDER BY id_alerta) LOOP
            v_r := DBMS_RANDOM.VALUE;
            v_estado := CASE
                            WHEN a.fecha < SYSDATE - 20 THEN
                                CASE WHEN v_r < 0.58 THEN 'ATENDIDA' WHEN v_r < 0.76 THEN 'DESCARTADA'
                                     WHEN v_r < 0.87 THEN 'EN_REVISION' ELSE 'ABIERTA' END
                            WHEN a.fecha < SYSDATE - 5 THEN
                                CASE WHEN v_r < 0.25 THEN 'ATENDIDA' WHEN v_r < 0.55 THEN 'EN_REVISION' ELSE 'ABIERTA' END
                            ELSE 'ABIERTA' END;
            CONTINUE WHEN v_estado = 'ABIERTA';
            v_rev := uno(v_inspectores);
            v_res := CASE v_estado
                         WHEN 'ATENDIDA' THEN
                             CASE a.tipo_alerta
                                 WHEN 'UBICACION_IMPOSIBLE'       THEN 'Placa clonada confirmada: se bloqueó el abastecimiento y se derivó el caso.'
                                 WHEN 'FRECUENCIA_EXCEDIDA'       THEN 'Acopio verificado con registros de la estación; se notificó al titular.'
                                 WHEN 'EXCEDE_CAPACIDAD_TANQUE'   THEN 'Inspección del vehículo; se levantó acta por exceso de volumen.'
                                 WHEN 'USO_BIDON_SOSPECHOSO'      THEN 'Se verificó el uso declarado y se limitó la venta en bidón.'
                                 WHEN 'CONSUMO_EXCESIVO'          THEN 'Titular citado; se suspendió el cupo hasta justificar el consumo.'
                                 WHEN 'CONCENTRACION_PROPIETARIO' THEN 'Se identificó intermediación; caso remitido a fiscalización.'
                                 WHEN 'DIFERENCIA_VOLUMETRICA'    THEN 'Inspección en sitio del tanque; se ordenó prueba de hermeticidad.'
                                 ELSE 'Se revisaron los comprobantes del día; sanción administrativa a la estación.' END
                         WHEN 'DESCARTADA' THEN 'Justificado documentalmente: operación legítima verificada.'
                         END;
            v_fecha := LEAST(a.fecha_alerta + NUMTODSINTERVAL(rnd(0.1, 9), 'DAY'), CAST(SYSDATE - 0.01 AS TIMESTAMP));
            v_fecha := GREATEST(v_fecha, a.fecha_alerta);
            UPDATE alerta_fraude
               SET estado = v_estado, id_usuario_revisor = v_rev, resolucion = v_res, fecha_revision = v_fecha
             WHERE id_alerta = a.id_alerta;
            v_n := v_n + 1;
        END LOOP;
        COMMIT;
        log('Alertas con gestión simulada: ' || v_n);
    END simular_gestion;

    PROCEDURE un_reclamo (p_sucursal IN NUMBER, p_combustible IN VARCHAR2, p_fecha IN DATE,
                          p_vehiculo IN NUMBER, p_persona IN NUMBER, p_texto IN VARCHAR2,
                          p_cuenta IN OUT PLS_INTEGER) IS
        v_despacho NUMBER;
        v_fecha    DATE := LEAST(p_fecha + rnd(0.05, 1.5), SYSDATE - 0.01);
        v_estado   VARCHAR2(12);
        v_r        NUMBER := DBMS_RANDOM.VALUE;
        v_resol    TIMESTAMP;
        v_t        TIMESTAMP := CAST(p_fecha AS TIMESTAMP);
        v_ts       TIMESTAMP;
    BEGIN
        SELECT MAX(id_despacho) KEEP (DENSE_RANK LAST ORDER BY fecha_hora) INTO v_despacho
          FROM despacho_ypfb
         WHERE id_sucursal = p_sucursal AND tipo_combustible = p_combustible AND fecha_hora <= v_t;
        v_estado := CASE
                        WHEN v_fecha < SYSDATE - 20 THEN
                            CASE WHEN v_r < 0.65 THEN 'RESUELTO' WHEN v_r < 0.82 THEN 'RECHAZADO' ELSE 'EN_ANALISIS' END
                        ELSE CASE WHEN v_r < 0.55 THEN 'ABIERTO' ELSE 'EN_ANALISIS' END END;
        v_ts := CAST(v_fecha AS TIMESTAMP);
        IF v_estado IN ('RESUELTO', 'RECHAZADO') THEN
            v_resol := CAST(LEAST(v_fecha + rnd(1, 14), SYSDATE - 0.005) AS TIMESTAMP);
        END IF;
        INSERT INTO reclamo_calidad (id_sucursal, id_despacho, id_persona, id_vehiculo, descripcion, estado,
                                     fecha_reclamo, fecha_resolucion)
        VALUES (p_sucursal, v_despacho, p_persona, p_vehiculo, p_texto, v_estado, v_ts, v_resol);
        p_cuenta := p_cuenta + 1;
    END un_reclamo;

    PROCEDURE generar_reclamos_e_inspecciones IS
        c_textos CONSTANT t_textos := t_textos(
            'El motor presenta tirones y pérdida de potencia después de la carga.',
            'Combustible con presencia de agua; el vehículo no enciende.',
            'Color y olor anormales en el combustible despachado.',
            'Consumo mucho mayor al habitual desde esta carga.',
            'El volumen cobrado no coincide con lo que marcó el tablero.',
            'Encendido de la luz de falla del motor tras abastecer.');
        c_inspectores CONSTANT t_textos := t_textos('Ing. Marcela Aliaga', 'Ing. Fernando Cuéllar',
            'Lic. Ruth Poma', 'Ing. Álvaro Zenteno', 'Ing. Noelia Barrientos');
        v_n      PLS_INTEGER := 0;
        v_k      PLS_INTEGER;
        v_i      PLS_INTEGER := 0;
        v_fecha  TIMESTAMP;
        -- duración de cada una de las tres rondas de inspección
        v_tramo  CONSTANT PLS_INTEGER := FLOOR((g_fin - g_inicio) / 3);
        v_res    VARCHAR2(12);
        v_obs    VARCHAR2(1000);
        v_insp   VARCHAR2(100);
        v_r      NUMBER;
        v_lim    TIMESTAMP := CAST(SYSDATE - 25 AS TIMESTAMP);
        v_m      r_muestra;
        v_texto  VARCHAR2(255);
        v_desde  DATE;
    BEGIN
        -- Reclamos dispersos a partir de cargas muestreadas
        v_k := 1;
        WHILE v_k <= g_muestra.COUNT AND v_n < 150 LOOP
            v_m     := g_muestra(v_k);
            v_texto := elegir(c_textos);
            un_reclamo(v_m.id_sucursal, v_m.combustible, v_m.fecha, v_m.id_vehiculo, v_m.persona, v_texto, v_n);
            v_k := v_k + 1;
        END LOOP;
        -- Dos lotes defectuosos: muchos reclamos en los días siguientes
        FOR d IN (SELECT id_despacho, id_sucursal, tipo_combustible, CAST(fecha_hora AS DATE) AS fecha
                    FROM despacho_ypfb
                   WHERE fecha_hora < v_lim AND tipo_combustible IN ('GASOLINA', 'DIESEL')
                     AND id_sucursal IN (SELECT id_sucursal FROM sucursal WHERE codigo_anh IN ('ANH-CBA-003', 'ANH-SCZ-017'))
                   ORDER BY id_sucursal, fecha_hora DESC) LOOP
            CONTINUE WHEN v_i = d.id_sucursal;
            v_i     := d.id_sucursal;
            v_desde := d.fecha;
            FOR c IN (SELECT t.id_vehiculo, h.id_persona, CAST(t.fecha_hora AS DATE) AS fecha
                        FROM transaccion_carga t
                        JOIN surtidor s       ON s.id_surtidor = t.id_surtidor
                        JOIN huella_digital h ON h.id_huella = t.id_huella
                       WHERE s.id_sucursal = d.id_sucursal AND s.tipo_combustible = d.tipo_combustible
                         AND t.estado = 'APROBADA' AND t.tipo_carga = 'VEHICULO'
                         AND CAST(t.fecha_hora AS DATE) BETWEEN v_desde AND v_desde + 3
                       ORDER BY t.fecha_hora
                       FETCH FIRST 14 ROWS ONLY) LOOP
                un_reclamo(d.id_sucursal, d.tipo_combustible, c.fecha, c.id_vehiculo, c.id_persona,
                           'Falla del motor tras la carga: posible lote contaminado.', v_n);
            END LOOP;
        END LOOP;
        COMMIT;
        log('Reclamos de calidad: ' || v_n);

        -- Inspecciones de la ANH: tres rondas por estación
        v_n := 0;
        FOR s IN (SELECT id_sucursal FROM sucursal ORDER BY id_sucursal) LOOP
            FOR ronda IN 0 .. 2 LOOP
                v_fecha := CAST(g_inicio + ronda * v_tramo + rint(2, v_tramo - 3) + rnd(0.35, 0.7) AS TIMESTAMP);
                CONTINUE WHEN v_fecha >= CAST(g_fin AS TIMESTAMP);
                v_r   := DBMS_RANDOM.VALUE;
                v_res := CASE WHEN v_r < 0.80 THEN 'CONFORME' WHEN v_r < 0.975 THEN 'OBSERVADA' ELSE 'PRECINTADA' END;
                v_obs := CASE v_res
                             WHEN 'CONFORME'  THEN 'Surtidores calibrados y combustible dentro de especificación.'
                             WHEN 'OBSERVADA' THEN CASE rint(1, 3)
                                                      WHEN 1 THEN 'Desviación en la calibración de un surtidor; plazo de 10 días para corregir.'
                                                      WHEN 2 THEN 'Libro de mediciones incompleto en el periodo revisado.'
                                                      ELSE 'Diferencias entre varillado y registro de ventas.' END
                             ELSE 'Surtidor precintado por alteración del medidor; precinto levantado tras reparación.'
                         END;
                v_insp := elegir(c_inspectores);
                INSERT INTO inspeccion_anh (id_sucursal, inspector, fecha_hora, resultado, observaciones)
                VALUES (s.id_sucursal, v_insp, v_fecha, v_res, v_obs);
                v_n := v_n + 1;
            END LOOP;
        END LOOP;
        COMMIT;
        log('Inspecciones ANH: ' || v_n);
    END generar_reclamos_e_inspecciones;

    -- =================================================================
    -- 8. Historial de accesos a la aplicación
    --    Eventos SINTÉTICOS (marcados en el detalle) para el indicador de
    --    seguridad: actividad diaria, errores de digitación y algunos
    --    intentos de fuerza bruta desde direcciones de documentación
    --    (203.0.113.0/24, RFC 5737).
    -- =================================================================
    PROCEDURE un_acceso (p_id IN NUMBER, p_user IN VARCHAR2, p_evento IN VARCHAR2, p_ip IN VARCHAR2,
                         p_fecha IN DATE) IS
        v_json VARCHAR2(600);
        v_ts   TIMESTAMP := CAST(p_fecha AS TIMESTAMP);
    BEGIN
        IF p_fecha >= g_fin THEN
            RETURN;
        END IF;
        SELECT JSON_OBJECT('evento' VALUE p_evento, 'username' VALUE p_user,
                           'detalle' VALUE 'Dato sintético de demostración', 'agente' VALUE 'generador')
          INTO v_json FROM dual;
        INSERT INTO auditoria_operacion (tabla_afectada, id_registro, operacion, usuario_bd, usuario_app,
                                         terminal, valores_nuevos, fecha_hora)
        VALUES ('usuario_sistema', NVL(TO_CHAR(p_id), '-'), 'UPDATE', 'APP_COMBUSTIBLE', p_user, p_ip,
                v_json, v_ts);
    END un_acceso;

    PROCEDURE generar_accesos IS
        TYPE t_cuenta IS RECORD (id NUMBER, username VARCHAR2(50));
        TYPE t_cuentas IS TABLE OF t_cuenta;
        v_c     t_cuentas;
        v_dia   DATE := TRUNC(g_inicio);
        v_hora  DATE;
        v_ip    VARCHAR2(20);
        v_i     PLS_INTEGER;
        v_veces PLS_INTEGER;
    BEGIN
        SELECT id_usuario, username BULK COLLECT INTO v_c FROM usuario_sistema ORDER BY id_usuario;
        WHILE v_dia < g_fin LOOP
            FOR i IN 1 .. v_c.COUNT LOOP
                IF prob(0.55) THEN
                    v_ip   := '10.20.' || MOD(v_c(i).id, 200) || '.' || rint(10, 14);
                    v_hora := v_dia + rnd(6.5, 20) / 24;
                    IF prob(0.06) THEN
                        un_acceso(v_c(i).id, v_c(i).username, 'FALLO_CLAVE', v_ip, v_hora - 40 / 86400);
                    END IF;
                    un_acceso(v_c(i).id, v_c(i).username, 'EXITO', v_ip, v_hora);
                END IF;
            END LOOP;
            IF prob(0.12) THEN
                un_acceso(NULL, elegir(t_textos('adminn', 'operador', 'root', 'test')), 'USUARIO_INEXISTENTE',
                          '10.20.' || rint(1, 199) || '.' || rint(10, 14), v_dia + rnd(7, 22) / 24);
            END IF;
            -- Ráfaga de fuerza bruta aproximadamente cada tres semanas
            IF MOD(v_dia - TRUNC(g_inicio), 23) = 17 THEN
                v_ip    := '203.0.113.' || rint(5, 250);
                v_hora  := v_dia + rnd(1, 4) / 24;
                v_i     := rint(1, v_c.COUNT);
                v_veces := rint(12, 28);
                FOR n IN 1 .. v_veces LOOP
                    IF n <= 5 THEN
                        un_acceso(v_c(v_i).id, v_c(v_i).username, 'FALLO_CLAVE', v_ip, v_hora + n * 7 / 86400);
                    ELSIF n <= 8 THEN
                        un_acceso(v_c(v_i).id, v_c(v_i).username, 'CUENTA_BLOQUEADA', v_ip, v_hora + n * 7 / 86400);
                    ELSE
                        un_acceso(NULL, elegir(t_textos('administrator', 'sa', 'oracle', 'sysadmin', 'anh')),
                                  'USUARIO_INEXISTENTE', v_ip, v_hora + n * 7 / 86400);
                    END IF;
                END LOOP;
            END IF;
            v_dia := v_dia + 1;
        END LOOP;
        UPDATE usuario_sistema u
           SET fecha_creacion = CAST(g_inicio AS TIMESTAMP),
               ultimo_acceso  = (SELECT MAX(a.fecha_hora) FROM auditoria_operacion a
                                  WHERE a.tabla_afectada = 'usuario_sistema'
                                    AND a.id_registro = TO_CHAR(u.id_usuario)
                                    AND JSON_VALUE(a.valores_nuevos, '$.evento') = 'EXITO');
        COMMIT;
        log('Historial sintético de accesos generado');
    END generar_accesos;

    -- =================================================================
    PROCEDURE pr_ejecutar (p_semilla   IN NUMBER      DEFAULT 20261,
                           p_personas  IN PLS_INTEGER DEFAULT 1300,
                           p_vehiculos IN PLS_INTEGER DEFAULT 1650) IS
        v_n      NUMBER;
        v_alert  NUMBER;
        v_motivo CONSTANT VARCHAR2(100) := 'Anulación por error de digitación en surtidor';
        v_ids    t_nums;
    BEGIN
        SELECT COUNT(*) INTO v_n FROM transaccion_carga;
        IF v_n > 0 THEN
            RAISE_APPLICATION_ERROR(-20000, 'La base ya contiene cargas: reinstale con --reconstruir.');
        END IF;
        IF p_personas < 1250 OR p_vehiculos < 1500 THEN
            RAISE_APPLICATION_ERROR(-20000, 'Se requieren al menos 1250 personas y 1500 vehículos.');
        END IF;
        g_t0 := DBMS_UTILITY.GET_TIME;
        DBMS_RANDOM.SEED(p_semilla);
        SELECT CAST(MIN(fecha_stock_inicial) AS DATE) INTO g_inicio FROM tanque_estacion;
        g_fin := TRUNC(SYSDATE - 1 / 24, 'MI');
        log('Periodo simulado: ' || TO_CHAR(g_inicio, 'DD/MM/YYYY') || ' - ' || TO_CHAR(g_fin, 'DD/MM/YYYY HH24:MI'));

        pkg_auditoria.g_carga_historica := TRUE;
        cargar_cache;
        generar_personas(p_personas);
        generar_flota(p_vehiculos);
        generar_cupos;
        COMMIT;
        planificar_anomalias;
        cargar_historia;
        g_ev.DELETE;

        pkg_alertas.pr_ejecutar_analisis(g_inicio, SYSDATE, v_alert);
        SELECT COUNT(*) INTO v_n FROM alerta_fraude;
        log('Análisis histórico de reglas: ' || v_n || ' alertas');
        evaluar_deteccion;
        simular_gestion;
        generar_reclamos_e_inspecciones;
        generar_accesos;
        pkg_auditoria.g_carga_historica := FALSE;

        -- Anulaciones reales mediante la API (quedan en la bitácora de auditoría)
        SELECT id_transaccion BULK COLLECT INTO v_ids
          FROM (SELECT id_transaccion FROM transaccion_carga
                 WHERE estado = 'APROBADA' AND tipo_carga = 'VEHICULO'
                 ORDER BY fecha_hora DESC, id_transaccion DESC)
         WHERE ROWNUM <= 4;
        FOR i IN 1 .. v_ids.COUNT LOOP
            pkg_cargas.pr_anular_carga(v_ids(i), v_motivo);
        END LOOP;

        pkg_reportes.pr_refrescar_mv;
        DBMS_STATS.GATHER_SCHEMA_STATS(ownname => USER, cascade => TRUE);
        log('Vistas materializadas refrescadas y estadísticas recolectadas');
    EXCEPTION
        WHEN OTHERS THEN
            pkg_auditoria.g_carga_historica := FALSE;
            ROLLBACK;
            DBMS_OUTPUT.PUT_LINE(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE);
            RAISE;
    END pr_ejecutar;

END pkg_generador;
/
