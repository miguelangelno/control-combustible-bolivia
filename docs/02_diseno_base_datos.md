# Diseño de la base de datos

Entregables 2 y 3 (sección 3.2 del enunciado).

| Documento | Contenido |
|-----------|-----------|
| [diagramas/modelo_conceptual.md](diagramas/modelo_conceptual.md) | Diagrama Entidad-Relación y cardinalidades |
| [diagramas/modelo_logico.md](diagramas/modelo_logico.md) | Modelo lógico relacional por área |
| [diagramas/modelo_fisico.md](diagramas/modelo_fisico.md) | Modelo físico Oracle: tipos, tablespaces, índices y volumen |
| [04_diccionario_datos.md](04_diccionario_datos.md) | Diccionario de datos |
| [../db/modelo/control_combustible_v2.dbml](../db/modelo/control_combustible_v2.dbml) | Modelo fuente (23 tablas) |

## 1. Punto de partida y criterios

El modelo son las **23 tablas** de `control_combustible_v2.dbml`, implementadas
sin añadir, quitar ni cambiar columnas. La correspondencia se comprueba en cada
instalación con `db/03_datos/05_verificacion_modelo.sql`: 23 tablas, 181
columnas, 42 claves primarias o únicas, 33 claves foráneas, 27 índices del modelo
y 66 valores de enumeración.

Todo lo que el sistema necesita además del modelo se resuelve con objetos que no
alteran las tablas: vistas, vistas materializadas, paquetes, triggers,
comentarios e índices adicionales.

## 2. Entidades y justificación funcional

| N.º | Entidad | Para qué existe (qué se perdería sin ella) | Necesidad |
|----:|---------|--------------------------------------------|-----------|
| 1 | `persona` | Identifica una sola vez a quien es propietario, titular, operador, reclamante o quien carga; permite relacionar sus conductas | N1 |
| 2 | `huella_digital` | Prueba quién autorizó cada carga; permite varias huellas por persona y desactivarlas sin perder historia | N1, N6 |
| 3 | `rol` | Define el perfil de permisos de cada cuenta, mapeado a roles de Oracle | N8 |
| 4 | `usuario_sistema` | Cuenta de la aplicación ligada a una persona identificada, con bloqueo y estación asignada | N8 |
| 5 | `categoria_vehiculo` | Fija el consumo diario esperado, base de la comparación real/esperado | N2 |
| 6 | `modelo_vehiculo` | Cilindrada, combustible, capacidad de tanque y rendimiento, comunes a muchos vehículos | N1, N2 |
| 7 | `vehiculo` | Sujeto del abastecimiento: placa, RFID, propietario | N1 |
| 8 | `regla_negocio` | Umbrales parametrizables y con vigencia; cada alerta apunta a la versión incumplida | N2, N6 |
| 9 | `precio_combustible` | Historial de precios subvencionado e internacional | N6 |
| 10 | `subvencion_vehiculo` | Cupo por vehículo y periodo, con titular y consumo | N1, N3 |
| 11 | `localidad` | Evita repetir departamento y ciudad; agrupa el análisis geográfico | N1 |
| 12 | `sucursal` | Estación de servicio habilitada, con coordenadas para el control de desplazamientos | N1, N3 |
| 13 | `surtidor` | Punto exacto de despacho; determina estación y combustible de cada carga | N1, N6 |
| 14 | `tanque_estacion` | Existencia de partida y capacidad por combustible; base del balance y la autonomía | N4 |
| 15 | `medicion_tanque` | Evidencia física que se contrasta con el saldo estimado | N4 |
| 16 | `planta_ypfb` | Origen del combustible | N4, N5 |
| 17 | `despacho_ypfb` | Entrada de combustible con lote y cisterna | N4, N5 |
| 18 | `inspeccion_anh` | Resultado de la fiscalización en sitio | N7 |
| 19 | `reclamo_calidad` | Denuncia ligada a estación, lote, persona y vehículo | N5 |
| 20 | `transaccion_carga` | Hecho central: cada despacho con su reparto, precios aplicados y estado | N1, N6 |
| 21 | `carga_bidon` | Datos que solo existen cuando se carga en envases (relación 1:1) | N3 |
| 22 | `alerta_fraude` | Hallazgo con sujeto, regla, severidad y seguimiento | N7 |
| 23 | `auditoria_operacion` | Bitácora de cambios con valores anteriores y nuevos | N6 |

