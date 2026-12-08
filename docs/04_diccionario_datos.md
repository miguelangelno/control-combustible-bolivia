<!-- Generado por scripts/generar_documentacion_modelo.py a partir del diccionario de Oracle. No editar a mano. -->

# Diccionario de datos

Esquema `COMBUSTIBLE`: 23 tablas y 181 columnas, 20 vistas y 2 vistas materializadas. Las filas indicadas corresponden a la carga de datos sintéticos.

## Índice

* **Personas y seguridad de la aplicación:** [persona](#persona) · [huella_digital](#huella_digital) · [rol](#rol) · [usuario_sistema](#usuario_sistema)
* **Vehículos:** [categoria_vehiculo](#categoria_vehiculo) · [modelo_vehiculo](#modelo_vehiculo) · [vehiculo](#vehiculo)
* **Reglas, precios y subsidio:** [regla_negocio](#regla_negocio) · [precio_combustible](#precio_combustible) · [subvencion_vehiculo](#subvencion_vehiculo)
* **Estaciones de servicio:** [localidad](#localidad) · [sucursal](#sucursal) · [surtidor](#surtidor) · [tanque_estacion](#tanque_estacion) · [medicion_tanque](#medicion_tanque)
* **YPFB y ANH:** [planta_ypfb](#planta_ypfb) · [despacho_ypfb](#despacho_ypfb) · [inspeccion_anh](#inspeccion_anh) · [reclamo_calidad](#reclamo_calidad)
* **Operaciones de abastecimiento:** [transaccion_carga](#transaccion_carga) · [carga_bidon](#carga_bidon)
* **Control y auditoría:** [alerta_fraude](#alerta_fraude) · [auditoria_operacion](#auditoria_operacion)

## Personas y seguridad de la aplicación

### persona

Ciudadano: propietario, titular de subsidio o persona que carga. Datos 100% sintéticos. *(1337 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_persona | NUMBER(10) | no | identidad | PK | Identificador de la persona. |
| ci | VARCHAR2(20) | no |  | UK | Cedula de identidad (dato sensible, sintetico) |
| nombres | VARCHAR2(100) | no |  |  | Nombres de la persona (sintéticos). |
| apellidos | VARCHAR2(100) | no |  |  | Apellidos de la persona (sintéticos). |
| fecha_nacimiento | DATE | sí |  |  | Fecha de nacimiento; opcional. |
| telefono | VARCHAR2(20) | sí |  |  | Dato sensible: enmascarar en vistas |
| correo | VARCHAR2(120) | sí |  |  | Dato sensible: enmascarar en vistas |
| activa | NUMBER(1) | no | 1 |  | 1 = habilitada para cargar y operar; 0 = dada de baja sin perder su historia. |
| fecha_registro | TIMESTAMP | no | SYSTIMESTAMP |  | Momento del alta en el sistema. |

Restricciones `CHECK`:

* `CK_PERSONA_ACTIVA`: `activa IN (0, 1)`

Triggers: `trg_aud_persona` (insert or update or delete), `trg_persona_validar` (insert or update).

### huella_digital

Huellas registradas por persona (plantilla biométrica cifrada, sintética; nunca la imagen). *(1528 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_huella | NUMBER(10) | no | identidad | PK | Identificador de la huella; es lo que referencia cada carga. |
| id_persona | NUMBER(10) | no |  | FK → persona; UK (id_persona, dedo) | Persona a la que pertenece la huella. |
| dedo | VARCHAR2(20) | no |  | UK (id_persona, dedo) | Dedo registrado; una sola plantilla por persona y dedo. |
| plantilla_cifrada | BLOB | no |  |  | Plantilla biometrica cifrada (sintetica). Nunca la imagen de la huella. |
| fecha_registro | TIMESTAMP | no | SYSTIMESTAMP |  | Momento del enrolamiento. |
| activa | NUMBER(1) | no | 1 |  | 1 = utilizable para autorizar cargas. |

Restricciones `CHECK`:

* `CK_HUELLA_ACTIVA`: `activa IN (0, 1)`
* `CK_HUELLA_DEDO`: `dedo IN ('PULGAR_DERECHO', 'INDICE_DERECHO', 'MEDIO_DERECHO', 'PULGAR_IZQUIERDO', 'INDICE_IZQUIERDO', 'MEDIO_IZQUIERDO')`

Triggers: `trg_aud_huella` (insert or update or delete).

### rol

Roles de la aplicación; se mapean a roles de Oracle (mínimo privilegio). *(4 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_rol | NUMBER(10) | no | identidad | PK | Identificador del rol. |
| codigo | VARCHAR2(30) | no |  | UK | ADMIN, ANALISTA, INSPECTOR_ANH, OPERADOR_ESTACION. Se mapea a roles de Oracle (minimo privilegio) |
| descripcion | VARCHAR2(200) | no |  |  | Alcance funcional del rol. |

Triggers: `trg_aud_rol` (insert or update or delete).

### usuario_sistema

Cuentas de la aplicación web, cada una asociada a una persona identificada. *(37 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_usuario | NUMBER(10) | no | identidad | PK | Identificador de la cuenta. |
| id_persona | NUMBER(10) | no |  | FK → persona; UK | Toda cuenta pertenece a una persona identificada (trazabilidad) |
| id_rol | NUMBER(10) | no |  | FK → rol | Rol que determina los permisos de la cuenta. |
| id_sucursal | NUMBER(10) | sí |  | FK → sucursal | Solo para OPERADOR_ESTACION: estacion donde trabaja |
| username | VARCHAR2(50) | no |  | UK | Nombre de inicio de sesión, único. |
| password_hash | VARCHAR2(255) | no |  |  | Hash con sal. Nunca contrasena en claro |
| activo | NUMBER(1) | no | 1 |  | 1 = la cuenta puede iniciar sesión. |
| intentos_fallidos | NUMBER(10) | no | 0 |  | Fallos consecutivos de autenticación; se reinicia al ingresar correctamente. |
| bloqueado_hasta | TIMESTAMP | sí |  |  | Bloqueo temporal tras N intentos fallidos |
| ultimo_acceso | TIMESTAMP | sí |  |  | Último inicio de sesión exitoso. |
| fecha_creacion | TIMESTAMP | no | SYSTIMESTAMP |  | Momento de creación de la cuenta. |

Restricciones `CHECK`:

* `CK_USUARIO_ACTIVO`: `activo IN (0, 1)`

Triggers: `trg_aud_usuario` (insert or update or delete), `trg_usuario_validar` (insert or update).

## Vehículos

### categoria_vehiculo

Categorías de vehículo con su consumo diario esperado. *(8 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_categoria | NUMBER(10) | no | identidad | PK | Identificador de la categoría. |
| nombre | VARCHAR2(40) | no |  | UK | AUTOMOVIL, VAGONETA, CAMIONETA, MOTO, MINIBUS, CAMION... |
| descripcion | VARCHAR2(150) | sí |  |  | Descripción de la categoría. |
| consumo_esperado_litros_dia | NUMBER(7,2) | no |  |  | Consumo diario esperado para la categoria. Base del indicador real vs esperado |

Triggers: `trg_aud_categoria` (insert or update or delete).

### modelo_vehiculo

Modelos de vehículo: cilindrada, combustible, capacidad de tanque y consumo teórico. *(40 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_modelo | NUMBER(10) | no | identidad | PK | Identificador del modelo. |
| id_categoria | NUMBER(10) | no |  | FK → categoria_vehiculo | Categoría a la que pertenece el modelo. |
| marca | VARCHAR2(60) | no |  | UK (marca, nombre, anio_modelo, cilindrada_cc) | Ej: Toyota, Suzuki, Nissan |
| nombre | VARCHAR2(80) | no |  | UK (marca, nombre, anio_modelo, cilindrada_cc) | Ej: Corolla, Vitara, Hilux |
| anio_modelo | NUMBER(10) | no |  | UK (marca, nombre, anio_modelo, cilindrada_cc) | Año del modelo. |
| cilindrada_cc | NUMBER(10) | no |  | UK (marca, nombre, anio_modelo, cilindrada_cc) | Ej: 1100, 1300, 1600, 2000 |
| tipo_combustible | VARCHAR2(10) | no |  |  | Combustible que usa: GASOLINA, DIESEL o GAS. |
| capacidad_tanque_litros | NUMBER(7,2) | no |  |  | Maximo que le entra al tanque. Para GAS se expresa en m3 equivalentes |
| consumo_km_por_litro | NUMBER(6,2) | sí |  |  | Consumo teorico |
| autonomia_horas_tanque_lleno | NUMBER(7,2) | sí |  |  | Horas teoricas en que se acaba un tanque lleno |

Restricciones `CHECK`:

* `CK_MODELO_COMBUSTIBLE`: `tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')`

Triggers: `trg_aud_modelo` (insert or update or delete).

### vehiculo

Vehículos registrados (RUAT) identificados por placa y tag RFID. *(1650 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_vehiculo | NUMBER(10) | no | identidad | PK | Identificador del vehículo. |
| id_modelo | NUMBER(10) | no |  | FK → modelo_vehiculo | Modelo del vehículo; determina combustible y capacidad de tanque. |
| id_persona | NUMBER(10) | no |  | FK → persona | Propietario segun el RUAT |
| placa | VARCHAR2(10) | no |  | UK | Placa de circulación, única (sintética). |
| codigo_rfid | VARCHAR2(64) | no |  | UK | Codigo del tag RFID pegado al vehiculo |
| nro_chasis | VARCHAR2(30) | sí |  | UK | Número de chasis, único cuando se registra. |
| color | VARCHAR2(30) | sí |  |  | Color declarado. |
| activo | NUMBER(1) | no | 1 |  | 1 = habilitado para cargar. |

Restricciones `CHECK`:

* `CK_VEHICULO_ACTIVO`: `activo IN (0, 1)`

Triggers: `trg_aud_vehiculo` (insert or update or delete), `trg_vehiculo_validar` (insert or update).

## Reglas, precios y subsidio

### regla_negocio

Reglas parametrizables: cambiar un valor no requiere tocar código ni estructura. *(15 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_regla | NUMBER(10) | no | identidad | PK | Identificador de la versión de la regla. |
| codigo | VARCHAR2(50) | no |  | UK (codigo, tipo_combustible, vigente_desde) | LITROS_SUBVENCION, MAX_VEHICULOS_SUBVENCIONADOS, MAX_CARGAS_PERIODO, VENTANA_HORAS_FRECUENCIA, UMBRAL_EXCESO_CONSUMO_PCT (50), MAX_TANQUES_24H (2), MAX_VEHICULOS_PERSONA_SEMANA (3), VELOCIDAD_MAX_KMH, UMBRAL_DIFERENCIA_VOLUMETRICA_PCT |
| descripcion | VARCHAR2(255) | no |  |  | Explicación legible de la regla. |
| tipo_combustible | VARCHAR2(10) | sí |  | UK (codigo, tipo_combustible, vigente_desde) | NULL = la regla aplica a todos los combustibles |
| valor_numerico | NUMBER(12,2) | no |  |  | El valor de la regla: 2, 10, 50, etc. |
| vigente_desde | TIMESTAMP | no |  | UK (codigo, tipo_combustible, vigente_desde) | Inicio de vigencia de esta versión. |
| vigente_hasta | TIMESTAMP | sí |  |  | NULL = sin fecha de fin |
| activa | NUMBER(1) | no | 1 |  | 1 = versión utilizable; permite desactivar sin borrar. |

Restricciones `CHECK`:

* `CK_REGLA_ACTIVA`: `activa IN (0, 1)`
* `CK_REGLA_COMBUSTIBLE`: `tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')`

Triggers: `trg_aud_regla` (insert or update or delete), `trg_regla_vigencia` (insert or update).

### precio_combustible

Precios por combustible, tipo (subvencionado/internacional) y vigencia. *(9 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_precio | NUMBER(10) | no | identidad | PK | Identificador del precio. |
| tipo_combustible | VARCHAR2(10) | no |  | UK (tipo_combustible, tipo_precio, vigente_desde) | Combustible al que aplica el precio. |
| tipo_precio | VARCHAR2(15) | no |  | UK (tipo_combustible, tipo_precio, vigente_desde) | SUBVENCIONADO o INTERNACIONAL. |
| precio_unidad | NUMBER(8,2) | no |  |  | Precio por litro (por m3 en el caso del gas) |
| vigente_desde | TIMESTAMP | no |  | UK (tipo_combustible, tipo_precio, vigente_desde) | Inicio de vigencia del precio. |
| vigente_hasta | TIMESTAMP | sí |  |  | NULL = precio vigente actualmente |

Restricciones `CHECK`:

* `CK_PRECIO_COMBUSTIBLE`: `tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')`
* `CK_PRECIO_TIPO`: `tipo_precio IN ('SUBVENCIONADO', 'INTERNACIONAL')`

Triggers: `trg_aud_precio` (insert or update or delete), `trg_precio_vigencia` (insert or update).

### subvencion_vehiculo

Cupo subvencionado por vehículo y periodo. *(12168 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_subvencion | NUMBER(10) | no | identidad | PK | Identificador del cupo. |
| id_persona | NUMBER(10) | no |  | FK → persona | Titular del subsidio (puede diferir del propietario RUAT: regla NO_ES_TITULAR) |
| id_vehiculo | NUMBER(10) | no |  | FK → vehiculo; UK (id_vehiculo, periodo_inicio) | Vehículo que recibe el cupo. |
| id_regla | NUMBER(10) | sí |  | FK → regla_negocio | Regla que fijo los litros asignados |
| periodo_inicio | DATE | no |  | UK (id_vehiculo, periodo_inicio) | Inicio del periodo del cupo (ej: primer dia del mes) |
| periodo_fin | DATE | no |  |  | Último día del periodo del cupo (inclusive). |
| litros_asignados | NUMBER(10,2) | no |  |  | Litros (m3 para GAS) subvencionados en el periodo. |
| litros_consumidos | NUMBER(10,2) | no | 0 |  | Contador desnormalizado: lo mantiene un trigger a partir de transaccion_carga |
| estado | VARCHAR2(12) | no | 'VIGENTE' |  | VIGENTE, AGOTADA, SUSPENDIDA o BAJA. |
| fecha_asignacion | TIMESTAMP | no | SYSTIMESTAMP |  | Momento de asignación; ordena los vehículos de un titular para el límite. |
| fecha_agotamiento | TIMESTAMP | sí |  |  | Momento en que el cupo quedó consumido. |

Restricciones `CHECK`:

* `CK_SUBVENCION_CONSUMO`: `litros_consumidos <= litros_asignados`
* `CK_SUBVENCION_ESTADO`: `estado IN ('VIGENTE', 'AGOTADA', 'SUSPENDIDA', 'BAJA')`
* `CK_SUBVENCION_PERIODO`: `periodo_fin > periodo_inicio`

Triggers: `trg_aud_subvencion` (insert or update or delete), `trg_subvencion_validar` (insert).

## Estaciones de servicio

### localidad

Departamentos y ciudades. *(19 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_localidad | NUMBER(10) | no | identidad | PK | Identificador de la localidad. |
| departamento | VARCHAR2(30) | no |  | UK (departamento, ciudad) | Ej: Cochabamba, Santa Cruz, La Paz |
| ciudad | VARCHAR2(80) | no |  | UK (departamento, ciudad) | Ej: Cochabamba, Quillacollo, Sacaba |

Triggers: `trg_aud_localidad` (insert or update or delete).

### sucursal

Estaciones de servicio habilitadas por la ANH. *(30 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_sucursal | NUMBER(10) | no | identidad | PK | Identificador de la estación de servicio. |
| id_localidad | NUMBER(10) | no |  | FK → localidad | Localidad donde se ubica. |
| codigo_anh | VARCHAR2(30) | no |  | UK | Codigo de habilitacion otorgado por la ANH |
| nombre | VARCHAR2(120) | no |  |  | Ej: Estacion Central Quillacollo |
| empresa | VARCHAR2(150) | no |  |  | Razon social de la empresa duena de la estacion |
| zona | VARCHAR2(60) | sí |  |  | Zona dentro de la ciudad. Ej: Zona Sud, Cala Cala |
| direccion | VARCHAR2(200) | sí |  |  | Dirección referencial. |
| latitud | NUMBER(9,6) | no |  |  | Para calcular distancias entre cargas (antifraude) |
| longitud | NUMBER(9,6) | no |  |  | Longitud en grados decimales; base del cálculo de distancias. |
| activa | NUMBER(1) | no | 1 |  | 1 = habilitada para operar. |

Restricciones `CHECK`:

* `CK_SUCURSAL_ACTIVA`: `activa IN (0, 1)`

Triggers: `trg_aud_sucursal` (insert or update or delete), `trg_sucursal_validar` (insert or update).

### surtidor

Bombas de despacho de cada estación. *(161 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_surtidor | NUMBER(10) | no | identidad | PK | Identificador del surtidor. |
| id_sucursal | NUMBER(10) | no |  | FK → sucursal; UK (id_sucursal, numero) | Estación a la que pertenece. |
| numero | NUMBER(10) | no |  | UK (id_sucursal, numero) | Numero de la bomba dentro de la estacion: 1, 2, 3... |
| tipo_combustible | VARCHAR2(10) | no |  |  | Combustible que despacha esta bomba |
| activo | NUMBER(1) | no | 1 |  | 1 = habilitado para despachar. |

Restricciones `CHECK`:

* `CK_SURTIDOR_ACTIVO`: `activo IN (0, 1)`
* `CK_SURTIDOR_COMBUSTIBLE`: `tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')`

Triggers: `trg_aud_surtidor` (insert or update or delete).

### tanque_estacion

Tanque de almacenamiento por combustible y estación. *(71 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_tanque | NUMBER(10) | no | identidad | PK | Identificador del tanque. |
| id_sucursal | NUMBER(10) | no |  | FK → sucursal; UK (id_sucursal, tipo_combustible) | Estación propietaria del tanque. |
| tipo_combustible | VARCHAR2(10) | no |  | UK (id_sucursal, tipo_combustible) | Combustible almacenado. |
| capacidad_litros | NUMBER(12,2) | no |  |  | Capacidad máxima del tanque en litros (m3 para GAS). |
| stock_inicial_litros | NUMBER(12,2) | no |  |  | Existencia al inicio del periodo simulado. Base del saldo estimado |
| fecha_stock_inicial | TIMESTAMP | no |  |  | Momento de la existencia inicial; el saldo se calcula desde aquí. |
| activo | NUMBER(1) | no | 1 |  | 1 = habilitado para recibir y despachar. |

Restricciones `CHECK`:

* `CK_TANQUE_ACTIVO`: `activo IN (0, 1)`
* `CK_TANQUE_COMBUSTIBLE`: `tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')`

Triggers: `trg_aud_tanque` (insert or update or delete), `trg_tanque_validar` (insert or update).

### medicion_tanque

Mediciones físicas de tanque para el control volumétrico. *(15336 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_medicion | NUMBER(19) | no | identidad | PK | Identificador de la medición. |
| id_tanque | NUMBER(10) | no |  | FK → tanque_estacion | Tanque medido. |
| id_usuario | NUMBER(10) | sí |  | FK → usuario_sistema | Quien registro la medicion |
| litros_medidos | NUMBER(12,2) | no |  |  | Medicion fisica del tanque. Se compara contra el saldo estimado para detectar diferencias |
| fecha_hora | TIMESTAMP | no |  |  | Momento de la medición física. |
| observaciones | VARCHAR2(255) | sí |  |  | Nota del responsable de la medición. |

Triggers: `trg_aud_medicion` (insert or update or delete), `trg_medicion_validar` (insert or update).

## YPFB y ANH

### planta_ypfb

Plantas de almacenaje de YPFB. *(5 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_planta | NUMBER(10) | no | identidad | PK | Identificador de la planta. |
| nombre | VARCHAR2(100) | no |  | UK | Ej: Planta de almacenaje Senkata |
| ubicacion | VARCHAR2(100) | sí |  |  | Ciudad o referencia de la planta. |

Triggers: `trg_aud_planta` (insert or update or delete).

### despacho_ypfb

Entregas de combustible de YPFB a las estaciones, con lote. *(344 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_despacho | NUMBER(10) | no | identidad | PK | Identificador del despacho recibido. |
| id_sucursal | NUMBER(10) | no |  | FK → sucursal | Gasolinera que recibe el combustible |
| id_planta | NUMBER(10) | no |  | FK → planta_ypfb | Planta de origen. |
| tipo_combustible | VARCHAR2(10) | no |  |  | Combustible entregado. |
| nro_lote | VARCHAR2(40) | sí |  |  | Lote entregado: permite rastrear calidad por lote |
| litros | NUMBER(12,2) | no |  |  | Litros entregados a la sucursal |
| placa_cisterna | VARCHAR2(10) | sí |  |  | Placa del camion cisterna que transporta el combustible |
| fecha_hora | TIMESTAMP | no |  |  | Cuando se entrego el combustible |

Restricciones `CHECK`:

* `CK_DESPACHO_COMBUSTIBLE`: `tipo_combustible IN ('GASOLINA', 'DIESEL', 'GAS')`

Triggers: `trg_aud_despacho` (insert or update or delete), `trg_despacho_validar` (insert).

### inspeccion_anh

Inspecciones de la ANH a estaciones de servicio. *(90 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_inspeccion | NUMBER(10) | no | identidad | PK | Identificador de la inspección. |
| id_sucursal | NUMBER(10) | no |  | FK → sucursal | Gasolinera inspeccionada |
| inspector | VARCHAR2(100) | no |  |  | Nombre del funcionario de la ANH que inspecciono |
| fecha_hora | TIMESTAMP | no |  |  | Cuando se hizo la inspeccion |
| resultado | VARCHAR2(12) | no |  |  | CONFORME, OBSERVADA o PRECINTADA. |
| observaciones | CLOB | sí |  |  | Detalle: surtidor alterado, combustible fuera de especificacion, etc. |

Restricciones `CHECK`:

* `CK_INSPECCION_RESULT`: `resultado IN ('CONFORME', 'OBSERVADA', 'PRECINTADA')`

Triggers: `trg_aud_inspeccion` (insert or update or delete).

### reclamo_calidad

Reclamos sobre la calidad del combustible. *(160 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_reclamo | NUMBER(10) | no | identidad | PK | Identificador del reclamo. |
| id_sucursal | NUMBER(10) | no |  | FK → sucursal | Estación reclamada. |
| id_despacho | NUMBER(10) | sí |  | FK → despacho_ypfb | Despacho/lote sospechoso, si se puede identificar |
| id_persona | NUMBER(10) | sí |  | FK → persona | Quien reclama |
| id_vehiculo | NUMBER(10) | sí |  | FK → vehiculo | Vehiculo afectado (ej: dano por combustible adulterado) |
| descripcion | VARCHAR2(255) | no |  |  | Motivo del reclamo. |
| estado | VARCHAR2(12) | no | 'ABIERTO' |  | ABIERTO, EN_ANALISIS, RESUELTO o RECHAZADO. |
| fecha_reclamo | TIMESTAMP | no | SYSTIMESTAMP |  | Momento de presentación. |
| fecha_resolucion | TIMESTAMP | sí |  |  | Momento de cierre; vacío mientras está pendiente. |

Restricciones `CHECK`:

* `CK_RECLAMO_ESTADO`: `estado IN ('ABIERTO', 'EN_ANALISIS', 'RESUELTO', 'RECHAZADO')`

Triggers: `trg_aud_reclamo` (insert or update or delete), `trg_reclamo_validar` (insert or update).

## Operaciones de abastecimiento

### transaccion_carga

Operaciones de abastecimiento (carga en surtidor). *(75217 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_transaccion | NUMBER(19) | no | identidad | PK | Identificador de la carga. |
| id_surtidor | NUMBER(10) | no |  | FK → surtidor | La estacion y su ubicacion salen de aqui (surtidor -> sucursal) |
| id_huella | NUMBER(10) | no |  | FK → huella_digital | Identifica a la persona que carga (persona = huella.id_persona) |
| id_vehiculo | NUMBER(10) | sí |  | FK → vehiculo | Vacio cuando la carga es en bidon |
| id_subvencion | NUMBER(10) | sí |  | FK → subvencion_vehiculo | Solo si se aplico subsidio |
| tipo_carga | VARCHAR2(10) | no | 'VEHICULO' |  | VEHICULO o BIDON. |
| litros_total | NUMBER(8,2) | no |  |  | Litros (m3 para GAS) de la operación. |
| litros_subvencionados | NUMBER(8,2) | no | 0 |  | Parte cobrada a precio subvencionado. |
| litros_internacionales | NUMBER(8,2) | no | 0 |  | Parte cobrada a precio internacional. |
| precio_subvencionado | NUMBER(8,2) | sí |  |  | Foto historica del precio aplicado a los litros subvencionados |
| precio_internacional | NUMBER(8,2) | sí |  |  | Foto historica del precio aplicado a los litros internacionales |
| monto_total | NUMBER(10,2) | no |  |  | Importe en Bs calculado por el sistema. |
| tanque_lleno | NUMBER(1) | no | 0 |  | Permite calcular en cuanto tiempo se acaba un tanque lleno |
| motivo_precio_internacional | VARCHAR2(30) | sí |  |  | Por que se cobro internacional (total o parcialmente) |
| estado | VARCHAR2(10) | no | 'APROBADA' |  | APROBADA, RECHAZADA o ANULADA. |
| fecha_hora | TIMESTAMP | no | SYSTIMESTAMP |  | Momento del despacho. |

Restricciones `CHECK`:

* `CK_TRANSACCION_ESTADO`: `estado IN ('APROBADA', 'RECHAZADA', 'ANULADA')`
* `CK_TRANSACCION_LITROS`: `litros_total = litros_subvencionados + litros_internacionales`
* `CK_TRANSACCION_LLENO`: `tanque_lleno IN (0, 1)`
* `CK_TRANSACCION_MOTIVO`: `motivo_precio_internacional IN ('CUPO_AGOTADO', 'NO_ES_TITULAR', 'VEHICULO_SIN_SUBVENCION', 'LIMITE_VEHICULOS_EXCEDIDO', 'CARGA_EN_BIDON')`
* `CK_TRANSACCION_TIPO`: `tipo_carga IN ('VEHICULO', 'BIDON')`
* `CK_TRANSACCION_VEHICULO`: `(tipo_carga = 'VEHICULO' AND id_vehiculo IS NOT NULL) OR tipo_carga = 'BIDON'`

Triggers: `trg_aud_carga` (insert or update), `trg_carga_inmutable` (update or delete), `trg_carga_subvencion` (insert or update), `trg_carga_validar` (insert).

### carga_bidon

Detalle de las cargas en bidón (1 a 1 con la transacción). *(1043 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_carga_bidon | NUMBER(19) | no | identidad | PK | Identificador del detalle de bidón. |
| id_transaccion | NUMBER(19) | no |  | FK → transaccion_carga; UK | 1 a 1 con la transaccion de tipo BIDON |
| capacidad_bidon_litros | NUMBER(6,2) | no |  |  | Tamano del bidon: 10, 20, etc. |
| cantidad_bidones | NUMBER(10) | no | 1 |  | Número de bidones llenados. |
| litros_cargados | NUMBER(8,2) | no |  |  | Litros realmente cargados en esos bidones |
| uso_declarado | VARCHAR2(100) | sí |  |  | Ej: generador, maquinaria, agricola |

Triggers: `trg_aud_bidon` (insert or update or delete), `trg_bidon_validar` (insert or update).

## Control y auditoría

### alerta_fraude

Alertas de comportamientos irregulares y su seguimiento. *(376 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_alerta | NUMBER(19) | no | identidad | PK | Identificador de la alerta. |
| id_transaccion | NUMBER(19) | sí |  | FK → transaccion_carga | Opcional: alertas de nivel estacion o propietario no tienen transaccion |
| id_sucursal | NUMBER(10) | sí |  | FK → sucursal | Para alertas de estacion (diferencia volumetrica, ventas inusuales) |
| id_persona | NUMBER(10) | sí |  | FK → persona | Para alertas de propietario (concentracion de compras) |
| id_vehiculo | NUMBER(10) | sí |  | FK → vehiculo | Para alertas de vehiculo (consumo excesivo) |
| id_regla | NUMBER(10) | sí |  | FK → regla_negocio | Regla que se rompio |
| id_usuario_revisor | NUMBER(10) | sí |  | FK → usuario_sistema | Cuenta asignada para investigar la alerta. |
| tipo_alerta | VARCHAR2(30) | no |  |  | Comportamiento detectado (ocho tipos). |
| severidad | VARCHAR2(10) | no | 'MEDIA' |  | BAJA, MEDIA, ALTA o CRITICA según cuánto se excede la regla. |
| descripcion | VARCHAR2(255) | sí |  |  | Explicación del hallazgo con sus cifras. |
| distancia_km | NUMBER(8,2) | sí |  |  | Solo para UBICACION_IMPOSIBLE |
| tiempo_transcurrido_min | NUMBER(10) | sí |  |  | Minutos entre las dos cargas |
| estado | VARCHAR2(12) | no | 'ABIERTA' |  | ABIERTA, EN_REVISION, ATENDIDA o DESCARTADA. |
| resolucion | VARCHAR2(255) | sí |  |  | Motivo de ATENDIDA o DESCARTADA |
| fecha_alerta | TIMESTAMP | no | SYSTIMESTAMP |  | Momento del hecho que originó la alerta. |
| fecha_revision | TIMESTAMP | sí |  |  | Cuando la ANH reviso la alerta |

Restricciones `CHECK`:

* `CK_ALERTA_ESTADO`: `estado IN ('ABIERTA', 'EN_REVISION', 'ATENDIDA', 'DESCARTADA')`
* `CK_ALERTA_SEVERIDAD`: `severidad IN ('BAJA', 'MEDIA', 'ALTA', 'CRITICA')`
* `CK_ALERTA_SUJETO`: `id_transaccion IS NOT NULL OR id_sucursal IS NOT NULL OR id_persona IS NOT NULL OR id_vehiculo IS NOT NULL`
* `CK_ALERTA_TIPO`: `tipo_alerta IN ('UBICACION_IMPOSIBLE', 'FRECUENCIA_EXCEDIDA', 'EXCEDE_CAPACIDAD_TANQUE', 'USO_BIDON_SOSPECHOSO', 'CONSUMO_EXCESIVO', 'CONCENTRACION_PROPIETARIO', 'DIFERENCIA_VOLUMETRICA', 'VENTAS_INUSUALES_ESTACION')`

Triggers: `trg_alerta_estado` (update), `trg_alerta_no_borrar` (delete), `trg_aud_alerta` (update).

### auditoria_operacion

Bitácora funcional llenada por triggers y por la autenticación. Inmutable. *(5312 filas)*

| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |
|---|---|---|---|---|---|
| id_auditoria | NUMBER(19) | no | identidad | PK | Identificador del asiento de bitácora. |
| tabla_afectada | VARCHAR2(50) | no |  |  | Tabla donde ocurrió el cambio. |
| id_registro | VARCHAR2(40) | no |  |  | PK del registro afectado, como texto |
| operacion | VARCHAR2(6) | no |  |  | INSERT, UPDATE o DELETE. |
| usuario_bd | VARCHAR2(60) | no |  |  | Usuario Oracle (SYS_CONTEXT SESSION_USER) |
| usuario_app | VARCHAR2(50) | sí |  |  | Usuario de la aplicacion, si lo hay |
| terminal | VARCHAR2(100) | sí |  |  | Host o IP de origen |
| fecha_hora | TIMESTAMP | no | SYSTIMESTAMP |  | Momento del cambio. |
| valores_anteriores | CLOB | sí |  |  | Valores previos en JSON (vacío en inserciones). Nunca contiene hashes ni plantillas; lectura restringida a R_AUDITOR. |
| valores_nuevos | CLOB | sí |  |  | Valores posteriores en JSON (vacío en borrados). Nunca contiene hashes ni plantillas; lectura restringida a R_AUDITOR. |

Restricciones `CHECK`:

* `CK_AUDITORIA_OPERACION`: `operacion IN ('INSERT', 'UPDATE', 'DELETE')`

Triggers: `trg_auditoria_inmutable` (update or delete).

## Vistas

| Vista | Propósito |
|---|---|
| v_acceso_usuario |  |
| v_alerta_detalle |  |
| v_auditoria_operacion |  |
| v_balance_tanque |  |
| v_consumo_esperado_real |  |
| v_consumo_propietario |  |
| v_cuenta_sesion |  |
| v_despacho_detalle |  |
| v_huella |  |
| v_inspeccion_detalle |  |
| v_medicion_diferencia |  |
| v_persona_anonima |  |
| v_persona_protegida |  |
| v_reclamo_detalle |  |
| v_resumen_accesos |  |
| v_subvencion_detalle |  |
| v_transaccion_detalle |  |
| v_usuario_sistema |  |
| v_vehiculo_detalle |  |
| v_vehiculo_publico |  |

## Vistas materializadas

| Vista materializada | Propósito |
|---|---|
| mv_consumo_diario_vehiculo | Consumo diario por vehículo (dashboard: consumo real vs esperado). |
| mv_ventas_diarias | Ventas diarias por estación y combustible (dashboard: tendencias y rendimiento). |

## Secuencias (columnas de identidad)

| Tabla.columna | Secuencia del sistema |
|---|---|
| alerta_fraude.id_alerta | ISEQ$$_77290 |
| auditoria_operacion.id_auditoria | ISEQ$$_77293 |
| carga_bidon.id_carga_bidon | ISEQ$$_77286 |
| categoria_vehiculo.id_categoria | ISEQ$$_77231 |
| despacho_ypfb.id_despacho | ISEQ$$_77272 |
| huella_digital.id_huella | ISEQ$$_77208 |
| inspeccion_anh.id_inspeccion | ISEQ$$_77275 |
| localidad.id_localidad | ISEQ$$_77218 |
| medicion_tanque.id_medicion | ISEQ$$_77265 |
| modelo_vehiculo.id_modelo | ISEQ$$_77235 |
| persona.id_persona | ISEQ$$_77204 |
| planta_ypfb.id_planta | ISEQ$$_77268 |
| precio_combustible.id_precio | ISEQ$$_77249 |
| reclamo_calidad.id_reclamo | ISEQ$$_77280 |
| regla_negocio.id_regla | ISEQ$$_77245 |
| rol.id_rol | ISEQ$$_77214 |
| subvencion_vehiculo.id_subvencion | ISEQ$$_77253 |
| sucursal.id_sucursal | ISEQ$$_77222 |
| surtidor.id_surtidor | ISEQ$$_77257 |
| tanque_estacion.id_tanque | ISEQ$$_77261 |
| transaccion_carga.id_transaccion | ISEQ$$_77283 |
| usuario_sistema.id_usuario | ISEQ$$_77226 |
| vehiculo.id_vehiculo | ISEQ$$_77239 |

## Paquetes, funciones y procedimientos

| Objeto | Tipo | Estado | Subprogramas públicos |
|---|---|---|---|
| fn_autonomia_tanque | function | VALID |  |
| fn_clasificar_severidad | function | VALID |  |
| fn_consumo_acumulado | function | VALID |  |
| fn_consumo_esperado | function | VALID |  |
| fn_diferencia_consumo | function | VALID |  |
| fn_distancia_km | function | VALID |  |
| fn_id_regla | function | VALID |  |
| fn_indice_consumo | function | VALID |  |
| fn_nivel_riesgo_vehiculo | function | VALID |  |
| fn_precio_vigente | function | VALID |  |
| fn_regla | function | VALID |  |
| fn_saldo_tanque | function | VALID |  |
| pkg_alertas | package | VALID | fn_evaluar_transaccion, fn_evaluar_mediciones, pr_alertar_rechazo, pr_ejecutar_analisis, pr_ejecutar_analisis_job, pr_cambiar_estado, pr_asignar_revisor |
| pkg_auditoria | package | VALID | pr_registrar, pr_registrar_intento |
| pkg_cargas | package | VALID | fn_id_huella, pr_cotizar, pr_registrar_carga, pr_anular_carga, pr_registrar_despacho, pr_registrar_medicion |
| pkg_contexto | package | VALID | pr_establecer, pr_limpiar, fn_usuario, fn_id_usuario, fn_id_persona, fn_rol, fn_id_sucursal, fn_ip, fn_puede_ver_sensible, pr_exigir_rol, pr_exigir_sucursal |
| pkg_gestion | package | VALID | pr_guardar_persona, pr_registrar_huella, pr_estado_huella, pr_guardar_vehiculo, pr_asignar_subvencion, pr_estado_subvencion, pr_generar_subvenciones, pr_generar_subvenciones_job, pr_guardar_sucursal, pr_guardar_surtidor, pr_guardar_tanque, pr_nueva_regla, pr_activar_regla, pr_actualizar_precio, pr_registrar_reclamo, pr_estado_reclamo, pr_registrar_inspeccion, pr_guardar_planta |
| pkg_reportes | package | VALID | pr_analizar_historial, pr_reporte_estadistico, pr_reporte_alertas, pr_imprimir_historial, pr_imprimir_estadistico, pr_imprimir_alertas, pr_refrescar_mv |
| pkg_seguridad | package | VALID | pr_obtener_credencial, pr_login_exitoso, pr_login_fallido, pr_logout, pr_crear_usuario, pr_actualizar_usuario, pr_restablecer_clave, pr_desbloquear, pr_cambiar_clave_propia, pr_inicializar_clave |

Triggers: 40 (detallados en cada tabla). Objetos PL/SQL no válidos: 0.
