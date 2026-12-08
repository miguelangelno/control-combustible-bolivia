-- =====================================================================
--  04_seguridad/01_privilegios_objetos.sql
--  Ejecutar como: COMBUSTIBLE (por proxy: dba_admin[combustible])
--  Privilegios de OBJETO por rol funcional (principio de mínimo
--  privilegio, CIS Oracle 5.x / ISO 27002:2022 5.15, 5.18, 8.3).
--
--  Regla general:
--    * Ningún rol recibe INSERT/UPDATE/DELETE sobre tablas: toda escritura
--      pasa por paquetes AUTHID DEFINER que validan rol, estación, reglas
--      de negocio e integridad (EXECUTE sobre la API, no sobre los datos).
--    * Los datos personales y las credenciales solo se leen a través de
--      VISTAS que enmascaran según el rol del usuario final
--      (CTX_COMBUSTIBLE). Las tablas PERSONA, HUELLA_DIGITAL,
--      USUARIO_SISTEMA, VEHICULO y AUDITORIA_OPERACION no se conceden.
--
--  ┌──────────────┬──────────────────────────────────────────────────────┐
--  │ Rol          │ Alcance                                              │
--  ├──────────────┼──────────────────────────────────────────────────────┤
--  │ R_OPERADOR   │ Consulta mínima para atender en surtidor.            │
--  │ R_ANALISTA   │ Catálogos, hechos sin identidad, vistas y MVs.       │
--  │ R_INSPECTOR  │ + vistas de detalle (enmascaradas por contexto).     │
--  │ R_AUDITOR    │ Bitácoras y cuentas (solo lectura).                  │
--  │ R_APLICACION │ EXECUTE de la API PL/SQL (hereda los anteriores).    │
--  └──────────────┴──────────────────────────────────────────────────────┘
-- =====================================================================
SET DEFINE OFF
PROMPT >> Privilegios de objeto por rol

-- ---------------------------------------------------------------------
-- R_OPERADOR: verificar vehículo, ver estaciones, tanques y precios
-- ---------------------------------------------------------------------
GRANT SELECT ON v_vehiculo_publico   TO r_operador;
GRANT SELECT ON localidad            TO r_operador;
GRANT SELECT ON sucursal             TO r_operador;
GRANT SELECT ON surtidor             TO r_operador;
GRANT SELECT ON tanque_estacion      TO r_operador;
GRANT SELECT ON precio_combustible   TO r_operador;
GRANT SELECT ON planta_ypfb          TO r_operador;
GRANT SELECT ON v_despacho_detalle   TO r_operador;
GRANT SELECT ON v_balance_tanque     TO r_operador;
GRANT SELECT ON v_medicion_diferencia TO r_operador;

-- ---------------------------------------------------------------------
-- R_ANALISTA: análisis sin datos personales identificables
-- ---------------------------------------------------------------------
GRANT SELECT ON localidad                  TO r_analista;
GRANT SELECT ON sucursal                   TO r_analista;
GRANT SELECT ON surtidor                   TO r_analista;
GRANT SELECT ON tanque_estacion            TO r_analista;
GRANT SELECT ON medicion_tanque            TO r_analista;
GRANT SELECT ON planta_ypfb                TO r_analista;
GRANT SELECT ON despacho_ypfb              TO r_analista;
GRANT SELECT ON inspeccion_anh             TO r_analista;
GRANT SELECT ON categoria_vehiculo         TO r_analista;
GRANT SELECT ON modelo_vehiculo            TO r_analista;
GRANT SELECT ON regla_negocio              TO r_analista;
GRANT SELECT ON precio_combustible         TO r_analista;
GRANT SELECT ON subvencion_vehiculo        TO r_analista;
GRANT SELECT ON transaccion_carga          TO r_analista;
GRANT SELECT ON carga_bidon                TO r_analista;
GRANT SELECT ON alerta_fraude              TO r_analista;
GRANT SELECT ON reclamo_calidad            TO r_analista;
GRANT SELECT ON v_vehiculo_publico         TO r_analista;
GRANT SELECT ON v_persona_anonima          TO r_analista;
GRANT SELECT ON v_transaccion_detalle      TO r_analista;
GRANT SELECT ON v_alerta_detalle           TO r_analista;
GRANT SELECT ON v_reclamo_detalle          TO r_analista;
GRANT SELECT ON v_despacho_detalle         TO r_analista;
GRANT SELECT ON v_inspeccion_detalle       TO r_analista;
GRANT SELECT ON v_medicion_diferencia      TO r_analista;
GRANT SELECT ON v_balance_tanque           TO r_analista;
GRANT SELECT ON v_consumo_esperado_real    TO r_analista;
GRANT SELECT ON v_consumo_propietario      TO r_analista;
GRANT SELECT ON v_resumen_accesos          TO r_analista;
GRANT SELECT ON mv_ventas_diarias          TO r_analista;
GRANT SELECT ON mv_consumo_diario_vehiculo TO r_analista;
-- Funciones de cálculo reutilizables en consultas analíticas
GRANT EXECUTE ON fn_distancia_km          TO r_analista;
GRANT EXECUTE ON fn_regla                 TO r_analista;
GRANT EXECUTE ON fn_precio_vigente        TO r_analista;
GRANT EXECUTE ON fn_saldo_tanque          TO r_analista;
GRANT EXECUTE ON fn_autonomia_tanque      TO r_analista;
GRANT EXECUTE ON fn_consumo_acumulado     TO r_analista;
GRANT EXECUTE ON fn_consumo_esperado      TO r_analista;
GRANT EXECUTE ON fn_indice_consumo        TO r_analista;
GRANT EXECUTE ON fn_diferencia_consumo    TO r_analista;
GRANT EXECUTE ON fn_nivel_riesgo_vehiculo TO r_analista;
GRANT EXECUTE ON fn_clasificar_severidad  TO r_analista;

