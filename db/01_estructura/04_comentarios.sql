-- =====================================================================
--  01_estructura/04_comentarios.sql
--  Ejecutar como: COMBUSTIBLE
--  Diccionario de datos: descripciones tomadas del modelo DBML.
-- =====================================================================
SET DEFINE OFF
PROMPT >> Registrando comentarios (diccionario de datos)

COMMENT ON TABLE persona IS 'Ciudadano: propietario, titular de subsidio o persona que carga. Datos 100% sintéticos.';
COMMENT ON COLUMN persona.id_persona IS 'Identificador de la persona.';
COMMENT ON COLUMN persona.ci IS 'Cedula de identidad (dato sensible, sintetico)';
COMMENT ON COLUMN persona.nombres IS 'Nombres de la persona (sintéticos).';
COMMENT ON COLUMN persona.apellidos IS 'Apellidos de la persona (sintéticos).';
COMMENT ON COLUMN persona.fecha_nacimiento IS 'Fecha de nacimiento; opcional.';
COMMENT ON COLUMN persona.telefono IS 'Dato sensible: enmascarar en vistas';
COMMENT ON COLUMN persona.correo IS 'Dato sensible: enmascarar en vistas';
COMMENT ON COLUMN persona.activa IS '1 = habilitada para cargar y operar; 0 = dada de baja sin perder su historia.';
COMMENT ON COLUMN persona.fecha_registro IS 'Momento del alta en el sistema.';

COMMENT ON TABLE huella_digital IS 'Huellas registradas por persona (plantilla biométrica cifrada, sintética; nunca la imagen).';
COMMENT ON COLUMN huella_digital.id_huella IS 'Identificador de la huella; es lo que referencia cada carga.';
COMMENT ON COLUMN huella_digital.id_persona IS 'Persona a la que pertenece la huella.';
COMMENT ON COLUMN huella_digital.dedo IS 'Dedo registrado; una sola plantilla por persona y dedo.';
COMMENT ON COLUMN huella_digital.plantilla_cifrada IS 'Plantilla biometrica cifrada (sintetica). Nunca la imagen de la huella.';
COMMENT ON COLUMN huella_digital.fecha_registro IS 'Momento del enrolamiento.';
COMMENT ON COLUMN huella_digital.activa IS '1 = utilizable para autorizar cargas.';

COMMENT ON TABLE rol IS 'Roles de la aplicación; se mapean a roles de Oracle (mínimo privilegio).';
COMMENT ON COLUMN rol.id_rol IS 'Identificador del rol.';
COMMENT ON COLUMN rol.codigo IS 'ADMIN, ANALISTA, INSPECTOR_ANH, OPERADOR_ESTACION. Se mapea a roles de Oracle (minimo privilegio)';
COMMENT ON COLUMN rol.descripcion IS 'Alcance funcional del rol.';

COMMENT ON TABLE usuario_sistema IS 'Cuentas de la aplicación web, cada una asociada a una persona identificada.';
COMMENT ON COLUMN usuario_sistema.id_usuario IS 'Identificador de la cuenta.';
COMMENT ON COLUMN usuario_sistema.id_persona IS 'Toda cuenta pertenece a una persona identificada (trazabilidad)';
COMMENT ON COLUMN usuario_sistema.id_rol IS 'Rol que determina los permisos de la cuenta.';
COMMENT ON COLUMN usuario_sistema.id_sucursal IS 'Solo para OPERADOR_ESTACION: estacion donde trabaja';
COMMENT ON COLUMN usuario_sistema.username IS 'Nombre de inicio de sesión, único.';
COMMENT ON COLUMN usuario_sistema.password_hash IS 'Hash con sal. Nunca contrasena en claro';
COMMENT ON COLUMN usuario_sistema.activo IS '1 = la cuenta puede iniciar sesión.';
COMMENT ON COLUMN usuario_sistema.intentos_fallidos IS 'Fallos consecutivos de autenticación; se reinicia al ingresar correctamente.';
COMMENT ON COLUMN usuario_sistema.bloqueado_hasta IS 'Bloqueo temporal tras N intentos fallidos';
COMMENT ON COLUMN usuario_sistema.ultimo_acceso IS 'Último inicio de sesión exitoso.';
COMMENT ON COLUMN usuario_sistema.fecha_creacion IS 'Momento de creación de la cuenta.';

