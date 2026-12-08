-- =====================================================================
--  03_datos/01_catalogos.sql
--  Ejecutar como: COMBUSTIBLE
--  Datos de referencia. Son datos SINTÉTICOS: estaciones, empresas,
--  personas y cuentas son ficticias; las coordenadas corresponden a los
--  centros urbanos reales para que el cálculo de distancias sea verosímil.
--  Precios y reglas son valores de la simulación, parametrizables desde la
--  aplicación (PKG_GESTION) sin modificar código ni estructura.
--  El periodo simulado empieza 7 meses antes del mes en curso.
-- =====================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED

PROMPT >> Catálogos: roles
INSERT INTO rol (codigo, descripcion) VALUES ('ADMIN',             'Administrador del sistema: datos maestros, reglas, precios y cuentas.');
INSERT INTO rol (codigo, descripcion) VALUES ('ANALISTA',          'Analista: reportes y dashboard, sin datos personales sin enmascarar.');
INSERT INTO rol (codigo, descripcion) VALUES ('INSPECTOR_ANH',     'Inspector de la ANH: alertas, inspecciones, reclamos y auditoría.');
INSERT INTO rol (codigo, descripcion) VALUES ('OPERADOR_ESTACION', 'Operador de estación: registra cargas, despachos y mediciones de su estación.');

PROMPT >> Catálogos: localidades, estaciones, tanques y surtidores
DECLARE
    v_ini  CONSTANT TIMESTAMP := CAST(ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -7) AS TIMESTAMP);
    v_n    PLS_INTEGER := 0;

    FUNCTION localidad_de (p_depto IN VARCHAR2, p_ciudad IN VARCHAR2) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT id_localidad INTO v_id FROM localidad WHERE departamento = p_depto AND ciudad = p_ciudad;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            INSERT INTO localidad (departamento, ciudad) VALUES (p_depto, p_ciudad)
            RETURNING id_localidad INTO v_id;
            RETURN v_id;
    END localidad_de;

    -- Capacidades en litros (GAS: m3). NULL = la estación no vende ese combustible
    PROCEDURE estacion (p_codigo IN VARCHAR2, p_nombre IN VARCHAR2, p_depto IN VARCHAR2, p_ciudad IN VARCHAR2,
                        p_zona IN VARCHAR2, p_direccion IN VARCHAR2, p_lat IN NUMBER, p_lon IN NUMBER,
                        p_gasolina IN NUMBER, p_diesel IN NUMBER, p_gas IN NUMBER) IS
        v_id    NUMBER;
        v_loc   NUMBER := localidad_de(p_depto, p_ciudad);
        v_num   PLS_INTEGER := 0;

        PROCEDURE combustible (p_tipo IN VARCHAR2, p_capacidad IN NUMBER, p_surtidores IN PLS_INTEGER) IS
        BEGIN
            IF p_capacidad IS NULL THEN
                RETURN;
            END IF;
            INSERT INTO tanque_estacion (id_sucursal, tipo_combustible, capacidad_litros, stock_inicial_litros, fecha_stock_inicial)
            VALUES (v_id, p_tipo, p_capacidad, ROUND(p_capacidad * 0.8), v_ini);
            FOR i IN 1 .. p_surtidores LOOP
                v_num := v_num + 1;
                INSERT INTO surtidor (id_sucursal, numero, tipo_combustible) VALUES (v_id, v_num, p_tipo);
            END LOOP;
        END combustible;
    BEGIN
        v_n := v_n + 1;
        INSERT INTO sucursal (id_localidad, codigo_anh, nombre, empresa, zona, direccion, latitud, longitud)
        VALUES (v_loc, p_codigo, p_nombre, 'Operadora ' || SUBSTR(p_nombre, 6) || ' S.R.L.', p_zona, p_direccion,
                -- desplazamiento determinístico respecto del centro urbano (± ~3 km)
                ROUND(p_lat + (MOD(v_n * 7, 9) - 4) * 0.007, 6),
                ROUND(p_lon + (MOD(v_n * 5, 9) - 4) * 0.007, 6))
        RETURNING id_sucursal INTO v_id;
        combustible('GASOLINA', p_gasolina, 3);
        combustible('DIESEL',   p_diesel,   2);
        combustible('GAS',      p_gas,      1);
    END estacion;
