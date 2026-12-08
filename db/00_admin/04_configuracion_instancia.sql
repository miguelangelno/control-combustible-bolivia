-- =====================================================================
--  00_admin/04_configuracion_instancia.sql
--  Ejecutar como: SYS (AS SYSDBA) en CDB$ROOT.
--  Propósito   : Configuración de la instancia para disponibilidad,
--                recuperación y endurecimiento.
--
--  * La imagen oficial 26ai Free trae ARCHIVELOG activo pero archiva en
--    $ORACLE_HOME/dbs/arch: una ruta de la capa efímera del contenedor que
--    NO está en el volumen. Se redirige a una Fast Recovery Area (FRA)
--    dentro del volumen persistente, con tamaño acotado.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
PROMPT >> Configurando Fast Recovery Area persistente y parámetros de seguridad

ALTER SYSTEM SET db_recovery_file_dest_size = 15G SCOPE = BOTH;
ALTER SYSTEM SET db_recovery_file_dest = '/opt/oracle/oradata/fra' SCOPE = BOTH;
ALTER SYSTEM SET log_archive_dest_1 = 'LOCATION=USE_DB_RECOVERY_FILE_DEST' SCOPE = BOTH;
ALTER SYSTEM SET control_file_record_keep_time = 14 SCOPE = BOTH;

-- Endurecimiento (CIS Oracle Database Benchmark, sección 2.2)
ALTER SYSTEM SET global_names = TRUE SCOPE = BOTH;
ALTER SYSTEM SET sec_max_failed_login_attempts = 3 SCOPE = SPFILE;
ALTER SYSTEM SET sec_protocol_error_further_action = '(DROP,3)' SCOPE = SPFILE;
ALTER SYSTEM SET sec_return_server_release_banner = FALSE SCOPE = SPFILE;
ALTER SYSTEM SET sql92_security = TRUE SCOPE = SPFILE;
ALTER SYSTEM SET resource_limit = TRUE SCOPE = BOTH;
-- Prohíbe algoritmos débiles (DES, 3DES, MD5, SHA-1) en cifrado/checksum de red
ALTER SYSTEM SET allow_weak_crypto = FALSE SCOPE = SPFILE;

-- Forzar el archivado del redo actual para validar el nuevo destino
ALTER SYSTEM ARCHIVE LOG CURRENT;

SELECT dest_name, status, destination FROM v$archive_dest WHERE dest_id = 1;
SELECT name, ROUND(space_limit / 1024 / 1024 / 1024, 1) AS limite_gb FROM v$recovery_file_dest;
