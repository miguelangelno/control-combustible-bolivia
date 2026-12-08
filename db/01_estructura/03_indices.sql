-- =====================================================================
--  01_estructura/03_indices.sql
--  Ejecutar como: COMBUSTIBLE
--  Índices declarados en el modelo (los UNIQUE ya los crea su restricción;
--  cuando una UNIQUE cubre la columna inicial de un índice del modelo no se
--  duplica). Se añaden además índices sobre claves foráneas consultadas en
--  JOIN, que no alteran las tablas.
-- =====================================================================
SET DEFINE OFF
PROMPT >> Creando índices

-- Del modelo
CREATE INDEX ix_usuario_rol            ON usuario_sistema (id_rol)                  TABLESPACE ts_comb_idx;
CREATE INDEX ix_usuario_sucursal       ON usuario_sistema (id_sucursal)             TABLESPACE ts_comb_idx;
CREATE INDEX ix_modelo_categoria       ON modelo_vehiculo (id_categoria)            TABLESPACE ts_comb_idx;
CREATE INDEX ix_vehiculo_persona       ON vehiculo (id_persona)                     TABLESPACE ts_comb_idx;
CREATE INDEX ix_vehiculo_modelo        ON vehiculo (id_modelo)                      TABLESPACE ts_comb_idx;
CREATE INDEX ix_subvencion_persona     ON subvencion_vehiculo (id_persona, estado)  TABLESPACE ts_comb_idx;
CREATE INDEX ix_subvencion_vehiculo    ON subvencion_vehiculo (id_vehiculo, estado) TABLESPACE ts_comb_idx;
CREATE INDEX ix_sucursal_localidad     ON sucursal (id_localidad)                   TABLESPACE ts_comb_idx;
CREATE INDEX ix_medicion_tanque_fecha  ON medicion_tanque (id_tanque, fecha_hora)   TABLESPACE ts_comb_idx;
CREATE INDEX ix_despacho_suc_fecha     ON despacho_ypfb (id_sucursal, fecha_hora)   TABLESPACE ts_comb_idx;
CREATE INDEX ix_despacho_planta        ON despacho_ypfb (id_planta)                 TABLESPACE ts_comb_idx;
CREATE INDEX ix_despacho_lote          ON despacho_ypfb (nro_lote)                  TABLESPACE ts_comb_idx;
CREATE INDEX ix_inspeccion_suc_fecha   ON inspeccion_anh (id_sucursal, fecha_hora)  TABLESPACE ts_comb_idx;
CREATE INDEX ix_reclamo_suc_fecha      ON reclamo_calidad (id_sucursal, fecha_reclamo) TABLESPACE ts_comb_idx;
CREATE INDEX ix_reclamo_despacho       ON reclamo_calidad (id_despacho)             TABLESPACE ts_comb_idx;
CREATE INDEX ix_carga_vehiculo_fecha   ON transaccion_carga (id_vehiculo, fecha_hora) TABLESPACE ts_comb_idx;
CREATE INDEX ix_carga_huella_fecha     ON transaccion_carga (id_huella, fecha_hora)   TABLESPACE ts_comb_idx;
CREATE INDEX ix_carga_surtidor_fecha   ON transaccion_carga (id_surtidor, fecha_hora) TABLESPACE ts_comb_idx;
CREATE INDEX ix_carga_fecha            ON transaccion_carga (fecha_hora)              TABLESPACE ts_comb_idx;
CREATE INDEX ix_carga_subvencion       ON transaccion_carga (id_subvencion)           TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_estado_fecha    ON alerta_fraude (estado, fecha_alerta)      TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_transaccion     ON alerta_fraude (id_transaccion)            TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_suc_fecha       ON alerta_fraude (id_sucursal, fecha_alerta) TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_veh_fecha       ON alerta_fraude (id_vehiculo, fecha_alerta) TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_per_fecha       ON alerta_fraude (id_persona, fecha_alerta)  TABLESPACE ts_comb_idx;
CREATE INDEX ix_auditoria_tabla        ON auditoria_operacion (tabla_afectada, id_registro) TABLESPACE ts_comb_idx;
CREATE INDEX ix_auditoria_fecha        ON auditoria_operacion (fecha_hora)          TABLESPACE ts_comb_idx;

-- Claves foráneas adicionales consultadas en JOIN
CREATE INDEX ix_medicion_usuario       ON medicion_tanque (id_usuario)              TABLESPACE ts_comb_idx;
CREATE INDEX ix_reclamo_persona        ON reclamo_calidad (id_persona)              TABLESPACE ts_comb_idx;
CREATE INDEX ix_reclamo_vehiculo       ON reclamo_calidad (id_vehiculo)             TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_regla           ON alerta_fraude (id_regla)                  TABLESPACE ts_comb_idx;
CREATE INDEX ix_alerta_revisor         ON alerta_fraude (id_usuario_revisor)        TABLESPACE ts_comb_idx;

-- Optimización medida (db/pruebas/rendimiento.sql): índice cubriente para el
-- balance volumétrico; las ventas se suman sin visitar la tabla.
CREATE INDEX ix_carga_balance          ON transaccion_carga (id_surtidor, estado, fecha_hora, litros_total) TABLESPACE ts_comb_idx;
