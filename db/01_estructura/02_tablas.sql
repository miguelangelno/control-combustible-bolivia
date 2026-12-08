-- =====================================================================
--  01_estructura/02_tablas.sql
--  Ejecutar como: COMBUSTIBLE
--  Las 23 tablas de db/modelo/control_combustible_v2.dbml, SIN cambios.
--  Reglas de portado indicadas en el propio modelo:
--    integer -> NUMBER(10)   bigint -> NUMBER(19)   decimal -> NUMBER
--    increment -> GENERATED ALWAYS AS IDENTITY
--    boolean -> NUMBER(1) CHECK (0,1)    enums -> CHECK IN (...)
--    blob / clob nativos;  default SYSTIMESTAMP
--  Los CHECK adicionales son exactamente los anotados en el modelo (Note).
--  La verificación automática modelo <-> base: 03_datos/05_verificacion_modelo.
-- =====================================================================
SET DEFINE OFF
PROMPT >> Creando las 23 tablas del modelo

-- ===================== 1. PERSONAS Y SEGURIDAD =======================
CREATE TABLE persona (
    id_persona        NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    ci                VARCHAR2(20)  NOT NULL,
    nombres           VARCHAR2(100) NOT NULL,
    apellidos         VARCHAR2(100) NOT NULL,
    fecha_nacimiento  DATE,
    telefono          VARCHAR2(20),
    correo            VARCHAR2(120),
    activa            NUMBER(1)     DEFAULT 1 NOT NULL,
    fecha_registro    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_persona        PRIMARY KEY (id_persona) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_persona_ci     UNIQUE (ci)              USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT ck_persona_activa CHECK (activa IN (0, 1))
) TABLESPACE ts_comb_datos;

CREATE TABLE huella_digital (
    id_huella         NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    id_persona        NUMBER(10)    NOT NULL,
    dedo              VARCHAR2(20)  NOT NULL,
    plantilla_cifrada BLOB          NOT NULL,
    fecha_registro    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    activa            NUMBER(1)     DEFAULT 1 NOT NULL,
    CONSTRAINT pk_huella            PRIMARY KEY (id_huella) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_huella_persona    UNIQUE (id_persona, dedo) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_huella_persona    FOREIGN KEY (id_persona) REFERENCES persona,
    CONSTRAINT ck_huella_dedo       CHECK (dedo IN ('PULGAR_DERECHO', 'INDICE_DERECHO', 'MEDIO_DERECHO',
                                                    'PULGAR_IZQUIERDO', 'INDICE_IZQUIERDO', 'MEDIO_IZQUIERDO')),
    CONSTRAINT ck_huella_activa     CHECK (activa IN (0, 1))
) TABLESPACE ts_comb_datos;

CREATE TABLE rol (
    id_rol       NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    codigo       VARCHAR2(30)  NOT NULL,
    descripcion  VARCHAR2(200) NOT NULL,
    CONSTRAINT pk_rol        PRIMARY KEY (id_rol) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_rol_codigo UNIQUE (codigo)      USING INDEX TABLESPACE ts_comb_idx
) TABLESPACE ts_comb_datos;

-- ===================== 5. GASOLINERAS (antes por dependencia) ========
CREATE TABLE localidad (
    id_localidad  NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    departamento  VARCHAR2(30) NOT NULL,
    ciudad        VARCHAR2(80) NOT NULL,
    CONSTRAINT pk_localidad    PRIMARY KEY (id_localidad) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_localidad    UNIQUE (departamento, ciudad) USING INDEX TABLESPACE ts_comb_idx
) TABLESPACE ts_comb_datos;

CREATE TABLE sucursal (
    id_sucursal  NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    id_localidad NUMBER(10)    NOT NULL,
    codigo_anh   VARCHAR2(30)  NOT NULL,
    nombre       VARCHAR2(120) NOT NULL,
    empresa      VARCHAR2(150) NOT NULL,
    zona         VARCHAR2(60),
    direccion    VARCHAR2(200),
    latitud      NUMBER(9,6)   NOT NULL,
    longitud     NUMBER(9,6)   NOT NULL,
    activa       NUMBER(1)     DEFAULT 1 NOT NULL,
    CONSTRAINT pk_sucursal           PRIMARY KEY (id_sucursal) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_sucursal_codigo    UNIQUE (codigo_anh) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_sucursal_localidad FOREIGN KEY (id_localidad) REFERENCES localidad,
    CONSTRAINT ck_sucursal_activa    CHECK (activa IN (0, 1))
) TABLESPACE ts_comb_datos;