BEGIN
    --        código ANH      nombre                    departamento  ciudad                    zona         dirección                            latitud    longitud   gasolina diésel   gas
    estacion('ANH-CBA-001', 'EESS Blanco Galindo',    'Cochabamba', 'Cochabamba',             'Oeste',     'Av. Blanco Galindo km 2',           -17.3935,  -66.1570,  16000,  20000,  9000);
    estacion('ANH-CBA-002', 'EESS América',           'Cochabamba', 'Cochabamba',             'Norte',     'Av. América esq. Av. Libertador',   -17.3935,  -66.1570,  16000,  14000,  8000);
    estacion('ANH-CBA-003', 'EESS Petrolera',         'Cochabamba', 'Cochabamba',             'Sur',       'Av. Petrolera km 3',                -17.3935,  -66.1570,  14000,  20000,  NULL);
    estacion('ANH-CBA-004', 'EESS Aroma',             'Cochabamba', 'Cochabamba',             'Centro',    'Av. Aroma esq. calle Lanza',        -17.3935,  -66.1570,  12000,  10000,  NULL);
    estacion('ANH-CBA-005', 'EESS Quillacollo Centro','Cochabamba', 'Quillacollo',            'Centro',    'Av. Martín Cárdenas',               -17.3923,  -66.2786,  14000,  16000,  8000);
    estacion('ANH-CBA-006', 'EESS Sacaba',            'Cochabamba', 'Sacaba',                 'Centro',    'Av. Villazón km 7',                 -17.4040,  -66.0408,  14000,  14000,  NULL);
    estacion('ANH-CBA-007', 'EESS Trópico',           'Cochabamba', 'Villa Tunari',           'Centro',    'Carretera Cochabamba - Santa Cruz', -16.9725,  -65.4203,  10000,  20000,  NULL);
    estacion('ANH-LPZ-008', 'EESS Obrajes',           'La Paz',     'La Paz',                 'Sur',       'Av. Hernando Siles',                -16.4955,  -68.1336,  16000,  14000,  8000);
    estacion('ANH-LPZ-009', 'EESS Miraflores',        'La Paz',     'La Paz',                 'Miraflores','Av. Busch',                         -16.4955,  -68.1336,  12000,  10000,  NULL);
    estacion('ANH-LPZ-010', 'EESS Autopista',         'La Paz',     'La Paz',                 'Norte',     'Autopista La Paz - El Alto',        -16.4955,  -68.1336,  16000,  16000,  NULL);
    estacion('ANH-LPZ-011', 'EESS Ceja',              'La Paz',     'El Alto',                'Ceja',      'Av. 6 de Marzo',                    -16.5048,  -68.1631,  16000,  20000,  9000);
    estacion('ANH-LPZ-012', 'EESS Senkata',           'La Paz',     'El Alto',                'Senkata',   'Carretera a Oruro km 5',            -16.5048,  -68.1631,  14000,  20000,  NULL);
    estacion('ANH-LPZ-013', 'EESS Desaguadero',       'La Paz',     'Desaguadero',            'Frontera',  'Av. Costanera',                     -16.5656,  -69.0381,  10000,  10000,  NULL);
    estacion('ANH-SCZ-014', 'EESS Cristo Redentor',   'Santa Cruz', 'Santa Cruz de la Sierra','Norte',     'Av. Cristo Redentor, 4to anillo',   -17.7833,  -63.1821,  20000,  20000, 10000);
    estacion('ANH-SCZ-015', 'EESS Doble Vía',         'Santa Cruz', 'Santa Cruz de la Sierra','Sur',       'Doble vía a La Guardia km 6',       -17.7833,  -63.1821,  20000,  20000, 10000);
    estacion('ANH-SCZ-016', 'EESS Banzer',            'Santa Cruz', 'Santa Cruz de la Sierra','Norte',     'Av. Banzer, 6to anillo',            -17.7833,  -63.1821,  18000,  18000,  NULL);
    estacion('ANH-SCZ-017', 'EESS Virgen de Cotoca',  'Santa Cruz', 'Santa Cruz de la Sierra','Este',      'Av. Virgen de Cotoca, 5to anillo',  -17.7833,  -63.1821,  16000,  20000,  NULL);
    estacion('ANH-SCZ-018', 'EESS Pampa de la Isla',  'Santa Cruz', 'Santa Cruz de la Sierra','Este',      'Av. Paurito',                       -17.7833,  -63.1821,  12000,  10000,  NULL);
    estacion('ANH-SCZ-019', 'EESS Montero',           'Santa Cruz', 'Montero',                'Centro',    'Av. Circunvalación',                -17.3385,  -63.2505,  14000,  20000,  8000);
    estacion('ANH-SCZ-020', 'EESS Puerto Suárez',     'Santa Cruz', 'Puerto Suárez',          'Frontera',  'Av. Bolívar',                       -18.9633,  -57.8000,  10000,  10000,  NULL);
    estacion('ANH-ORU-021', 'EESS Oruro Norte',       'Oruro',      'Oruro',                  'Norte',     'Av. Dehene',                        -17.9647,  -67.1060,  14000,  16000,  8000);
    estacion('ANH-ORU-022', 'EESS Oruro Sur',         'Oruro',      'Oruro',                  'Sur',       'Av. 6 de Agosto',                   -17.9647,  -67.1060,  12000,  18000,  NULL);
    estacion('ANH-PTS-023', 'EESS Potosí',            'Potosí',     'Potosí',                 'Centro',    'Av. Universitaria',                 -19.5836,  -65.7531,  14000,  14000,  NULL);
    estacion('ANH-PTS-024', 'EESS Villazón',          'Potosí',     'Villazón',               'Frontera',  'Av. Internacional',                 -22.0866,  -65.5942,  10000,  10000,  NULL);
    estacion('ANH-CHQ-025', 'EESS Sucre',             'Chuquisaca', 'Sucre',                  'Centro',    'Av. Jaime Mendoza',                 -19.0196,  -65.2619,  14000,  14000,  8000);
    estacion('ANH-TJA-026', 'EESS Tarija',            'Tarija',     'Tarija',                 'Centro',    'Av. Panamericana',                  -21.5355,  -64.7296,  14000,  14000,  8000);
    estacion('ANH-TJA-027', 'EESS Yacuiba',           'Tarija',     'Yacuiba',                'Frontera',  'Av. San Martín',                    -22.0155,  -63.6775,  10000,  16000,  NULL);
    estacion('ANH-BEN-028', 'EESS Trinidad',          'Beni',       'Trinidad',               'Centro',    'Av. Cipriano Barace',               -14.8333,  -64.9000,  12000,  12000,  NULL);
    estacion('ANH-BEN-029', 'EESS Riberalta',         'Beni',       'Riberalta',              'Centro',    'Av. Máximo Henicke',                -11.0068,  -66.0631,  10000,  10000,  NULL);
    estacion('ANH-PND-030', 'EESS Cobija',            'Pando',      'Cobija',                 'Frontera',  'Av. 9 de Febrero',                  -11.0267,  -68.7692,  10000,  10000,  NULL);
