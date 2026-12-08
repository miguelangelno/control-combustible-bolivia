-- =====================================================================
--  02_logica/05b_triggers_auditoria.sql  (generado a partir del modelo)
--  Ejecutar como: COMBUSTIBLE
--  Registra en AUDITORIA_OPERACION quién cambió qué (valores anteriores y
--  nuevos en JSON). Nunca se copian hashes de contraseña ni plantillas
--  biométricas. Solo la carga de datos de prueba queda excluida.
-- =====================================================================
SET DEFINE OFF
PROMPT >> Triggers de auditoría

CREATE OR REPLACE TRIGGER trg_aud_persona
AFTER INSERT OR UPDATE OR DELETE ON persona
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_persona;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_persona;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_persona;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_persona' VALUE :OLD.id_persona, 'ci' VALUE :OLD.ci, 'nombres' VALUE :OLD.nombres,
                           'apellidos' VALUE :OLD.apellidos, 'fecha_nacimiento' VALUE :OLD.fecha_nacimiento, 'telefono' VALUE :OLD.telefono,
                           'correo' VALUE :OLD.correo, 'activa' VALUE :OLD.activa, 'fecha_registro' VALUE :OLD.fecha_registro RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_persona' VALUE :NEW.id_persona, 'ci' VALUE :NEW.ci, 'nombres' VALUE :NEW.nombres,
                           'apellidos' VALUE :NEW.apellidos, 'fecha_nacimiento' VALUE :NEW.fecha_nacimiento, 'telefono' VALUE :NEW.telefono,
                           'correo' VALUE :NEW.correo, 'activa' VALUE :NEW.activa, 'fecha_registro' VALUE :NEW.fecha_registro RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('persona', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_huella
AFTER INSERT OR UPDATE OR DELETE ON huella_digital
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_huella;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_huella;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_huella;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_huella' VALUE :OLD.id_huella, 'id_persona' VALUE :OLD.id_persona, 'dedo' VALUE :OLD.dedo,
                           'fecha_registro' VALUE :OLD.fecha_registro, 'activa' VALUE :OLD.activa RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_huella' VALUE :NEW.id_huella, 'id_persona' VALUE :NEW.id_persona, 'dedo' VALUE :NEW.dedo,
                           'fecha_registro' VALUE :NEW.fecha_registro, 'activa' VALUE :NEW.activa RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('huella_digital', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_rol
AFTER INSERT OR UPDATE OR DELETE ON rol
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_rol;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_rol;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_rol;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_rol' VALUE :OLD.id_rol, 'codigo' VALUE :OLD.codigo, 'descripcion' VALUE :OLD.descripcion RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_rol' VALUE :NEW.id_rol, 'codigo' VALUE :NEW.codigo, 'descripcion' VALUE :NEW.descripcion RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('rol', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_usuario
AFTER INSERT OR UPDATE OR DELETE ON usuario_sistema
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
    v_clave VARCHAR2(1) := 'N';
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF UPDATING AND :NEW.password_hash <> :OLD.password_hash THEN
        v_clave := 'S';
    END IF;
    -- Los cambios propios del inicio de sesión se registran como eventos de acceso
    IF UPDATING AND v_clave = 'N'
       AND NVL(TO_CHAR(:NEW.id_usuario), '~') = NVL(TO_CHAR(:OLD.id_usuario), '~') AND NVL(TO_CHAR(:NEW.id_persona), '~') = NVL(TO_CHAR(:OLD.id_persona), '~') AND NVL(TO_CHAR(:NEW.id_rol), '~') = NVL(TO_CHAR(:OLD.id_rol), '~') AND NVL(TO_CHAR(:NEW.id_sucursal), '~') = NVL(TO_CHAR(:OLD.id_sucursal), '~') AND NVL(TO_CHAR(:NEW.username), '~') = NVL(TO_CHAR(:OLD.username), '~') AND NVL(TO_CHAR(:NEW.activo), '~') = NVL(TO_CHAR(:OLD.activo), '~') THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_usuario;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_usuario;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_usuario;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_usuario' VALUE :OLD.id_usuario, 'id_persona' VALUE :OLD.id_persona, 'id_rol' VALUE :OLD.id_rol,
                           'id_sucursal' VALUE :OLD.id_sucursal, 'username' VALUE :OLD.username, 'activo' VALUE :OLD.activo,
                           'fecha_creacion' VALUE :OLD.fecha_creacion, 'clave_modificada' VALUE v_clave RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_usuario' VALUE :NEW.id_usuario, 'id_persona' VALUE :NEW.id_persona, 'id_rol' VALUE :NEW.id_rol,
                           'id_sucursal' VALUE :NEW.id_sucursal, 'username' VALUE :NEW.username, 'activo' VALUE :NEW.activo,
                           'fecha_creacion' VALUE :NEW.fecha_creacion, 'clave_modificada' VALUE v_clave RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('usuario_sistema', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_categoria
AFTER INSERT OR UPDATE OR DELETE ON categoria_vehiculo
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_categoria;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_categoria;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_categoria;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_categoria' VALUE :OLD.id_categoria, 'nombre' VALUE :OLD.nombre, 'descripcion' VALUE :OLD.descripcion,
                           'consumo_esperado_litros_dia' VALUE :OLD.consumo_esperado_litros_dia RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_categoria' VALUE :NEW.id_categoria, 'nombre' VALUE :NEW.nombre, 'descripcion' VALUE :NEW.descripcion,
                           'consumo_esperado_litros_dia' VALUE :NEW.consumo_esperado_litros_dia RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('categoria_vehiculo', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_modelo
AFTER INSERT OR UPDATE OR DELETE ON modelo_vehiculo
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_modelo;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_modelo;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_modelo;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_modelo' VALUE :OLD.id_modelo, 'id_categoria' VALUE :OLD.id_categoria, 'marca' VALUE :OLD.marca,
                           'nombre' VALUE :OLD.nombre, 'anio_modelo' VALUE :OLD.anio_modelo, 'cilindrada_cc' VALUE :OLD.cilindrada_cc,
                           'tipo_combustible' VALUE :OLD.tipo_combustible, 'capacidad_tanque_litros' VALUE :OLD.capacidad_tanque_litros, 'consumo_km_por_litro' VALUE :OLD.consumo_km_por_litro,
                           'autonomia_horas_tanque_lleno' VALUE :OLD.autonomia_horas_tanque_lleno RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_modelo' VALUE :NEW.id_modelo, 'id_categoria' VALUE :NEW.id_categoria, 'marca' VALUE :NEW.marca,
                           'nombre' VALUE :NEW.nombre, 'anio_modelo' VALUE :NEW.anio_modelo, 'cilindrada_cc' VALUE :NEW.cilindrada_cc,
                           'tipo_combustible' VALUE :NEW.tipo_combustible, 'capacidad_tanque_litros' VALUE :NEW.capacidad_tanque_litros, 'consumo_km_por_litro' VALUE :NEW.consumo_km_por_litro,
                           'autonomia_horas_tanque_lleno' VALUE :NEW.autonomia_horas_tanque_lleno RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('modelo_vehiculo', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_vehiculo
AFTER INSERT OR UPDATE OR DELETE ON vehiculo
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_vehiculo;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_vehiculo;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_vehiculo;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_vehiculo' VALUE :OLD.id_vehiculo, 'id_modelo' VALUE :OLD.id_modelo, 'id_persona' VALUE :OLD.id_persona,
                           'placa' VALUE :OLD.placa, 'codigo_rfid' VALUE :OLD.codigo_rfid, 'nro_chasis' VALUE :OLD.nro_chasis,
                           'color' VALUE :OLD.color, 'activo' VALUE :OLD.activo RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_vehiculo' VALUE :NEW.id_vehiculo, 'id_modelo' VALUE :NEW.id_modelo, 'id_persona' VALUE :NEW.id_persona,
                           'placa' VALUE :NEW.placa, 'codigo_rfid' VALUE :NEW.codigo_rfid, 'nro_chasis' VALUE :NEW.nro_chasis,
                           'color' VALUE :NEW.color, 'activo' VALUE :NEW.activo RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('vehiculo', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_regla
AFTER INSERT OR UPDATE OR DELETE ON regla_negocio
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_regla;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_regla;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_regla;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_regla' VALUE :OLD.id_regla, 'codigo' VALUE :OLD.codigo, 'descripcion' VALUE :OLD.descripcion,
                           'tipo_combustible' VALUE :OLD.tipo_combustible, 'valor_numerico' VALUE :OLD.valor_numerico, 'vigente_desde' VALUE :OLD.vigente_desde,
                           'vigente_hasta' VALUE :OLD.vigente_hasta, 'activa' VALUE :OLD.activa RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_regla' VALUE :NEW.id_regla, 'codigo' VALUE :NEW.codigo, 'descripcion' VALUE :NEW.descripcion,
                           'tipo_combustible' VALUE :NEW.tipo_combustible, 'valor_numerico' VALUE :NEW.valor_numerico, 'vigente_desde' VALUE :NEW.vigente_desde,
                           'vigente_hasta' VALUE :NEW.vigente_hasta, 'activa' VALUE :NEW.activa RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('regla_negocio', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_precio
AFTER INSERT OR UPDATE OR DELETE ON precio_combustible
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_precio;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_precio;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_precio;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_precio' VALUE :OLD.id_precio, 'tipo_combustible' VALUE :OLD.tipo_combustible, 'tipo_precio' VALUE :OLD.tipo_precio,
                           'precio_unidad' VALUE :OLD.precio_unidad, 'vigente_desde' VALUE :OLD.vigente_desde, 'vigente_hasta' VALUE :OLD.vigente_hasta RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_precio' VALUE :NEW.id_precio, 'tipo_combustible' VALUE :NEW.tipo_combustible, 'tipo_precio' VALUE :NEW.tipo_precio,
                           'precio_unidad' VALUE :NEW.precio_unidad, 'vigente_desde' VALUE :NEW.vigente_desde, 'vigente_hasta' VALUE :NEW.vigente_hasta RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('precio_combustible', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_subvencion
AFTER INSERT OR UPDATE OR DELETE ON subvencion_vehiculo
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    -- El consumo del cupo lo actualiza cada carga (ya queda auditada la carga)
    IF UPDATING AND :NEW.litros_asignados = :OLD.litros_asignados AND :NEW.id_persona = :OLD.id_persona
       AND :NEW.periodo_inicio = :OLD.periodo_inicio AND :NEW.periodo_fin = :OLD.periodo_fin
       AND (:NEW.estado = :OLD.estado OR (:NEW.estado IN ('VIGENTE', 'AGOTADA') AND :OLD.estado IN ('VIGENTE', 'AGOTADA'))) THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_subvencion;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_subvencion;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_subvencion;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_subvencion' VALUE :OLD.id_subvencion, 'id_persona' VALUE :OLD.id_persona, 'id_vehiculo' VALUE :OLD.id_vehiculo,
                           'id_regla' VALUE :OLD.id_regla, 'periodo_inicio' VALUE :OLD.periodo_inicio, 'periodo_fin' VALUE :OLD.periodo_fin,
                           'litros_asignados' VALUE :OLD.litros_asignados, 'litros_consumidos' VALUE :OLD.litros_consumidos, 'estado' VALUE :OLD.estado,
                           'fecha_asignacion' VALUE :OLD.fecha_asignacion, 'fecha_agotamiento' VALUE :OLD.fecha_agotamiento RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_subvencion' VALUE :NEW.id_subvencion, 'id_persona' VALUE :NEW.id_persona, 'id_vehiculo' VALUE :NEW.id_vehiculo,
                           'id_regla' VALUE :NEW.id_regla, 'periodo_inicio' VALUE :NEW.periodo_inicio, 'periodo_fin' VALUE :NEW.periodo_fin,
                           'litros_asignados' VALUE :NEW.litros_asignados, 'litros_consumidos' VALUE :NEW.litros_consumidos, 'estado' VALUE :NEW.estado,
                           'fecha_asignacion' VALUE :NEW.fecha_asignacion, 'fecha_agotamiento' VALUE :NEW.fecha_agotamiento RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('subvencion_vehiculo', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_localidad
AFTER INSERT OR UPDATE OR DELETE ON localidad
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_localidad;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_localidad;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_localidad;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_localidad' VALUE :OLD.id_localidad, 'departamento' VALUE :OLD.departamento, 'ciudad' VALUE :OLD.ciudad RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_localidad' VALUE :NEW.id_localidad, 'departamento' VALUE :NEW.departamento, 'ciudad' VALUE :NEW.ciudad RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('localidad', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_sucursal
AFTER INSERT OR UPDATE OR DELETE ON sucursal
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_sucursal;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_sucursal;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_sucursal;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_sucursal' VALUE :OLD.id_sucursal, 'id_localidad' VALUE :OLD.id_localidad, 'codigo_anh' VALUE :OLD.codigo_anh,
                           'nombre' VALUE :OLD.nombre, 'empresa' VALUE :OLD.empresa, 'zona' VALUE :OLD.zona,
                           'direccion' VALUE :OLD.direccion, 'latitud' VALUE :OLD.latitud, 'longitud' VALUE :OLD.longitud,
                           'activa' VALUE :OLD.activa RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_sucursal' VALUE :NEW.id_sucursal, 'id_localidad' VALUE :NEW.id_localidad, 'codigo_anh' VALUE :NEW.codigo_anh,
                           'nombre' VALUE :NEW.nombre, 'empresa' VALUE :NEW.empresa, 'zona' VALUE :NEW.zona,
                           'direccion' VALUE :NEW.direccion, 'latitud' VALUE :NEW.latitud, 'longitud' VALUE :NEW.longitud,
                           'activa' VALUE :NEW.activa RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('sucursal', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_surtidor
AFTER INSERT OR UPDATE OR DELETE ON surtidor
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_surtidor;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_surtidor;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_surtidor;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_surtidor' VALUE :OLD.id_surtidor, 'id_sucursal' VALUE :OLD.id_sucursal, 'numero' VALUE :OLD.numero,
                           'tipo_combustible' VALUE :OLD.tipo_combustible, 'activo' VALUE :OLD.activo RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_surtidor' VALUE :NEW.id_surtidor, 'id_sucursal' VALUE :NEW.id_sucursal, 'numero' VALUE :NEW.numero,
                           'tipo_combustible' VALUE :NEW.tipo_combustible, 'activo' VALUE :NEW.activo RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('surtidor', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_tanque
AFTER INSERT OR UPDATE OR DELETE ON tanque_estacion
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_tanque;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_tanque;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_tanque;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_tanque' VALUE :OLD.id_tanque, 'id_sucursal' VALUE :OLD.id_sucursal, 'tipo_combustible' VALUE :OLD.tipo_combustible,
                           'capacidad_litros' VALUE :OLD.capacidad_litros, 'stock_inicial_litros' VALUE :OLD.stock_inicial_litros, 'fecha_stock_inicial' VALUE :OLD.fecha_stock_inicial,
                           'activo' VALUE :OLD.activo RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_tanque' VALUE :NEW.id_tanque, 'id_sucursal' VALUE :NEW.id_sucursal, 'tipo_combustible' VALUE :NEW.tipo_combustible,
                           'capacidad_litros' VALUE :NEW.capacidad_litros, 'stock_inicial_litros' VALUE :NEW.stock_inicial_litros, 'fecha_stock_inicial' VALUE :NEW.fecha_stock_inicial,
                           'activo' VALUE :NEW.activo RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('tanque_estacion', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_medicion
AFTER INSERT OR UPDATE OR DELETE ON medicion_tanque
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_medicion;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_medicion;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_medicion;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_medicion' VALUE :OLD.id_medicion, 'id_tanque' VALUE :OLD.id_tanque, 'id_usuario' VALUE :OLD.id_usuario,
                           'litros_medidos' VALUE :OLD.litros_medidos, 'fecha_hora' VALUE :OLD.fecha_hora, 'observaciones' VALUE :OLD.observaciones RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_medicion' VALUE :NEW.id_medicion, 'id_tanque' VALUE :NEW.id_tanque, 'id_usuario' VALUE :NEW.id_usuario,
                           'litros_medidos' VALUE :NEW.litros_medidos, 'fecha_hora' VALUE :NEW.fecha_hora, 'observaciones' VALUE :NEW.observaciones RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('medicion_tanque', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_planta
AFTER INSERT OR UPDATE OR DELETE ON planta_ypfb
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_planta;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_planta;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_planta;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_planta' VALUE :OLD.id_planta, 'nombre' VALUE :OLD.nombre, 'ubicacion' VALUE :OLD.ubicacion RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_planta' VALUE :NEW.id_planta, 'nombre' VALUE :NEW.nombre, 'ubicacion' VALUE :NEW.ubicacion RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('planta_ypfb', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_despacho
AFTER INSERT OR UPDATE OR DELETE ON despacho_ypfb
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_despacho;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_despacho;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_despacho;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_despacho' VALUE :OLD.id_despacho, 'id_sucursal' VALUE :OLD.id_sucursal, 'id_planta' VALUE :OLD.id_planta,
                           'tipo_combustible' VALUE :OLD.tipo_combustible, 'nro_lote' VALUE :OLD.nro_lote, 'litros' VALUE :OLD.litros,
                           'placa_cisterna' VALUE :OLD.placa_cisterna, 'fecha_hora' VALUE :OLD.fecha_hora RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_despacho' VALUE :NEW.id_despacho, 'id_sucursal' VALUE :NEW.id_sucursal, 'id_planta' VALUE :NEW.id_planta,
                           'tipo_combustible' VALUE :NEW.tipo_combustible, 'nro_lote' VALUE :NEW.nro_lote, 'litros' VALUE :NEW.litros,
                           'placa_cisterna' VALUE :NEW.placa_cisterna, 'fecha_hora' VALUE :NEW.fecha_hora RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('despacho_ypfb', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_inspeccion
AFTER INSERT OR UPDATE OR DELETE ON inspeccion_anh
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_inspeccion;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_inspeccion;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_inspeccion;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_inspeccion' VALUE :OLD.id_inspeccion, 'id_sucursal' VALUE :OLD.id_sucursal, 'inspector' VALUE :OLD.inspector,
                           'fecha_hora' VALUE :OLD.fecha_hora, 'resultado' VALUE :OLD.resultado, 'observaciones' VALUE :OLD.observaciones RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_inspeccion' VALUE :NEW.id_inspeccion, 'id_sucursal' VALUE :NEW.id_sucursal, 'inspector' VALUE :NEW.inspector,
                           'fecha_hora' VALUE :NEW.fecha_hora, 'resultado' VALUE :NEW.resultado, 'observaciones' VALUE :NEW.observaciones RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('inspeccion_anh', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_reclamo
AFTER INSERT OR UPDATE OR DELETE ON reclamo_calidad
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_reclamo;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_reclamo;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_reclamo;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_reclamo' VALUE :OLD.id_reclamo, 'id_sucursal' VALUE :OLD.id_sucursal, 'id_despacho' VALUE :OLD.id_despacho,
                           'id_persona' VALUE :OLD.id_persona, 'id_vehiculo' VALUE :OLD.id_vehiculo, 'descripcion' VALUE :OLD.descripcion,
                           'estado' VALUE :OLD.estado, 'fecha_reclamo' VALUE :OLD.fecha_reclamo, 'fecha_resolucion' VALUE :OLD.fecha_resolucion RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_reclamo' VALUE :NEW.id_reclamo, 'id_sucursal' VALUE :NEW.id_sucursal, 'id_despacho' VALUE :NEW.id_despacho,
                           'id_persona' VALUE :NEW.id_persona, 'id_vehiculo' VALUE :NEW.id_vehiculo, 'descripcion' VALUE :NEW.descripcion,
                           'estado' VALUE :NEW.estado, 'fecha_reclamo' VALUE :NEW.fecha_reclamo, 'fecha_resolucion' VALUE :NEW.fecha_resolucion RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('reclamo_calidad', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_carga
AFTER INSERT OR UPDATE ON transaccion_carga
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
    v_motivo VARCHAR2(255) := pkg_auditoria.g_motivo;
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_transaccion;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_transaccion;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_transaccion' VALUE :OLD.id_transaccion, 'id_surtidor' VALUE :OLD.id_surtidor, 'id_huella' VALUE :OLD.id_huella,
                           'id_vehiculo' VALUE :OLD.id_vehiculo, 'id_subvencion' VALUE :OLD.id_subvencion, 'tipo_carga' VALUE :OLD.tipo_carga,
                           'litros_total' VALUE :OLD.litros_total, 'litros_subvencionados' VALUE :OLD.litros_subvencionados, 'litros_internacionales' VALUE :OLD.litros_internacionales,
                           'precio_subvencionado' VALUE :OLD.precio_subvencionado, 'precio_internacional' VALUE :OLD.precio_internacional, 'monto_total' VALUE :OLD.monto_total,
                           'tanque_lleno' VALUE :OLD.tanque_lleno, 'motivo_precio_internacional' VALUE :OLD.motivo_precio_internacional, 'estado' VALUE :OLD.estado,
                           'fecha_hora' VALUE :OLD.fecha_hora RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_transaccion' VALUE :NEW.id_transaccion, 'id_surtidor' VALUE :NEW.id_surtidor, 'id_huella' VALUE :NEW.id_huella,
                           'id_vehiculo' VALUE :NEW.id_vehiculo, 'id_subvencion' VALUE :NEW.id_subvencion, 'tipo_carga' VALUE :NEW.tipo_carga,
                           'litros_total' VALUE :NEW.litros_total, 'litros_subvencionados' VALUE :NEW.litros_subvencionados, 'litros_internacionales' VALUE :NEW.litros_internacionales,
                           'precio_subvencionado' VALUE :NEW.precio_subvencionado, 'precio_internacional' VALUE :NEW.precio_internacional, 'monto_total' VALUE :NEW.monto_total,
                           'tanque_lleno' VALUE :NEW.tanque_lleno, 'motivo_precio_internacional' VALUE :NEW.motivo_precio_internacional, 'estado' VALUE :NEW.estado,
                           'fecha_hora' VALUE :NEW.fecha_hora, 'motivo_anulacion' VALUE v_motivo RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('transaccion_carga', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_bidon
AFTER INSERT OR UPDATE OR DELETE ON carga_bidon
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF INSERTING THEN
        v_op := 'INSERT';
        v_id := :NEW.id_carga_bidon;
    ELSIF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_carga_bidon;
    ELSIF DELETING THEN
        v_op := 'DELETE';
        v_id := :OLD.id_carga_bidon;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_carga_bidon' VALUE :OLD.id_carga_bidon, 'id_transaccion' VALUE :OLD.id_transaccion, 'capacidad_bidon_litros' VALUE :OLD.capacidad_bidon_litros,
                           'cantidad_bidones' VALUE :OLD.cantidad_bidones, 'litros_cargados' VALUE :OLD.litros_cargados, 'uso_declarado' VALUE :OLD.uso_declarado RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_carga_bidon' VALUE :NEW.id_carga_bidon, 'id_transaccion' VALUE :NEW.id_transaccion, 'capacidad_bidon_litros' VALUE :NEW.capacidad_bidon_litros,
                           'cantidad_bidones' VALUE :NEW.cantidad_bidones, 'litros_cargados' VALUE :NEW.litros_cargados, 'uso_declarado' VALUE :NEW.uso_declarado RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('carga_bidon', v_id, v_op, v_ant, v_nue);
END;
/

CREATE OR REPLACE TRIGGER trg_aud_alerta
AFTER UPDATE ON alerta_fraude
FOR EACH ROW
DECLARE
    v_op   VARCHAR2(6);
    v_ant  CLOB;
    v_nue  CLOB;
    v_id   VARCHAR2(40);
BEGIN
    IF pkg_auditoria.g_carga_historica THEN
        RETURN;
    END IF;
    IF UPDATING THEN
        v_op := 'UPDATE';
        v_id := :NEW.id_alerta;
    END IF;
    IF v_op <> 'INSERT' THEN
        SELECT JSON_OBJECT('id_alerta' VALUE :OLD.id_alerta, 'id_transaccion' VALUE :OLD.id_transaccion, 'id_sucursal' VALUE :OLD.id_sucursal,
                           'id_persona' VALUE :OLD.id_persona, 'id_vehiculo' VALUE :OLD.id_vehiculo, 'id_regla' VALUE :OLD.id_regla,
                           'id_usuario_revisor' VALUE :OLD.id_usuario_revisor, 'tipo_alerta' VALUE :OLD.tipo_alerta, 'severidad' VALUE :OLD.severidad,
                           'descripcion' VALUE :OLD.descripcion, 'distancia_km' VALUE :OLD.distancia_km, 'tiempo_transcurrido_min' VALUE :OLD.tiempo_transcurrido_min,
                           'estado' VALUE :OLD.estado, 'resolucion' VALUE :OLD.resolucion, 'fecha_alerta' VALUE :OLD.fecha_alerta,
                           'fecha_revision' VALUE :OLD.fecha_revision RETURNING CLOB)
          INTO v_ant FROM dual;
    END IF;
    IF v_op <> 'DELETE' THEN
        SELECT JSON_OBJECT('id_alerta' VALUE :NEW.id_alerta, 'id_transaccion' VALUE :NEW.id_transaccion, 'id_sucursal' VALUE :NEW.id_sucursal,
                           'id_persona' VALUE :NEW.id_persona, 'id_vehiculo' VALUE :NEW.id_vehiculo, 'id_regla' VALUE :NEW.id_regla,
                           'id_usuario_revisor' VALUE :NEW.id_usuario_revisor, 'tipo_alerta' VALUE :NEW.tipo_alerta, 'severidad' VALUE :NEW.severidad,
                           'descripcion' VALUE :NEW.descripcion, 'distancia_km' VALUE :NEW.distancia_km, 'tiempo_transcurrido_min' VALUE :NEW.tiempo_transcurrido_min,
                           'estado' VALUE :NEW.estado, 'resolucion' VALUE :NEW.resolucion, 'fecha_alerta' VALUE :NEW.fecha_alerta,
                           'fecha_revision' VALUE :NEW.fecha_revision RETURNING CLOB)
          INTO v_nue FROM dual;
    END IF;
    pkg_auditoria.pr_registrar('alerta_fraude', v_id, v_op, v_ant, v_nue);
END;
/
