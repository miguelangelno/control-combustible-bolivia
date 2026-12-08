-- =====================================================================
--  02_logica/03_vistas.sql
--  Ejecutar como: COMBUSTIBLE
--  Vistas de consulta. Las vistas con datos personales enmascaran según el
--  rol del usuario final (PKG_CONTEXTO.FN_PUEDE_VER_SENSIBLE).
-- =====================================================================
SET DEFINE OFF
PROMPT >> Vistas

CREATE OR REPLACE VIEW v_persona_protegida AS
SELECT p.id_persona,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.ci
            ELSE '****' || SUBSTR(p.ci, -3) END                                   AS ci,
       p.nombres, p.apellidos,
       p.nombres || ' ' || p.apellidos                                            AS nombre_completo,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.fecha_nacimiento END AS fecha_nacimiento,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.telefono
            WHEN p.telefono IS NOT NULL THEN SUBSTR(p.telefono, 1, 1) || '*****' || SUBSTR(p.telefono, -2) END AS telefono,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.correo
            WHEN p.correo IS NOT NULL THEN SUBSTR(p.correo, 1, 2) || '***' || SUBSTR(p.correo, INSTR(p.correo, '@')) END AS correo,
       p.activa, p.fecha_registro,
       (SELECT COUNT(*) FROM huella_digital h WHERE h.id_persona = p.id_persona AND h.activa = 1) AS huellas,
       (SELECT COUNT(*) FROM vehiculo v WHERE v.id_persona = p.id_persona)        AS vehiculos
  FROM persona p;

-- Sin identificación: para análisis estadístico
CREATE OR REPLACE VIEW v_persona_anonima AS
SELECT id_persona,
       SUBSTR(nombres, 1, 1) || '. ' || SUBSTR(apellidos, 1, 1) || '.' AS iniciales,
       activa, fecha_registro
  FROM persona;

CREATE OR REPLACE VIEW v_huella AS
SELECT id_huella, id_persona, dedo, fecha_registro, activa
  FROM huella_digital;

CREATE OR REPLACE VIEW v_usuario_sistema AS
SELECT u.id_usuario, u.username, u.id_persona, p.nombres || ' ' || p.apellidos AS nombre_completo,
       p.correo, r.codigo AS rol, u.id_sucursal, s.nombre AS sucursal, u.activo,
       u.intentos_fallidos, u.bloqueado_hasta, u.ultimo_acceso, u.fecha_creacion,
       CASE WHEN u.password_hash = 'SIN_CLAVE' OR u.password_hash LIKE 'temp:%' THEN 'S' ELSE 'N' END AS debe_cambiar_clave,
       CASE WHEN u.password_hash = 'SIN_CLAVE' THEN 'N' ELSE 'S' END AS tiene_clave
  FROM usuario_sistema u
  JOIN persona p ON p.id_persona = u.id_persona
  JOIN rol r     ON r.id_rol = u.id_rol
  LEFT JOIN sucursal s ON s.id_sucursal = u.id_sucursal;

-- Estado de la cuenta para validar sesiones abiertas: sin datos personales,
-- para no llenar la auditoría de accesos sensibles con comprobaciones técnicas
CREATE OR REPLACE VIEW v_cuenta_sesion AS
SELECT u.id_usuario, r.codigo AS rol, u.id_sucursal, u.activo,
       CASE WHEN u.password_hash = 'SIN_CLAVE' OR u.password_hash LIKE 'temp:%' THEN 'S' ELSE 'N' END AS debe_cambiar_clave
  FROM usuario_sistema u
  JOIN rol r ON r.id_rol = u.id_rol;

CREATE OR REPLACE VIEW v_vehiculo_detalle AS
SELECT v.id_vehiculo, v.placa,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN v.codigo_rfid
            ELSE '****' || SUBSTR(v.codigo_rfid, -4) END            AS codigo_rfid,
       v.nro_chasis, v.color, v.activo,
       m.id_modelo, m.marca, m.nombre AS modelo, m.anio_modelo, m.cilindrada_cc, m.tipo_combustible,
       m.capacidad_tanque_litros, m.consumo_km_por_litro, m.autonomia_horas_tanque_lleno,
       c.id_categoria, c.nombre AS categoria, c.consumo_esperado_litros_dia,
       v.id_persona AS id_propietario,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.nombres || ' ' || p.apellidos
            ELSE SUBSTR(p.nombres, 1, 1) || '. ' || SUBSTR(p.apellidos, 1, 1) || '.' END AS propietario,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.ci
            ELSE '****' || SUBSTR(p.ci, -3) END                     AS propietario_ci
  FROM vehiculo v
  JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
  JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria
  JOIN persona p            ON p.id_persona = v.id_persona;

