-- =====================================================================
--  db/pruebas/integridad.sql - Pruebas de integridad referencial,
--  restricciones, inserción/actualización y reglas (sección 6).
--  Cada caso se revierte: no deja cambios en los datos. Los intentos
--  rechazados por reglas pueden quedar anotados en la bitácora.
--
--  Ejecutar (desde el host):
--     docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh ../pruebas/integridad.sql
-- =====================================================================
SET ECHO OFF VERIFY OFF FEEDBACK OFF TAB OFF LINESIZE 200 SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
    v_total   PLS_INTEGER := 0;
    v_fallos  PLS_INTEGER := 0;

    PROCEDURE informar (p_id VARCHAR2, p_desc VARCHAR2, p_esperado VARCHAR2, p_obtenido VARCHAR2, p_ok BOOLEAN) IS
    BEGIN
        v_total := v_total + 1;
        IF NOT p_ok THEN v_fallos := v_fallos + 1; END IF;
        DBMS_OUTPUT.PUT_LINE(p_id || '|' || CASE WHEN p_ok THEN 'CONFORME' ELSE 'NO CONFORME' END || '|' ||
                             p_desc || '|' || p_esperado || '|' || p_obtenido);
    END;

    PROCEDURE rechazar (p_id VARCHAR2, p_desc VARCHAR2, p_codigos VARCHAR2, p_sql VARCHAR2) IS
        v_obtenido VARCHAR2(40) := 'aceptado';
    BEGIN
        SAVEPOINT caso;
        BEGIN
            EXECUTE IMMEDIATE p_sql;
        EXCEPTION
            WHEN OTHERS THEN v_obtenido := 'ORA-' || LPAD(ABS(SQLCODE), 5, '0');
        END;
        ROLLBACK TO caso;
        informar(p_id, p_desc, p_codigos, v_obtenido, REGEXP_LIKE(v_obtenido, p_codigos));
    END;
BEGIN
    rechazar('P01', 'Integridad referencial: vehículo con un modelo inexistente', 'ORA-02291',
        q'[INSERT INTO vehiculo (id_modelo, id_persona, placa, codigo_rfid)
           SELECT 999999, MIN(id_persona), '9999ZZZ', 'RFID-PRUEBA-P01' FROM persona]');
    rechazar('P02', 'Integridad referencial: borrar un modelo que tiene vehículos', 'ORA-02292',
        'DELETE FROM modelo_vehiculo WHERE id_modelo = (SELECT MIN(id_modelo) FROM vehiculo)');
    rechazar('P03', 'Unicidad: registrar una placa ya existente', 'ORA-00001',
        q'[INSERT INTO vehiculo (id_modelo, id_persona, placa, codigo_rfid)
           SELECT id_modelo, id_persona, placa, 'RFID-PRUEBA-P03' FROM vehiculo
            WHERE id_vehiculo = (SELECT MIN(id_vehiculo) FROM vehiculo)]');
    rechazar('P04', 'Restricción CHECK: valor fuera del dominio', 'ORA-02290',
        'UPDATE vehiculo SET activo = 5 WHERE id_vehiculo = (SELECT MIN(id_vehiculo) FROM vehiculo)');
    rechazar('P05', 'Restricción NOT NULL: dejar un vehículo sin placa', 'ORA-01407',
        'UPDATE vehiculo SET placa = NULL WHERE id_vehiculo = (SELECT MIN(id_vehiculo) FROM vehiculo)');
    rechazar('P06', 'Restricción CHECK: consumir más cupo que el asignado', 'ORA-02290',
        'UPDATE subvencion_vehiculo SET litros_consumidos = litros_asignados + 1
          WHERE id_subvencion = (SELECT MIN(id_subvencion) FROM subvencion_vehiculo)');
    rechazar('P07', 'Regla de negocio: placa con formato inválido', 'ORA-20066',
        q'[UPDATE vehiculo SET placa = '??' WHERE id_vehiculo = (SELECT MIN(id_vehiculo) FROM vehiculo)]');
    rechazar('P08', 'Regla de negocio: reabrir una alerta ya cerrada', 'ORA-20[0-9]{3}',
        q'[UPDATE alerta_fraude SET estado = 'EN_REVISION'
            WHERE id_alerta = (SELECT MIN(id_alerta) FROM alerta_fraude WHERE estado = 'ATENDIDA')]');
    rechazar('P09', 'Regla de negocio: eliminar una alerta', 'ORA-20[0-9]{3}',
        'DELETE FROM alerta_fraude WHERE id_alerta = (SELECT MIN(id_alerta) FROM alerta_fraude)');
    rechazar('P10', 'Regla de negocio: dos precios vigentes solapados', 'ORA-20[0-9]{3}',
        'INSERT INTO precio_combustible (tipo_combustible, tipo_precio, precio_unidad, vigente_desde)
         SELECT tipo_combustible, tipo_precio, precio_unidad, SYSTIMESTAMP FROM precio_combustible
          WHERE vigente_hasta IS NULL AND ROWNUM = 1');

    -- Inserción y actualización válidas
    DECLARE
        v_id     vehiculo.id_vehiculo%TYPE;
        v_color  vehiculo.color%TYPE;
        v_error  VARCHAR2(40);
    BEGIN
        SAVEPOINT caso;
        INSERT INTO vehiculo (id_modelo, id_persona, placa, codigo_rfid, color)
        SELECT id_modelo, id_persona, '9998ZZY', 'RFID-PRUEBA-P11', 'Blanco' FROM vehiculo
         WHERE id_vehiculo = (SELECT MIN(id_vehiculo) FROM vehiculo);
        SELECT id_vehiculo INTO v_id FROM vehiculo WHERE placa = '9998ZZY';
        informar('P11', 'Inserción válida de un vehículo', '1 fila con identificador', 'id asignado por la base', v_id IS NOT NULL);
        UPDATE vehiculo SET color = 'Rojo' WHERE id_vehiculo = v_id;
        SELECT color INTO v_color FROM vehiculo WHERE id_vehiculo = v_id;
        informar('P12', 'Actualización válida del mismo vehículo', 'color Rojo', 'color ' || v_color, v_color = 'Rojo');
        ROLLBACK TO caso;
    EXCEPTION
        WHEN OTHERS THEN
            v_error := 'ORA-' || LPAD(ABS(SQLCODE), 5, '0');
            ROLLBACK TO caso;
            informar('P11', 'Inserción y actualización válidas', 'sin errores', v_error, FALSE);
    END;

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_total || ' pruebas, ' || v_fallos || ' no conformes');
END;
/