COMMENT ON TABLE categoria_vehiculo IS 'Categorías de vehículo con su consumo diario esperado.';
COMMENT ON COLUMN categoria_vehiculo.id_categoria IS 'Identificador de la categoría.';
COMMENT ON COLUMN categoria_vehiculo.nombre IS 'AUTOMOVIL, VAGONETA, CAMIONETA, MOTO, MINIBUS, CAMION...';
COMMENT ON COLUMN categoria_vehiculo.descripcion IS 'Descripción de la categoría.';
COMMENT ON COLUMN categoria_vehiculo.consumo_esperado_litros_dia IS 'Consumo diario esperado para la categoria. Base del indicador real vs esperado';

COMMENT ON TABLE modelo_vehiculo IS 'Modelos de vehículo: cilindrada, combustible, capacidad de tanque y consumo teórico.';
COMMENT ON COLUMN modelo_vehiculo.id_modelo IS 'Identificador del modelo.';
COMMENT ON COLUMN modelo_vehiculo.id_categoria IS 'Categoría a la que pertenece el modelo.';
COMMENT ON COLUMN modelo_vehiculo.marca IS 'Ej: Toyota, Suzuki, Nissan';
COMMENT ON COLUMN modelo_vehiculo.nombre IS 'Ej: Corolla, Vitara, Hilux';
COMMENT ON COLUMN modelo_vehiculo.anio_modelo IS 'Año del modelo.';
COMMENT ON COLUMN modelo_vehiculo.cilindrada_cc IS 'Ej: 1100, 1300, 1600, 2000';
COMMENT ON COLUMN modelo_vehiculo.tipo_combustible IS 'Combustible que usa: GASOLINA, DIESEL o GAS.';
COMMENT ON COLUMN modelo_vehiculo.capacidad_tanque_litros IS 'Maximo que le entra al tanque. Para GAS se expresa en m3 equivalentes';
COMMENT ON COLUMN modelo_vehiculo.consumo_km_por_litro IS 'Consumo teorico';
COMMENT ON COLUMN modelo_vehiculo.autonomia_horas_tanque_lleno IS 'Horas teoricas en que se acaba un tanque lleno';

COMMENT ON TABLE vehiculo IS 'Vehículos registrados (RUAT) identificados por placa y tag RFID.';
COMMENT ON COLUMN vehiculo.id_vehiculo IS 'Identificador del vehículo.';
COMMENT ON COLUMN vehiculo.id_modelo IS 'Modelo del vehículo; determina combustible y capacidad de tanque.';
COMMENT ON COLUMN vehiculo.id_persona IS 'Propietario segun el RUAT';
COMMENT ON COLUMN vehiculo.placa IS 'Placa de circulación, única (sintética).';
COMMENT ON COLUMN vehiculo.codigo_rfid IS 'Codigo del tag RFID pegado al vehiculo';
COMMENT ON COLUMN vehiculo.nro_chasis IS 'Número de chasis, único cuando se registra.';
COMMENT ON COLUMN vehiculo.color IS 'Color declarado.';
COMMENT ON COLUMN vehiculo.activo IS '1 = habilitado para cargar.';

COMMENT ON TABLE regla_negocio IS 'Reglas parametrizables: cambiar un valor no requiere tocar código ni estructura.';
COMMENT ON COLUMN regla_negocio.id_regla IS 'Identificador de la versión de la regla.';
COMMENT ON COLUMN regla_negocio.codigo IS 'LITROS_SUBVENCION, MAX_VEHICULOS_SUBVENCIONADOS, MAX_CARGAS_PERIODO, VENTANA_HORAS_FRECUENCIA, UMBRAL_EXCESO_CONSUMO_PCT (50), MAX_TANQUES_24H (2), MAX_VEHICULOS_PERSONA_SEMANA (3), VELOCIDAD_MAX_KMH, UMBRAL_DIFERENCIA_VOLUMETRICA_PCT';
COMMENT ON COLUMN regla_negocio.descripcion IS 'Explicación legible de la regla.';
COMMENT ON COLUMN regla_negocio.tipo_combustible IS 'NULL = la regla aplica a todos los combustibles';
COMMENT ON COLUMN regla_negocio.valor_numerico IS 'El valor de la regla: 2, 10, 50, etc.';
COMMENT ON COLUMN regla_negocio.vigente_desde IS 'Inicio de vigencia de esta versión.';
COMMENT ON COLUMN regla_negocio.vigente_hasta IS 'NULL = sin fecha de fin';
COMMENT ON COLUMN regla_negocio.activa IS '1 = versión utilizable; permite desactivar sin borrar.';