-- Verificación en surtidor: sin datos del propietario
CREATE OR REPLACE VIEW v_vehiculo_publico AS
SELECT v.id_vehiculo, v.placa, m.marca, m.nombre AS modelo, c.nombre AS categoria,
       m.tipo_combustible, m.capacidad_tanque_litros, v.activo
  FROM vehiculo v
  JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
  JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria;

CREATE OR REPLACE VIEW v_transaccion_detalle AS
SELECT t.id_transaccion, t.fecha_hora, t.tipo_carga, t.estado,
       t.litros_total, t.litros_subvencionados, t.litros_internacionales,
       t.precio_subvencionado, t.precio_internacional, t.monto_total, t.tanque_lleno,
       t.motivo_precio_internacional, t.id_subvencion,
       s.id_surtidor, s.numero AS surtidor_numero, s.tipo_combustible,
       e.id_sucursal, e.codigo_anh, e.nombre AS sucursal, e.latitud, e.longitud,
       l.id_localidad, l.departamento, l.ciudad,
       t.id_vehiculo, v.placa, m.cilindrada_cc, m.capacidad_tanque_litros,
       c.id_categoria, c.nombre AS categoria,
       v.id_persona AS id_propietario,
       h.id_persona AS id_persona_carga,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.nombres || ' ' || p.apellidos
            ELSE SUBSTR(p.nombres, 1, 1) || '. ' || SUBSTR(p.apellidos, 1, 1) || '.' END AS persona_carga,
       cb.cantidad_bidones, cb.capacidad_bidon_litros, cb.uso_declarado
  FROM transaccion_carga t
  JOIN surtidor s       ON s.id_surtidor = t.id_surtidor
  JOIN sucursal e       ON e.id_sucursal = s.id_sucursal
  JOIN localidad l      ON l.id_localidad = e.id_localidad
  JOIN huella_digital h ON h.id_huella = t.id_huella
  JOIN persona p        ON p.id_persona = h.id_persona
  LEFT JOIN vehiculo v           ON v.id_vehiculo = t.id_vehiculo
  LEFT JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
  LEFT JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria
  LEFT JOIN carga_bidon cb       ON cb.id_transaccion = t.id_transaccion;

CREATE OR REPLACE VIEW v_alerta_detalle AS
SELECT a.id_alerta, a.tipo_alerta, a.severidad, a.estado, a.fecha_alerta, a.fecha_revision,
       a.descripcion, a.distancia_km, a.tiempo_transcurrido_min, a.resolucion,
       a.id_regla, r.codigo AS regla_codigo, r.valor_numerico AS regla_valor,
       a.id_transaccion,
       NVL(a.id_sucursal, s.id_sucursal) AS id_sucursal, e.nombre AS sucursal,
       a.id_persona,
       CASE WHEN a.id_persona IS NULL THEN NULL
            WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.nombres || ' ' || p.apellidos
            ELSE SUBSTR(p.nombres, 1, 1) || '. ' || SUBSTR(p.apellidos, 1, 1) || '.' END AS persona,
       a.id_vehiculo, v.placa,
       a.id_usuario_revisor, u.username AS revisor,
       ROUND(CAST(NVL(a.fecha_revision, SYSTIMESTAMP) AS DATE) - CAST(a.fecha_alerta AS DATE), 1) AS dias_gestion
  FROM alerta_fraude a
  LEFT JOIN regla_negocio r     ON r.id_regla = a.id_regla
  LEFT JOIN transaccion_carga t ON t.id_transaccion = a.id_transaccion
  LEFT JOIN surtidor s          ON s.id_surtidor = t.id_surtidor
  LEFT JOIN sucursal e          ON e.id_sucursal = NVL(a.id_sucursal, s.id_sucursal)
  LEFT JOIN persona p           ON p.id_persona = a.id_persona
  LEFT JOIN vehiculo v          ON v.id_vehiculo = a.id_vehiculo
  LEFT JOIN usuario_sistema u   ON u.id_usuario = a.id_usuario_revisor;

