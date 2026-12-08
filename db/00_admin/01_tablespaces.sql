-- =====================================================================
--  00_admin/01_tablespaces.sql
--  Ejecutar como: SYS (AS SYSDBA) dentro del PDB.
--  Propósito   : Separar físicamente datos, índices y auditoría.
--     TS_COMB_DATOS  -> tablas operativas y catálogos
--     TS_COMB_IDX    -> índices (I/O separado, reconstrucción independiente)
--     TS_COMB_AUD    -> bitácoras de auditoría (crecimiento controlado y
--                       destino del trail de Unified Auditing)
--  Los datafiles se crean en el mismo directorio que SYSTEM del PDB, que
--  reside en el volumen persistente de Docker (/opt/oracle/oradata).
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
PROMPT >> Creando tablespaces del proyecto

DECLARE
    v_dir VARCHAR2(512);

    PROCEDURE crear_ts (p_nombre  IN VARCHAR2,
                        p_archivo IN VARCHAR2,
                        p_inicial IN VARCHAR2,
                        p_maximo  IN VARCHAR2) IS
        v_existe NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_existe FROM dba_tablespaces WHERE tablespace_name = p_nombre;
        IF v_existe = 0 THEN
            EXECUTE IMMEDIATE 'CREATE TABLESPACE ' || p_nombre ||
                              ' DATAFILE ''' || v_dir || '/' || p_archivo || ''' SIZE ' || p_inicial ||
                              ' AUTOEXTEND ON NEXT 64M MAXSIZE ' || p_maximo ||
                              ' EXTENT MANAGEMENT LOCAL SEGMENT SPACE MANAGEMENT AUTO';
            DBMS_OUTPUT.PUT_LINE('   Tablespace creado: ' || p_nombre);
        ELSE
            DBMS_OUTPUT.PUT_LINE('   Tablespace existente: ' || p_nombre);
        END IF;
    END crear_ts;
BEGIN
    SELECT SUBSTR(file_name, 1, INSTR(file_name, '/', -1) - 1)
      INTO v_dir
      FROM dba_data_files
     WHERE tablespace_name = 'SYSTEM'
       AND ROWNUM = 1;

    crear_ts('TS_COMB_DATOS', 'ts_comb_datos01.dbf', '256M', '6G');
    crear_ts('TS_COMB_IDX',   'ts_comb_idx01.dbf',   '128M', '3G');
    crear_ts('TS_COMB_AUD',   'ts_comb_aud01.dbf',   '128M', '2G');
END;
/