COMMENT ON TABLE precio_combustible IS 'Precios por combustible, tipo (subvencionado/internacional) y vigencia.';
COMMENT ON COLUMN precio_combustible.id_precio IS 'Identificador del precio.';
COMMENT ON COLUMN precio_combustible.tipo_combustible IS 'Combustible al que aplica el precio.';
COMMENT ON COLUMN precio_combustible.tipo_precio IS 'SUBVENCIONADO o INTERNACIONAL.';
COMMENT ON COLUMN precio_combustible.precio_unidad IS 'Precio por litro (por m3 en el caso del gas)';
COMMENT ON COLUMN precio_combustible.vigente_desde IS 'Inicio de vigencia del precio.';
COMMENT ON COLUMN precio_combustible.vigente_hasta IS 'NULL = precio vigente actualmente';

COMMENT ON TABLE subvencion_vehiculo IS 'Cupo subvencionado por vehículo y periodo.';
COMMENT ON COLUMN subvencion_vehiculo.id_subvencion IS 'Identificador del cupo.';
COMMENT ON COLUMN subvencion_vehiculo.id_persona IS 'Titular del subsidio (puede diferir del propietario RUAT: regla NO_ES_TITULAR)';
COMMENT ON COLUMN subvencion_vehiculo.id_vehiculo IS 'Vehículo que recibe el cupo.';
COMMENT ON COLUMN subvencion_vehiculo.id_regla IS 'Regla que fijo los litros asignados';
COMMENT ON COLUMN subvencion_vehiculo.periodo_inicio IS 'Inicio del periodo del cupo (ej: primer dia del mes)';
COMMENT ON COLUMN subvencion_vehiculo.periodo_fin IS 'Último día del periodo del cupo (inclusive).';
COMMENT ON COLUMN subvencion_vehiculo.litros_asignados IS 'Litros (m3 para GAS) subvencionados en el periodo.';
COMMENT ON COLUMN subvencion_vehiculo.litros_consumidos IS 'Contador desnormalizado: lo mantiene un trigger a partir de transaccion_carga';
COMMENT ON COLUMN subvencion_vehiculo.estado IS 'VIGENTE, AGOTADA, SUSPENDIDA o BAJA.';
COMMENT ON COLUMN subvencion_vehiculo.fecha_asignacion IS 'Momento de asignación; ordena los vehículos de un titular para el límite.';
COMMENT ON COLUMN subvencion_vehiculo.fecha_agotamiento IS 'Momento en que el cupo quedó consumido.';

COMMENT ON TABLE localidad IS 'Departamentos y ciudades.';
COMMENT ON COLUMN localidad.id_localidad IS 'Identificador de la localidad.';
COMMENT ON COLUMN localidad.departamento IS 'Ej: Cochabamba, Santa Cruz, La Paz';
COMMENT ON COLUMN localidad.ciudad IS 'Ej: Cochabamba, Quillacollo, Sacaba';

COMMENT ON TABLE sucursal IS 'Estaciones de servicio habilitadas por la ANH.';
COMMENT ON COLUMN sucursal.id_sucursal IS 'Identificador de la estación de servicio.';
COMMENT ON COLUMN sucursal.id_localidad IS 'Localidad donde se ubica.';
COMMENT ON COLUMN sucursal.codigo_anh IS 'Codigo de habilitacion otorgado por la ANH';
COMMENT ON COLUMN sucursal.nombre IS 'Ej: Estacion Central Quillacollo';
COMMENT ON COLUMN sucursal.empresa IS 'Razon social de la empresa duena de la estacion';
COMMENT ON COLUMN sucursal.zona IS 'Zona dentro de la ciudad. Ej: Zona Sud, Cala Cala';
COMMENT ON COLUMN sucursal.direccion IS 'Dirección referencial.';
COMMENT ON COLUMN sucursal.latitud IS 'Para calcular distancias entre cargas (antifraude)';
COMMENT ON COLUMN sucursal.longitud IS 'Longitud en grados decimales; base del cálculo de distancias.';
COMMENT ON COLUMN sucursal.activa IS '1 = habilitada para operar.';