CREATE OR REPLACE VIEW v_reclamo_detalle AS
SELECT r.id_reclamo, r.fecha_reclamo, r.fecha_resolucion, r.estado, r.descripcion,
       r.id_sucursal, e.nombre AS sucursal,
       r.id_despacho, d.nro_lote, d.tipo_combustible, d.fecha_hora AS fecha_despacho,
       pl.id_planta, pl.nombre AS planta,
       r.id_persona,
       CASE WHEN r.id_persona IS NULL THEN NULL
            WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.nombres || ' ' || p.apellidos
            ELSE SUBSTR(p.nombres, 1, 1) || '. ' || SUBSTR(p.apellidos, 1, 1) || '.' END AS persona,
       r.id_vehiculo, v.placa
  FROM reclamo_calidad r
  JOIN sucursal e            ON e.id_sucursal = r.id_sucursal
  LEFT JOIN despacho_ypfb d  ON d.id_despacho = r.id_despacho
  LEFT JOIN planta_ypfb pl   ON pl.id_planta = d.id_planta
  LEFT JOIN persona p        ON p.id_persona = r.id_persona
  LEFT JOIN vehiculo v       ON v.id_vehiculo = r.id_vehiculo;

CREATE OR REPLACE VIEW v_despacho_detalle AS
SELECT d.id_despacho, d.fecha_hora, d.nro_lote, d.litros, d.placa_cisterna, d.tipo_combustible,
       d.id_sucursal, e.nombre AS sucursal, d.id_planta, p.nombre AS planta
  FROM despacho_ypfb d
  JOIN sucursal e    ON e.id_sucursal = d.id_sucursal
  JOIN planta_ypfb p ON p.id_planta = d.id_planta;

CREATE OR REPLACE VIEW v_inspeccion_detalle AS
SELECT i.id_inspeccion, i.fecha_hora, i.inspector, i.resultado, i.observaciones,
       i.id_sucursal, e.nombre AS sucursal, e.codigo_anh
  FROM inspeccion_anh i
  JOIN sucursal e ON e.id_sucursal = i.id_sucursal;

-- Cada medición comparada con el saldo estimado en ese instante. El saldo se
-- obtiene con una suma acumulada analítica de todos los movimientos del
-- tanque (una sola pasada, sin llamar a una función por fila).
CREATE OR REPLACE VIEW v_medicion_diferencia AS
WITH movimientos AS (
    SELECT t.id_tanque, d.fecha_hora, 0 AS orden, d.litros AS delta, CAST(NULL AS NUMBER) AS id_medicion
      FROM tanque_estacion t
      JOIN despacho_ypfb d ON d.id_sucursal = t.id_sucursal AND d.tipo_combustible = t.tipo_combustible
                          AND d.fecha_hora >= t.fecha_stock_inicial
    UNION ALL
    SELECT t.id_tanque, c.fecha_hora, 0, -c.litros_total, NULL
      FROM tanque_estacion t
      JOIN surtidor s          ON s.id_sucursal = t.id_sucursal AND s.tipo_combustible = t.tipo_combustible
      JOIN transaccion_carga c ON c.id_surtidor = s.id_surtidor AND c.estado = 'APROBADA'
                              AND c.fecha_hora >= t.fecha_stock_inicial
    UNION ALL
    SELECT id_tanque, fecha_hora, 1, 0, id_medicion FROM medicion_tanque
), saldos AS (
    SELECT id_tanque, id_medicion,
           SUM(delta) OVER (PARTITION BY id_tanque ORDER BY fecha_hora, orden
                            ROWS UNBOUNDED PRECEDING) AS neto
      FROM movimientos
), medidas AS (
    SELECT m.id_medicion, m.id_tanque, m.id_usuario, m.fecha_hora, m.litros_medidos, m.observaciones,
           t.id_sucursal, t.tipo_combustible, t.capacidad_litros,
           ROUND(t.stock_inicial_litros + s.neto, 2)                    AS saldo_estimado,
           ROUND(m.litros_medidos - (t.stock_inicial_litros + s.neto), 2) AS diferencia_litros
      FROM saldos s
      JOIN medicion_tanque m  ON m.id_medicion = s.id_medicion
      JOIN tanque_estacion t  ON t.id_tanque = m.id_tanque
)
SELECT d.*,
       ROUND(d.diferencia_litros - NVL(LAG(d.diferencia_litros) OVER
             (PARTITION BY d.id_tanque ORDER BY d.fecha_hora, d.id_medicion), 0), 2) AS diferencia_incremental,
       ROUND((d.diferencia_litros - NVL(LAG(d.diferencia_litros) OVER
             (PARTITION BY d.id_tanque ORDER BY d.fecha_hora, d.id_medicion), 0)) * 100
             / d.capacidad_litros, 3) AS pct_capacidad
  FROM medidas d;