END;
/

PROMPT >> Catálogos: categorías y modelos de vehículo
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('MOTO',      'Motocicletas y cuadratrack.',                           2.00);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('AUTOMOVIL', 'Automóviles sedán y hatchback.',                        6.50);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('VAGONETA',  'Vagonetas y utilitarios deportivos.',                   8.50);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('CAMIONETA', 'Camionetas de carga liviana (pick-up).',               10.00);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('MINIBUS',   'Minibuses de transporte público.',                     24.00);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('MICRO',     'Micros y buses de transporte masivo.',                 40.00);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('CAMION',    'Camiones de carga mediana.',                           40.00);
INSERT INTO categoria_vehiculo (nombre, descripcion, consumo_esperado_litros_dia) VALUES ('TRAILER',   'Tractocamiones de larga distancia.',                   70.00);

DECLARE
    PROCEDURE modelo (p_categoria IN VARCHAR2, p_marca IN VARCHAR2, p_nombre IN VARCHAR2, p_anio IN NUMBER,
                      p_cc IN NUMBER, p_tipo IN VARCHAR2, p_tanque IN NUMBER, p_km_l IN NUMBER) IS
    BEGIN
        INSERT INTO modelo_vehiculo (id_categoria, marca, nombre, anio_modelo, cilindrada_cc, tipo_combustible,
                                     capacidad_tanque_litros, consumo_km_por_litro, autonomia_horas_tanque_lleno)
        SELECT id_categoria, p_marca, p_nombre, p_anio, p_cc, p_tipo, p_tanque, p_km_l,
               ROUND(p_tanque * p_km_l / 45, 1)           -- a una velocidad media de 45 km/h
          FROM categoria_vehiculo WHERE nombre = p_categoria;
    END modelo;