COMMENT ON TABLE surtidor IS 'Bombas de despacho de cada estación.';
COMMENT ON COLUMN surtidor.id_surtidor IS 'Identificador del surtidor.';
COMMENT ON COLUMN surtidor.id_sucursal IS 'Estación a la que pertenece.';
COMMENT ON COLUMN surtidor.numero IS 'Numero de la bomba dentro de la estacion: 1, 2, 3...';
COMMENT ON COLUMN surtidor.tipo_combustible IS 'Combustible que despacha esta bomba';
COMMENT ON COLUMN surtidor.activo IS '1 = habilitado para despachar.';

COMMENT ON TABLE tanque_estacion IS 'Tanque de almacenamiento por combustible y estación.';
COMMENT ON COLUMN tanque_estacion.id_tanque IS 'Identificador del tanque.';
COMMENT ON COLUMN tanque_estacion.id_sucursal IS 'Estación propietaria del tanque.';
COMMENT ON COLUMN tanque_estacion.tipo_combustible IS 'Combustible almacenado.';
COMMENT ON COLUMN tanque_estacion.capacidad_litros IS 'Capacidad máxima del tanque en litros (m3 para GAS).';
COMMENT ON COLUMN tanque_estacion.stock_inicial_litros IS 'Existencia al inicio del periodo simulado. Base del saldo estimado';
COMMENT ON COLUMN tanque_estacion.fecha_stock_inicial IS 'Momento de la existencia inicial; el saldo se calcula desde aquí.';
COMMENT ON COLUMN tanque_estacion.activo IS '1 = habilitado para recibir y despachar.';

COMMENT ON TABLE medicion_tanque IS 'Mediciones físicas de tanque para el control volumétrico.';
COMMENT ON COLUMN medicion_tanque.id_medicion IS 'Identificador de la medición.';
COMMENT ON COLUMN medicion_tanque.id_tanque IS 'Tanque medido.';
COMMENT ON COLUMN medicion_tanque.id_usuario IS 'Quien registro la medicion';
COMMENT ON COLUMN medicion_tanque.litros_medidos IS 'Medicion fisica del tanque. Se compara contra el saldo estimado para detectar diferencias';
COMMENT ON COLUMN medicion_tanque.fecha_hora IS 'Momento de la medición física.';
COMMENT ON COLUMN medicion_tanque.observaciones IS 'Nota del responsable de la medición.';

COMMENT ON TABLE planta_ypfb IS 'Plantas de almacenaje de YPFB.';
COMMENT ON COLUMN planta_ypfb.id_planta IS 'Identificador de la planta.';
COMMENT ON COLUMN planta_ypfb.nombre IS 'Ej: Planta de almacenaje Senkata';
COMMENT ON COLUMN planta_ypfb.ubicacion IS 'Ciudad o referencia de la planta.';

COMMENT ON TABLE despacho_ypfb IS 'Entregas de combustible de YPFB a las estaciones, con lote.';
COMMENT ON COLUMN despacho_ypfb.id_despacho IS 'Identificador del despacho recibido.';
COMMENT ON COLUMN despacho_ypfb.id_sucursal IS 'Gasolinera que recibe el combustible';
COMMENT ON COLUMN despacho_ypfb.id_planta IS 'Planta de origen.';
COMMENT ON COLUMN despacho_ypfb.tipo_combustible IS 'Combustible entregado.';
COMMENT ON COLUMN despacho_ypfb.nro_lote IS 'Lote entregado: permite rastrear calidad por lote';
COMMENT ON COLUMN despacho_ypfb.litros IS 'Litros entregados a la sucursal';
COMMENT ON COLUMN despacho_ypfb.placa_cisterna IS 'Placa del camion cisterna que transporta el combustible';
COMMENT ON COLUMN despacho_ypfb.fecha_hora IS 'Cuando se entrego el combustible';