-- Balance volumétrico y disponibilidad por tanque
CREATE OR REPLACE VIEW v_balance_tanque AS
WITH recibido AS (
    SELECT t.id_tanque, NVL(SUM(d.litros), 0) AS litros, MAX(d.fecha_hora) AS ultimo
      FROM tanque_estacion t
      LEFT JOIN despacho_ypfb d ON d.id_sucursal = t.id_sucursal AND d.tipo_combustible = t.tipo_combustible
                               AND d.fecha_hora >= t.fecha_stock_inicial
     GROUP BY t.id_tanque
), vendido AS (
    SELECT t.id_tanque,
           NVL(SUM(c.litros_total), 0) AS litros,
           NVL(SUM(CASE WHEN c.fecha_hora >= CAST(SYSDATE - 14 AS TIMESTAMP) THEN c.litros_total END), 0) AS litros_14d
      FROM tanque_estacion t
      LEFT JOIN surtidor s          ON s.id_sucursal = t.id_sucursal AND s.tipo_combustible = t.tipo_combustible
      LEFT JOIN transaccion_carga c ON c.id_surtidor = s.id_surtidor AND c.estado = 'APROBADA'
                                   AND c.fecha_hora >= t.fecha_stock_inicial
     GROUP BY t.id_tanque
), medicion AS (
    SELECT id_tanque,
           MAX(fecha_hora)     KEEP (DENSE_RANK LAST ORDER BY fecha_hora)        AS ultima_medicion,
           MAX(litros_medidos) KEEP (DENSE_RANK LAST ORDER BY fecha_hora)        AS ultimo_medido,
           MAX(diferencia_litros) KEEP (DENSE_RANK LAST ORDER BY fecha_hora)     AS diferencia_acumulada,
           -- La regla se lee con una subconsulta escalar: Oracle la evalúa una vez y
           -- reutiliza el valor. Llamar a la función directamente provocaba un cambio
           -- de contexto SQL/PLSQL por cada medición (ver docs de optimización).
           SUM(CASE WHEN ABS(pct_capacidad) > (SELECT fn_regla('UMBRAL_DIFERENCIA_VOLUMETRICA_PCT') FROM dual)
                    THEN 1 ELSE 0 END) AS mediciones_fuera_rango
      FROM v_medicion_diferencia
     GROUP BY id_tanque
)
SELECT t.id_tanque, t.id_sucursal, e.codigo_anh, e.nombre AS sucursal, l.ciudad, l.departamento,
       t.tipo_combustible, t.capacidad_litros, t.stock_inicial_litros, t.activo,
       r.litros AS recibido_litros, r.ultimo AS ultimo_despacho,
       v.litros AS vendido_litros,
       ROUND(t.stock_inicial_litros + r.litros - v.litros, 2)                                  AS saldo_estimado,
       ROUND((t.stock_inicial_litros + r.litros - v.litros) * 100 / t.capacidad_litros, 1)     AS nivel_pct,
       ROUND(v.litros_14d / 14, 1)                                                             AS ritmo_diario,
       ROUND((t.stock_inicial_litros + r.litros - v.litros) / NULLIF(v.litros_14d / 14, 0), 1) AS autonomia_dias,
       m.ultima_medicion, m.ultimo_medido, m.diferencia_acumulada,
       ROUND(m.diferencia_acumulada * 100 / NULLIF(v.litros, 0), 3)                            AS diferencia_sobre_ventas_pct,
       NVL(m.mediciones_fuera_rango, 0)                                                        AS mediciones_fuera_rango
  FROM tanque_estacion t
  JOIN sucursal e  ON e.id_sucursal = t.id_sucursal
  JOIN localidad l ON l.id_localidad = e.id_localidad
  JOIN recibido r  ON r.id_tanque = t.id_tanque
  JOIN vendido v   ON v.id_tanque = t.id_tanque
  LEFT JOIN medicion m ON m.id_tanque = t.id_tanque;

CREATE OR REPLACE VIEW v_subvencion_detalle AS
SELECT s.id_subvencion, s.id_vehiculo, v.placa, s.id_persona,
       CASE WHEN pkg_contexto.fn_puede_ver_sensible = 'S' THEN p.nombres || ' ' || p.apellidos
            ELSE SUBSTR(p.nombres, 1, 1) || '. ' || SUBSTR(p.apellidos, 1, 1) || '.' END AS titular,
       CASE WHEN s.id_persona = v.id_persona THEN 'S' ELSE 'N' END AS titular_es_propietario,
       s.periodo_inicio, s.periodo_fin, s.litros_asignados, s.litros_consumidos,
       s.litros_asignados - s.litros_consumidos AS litros_disponibles,
       s.estado, s.fecha_asignacion, s.fecha_agotamiento, s.id_regla
  FROM subvencion_vehiculo s
  JOIN vehiculo v ON v.id_vehiculo = s.id_vehiculo
  JOIN persona p  ON p.id_persona = s.id_persona;

