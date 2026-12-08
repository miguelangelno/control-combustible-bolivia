-- =====================================================================
--  03_datos/03_generar.sql
--  Ejecutar como: COMBUSTIBLE (después de 01_catalogos.sql y 02_generador.sql)
--  Ejecuta la generación (incluye análisis de alertas, vistas
--  materializadas y estadísticas) y RETIRA el generador: no debe quedar en
--  el despliegue un paquete capaz de insertar datos con fechas históricas.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET TIMING ON
PROMPT >> Generación de datos sintéticos (algunos minutos)

BEGIN
    pkg_generador.pr_ejecutar(p_semilla   => 20261,
                              p_personas  => 1300,
                              p_vehiculos => 1650);
END;
/

PROMPT >> Retiro del generador
DROP PACKAGE pkg_generador;
SET TIMING OFF