COMMENT ON TABLE inspeccion_anh IS 'Inspecciones de la ANH a estaciones de servicio.';
COMMENT ON COLUMN inspeccion_anh.id_inspeccion IS 'Identificador de la inspección.';
COMMENT ON COLUMN inspeccion_anh.id_sucursal IS 'Gasolinera inspeccionada';
COMMENT ON COLUMN inspeccion_anh.inspector IS 'Nombre del funcionario de la ANH que inspecciono';
COMMENT ON COLUMN inspeccion_anh.fecha_hora IS 'Cuando se hizo la inspeccion';
COMMENT ON COLUMN inspeccion_anh.resultado IS 'CONFORME, OBSERVADA o PRECINTADA.';
COMMENT ON COLUMN inspeccion_anh.observaciones IS 'Detalle: surtidor alterado, combustible fuera de especificacion, etc.';

COMMENT ON TABLE reclamo_calidad IS 'Reclamos sobre la calidad del combustible.';
COMMENT ON COLUMN reclamo_calidad.id_reclamo IS 'Identificador del reclamo.';
COMMENT ON COLUMN reclamo_calidad.id_sucursal IS 'Estación reclamada.';
COMMENT ON COLUMN reclamo_calidad.id_despacho IS 'Despacho/lote sospechoso, si se puede identificar';
COMMENT ON COLUMN reclamo_calidad.id_persona IS 'Quien reclama';
COMMENT ON COLUMN reclamo_calidad.id_vehiculo IS 'Vehiculo afectado (ej: dano por combustible adulterado)';
COMMENT ON COLUMN reclamo_calidad.descripcion IS 'Motivo del reclamo.';
COMMENT ON COLUMN reclamo_calidad.estado IS 'ABIERTO, EN_ANALISIS, RESUELTO o RECHAZADO.';
COMMENT ON COLUMN reclamo_calidad.fecha_reclamo IS 'Momento de presentación.';
COMMENT ON COLUMN reclamo_calidad.fecha_resolucion IS 'Momento de cierre; vacío mientras está pendiente.';

COMMENT ON TABLE transaccion_carga IS 'Operaciones de abastecimiento (carga en surtidor).';
COMMENT ON COLUMN transaccion_carga.id_transaccion IS 'Identificador de la carga.';
COMMENT ON COLUMN transaccion_carga.id_surtidor IS 'La estacion y su ubicacion salen de aqui (surtidor -> sucursal)';
COMMENT ON COLUMN transaccion_carga.id_huella IS 'Identifica a la persona que carga (persona = huella.id_persona)';
COMMENT ON COLUMN transaccion_carga.id_vehiculo IS 'Vacio cuando la carga es en bidon';
COMMENT ON COLUMN transaccion_carga.id_subvencion IS 'Solo si se aplico subsidio';
COMMENT ON COLUMN transaccion_carga.tipo_carga IS 'VEHICULO o BIDON.';
COMMENT ON COLUMN transaccion_carga.litros_total IS 'Litros (m3 para GAS) de la operación.';
COMMENT ON COLUMN transaccion_carga.litros_subvencionados IS 'Parte cobrada a precio subvencionado.';
COMMENT ON COLUMN transaccion_carga.litros_internacionales IS 'Parte cobrada a precio internacional.';
COMMENT ON COLUMN transaccion_carga.precio_subvencionado IS 'Foto historica del precio aplicado a los litros subvencionados';
COMMENT ON COLUMN transaccion_carga.precio_internacional IS 'Foto historica del precio aplicado a los litros internacionales';
COMMENT ON COLUMN transaccion_carga.monto_total IS 'Importe en Bs calculado por el sistema.';
COMMENT ON COLUMN transaccion_carga.tanque_lleno IS 'Permite calcular en cuanto tiempo se acaba un tanque lleno';
COMMENT ON COLUMN transaccion_carga.motivo_precio_internacional IS 'Por que se cobro internacional (total o parcialmente)';
COMMENT ON COLUMN transaccion_carga.estado IS 'APROBADA, RECHAZADA o ANULADA.';
COMMENT ON COLUMN transaccion_carga.fecha_hora IS 'Momento del despacho.';