-- Consumo real vs esperado de los últimos 30 días por vehículo activo
CREATE OR REPLACE VIEW v_consumo_esperado_real AS
SELECT v.id_vehiculo, v.placa, c.id_categoria, c.nombre AS categoria, m.cilindrada_cc, m.tipo_combustible,
       m.capacidad_tanque_litros, c.consumo_esperado_litros_dia,
       ROUND(c.consumo_esperado_litros_dia * 30, 2)                             AS esperado_30d,
       NVL(x.litros, 0)                                                         AS real_30d,
       ROUND(NVL(x.litros, 0) - c.consumo_esperado_litros_dia * 30, 2)          AS diferencia_litros,
       ROUND(NVL(x.litros, 0) / NULLIF(c.consumo_esperado_litros_dia * 30, 0), 3) AS indice_consumo,
       NVL(x.cargas, 0)                                                         AS cargas_30d
  FROM vehiculo v
  JOIN modelo_vehiculo m    ON m.id_modelo = v.id_modelo
  JOIN categoria_vehiculo c ON c.id_categoria = m.id_categoria
  LEFT JOIN (SELECT id_vehiculo, SUM(litros_total) AS litros, COUNT(*) AS cargas
               FROM transaccion_carga
              WHERE estado = 'APROBADA' AND fecha_hora >= CAST(SYSDATE - 30 AS TIMESTAMP)
              GROUP BY id_vehiculo) x ON x.id_vehiculo = v.id_vehiculo
 WHERE v.activo = 1;

-- Consumo agregado por propietario (sin datos identificables)
CREATE OR REPLACE VIEW v_consumo_propietario AS
SELECT v.id_persona AS id_propietario,
       COUNT(DISTINCT v.id_vehiculo)                                        AS vehiculos,
       COUNT(t.id_transaccion)                                              AS operaciones,
       NVL(SUM(t.litros_total), 0)                                          AS litros_total,
       NVL(SUM(CASE WHEN t.fecha_hora >= CAST(SYSDATE - 30 AS TIMESTAMP) THEN t.litros_total END), 0) AS litros_30d,
       NVL(SUM(CASE WHEN t.fecha_hora >= CAST(SYSDATE - 30 AS TIMESTAMP) THEN t.monto_total END), 0)  AS monto_30d,
       MAX(t.fecha_hora)                                                    AS ultima_carga
  FROM vehiculo v
  LEFT JOIN transaccion_carga t ON t.id_vehiculo = v.id_vehiculo AND t.estado = 'APROBADA'
 GROUP BY v.id_persona;

CREATE OR REPLACE VIEW v_auditoria_operacion AS
SELECT id_auditoria, fecha_hora, tabla_afectada, id_registro, operacion, usuario_bd, usuario_app,
       terminal, valores_anteriores, valores_nuevos
  FROM auditoria_operacion;

-- Eventos de autenticación de la aplicación (PKG_SEGURIDAD los registra en la
-- bitácora con la clave JSON "evento")
CREATE OR REPLACE VIEW v_acceso_usuario AS
SELECT a.id_auditoria, a.fecha_hora,
       JSON_VALUE(a.valores_nuevos, '$.username')   AS username_intentado,
       CASE WHEN a.id_registro <> '-' THEN TO_NUMBER(a.id_registro) END AS id_usuario,
       JSON_VALUE(a.valores_nuevos, '$.evento')     AS resultado,
       JSON_VALUE(a.valores_nuevos, '$.detalle')    AS detalle,
       a.terminal                                   AS ip_origen,
       JSON_VALUE(a.valores_nuevos, '$.agente')     AS agente
  FROM auditoria_operacion a
 WHERE a.tabla_afectada = 'usuario_sistema'
   AND JSON_EXISTS(a.valores_nuevos, '$.evento');

CREATE OR REPLACE VIEW v_resumen_accesos AS
SELECT TRUNC(CAST(fecha_hora AS DATE)) AS dia, resultado,
       COUNT(*)                          AS intentos,
       COUNT(DISTINCT username_intentado) AS cuentas_distintas,
       COUNT(DISTINCT ip_origen)         AS ips_distintas
  FROM v_acceso_usuario
 GROUP BY TRUNC(CAST(fecha_hora AS DATE)), resultado;