Las necesidades N1–N9 se definen en [01_requerimientos.md](01_requerimientos.md#2-necesidades-identificadas).

## 3. Relaciones y cardinalidades

La tabla completa de las 33 relaciones está en el
[modelo conceptual](diagramas/modelo_conceptual.md#cardinalidades). Las que
condicionan el diseño:

| Relación | Cardinalidad | Decisión que expresa |
|----------|--------------|----------------------|
| persona → vehiculo | 1:N | Un propietario puede tener varios vehículos |
| persona → subvencion_vehiculo | 1:N | El titular del subsidio puede **no** ser el propietario del RUAT |
| vehiculo → subvencion_vehiculo | 1:N, única por (vehículo, inicio de periodo) | Un cupo por vehículo y periodo |
| persona → usuario_sistema | 1:0..1 | Una persona tiene como máximo una cuenta |
| huella_digital → transaccion_carga | 1:N obligatoria | No hay carga sin identificación |
| vehiculo → transaccion_carga | 0..1:N | Vacía en las cargas en bidón |
| transaccion_carga → carga_bidon | 1:0..1 | Detalle exclusivo del tipo `BIDON` |
| sucursal → tanque_estacion | 1:N, única por (estación, combustible) | Un tanque por combustible |
| despacho_ypfb → reclamo_calidad | 0..1:N | El lote se vincula cuando se puede identificar |
| alerta_fraude → sujetos | 0..1 cada una | La alerta puede referirse a una carga, estación, persona o vehículo |

## 4. Del modelo conceptual al lógico

* Cada entidad fuerte es una tabla con clave primaria sustituta numérica
  (`id_…`), estable aunque cambien la placa, la cédula o el código de la estación.
* Las claves naturales se conservan como `UNIQUE`: `persona.ci`, `vehiculo.placa`,
  `vehiculo.codigo_rfid`, `vehiculo.nro_chasis`, `sucursal.codigo_anh`,
  `usuario_sistema.username`.
* Las relaciones 1:N son claves foráneas en el lado N; las 1:1 son claves
  foráneas con `UNIQUE` (`usuario_sistema.id_persona`, `carga_bidon.id_transaccion`).
* No hay relaciones N:M directas; las asociaciones con atributos propios son
  entidades (`subvencion_vehiculo`, `transaccion_carga`).

## 5. Del lógico al físico (Oracle)

| Modelo | Oracle | Motivo |
|--------|--------|--------|
| `integer` / `bigint` | `NUMBER(10)` / `NUMBER(19)` | Rango explícito |
| `increment` | `GENERATED ALWAYS AS IDENTITY` | La aplicación no puede imponer identificadores |
| `varchar(n)` | `VARCHAR2(n)` | — |
| `decimal(p,s)` | `NUMBER(p,s)` | Aritmética exacta para litros y dinero |
| `boolean` | `NUMBER(1)` con `CHECK (… IN (0,1))` | Compatibilidad |
| `enum` | `VARCHAR2` con `CHECK (… IN (…))` | Valores legibles sin tablas adicionales |
| `blob`, `clob` | nativos | Plantillas y observaciones |
| `SYSTIMESTAMP` | valor por defecto | Fecha asignada por el servidor |

Almacenamiento: datos en el tablespace `TS_COMB_DATOS` e índices en
`TS_COMB_IDX`, separados del resto de la instancia para medir su uso,
limitar cuotas y respaldar con claridad. El esquema `COMBUSTIBLE` no tiene
contraseña (se accede por autenticación *proxy*).

## 6. Claves e integridad

La integridad se aplica en la capa más cercana al dato que pueda expresarla:

| Nivel | Mecanismo | Ejemplos |
|-------|-----------|----------|
| Columna | `NOT NULL`, tipos, valores por defecto | Toda carga tiene surtidor, huella, litros y monto |
| Fila | `CHECK` anotados en el modelo y dominios | `litros_total = subvencionados + internacionales`; `periodo_fin > periodo_inicio`; `litros_consumidos <= litros_asignados`; alerta con al menos un sujeto |
| Tabla | `PRIMARY KEY`, `UNIQUE` | Una huella por persona y dedo; un surtidor por número en cada estación |
| Entre tablas | `FOREIGN KEY` (sin borrado en cascada) | No se puede borrar un vehículo con historia |
| Regla que cruza tablas | Triggers | Combustible surtidor = vehículo; subvención solo para su titular; cupo disponible; alertas sin reapertura; vigencias sin solape |
| Proceso | Paquetes PL/SQL con transacción | Registrar carga: bloqueo del tanque, validación de saldo, reparto, alertas y confirmación atómica |

No se usa `ON DELETE CASCADE`: en un sistema de fiscalización los hechos no deben
desaparecer arrastrados por el borrado de un maestro. Las bajas son lógicas
(`activo`/`activa`, estados).

Consistencia ante concurrencia: `pkg_cargas.pr_registrar_carga` bloquea la fila
del tanque (`SELECT … FOR UPDATE`) antes de validar el saldo, de modo que dos
surtidores no pueden vender el mismo combustible.

## 7. Normalización

### 7.1 Primera forma normal

Todos los atributos son atómicos y no hay grupos repetidos: las huellas, los
vehículos de una persona, los surtidores de una estación y los cupos por periodo
son filas, no columnas numeradas ni listas. Excepción deliberada:
`auditoria_operacion.valores_anteriores/nuevos` guarda un documento JSON, porque
la bitácora conserva la forma de filas de tablas distintas y no se usa para
operar el negocio.

### 7.2 Segunda forma normal

Todas las tablas tienen clave primaria de una sola columna, así que no puede haber
dependencias parciales. Respecto de las claves candidatas compuestas (por ejemplo
`surtidor(id_sucursal, numero)` o `tanque_estacion(id_sucursal, tipo_combustible)`),
los demás atributos dependen de la combinación completa.

### 7.3 Tercera forma normal

No se almacenan atributos que dependan de otro atributo no clave:

| Dependencia que se evitó | Cómo se obtiene |
|--------------------------|-----------------|
| carga → surtidor → estación → localidad | `JOIN`; la carga no repite estación ni ciudad |
| carga → huella → persona | `JOIN`; la carga no repite la persona |
| vehículo → modelo → categoría → consumo esperado | `JOIN`; el vehículo no repite cilindrada ni tanque |
| estación → localidad → departamento | Tabla `localidad` |

Desnormalizaciones **controladas**, todas con un motivo y un mecanismo que impide
la incoherencia:

| Dato | Por qué se almacena | Cómo se mantiene coherente |
|------|---------------------|----------------------------|
| `subvencion_vehiculo.litros_consumidos` | El surtidor necesita el cupo disponible al instante | Solo lo escribe `trg_carga_subvencion`; `CHECK` ≤ asignado; verificado contra las cargas |
| `transaccion_carga.precio_subvencionado` / `precio_internacional` | Son el hecho histórico: el precio realmente aplicado | Los fija `trg_carga_validar`; la carga es inmutable |
| `transaccion_carga.monto_total` | Importe cobrado | Calculado por el trigger; verificado como litros × precio |
| `carga_bidon.litros_cargados` | Definido en el modelo; igual a los litros de la carga | `trg_bidon_validar` |
| `alerta_fraude.id_vehiculo` junto a `id_transaccion` | Hay alertas sin transacción; permite filtrar por vehículo directamente | Solo las crea `pkg_alertas`, que toma el vehículo de la propia carga |

### 7.4 Observaciones sobre el modelo

Quedan anotadas como mejoras posibles; **no se aplicaron** porque el modelo es el
acordado:

* `inspeccion_anh.inspector` es texto; una referencia a `usuario_sistema`
  permitiría atribuir inspecciones a cuentas.
* No hay tabla de lotes: `nro_lote` vive en `despacho_ypfb`. Si un lote se
  repartiera en muchos despachos con atributos propios, convendría separarlo.
* El saldo del tanque se calcula desde `fecha_stock_inicial`; con muchos años de
  historia convendrían cierres periódicos.

## 8. Índices y su justificación

Las claves primarias y únicas crean su índice. Además:

| Índice | Columnas | Consulta que sirve |
|--------|----------|--------------------|
| `ix_carga_vehiculo_fecha` | (id_vehiculo, fecha_hora) | Historial y consumo por vehículo; reglas de frecuencia, capacidad y ubicación |
| `ix_carga_huella_fecha` | (id_huella, fecha_hora) | Concentración por persona y uso de bidones |
| `ix_carga_surtidor_fecha` | (id_surtidor, fecha_hora) | Ventas por estación y periodo |
| `ix_carga_fecha` | (fecha_hora) | Reportes y dashboard por rango de fechas |
| `ix_carga_subvencion` | (id_subvencion) | Consumo de cada cupo; evita bloqueos por clave foránea |
| `ix_carga_balance` *(adicional)* | (id_surtidor, estado, fecha_hora, litros_total) | Balance volumétrico sin visitar la tabla; justificado con medición en [informe final, sección 3.11](../Informe_Final_TBD_Combustibles.docx) |
| `ix_alerta_estado_fecha` | (estado, fecha_alerta) | Bandeja de alertas pendientes |
| `ix_alerta_suc_fecha`, `ix_alerta_veh_fecha`, `ix_alerta_per_fecha` | (sujeto, fecha_alerta) | Seguimiento y reincidencia; control de duplicados |
| `ix_alerta_transaccion` | (id_transaccion) | Alertas de una carga |
| `ix_medicion_tanque_fecha` | (id_tanque, fecha_hora) | Última medición y diferencia entre mediciones |
| `ix_despacho_suc_fecha`, `ix_despacho_planta`, `ix_despacho_lote` | — | Balance, origen y trazabilidad de lote |
| `ix_inspeccion_suc_fecha`, `ix_reclamo_suc_fecha`, `ix_reclamo_despacho` | — | Historial por estación y lote |
| `ix_subvencion_persona`, `ix_subvencion_vehiculo` | (sujeto, estado) | Cupo vigente y límite de vehículos por titular |
| `ix_vehiculo_persona`, `ix_vehiculo_modelo`, `ix_modelo_categoria`, `ix_sucursal_localidad`, `ix_usuario_rol`, `ix_usuario_sucursal` | clave foránea | `JOIN` habituales |
| `ix_auditoria_tabla`, `ix_auditoria_fecha` | — | Historia de un registro y consulta por periodo |
| `ix_medicion_usuario`, `ix_reclamo_persona`, `ix_reclamo_vehiculo`, `ix_alerta_regla`, `ix_alerta_revisor` *(adicionales)* | clave foránea | `JOIN` y evitar bloqueos de tabla al modificar el padre |

No se crean índices sueltos sobre columnas de pocos valores (`tipo_carga`,
`estado` de la carga): solos no son selectivos y encarecerían cada inserción.

## 9. Vistas y vistas materializadas

Las vistas encapsulan los `JOIN` frecuentes y son la superficie de lectura de los
roles: las que contienen datos personales los **enmascaran** según quién consulta.
Las dos vistas materializadas (`mv_ventas_diarias`, `mv_consumo_diario_vehiculo`)
precalculan agregados diarios para el dashboard, se refrescan cada 15 minutos y a
demanda, y la verificación de datos comprueba que cuadran con las cargas.
El detalle está en el [diccionario](04_diccionario_datos.md#vistas).