COMMENT ON TABLE carga_bidon IS 'Detalle de las cargas en bidón (1 a 1 con la transacción).';
COMMENT ON COLUMN carga_bidon.id_carga_bidon IS 'Identificador del detalle de bidón.';
COMMENT ON COLUMN carga_bidon.id_transaccion IS '1 a 1 con la transaccion de tipo BIDON';
COMMENT ON COLUMN carga_bidon.capacidad_bidon_litros IS 'Tamano del bidon: 10, 20, etc.';
COMMENT ON COLUMN carga_bidon.cantidad_bidones IS 'Número de bidones llenados.';
COMMENT ON COLUMN carga_bidon.litros_cargados IS 'Litros realmente cargados en esos bidones';
COMMENT ON COLUMN carga_bidon.uso_declarado IS 'Ej: generador, maquinaria, agricola';

COMMENT ON TABLE alerta_fraude IS 'Alertas de comportamientos irregulares y su seguimiento.';
COMMENT ON COLUMN alerta_fraude.id_alerta IS 'Identificador de la alerta.';
COMMENT ON COLUMN alerta_fraude.id_transaccion IS 'Opcional: alertas de nivel estacion o propietario no tienen transaccion';
COMMENT ON COLUMN alerta_fraude.id_sucursal IS 'Para alertas de estacion (diferencia volumetrica, ventas inusuales)';
COMMENT ON COLUMN alerta_fraude.id_persona IS 'Para alertas de propietario (concentracion de compras)';
COMMENT ON COLUMN alerta_fraude.id_vehiculo IS 'Para alertas de vehiculo (consumo excesivo)';
COMMENT ON COLUMN alerta_fraude.id_regla IS 'Regla que se rompio';
COMMENT ON COLUMN alerta_fraude.id_usuario_revisor IS 'Cuenta asignada para investigar la alerta.';
COMMENT ON COLUMN alerta_fraude.tipo_alerta IS 'Comportamiento detectado (ocho tipos).';
COMMENT ON COLUMN alerta_fraude.severidad IS 'BAJA, MEDIA, ALTA o CRITICA según cuánto se excede la regla.';
COMMENT ON COLUMN alerta_fraude.descripcion IS 'Explicación del hallazgo con sus cifras.';
COMMENT ON COLUMN alerta_fraude.distancia_km IS 'Solo para UBICACION_IMPOSIBLE';
COMMENT ON COLUMN alerta_fraude.tiempo_transcurrido_min IS 'Minutos entre las dos cargas';
COMMENT ON COLUMN alerta_fraude.estado IS 'ABIERTA, EN_REVISION, ATENDIDA o DESCARTADA.';
COMMENT ON COLUMN alerta_fraude.resolucion IS 'Motivo de ATENDIDA o DESCARTADA';
COMMENT ON COLUMN alerta_fraude.fecha_alerta IS 'Momento del hecho que originó la alerta.';
COMMENT ON COLUMN alerta_fraude.fecha_revision IS 'Cuando la ANH reviso la alerta';

COMMENT ON TABLE auditoria_operacion IS 'Bitácora funcional llenada por triggers y por la autenticación. Inmutable.';
COMMENT ON COLUMN auditoria_operacion.id_auditoria IS 'Identificador del asiento de bitácora.';
COMMENT ON COLUMN auditoria_operacion.tabla_afectada IS 'Tabla donde ocurrió el cambio.';
COMMENT ON COLUMN auditoria_operacion.id_registro IS 'PK del registro afectado, como texto';
COMMENT ON COLUMN auditoria_operacion.operacion IS 'INSERT, UPDATE o DELETE.';
COMMENT ON COLUMN auditoria_operacion.usuario_bd IS 'Usuario Oracle (SYS_CONTEXT SESSION_USER)';
COMMENT ON COLUMN auditoria_operacion.usuario_app IS 'Usuario de la aplicacion, si lo hay';
COMMENT ON COLUMN auditoria_operacion.terminal IS 'Host o IP de origen';
COMMENT ON COLUMN auditoria_operacion.fecha_hora IS 'Momento del cambio.';
COMMENT ON COLUMN auditoria_operacion.valores_anteriores IS 'Valores previos en JSON (vacío en inserciones). Nunca contiene hashes ni plantillas; lectura restringida a R_AUDITOR.';
COMMENT ON COLUMN auditoria_operacion.valores_nuevos IS 'Valores posteriores en JSON (vacío en borrados). Nunca contiene hashes ni plantillas; lectura restringida a R_AUDITOR.';