CREATE TABLE usuario_sistema (
    id_usuario        NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    id_persona        NUMBER(10)    NOT NULL,
    id_rol            NUMBER(10)    NOT NULL,
    id_sucursal       NUMBER(10),
    username          VARCHAR2(50)  NOT NULL,
    password_hash     VARCHAR2(255) NOT NULL,
    activo            NUMBER(1)     DEFAULT 1 NOT NULL,
    intentos_fallidos NUMBER(10)    DEFAULT 0 NOT NULL,
    bloqueado_hasta   TIMESTAMP,
    ultimo_acceso     TIMESTAMP,
    fecha_creacion    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_usuario          PRIMARY KEY (id_usuario) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_usuario_persona  UNIQUE (id_persona) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_usuario_username UNIQUE (username)   USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_usuario_persona  FOREIGN KEY (id_persona)  REFERENCES persona,
    CONSTRAINT fk_usuario_rol      FOREIGN KEY (id_rol)      REFERENCES rol,
    CONSTRAINT fk_usuario_sucursal FOREIGN KEY (id_sucursal) REFERENCES sucursal,
    CONSTRAINT ck_usuario_activo   CHECK (activo IN (0, 1))
) TABLESPACE ts_comb_datos;

-- ===================== 2. VEHICULOS ==================================
CREATE TABLE categoria_vehiculo (
    id_categoria                NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    nombre                      VARCHAR2(40)  NOT NULL,
    descripcion                 VARCHAR2(150),
    consumo_esperado_litros_dia NUMBER(7,2)   NOT NULL,
    CONSTRAINT pk_categoria        PRIMARY KEY (id_categoria) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_categoria_nombre UNIQUE (nombre) USING INDEX TABLESPACE ts_comb_idx
) TABLESPACE ts_comb_datos;