BEGIN
    --      categoría    marca            modelo                año   cc     combustible  tanque km/L
    modelo('MOTO',      'Honda',          'CG 150',             2022,   150, 'GASOLINA',   16,  40);
    modelo('MOTO',      'Honda',          'XR 190',             2023,   190, 'GASOLINA',   12,  35);
    modelo('MOTO',      'Yamaha',         'YBR 125',            2021,   125, 'GASOLINA',   13,  45);
    modelo('MOTO',      'Bajaj',          'Pulsar 200',         2020,   200, 'GASOLINA',   15,  33);
    modelo('AUTOMOVIL', 'Toyota',         'Corolla',            2018,  1800, 'GASOLINA',   50,  13);
    modelo('AUTOMOVIL', 'Toyota',         'Yaris',              2020,  1300, 'GASOLINA',   42,  15);
    modelo('AUTOMOVIL', 'Suzuki',         'Alto',               2019,   800, 'GASOLINA',   35,  19);
    modelo('AUTOMOVIL', 'Suzuki',         'Swift',              2021,  1200, 'GASOLINA',   37,  17);
    modelo('AUTOMOVIL', 'Nissan',         'Sentra',             2017,  1600, 'GASOLINA',   50,  13);
    modelo('AUTOMOVIL', 'Kia',            'Picanto',            2022,  1000, 'GASOLINA',   35,  18);
    modelo('AUTOMOVIL', 'Hyundai',        'Accent',             2019,  1400, 'GASOLINA',   43,  14);
    modelo('AUTOMOVIL', 'Chevrolet',      'Sail',               2018,  1400, 'GASOLINA',   42,  14);
    modelo('AUTOMOVIL', 'Toyota',         'Corona GNV',         2008,  1800, 'GAS',        45,  11);
    modelo('AUTOMOVIL', 'Nissan',         'Tiida GNV',          2012,  1600, 'GAS',        42,  12);
    modelo('VAGONETA',  'Toyota',         'RAV4',               2019,  2000, 'GASOLINA',   55,  11);
    modelo('VAGONETA',  'Suzuki',         'Vitara',             2020,  1600, 'GASOLINA',   47,  13);
    modelo('VAGONETA',  'Hyundai',        'Tucson',             2021,  2000, 'GASOLINA',   62,  11);
    modelo('VAGONETA',  'Kia',            'Sportage',           2018,  2000, 'DIESEL',     62,  13);
    modelo('VAGONETA',  'Toyota',         'Land Cruiser Prado', 2017,  2700, 'GASOLINA',   87,   8);
    modelo('VAGONETA',  'Mitsubishi',     'Montero Sport',      2019,  2400, 'DIESEL',     68,  11);
    modelo('VAGONETA',  'Toyota',         'Ipsum GNV',          2006,  2400, 'GAS',        55,   9);
    modelo('CAMIONETA', 'Toyota',         'Hilux',              2020,  2800, 'DIESEL',     80,  11);
    modelo('CAMIONETA', 'Nissan',         'Frontier',           2019,  2500, 'DIESEL',     80,  11);
    modelo('CAMIONETA', 'Mitsubishi',     'L200',               2018,  2400, 'DIESEL',     75,  11);
    modelo('CAMIONETA', 'Volkswagen',     'Amarok',             2021,  2000, 'DIESEL',     80,  12);
    modelo('CAMIONETA', 'Toyota',         'Tacoma',             2016,  2700, 'GASOLINA',   80,   9);
    modelo('CAMIONETA', 'Foton',          'Tunland',            2022,  2400, 'GASOLINA',   76,   9);
    modelo('MINIBUS',   'Toyota',         'Hiace',              2015,  2700, 'GASOLINA',   70,   8);
    modelo('MINIBUS',   'Nissan',         'Urvan',              2016,  2500, 'DIESEL',     65,  10);
    modelo('MINIBUS',   'Hyundai',        'H-1',                2018,  2500, 'DIESEL',     75,  10);
    modelo('MINIBUS',   'Mercedes-Benz',  'Sprinter',           2019,  2100, 'DIESEL',     75,  10);
    modelo('MINIBUS',   'Toyota',         'Hiace GNV',          2012,  2700, 'GAS',        70,   7);
    modelo('MICRO',     'Toyota',         'Coaster',            2014,  4000, 'DIESEL',     95,   7);
    modelo('MICRO',     'Mercedes-Benz',  'OF 1721',            2017,  6400, 'DIESEL',    210,   4);
    modelo('CAMION',    'Isuzu',          'NPR',                2018,  4800, 'DIESEL',    100,   6);
    modelo('CAMION',    'Hino',           'Serie 500',          2019,  7700, 'DIESEL',    200,   4);
    modelo('CAMION',    'Foton',          'Aumark',             2021,  3800, 'DIESEL',    120,   7);
    modelo('CAMION',    'Volvo',          'FM 370',             2016, 10800, 'DIESEL',    400,   3);
    modelo('TRAILER',   'Mercedes-Benz',  'Actros',             2018, 12800, 'DIESEL',    500,   2.5);
    modelo('TRAILER',   'Volvo',          'FH 460',             2020, 12800, 'DIESEL',    600,   2.5);
