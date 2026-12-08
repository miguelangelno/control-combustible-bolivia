# Registro de cambios

El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/).

## [1.0.0] - 2026-12-03

### Añadido
- Modelo de datos de 23 tablas implementado en Oracle AI Database 26ai Free, con
  verificación automática contra el DBML.
- Paquetes PL/SQL, funciones, triggers, vistas, vistas materializadas y tareas
  programadas.
- Generador de datos sintéticos con anomalías sembradas y verificación de
  consistencia.
- API en FastAPI e interfaz web con cuatro roles y dashboard de 18 indicadores.
- Cuentas, roles, perfiles, auditoría unificada, bitácora inmutable y
  endurecimiento, con pruebas verificables en la base y desde el host.
- Docker Compose con redes segmentadas, secretos en archivos y perfiles
  `monitoreo` y `admin`.
- Respaldo RMAN y Data Pump, restauración y prueba de recuperación.
- Monitoreo con Prometheus y Grafana y prueba de rendimiento y optimización.
- Guiones de despliegue en la nube y documentación completa.

- Informe final en Word y pruebas de integridad, restricciones y reglas
  (`db/pruebas/integridad.sql`).
- Diagramas Entidad-Relación, lógico y físico en alta resolución
  (`scripts/generar_diagramas.py`, salidas en `docs/diagramas/img/`).

### Seguridad
- Oracle deja de publicar el puerto 1521: se comprobó que otras redes de
  contenedores alcanzaban un puerto publicado. El acceso administrativo se abre
  bajo demanda con el perfil `admin`, y la red de la base pasa a ser interna.

### Corregido
- Las inspecciones sintéticas cubren todo el periodo, incluido el último mes.
- El menú ocupa menos espacio en pantallas angostas.