CREATE TABLE modelo_vehiculo (
    id_modelo                    NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    id_categoria                 NUMBER(10)   NOT NULL,
    marca                        VARCHAR2(60) NOT NULL,
    nombre                       VARCHAR2(80) NOT NULL,
    anio_modelo                  NUMBER(10)   NOT NULL,
    cilindrada_cc                NUMBER(10)   NOT NULL,
    tipo_combustible             VARCHAR2(10) NOT NULL,
    capacidad_tanque_litros      NUMBER(7,2)  NOT NULL,
    consumo_km_por_litro         NUMBER(6,2),
    autonomia_horas_tanque_lleno NUMBER(7,2),
    CONSTRAINT pk_modelo             PRIMARY KEY (id_modelo) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_modelo             UNIQUE (marca, nombre, anio_modelo, cilindrada_cc) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_modelo_categoria   FOREIGN KEY (id_categoria) REFERENCES categoria_vehiculo,
    CONSTRAINT ck_modelo_combustible CHECK (tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS'))
) TABLESPACE ts_comb_datos;

CREATE TABLE vehiculo (
    id_vehiculo  NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    id_modelo    NUMBER(10)   NOT NULL,
    id_persona   NUMBER(10)   NOT NULL,
    placa        VARCHAR2(10) NOT NULL,
    codigo_rfid  VARCHAR2(64) NOT NULL,
    nro_chasis   VARCHAR2(30),
    color        VARCHAR2(30),
    activo       NUMBER(1)    DEFAULT 1 NOT NULL,
    CONSTRAINT pk_vehiculo         PRIMARY KEY (id_vehiculo) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_vehiculo_placa   UNIQUE (placa)       USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_vehiculo_rfid    UNIQUE (codigo_rfid) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_vehiculo_chasis  UNIQUE (nro_chasis)  USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_vehiculo_modelo  FOREIGN KEY (id_modelo)  REFERENCES modelo_vehiculo,
    CONSTRAINT fk_vehiculo_persona FOREIGN KEY (id_persona) REFERENCES persona,
    CONSTRAINT ck_vehiculo_activo  CHECK (activo IN (0, 1))
) TABLESPACE ts_comb_datos;

-- ===================== 3. REGLAS Y PRECIOS ===========================
CREATE TABLE regla_negocio (
    id_regla         NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    codigo           VARCHAR2(50)  NOT NULL,
    descripcion      VARCHAR2(255) NOT NULL,
    tipo_combustible VARCHAR2(10),
    valor_numerico   NUMBER(12,2)  NOT NULL,
    vigente_desde    TIMESTAMP     NOT NULL,
    vigente_hasta    TIMESTAMP,
    activa           NUMBER(1)     DEFAULT 1 NOT NULL,
    CONSTRAINT pk_regla             PRIMARY KEY (id_regla) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_regla             UNIQUE (codigo, tipo_combustible, vigente_desde) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT ck_regla_combustible CHECK (tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')),
    CONSTRAINT ck_regla_activa      CHECK (activa IN (0, 1))
) TABLESPACE ts_comb_datos;

CREATE TABLE precio_combustible (
    id_precio        NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    tipo_combustible VARCHAR2(10) NOT NULL,
    tipo_precio      VARCHAR2(15) NOT NULL,
    precio_unidad    NUMBER(8,2)  NOT NULL,
    vigente_desde    TIMESTAMP    NOT NULL,
    vigente_hasta    TIMESTAMP,
    CONSTRAINT pk_precio             PRIMARY KEY (id_precio) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_precio             UNIQUE (tipo_combustible, tipo_precio, vigente_desde) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT ck_precio_combustible CHECK (tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')),
    CONSTRAINT ck_precio_tipo        CHECK (tipo_precio IN ('SUBVENCIONADO', 'INTERNACIONAL'))
) TABLESPACE ts_comb_datos;

-- ===================== 4. SUBSIDIO ===================================
CREATE TABLE subvencion_vehiculo (
    id_subvencion     NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    id_persona        NUMBER(10)   NOT NULL,
    id_vehiculo       NUMBER(10)   NOT NULL,
    id_regla          NUMBER(10),
    periodo_inicio    DATE         NOT NULL,
    periodo_fin       DATE         NOT NULL,
    litros_asignados  NUMBER(10,2) NOT NULL,
    litros_consumidos NUMBER(10,2) DEFAULT 0 NOT NULL,
    estado            VARCHAR2(12) DEFAULT 'VIGENTE' NOT NULL,
    fecha_asignacion  TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
    fecha_agotamiento TIMESTAMP,
    CONSTRAINT pk_subvencion          PRIMARY KEY (id_subvencion) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_subvencion_veh_per  UNIQUE (id_vehiculo, periodo_inicio) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_subvencion_persona  FOREIGN KEY (id_persona)  REFERENCES persona,
    CONSTRAINT fk_subvencion_vehiculo FOREIGN KEY (id_vehiculo) REFERENCES vehiculo,
    CONSTRAINT fk_subvencion_regla    FOREIGN KEY (id_regla)    REFERENCES regla_negocio,
    CONSTRAINT ck_subvencion_estado   CHECK (estado IN ('VIGENTE', 'AGOTADA', 'SUSPENDIDA', 'BAJA')),
    CONSTRAINT ck_subvencion_periodo  CHECK (periodo_fin > periodo_inicio),
    CONSTRAINT ck_subvencion_consumo  CHECK (litros_consumidos <= litros_asignados)
) TABLESPACE ts_comb_datos;

-- ===================== 5. GASOLINERAS ================================
CREATE TABLE surtidor (
    id_surtidor      NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    id_sucursal      NUMBER(10)   NOT NULL,
    numero           NUMBER(10)   NOT NULL,
    tipo_combustible VARCHAR2(10) NOT NULL,
    activo           NUMBER(1)    DEFAULT 1 NOT NULL,
    CONSTRAINT pk_surtidor             PRIMARY KEY (id_surtidor) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_surtidor             UNIQUE (id_sucursal, numero) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_surtidor_sucursal    FOREIGN KEY (id_sucursal) REFERENCES sucursal,
    CONSTRAINT ck_surtidor_combustible CHECK (tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')),
    CONSTRAINT ck_surtidor_activo      CHECK (activo IN (0, 1))
) TABLESPACE ts_comb_datos;

CREATE TABLE tanque_estacion (
    id_tanque            NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    id_sucursal          NUMBER(10)   NOT NULL,
    tipo_combustible     VARCHAR2(10) NOT NULL,
    capacidad_litros     NUMBER(12,2) NOT NULL,
    stock_inicial_litros NUMBER(12,2) NOT NULL,
    fecha_stock_inicial  TIMESTAMP    NOT NULL,
    activo               NUMBER(1)    DEFAULT 1 NOT NULL,
    CONSTRAINT pk_tanque             PRIMARY KEY (id_tanque) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_tanque             UNIQUE (id_sucursal, tipo_combustible) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_tanque_sucursal    FOREIGN KEY (id_sucursal) REFERENCES sucursal,
    CONSTRAINT ck_tanque_combustible CHECK (tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')),
    CONSTRAINT ck_tanque_activo      CHECK (activo IN (0, 1))
) TABLESPACE ts_comb_datos;

CREATE TABLE medicion_tanque (
    id_medicion    NUMBER(19)    GENERATED ALWAYS AS IDENTITY,
    id_tanque      NUMBER(10)    NOT NULL,
    id_usuario     NUMBER(10),
    litros_medidos NUMBER(12,2)  NOT NULL,
    fecha_hora     TIMESTAMP     NOT NULL,
    observaciones  VARCHAR2(255),
    CONSTRAINT pk_medicion         PRIMARY KEY (id_medicion) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_medicion_tanque  FOREIGN KEY (id_tanque)  REFERENCES tanque_estacion,
    CONSTRAINT fk_medicion_usuario FOREIGN KEY (id_usuario) REFERENCES usuario_sistema
) TABLESPACE ts_comb_datos;

-- ===================== 6. YPFB Y ANH =================================
CREATE TABLE planta_ypfb (
    id_planta  NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    nombre     VARCHAR2(100) NOT NULL,
    ubicacion  VARCHAR2(100),
    CONSTRAINT pk_planta        PRIMARY KEY (id_planta) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_planta_nombre UNIQUE (nombre) USING INDEX TABLESPACE ts_comb_idx
) TABLESPACE ts_comb_datos;

CREATE TABLE despacho_ypfb (
    id_despacho      NUMBER(10)   GENERATED ALWAYS AS IDENTITY,
    id_sucursal      NUMBER(10)   NOT NULL,
    id_planta        NUMBER(10)   NOT NULL,
    tipo_combustible VARCHAR2(10) NOT NULL,
    nro_lote         VARCHAR2(40),
    litros           NUMBER(12,2) NOT NULL,
    placa_cisterna   VARCHAR2(10),
    fecha_hora       TIMESTAMP    NOT NULL,
    CONSTRAINT pk_despacho             PRIMARY KEY (id_despacho) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_despacho_sucursal    FOREIGN KEY (id_sucursal) REFERENCES sucursal,
    CONSTRAINT fk_despacho_planta      FOREIGN KEY (id_planta)   REFERENCES planta_ypfb,
    CONSTRAINT ck_despacho_combustible CHECK (tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS'))
) TABLESPACE ts_comb_datos;

CREATE TABLE inspeccion_anh (
    id_inspeccion NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    id_sucursal   NUMBER(10)    NOT NULL,
    inspector     VARCHAR2(100) NOT NULL,
    fecha_hora    TIMESTAMP     NOT NULL,
    resultado     VARCHAR2(12)  NOT NULL,
    observaciones CLOB,
    CONSTRAINT pk_inspeccion          PRIMARY KEY (id_inspeccion) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_inspeccion_sucursal FOREIGN KEY (id_sucursal) REFERENCES sucursal,
    CONSTRAINT ck_inspeccion_result   CHECK (resultado IN ('CONFORME', 'OBSERVADA', 'PRECINTADA'))
) TABLESPACE ts_comb_datos;

CREATE TABLE reclamo_calidad (
    id_reclamo       NUMBER(10)    GENERATED ALWAYS AS IDENTITY,
    id_sucursal      NUMBER(10)    NOT NULL,
    id_despacho      NUMBER(10),
    id_persona       NUMBER(10),
    id_vehiculo      NUMBER(10),
    descripcion      VARCHAR2(255) NOT NULL,
    estado           VARCHAR2(12)  DEFAULT 'ABIERTO' NOT NULL,
    fecha_reclamo    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    fecha_resolucion TIMESTAMP,
    CONSTRAINT pk_reclamo          PRIMARY KEY (id_reclamo) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_reclamo_sucursal FOREIGN KEY (id_sucursal) REFERENCES sucursal,
    CONSTRAINT fk_reclamo_despacho FOREIGN KEY (id_despacho) REFERENCES despacho_ypfb,
    CONSTRAINT fk_reclamo_persona  FOREIGN KEY (id_persona)  REFERENCES persona,
    CONSTRAINT fk_reclamo_vehiculo FOREIGN KEY (id_vehiculo) REFERENCES vehiculo,
    CONSTRAINT ck_reclamo_estado   CHECK (estado IN ('ABIERTO', 'EN_ANALISIS', 'RESUELTO', 'RECHAZADO'))
) TABLESPACE ts_comb_datos;

-- ===================== 7. CARGAS =====================================
CREATE TABLE transaccion_carga (
    id_transaccion              NUMBER(19)   GENERATED ALWAYS AS IDENTITY,
    id_surtidor                 NUMBER(10)   NOT NULL,
    id_huella                   NUMBER(10)   NOT NULL,
    id_vehiculo                 NUMBER(10),
    id_subvencion               NUMBER(10),
    tipo_carga                  VARCHAR2(10) DEFAULT 'VEHICULO' NOT NULL,
    litros_total                NUMBER(8,2)  NOT NULL,
    litros_subvencionados       NUMBER(8,2)  DEFAULT 0 NOT NULL,
    litros_internacionales      NUMBER(8,2)  DEFAULT 0 NOT NULL,
    precio_subvencionado        NUMBER(8,2),
    precio_internacional        NUMBER(8,2),
    monto_total                 NUMBER(10,2) NOT NULL,
    tanque_lleno                NUMBER(1)    DEFAULT 0 NOT NULL,
    motivo_precio_internacional VARCHAR2(30),
    estado                      VARCHAR2(10) DEFAULT 'APROBADA' NOT NULL,
    fecha_hora                  TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_transaccion            PRIMARY KEY (id_transaccion) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_transaccion_surtidor   FOREIGN KEY (id_surtidor)   REFERENCES surtidor,
    CONSTRAINT fk_transaccion_huella     FOREIGN KEY (id_huella)     REFERENCES huella_digital,
    CONSTRAINT fk_transaccion_vehiculo   FOREIGN KEY (id_vehiculo)   REFERENCES vehiculo,
    CONSTRAINT fk_transaccion_subvencion FOREIGN KEY (id_subvencion) REFERENCES subvencion_vehiculo,
    CONSTRAINT ck_transaccion_tipo       CHECK (tipo_carga IN ('VEHICULO', 'BIDON')),
    CONSTRAINT ck_transaccion_lleno      CHECK (tanque_lleno IN (0, 1)),
    CONSTRAINT ck_transaccion_motivo     CHECK (motivo_precio_internacional IN
        ('CUPO_AGOTADO', 'NO_ES_TITULAR', 'VEHICULO_SIN_SUBVENCION', 'LIMITE_VEHICULOS_EXCEDIDO', 'CARGA_EN_BIDON')),
    CONSTRAINT ck_transaccion_estado     CHECK (estado IN ('APROBADA', 'RECHAZADA', 'ANULADA')),
    CONSTRAINT ck_transaccion_litros     CHECK (litros_total = litros_subvencionados + litros_internacionales),
    CONSTRAINT ck_transaccion_vehiculo   CHECK ((tipo_carga = 'VEHICULO' AND id_vehiculo IS NOT NULL)
                                                OR tipo_carga = 'BIDON')
) TABLESPACE ts_comb_datos;

CREATE TABLE carga_bidon (
    id_carga_bidon         NUMBER(19)    GENERATED ALWAYS AS IDENTITY,
    id_transaccion         NUMBER(19)    NOT NULL,
    capacidad_bidon_litros NUMBER(6,2)   NOT NULL,
    cantidad_bidones       NUMBER(10)    DEFAULT 1 NOT NULL,
    litros_cargados        NUMBER(8,2)   NOT NULL,
    uso_declarado          VARCHAR2(100),
    CONSTRAINT pk_carga_bidon             PRIMARY KEY (id_carga_bidon) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT uq_carga_bidon_transaccion UNIQUE (id_transaccion) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_carga_bidon_transaccion FOREIGN KEY (id_transaccion) REFERENCES transaccion_carga
) TABLESPACE ts_comb_datos;

-- ===================== 8. CONTROL Y AUDITORIA ========================
CREATE TABLE alerta_fraude (
    id_alerta               NUMBER(19)    GENERATED ALWAYS AS IDENTITY,
    id_transaccion          NUMBER(19),
    id_sucursal             NUMBER(10),
    id_persona              NUMBER(10),
    id_vehiculo             NUMBER(10),
    id_regla                NUMBER(10),
    id_usuario_revisor      NUMBER(10),
    tipo_alerta             VARCHAR2(30)  NOT NULL,
    severidad               VARCHAR2(10)  DEFAULT 'MEDIA' NOT NULL,
    descripcion             VARCHAR2(255),
    distancia_km            NUMBER(8,2),
    tiempo_transcurrido_min NUMBER(10),
    estado                  VARCHAR2(12)  DEFAULT 'ABIERTA' NOT NULL,
    resolucion              VARCHAR2(255),
    fecha_alerta            TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    fecha_revision          TIMESTAMP,
    CONSTRAINT pk_alerta             PRIMARY KEY (id_alerta) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT fk_alerta_transaccion FOREIGN KEY (id_transaccion)     REFERENCES transaccion_carga,
    CONSTRAINT fk_alerta_sucursal    FOREIGN KEY (id_sucursal)        REFERENCES sucursal,
    CONSTRAINT fk_alerta_persona     FOREIGN KEY (id_persona)         REFERENCES persona,
    CONSTRAINT fk_alerta_vehiculo    FOREIGN KEY (id_vehiculo)        REFERENCES vehiculo,
    CONSTRAINT fk_alerta_regla       FOREIGN KEY (id_regla)           REFERENCES regla_negocio,
    CONSTRAINT fk_alerta_revisor     FOREIGN KEY (id_usuario_revisor) REFERENCES usuario_sistema,
    CONSTRAINT ck_alerta_tipo        CHECK (tipo_alerta IN
        ('UBICACION_IMPOSIBLE', 'FRECUENCIA_EXCEDIDA', 'EXCEDE_CAPACIDAD_TANQUE', 'USO_BIDON_SOSPECHOSO',
         'CONSUMO_EXCESIVO', 'CONCENTRACION_PROPIETARIO', 'DIFERENCIA_VOLUMETRICA', 'VENTAS_INUSUALES_ESTACION')),
    CONSTRAINT ck_alerta_severidad   CHECK (severidad IN ('BAJA', 'MEDIA', 'ALTA', 'CRITICA')),
    CONSTRAINT ck_alerta_estado      CHECK (estado IN ('ABIERTA', 'EN_REVISION', 'ATENDIDA', 'DESCARTADA')),
    CONSTRAINT ck_alerta_sujeto      CHECK (id_transaccion IS NOT NULL OR id_sucursal IS NOT NULL
                                            OR id_persona IS NOT NULL OR id_vehiculo IS NOT NULL)
) TABLESPACE ts_comb_datos;

CREATE TABLE auditoria_operacion (
    id_auditoria       NUMBER(19)    GENERATED ALWAYS AS IDENTITY,
    tabla_afectada     VARCHAR2(50)  NOT NULL,
    id_registro        VARCHAR2(40)  NOT NULL,
    operacion          VARCHAR2(6)   NOT NULL,
    usuario_bd         VARCHAR2(60)  NOT NULL,
    usuario_app        VARCHAR2(50),
    terminal           VARCHAR2(100),
    fecha_hora         TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    valores_anteriores CLOB,
    valores_nuevos     CLOB,
    CONSTRAINT pk_auditoria           PRIMARY KEY (id_auditoria) USING INDEX TABLESPACE ts_comb_idx,
    CONSTRAINT ck_auditoria_operacion CHECK (operacion IN ('INSERT', 'UPDATE', 'DELETE'))
) TABLESPACE ts_comb_aud;