-- ---------------------------------------------------------------------
-- R_INSPECTOR: detalle completo (el enmascaramiento depende del rol del
-- usuario final fijado en el contexto, no del rol de base de datos)
-- ---------------------------------------------------------------------
GRANT SELECT ON v_persona_protegida      TO r_inspector;
GRANT SELECT ON v_huella                 TO r_inspector;
GRANT SELECT ON v_vehiculo_detalle       TO r_inspector;
GRANT SELECT ON v_subvencion_detalle     TO r_inspector;
GRANT SELECT ON v_transaccion_detalle    TO r_inspector;
GRANT SELECT ON v_alerta_detalle         TO r_inspector;
GRANT SELECT ON v_reclamo_detalle        TO r_inspector;
GRANT SELECT ON v_inspeccion_detalle     TO r_inspector;
GRANT SELECT ON v_despacho_detalle       TO r_inspector;
GRANT SELECT ON v_balance_tanque         TO r_inspector;
GRANT SELECT ON v_medicion_diferencia    TO r_inspector;
GRANT SELECT ON v_consumo_esperado_real  TO r_inspector;
GRANT SELECT ON v_consumo_propietario    TO r_inspector;
GRANT SELECT ON sucursal                 TO r_inspector;
GRANT SELECT ON localidad                TO r_inspector;
GRANT SELECT ON regla_negocio            TO r_inspector;

-- ---------------------------------------------------------------------
-- R_AUDITOR: bitácoras de la aplicación, solo lectura. La bitácora tiene
-- además un trigger de inmutabilidad (UPDATE/DELETE rechazados incluso al
-- dueño) y la auditoría unificada registra cualquier intento.
-- ---------------------------------------------------------------------
GRANT SELECT ON v_auditoria_operacion TO r_auditor;
GRANT SELECT ON v_acceso_usuario      TO r_auditor;
GRANT SELECT ON v_resumen_accesos     TO r_auditor;
GRANT SELECT ON v_usuario_sistema     TO r_auditor;

-- ---------------------------------------------------------------------
-- R_APLICACION: API transaccional. PKG_CONTEXTO solo a este rol: quien
-- puede fijar el contexto puede actuar en nombre de un usuario final.
-- ---------------------------------------------------------------------
GRANT EXECUTE ON pkg_contexto      TO r_aplicacion;
GRANT EXECUTE ON pkg_seguridad     TO r_aplicacion;
GRANT EXECUTE ON pkg_cargas        TO r_aplicacion;
GRANT EXECUTE ON pkg_gestion       TO r_aplicacion;
GRANT EXECUTE ON pkg_alertas       TO r_aplicacion;
GRANT EXECUTE ON pkg_reportes      TO r_aplicacion;
GRANT SELECT  ON rol               TO r_aplicacion;
GRANT SELECT  ON v_usuario_sistema TO r_aplicacion;
GRANT SELECT  ON v_cuenta_sesion   TO r_aplicacion;

PROMPT >> Privilegios de objeto otorgados