END;
/

PROMPT >> Catálogos: reglas de negocio (versionadas)
DECLARE
    c_ini    CONSTANT TIMESTAMP := TIMESTAMP '2024-01-01 00:00:00';
    c_cambio CONSTANT TIMESTAMP := TIMESTAMP '2025-07-01 00:00:00';

    PROCEDURE regla (p_codigo IN VARCHAR2, p_tipo IN VARCHAR2, p_valor IN NUMBER, p_desc IN VARCHAR2,
                     p_desde IN TIMESTAMP DEFAULT NULL, p_hasta IN TIMESTAMP DEFAULT NULL) IS
    BEGIN
        INSERT INTO regla_negocio (codigo, tipo_combustible, valor_numerico, descripcion, vigente_desde, vigente_hasta)
        VALUES (p_codigo, p_tipo, p_valor, p_desc, NVL(p_desde, c_ini), p_hasta);
    END regla;
BEGIN
    regla('LITROS_SUBVENCION', 'GASOLINA', 250, 'Cupo mensual de gasolina subvencionada por vehículo (L).');
    regla('LITROS_SUBVENCION', 'DIESEL',   900, 'Cupo mensual de diésel subvencionado por vehículo (L).');
    regla('LITROS_SUBVENCION', 'GAS',      400, 'Cupo mensual de gas natural vehicular subvencionado (m3).');
    regla('MAX_VEHICULOS_SUBVENCIONADOS', NULL, 3, 'Vehículos de un mismo titular que acceden a precio subvencionado.');
    regla('MAX_CARGAS_PERIODO',           NULL, 3, 'Máximo de cargas de un vehículo dentro de la ventana de frecuencia.');
    regla('VENTANA_HORAS_FRECUENCIA',     NULL, 24, 'Ventana (horas) para evaluar la frecuencia de cargas.');
    -- Ejemplo de historial: el umbral de exceso de consumo se endureció
    regla('UMBRAL_EXCESO_CONSUMO_PCT',    NULL, 60, 'Exceso mensual sobre el consumo esperado que genera alerta (%).', c_ini, c_cambio);
    regla('UMBRAL_EXCESO_CONSUMO_PCT',    NULL, 50, 'Exceso mensual sobre el consumo esperado que genera alerta (%).', c_cambio);
    regla('MAX_TANQUES_24H',              NULL, 2, 'Volumen máximo en 24 h, en múltiplos de la capacidad del tanque.');
    regla('MAX_VEHICULOS_PERSONA_SEMANA', NULL, 3, 'Vehículos distintos en los que una persona puede cargar en una semana.');
    regla('VELOCIDAD_MAX_KMH',            NULL, 120, 'Velocidad máxima verosímil entre cargas en estaciones distintas (km/h).');
    regla('UMBRAL_DIFERENCIA_VOLUMETRICA_PCT', NULL, 1, 'Variación no explicada entre mediciones, en % de la capacidad del tanque.');
    regla('MAX_LITROS_BIDON_SEMANA',      NULL, 120, 'Litros en bidón por persona en 7 días antes de alertar.');
    regla('UMBRAL_VENTAS_INUSUALES_PCT',  NULL, 80, 'Exceso de venta diaria sobre el promedio de 28 días de la estación (%).');
    regla('MIN_LITROS_VENTAS_INUSUALES',  NULL, 400, 'Excedente mínimo en litros para considerar inusual la venta de un día.');
END;
/

PROMPT >> Catálogos: precios (con historial de vigencias)
DECLARE
    c_ini    CONSTANT TIMESTAMP := TIMESTAMP '2024-01-01 00:00:00';
    c_cambio CONSTANT TIMESTAMP := CAST(ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -3) AS TIMESTAMP);

    -- Valores referenciales de la simulación, en Bs por litro (m3 para el gas)
    PROCEDURE precio (p_tipo IN VARCHAR2, p_clase IN VARCHAR2, p_antes IN NUMBER, p_ahora IN NUMBER) IS
    BEGIN
        IF p_antes = p_ahora THEN      -- sin cambios: una sola vigencia abierta
            INSERT INTO precio_combustible (tipo_combustible, tipo_precio, precio_unidad, vigente_desde)
            VALUES (p_tipo, p_clase, p_ahora, c_ini);
            RETURN;
        END IF;
        INSERT INTO precio_combustible (tipo_combustible, tipo_precio, precio_unidad, vigente_desde, vigente_hasta)
        VALUES (p_tipo, p_clase, p_antes, c_ini, c_cambio);
        INSERT INTO precio_combustible (tipo_combustible, tipo_precio, precio_unidad, vigente_desde)
        VALUES (p_tipo, p_clase, p_ahora, c_cambio);
    END precio;
BEGIN
    precio('GASOLINA', 'SUBVENCIONADO', 6.96,  6.96);
    precio('GASOLINA', 'INTERNACIONAL', 8.70,  9.20);
    precio('DIESEL',   'SUBVENCIONADO', 9.80,  9.80);
    precio('DIESEL',   'INTERNACIONAL', 11.30, 11.90);
    precio('GAS',      'SUBVENCIONADO', 1.66,  1.66);
    precio('GAS',      'INTERNACIONAL', 3.40,  3.55);
END;
/

PROMPT >> Catálogos: plantas de YPFB
INSERT INTO planta_ypfb (nombre, ubicacion) VALUES ('Planta Valle Hermoso', 'Cochabamba');
INSERT INTO planta_ypfb (nombre, ubicacion) VALUES ('Planta Senkata',       'El Alto, La Paz');
INSERT INTO planta_ypfb (nombre, ubicacion) VALUES ('Planta Palmasola',     'Santa Cruz de la Sierra');
INSERT INTO planta_ypfb (nombre, ubicacion) VALUES ('Planta Oruro',         'Oruro');
INSERT INTO planta_ypfb (nombre, ubicacion) VALUES ('Planta Villamontes',   'Villamontes, Tarija');

PROMPT >> Catálogos: personal del sistema y cuentas (sin contraseña)
-- password_hash = 'SIN_CLAVE': la cuenta no puede autenticarse hasta que
-- backend/scripts/inicializar_claves.py genere una contraseña aleatoria
-- (fuera del repositorio) y la registre con PKG_SEGURIDAD.PR_INICIALIZAR_CLAVE.
DECLARE
    v_n PLS_INTEGER := 0;

    PROCEDURE cuenta (p_username IN VARCHAR2, p_nombres IN VARCHAR2, p_apellidos IN VARCHAR2,
                      p_rol IN VARCHAR2, p_id_sucursal IN NUMBER DEFAULT NULL) IS
        v_persona NUMBER;
        v_rol     NUMBER;
        v_ci      persona.ci%TYPE;
    BEGIN
        v_n  := v_n + 1;
        v_ci := TO_CHAR(9000000 + v_n);
        INSERT INTO persona (ci, nombres, apellidos, correo, fecha_registro)
        VALUES (v_ci, p_nombres, p_apellidos, p_username || '@example.com',
                CAST(ADD_MONTHS(TRUNC(SYSDATE, 'MM'), -12) AS TIMESTAMP))
        RETURNING id_persona INTO v_persona;
        SELECT id_rol INTO v_rol FROM rol WHERE codigo = p_rol;
        INSERT INTO usuario_sistema (id_persona, id_rol, id_sucursal, username, password_hash)
        VALUES (v_persona, v_rol, p_id_sucursal, p_username, 'SIN_CLAVE');
    END cuenta;
BEGIN
    cuenta('admin',         'Administración', 'Del Sistema',     'ADMIN');
    cuenta('analista.uno',  'Analista',       'De Datos Uno',    'ANALISTA');
    cuenta('analista.dos',  'Analista',       'De Datos Dos',    'ANALISTA');
    cuenta('inspector.cba', 'Inspección',     'Cochabamba',      'INSPECTOR_ANH');
    cuenta('inspector.lpz', 'Inspección',     'La Paz',          'INSPECTOR_ANH');
    cuenta('inspector.scz', 'Inspección',     'Santa Cruz',      'INSPECTOR_ANH');
    cuenta('inspector.sur', 'Inspección',     'Región Sur',      'INSPECTOR_ANH');
    -- Un operador por estación: op.<departamento><número>, p. ej. op.cba001
    FOR s IN (SELECT id_sucursal, codigo_anh, nombre FROM sucursal ORDER BY codigo_anh) LOOP
        cuenta('op.' || LOWER(SUBSTR(s.codigo_anh, 5, 3)) || SUBSTR(s.codigo_anh, 9, 3),
               'Operador', SUBSTR(s.nombre, 6), 'OPERADOR_ESTACION', s.id_sucursal);
    END LOOP;
END;
/
COMMIT;

SELECT 'rol' AS tabla, COUNT(*) AS filas FROM rol UNION ALL
SELECT 'localidad', COUNT(*) FROM localidad UNION ALL
SELECT 'sucursal', COUNT(*) FROM sucursal UNION ALL
SELECT 'surtidor', COUNT(*) FROM surtidor UNION ALL
SELECT 'tanque_estacion', COUNT(*) FROM tanque_estacion UNION ALL
SELECT 'categoria_vehiculo', COUNT(*) FROM categoria_vehiculo UNION ALL
SELECT 'modelo_vehiculo', COUNT(*) FROM modelo_vehiculo UNION ALL
SELECT 'regla_negocio', COUNT(*) FROM regla_negocio UNION ALL
SELECT 'precio_combustible', COUNT(*) FROM precio_combustible UNION ALL
SELECT 'planta_ypfb', COUNT(*) FROM planta_ypfb UNION ALL
SELECT 'usuario_sistema', COUNT(*) FROM usuario_sistema;
