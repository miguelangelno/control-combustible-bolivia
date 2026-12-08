# Seguridad y endurecimiento

Entregable 12 (sección 3.6 del enunciado).

## 1. Referencias

CIS Oracle Database Benchmark, Oracle Database Security Guide, Oracle Database
Security Assessment Tool (DBSAT), ISO/IEC 27001:2022, ISO/IEC 27002:2022, NIST
Cybersecurity Framework 2.0 y CIS Docker Benchmark. Las referencias a CIS se dan
por área; confirme la numeración exacta contra la versión del documento que
descargue el equipo.

## 2. Cómo se verifica

| Verificación | Orden | Pruebas | Evidencia |
|--------------|-------|---------|-----------|
| Dentro de la base | `docker compose exec oracle bash /opt/proyecto/db/pruebas/seguridad.sh` | S01–S33 | [verificacion_bd.txt](../evidencias/seguridad/verificacion_bd.txt) |
| Desde el host | `bash scripts/verificar_seguridad_host.sh` | H01–H19 | [verificacion_host.txt](../evidencias/seguridad/verificacion_host.txt) |
| API | `cd backend && python -m pytest -q` | 54 pruebas | [pytest.txt](../evidencias/pruebas/pytest.txt) |
| Configuración | Informe de `04_seguridad/03_endurecimiento.sql` durante la instalación | — | [informe_endurecimiento.txt](../evidencias/seguridad/informe_endurecimiento.txt) |

Cada prueba intenta la acción prohibida y comprueba el rechazo: no se limita a
leer la configuración.

## 3. Matriz de seguridad

| Id | Control | Referencia | Riesgo que mitiga | Implementación | Evidencia | Resultado |
|----|---------|------------|-------------------|----------------|-----------|-----------|
| C01 | Gestión de usuarios | ISO 27002 5.16; CIS Oracle (usuarios); NIST PR.AA | Cuentas compartidas o anónimas; falta de atribución | Cuentas diferenciadas por función; esquema `COMBUSTIBLE` sin contraseña, accesible solo por *proxy*; cada cuenta de la aplicación ligada a una persona | S01, S15, S16; informe de endurecimiento | Conforme |
| C02 | Roles y mínimo privilegio | ISO 27002 5.15, 5.18, 8.3; CIS Oracle (privilegios); NIST PR.AA-05 | Uso indebido o robo de una cuenta con permisos excesivos | Seis roles funcionales; ningún rol tiene DML sobre tablas; toda escritura por paquetes que exigen rol y estación | S02–S12; pytest (matriz de roles) | Conforme |
| C03 | Autenticación en la base | ISO 27002 5.17, 8.5; CIS Oracle (perfiles) | Contraseñas débiles, fuerza bruta | Perfiles `PF_COMB_PERSONAL` (5 intentos, 90 días, 3 sesiones, 30 min de inactividad) y `PF_COMB_SERVICIO` con `ORA12C_STRONG_VERIFY_FUNCTION` | S13, S14 | Conforme |
| C04 | Autenticación en la aplicación | ISO 27002 8.5, 8.26; OWASP ASVS | Robo de credenciales, fuerza bruta, CSRF, secuestro de sesión | PBKDF2-SHA256 (600 000 iteraciones); bloqueo tras 5 intentos y límite por IP; cookie `HttpOnly` y `SameSite=Strict`; cabecera anti-CSRF; expiración por inactividad; clave temporal de cambio obligatorio | pytest; H05–H07 | Conforme |
| C05 | Separación de administración y operación | ISO 27002 5.3, 8.2, 8.18; NIST PR.AA | Que quien opera pueda ocultar sus actos | `DBA_ADMIN` nominal (sin usar `SYS`/`SYSTEM`); `SEC_AUDITADMIN` administra auditoría sin acceso a datos; cuentas de servicio separadas (aplicación, dashboard, auditoría, monitoreo) | S12, S16, S24 | Conforme, con riesgo residual R1 |
| C06 | Acceso a objetos | ISO 27002 8.3; Security Guide (privilegios) | Lectura o alteración directa de tablas | Tablas con datos personales sin concesión a roles; acceso por vistas; `EXECUTE` solo sobre la API PL/SQL; `pkg_contexto` reservado a `R_APLICACION` | S03–S05, S08–S10 | Conforme, con riesgo residual R4 |
| C07 | Seguridad de red | ISO 27002 8.20–8.22; CIS Oracle (listener); NIST PR.IR-01 | Exposición de la base, movimiento lateral | Redes Docker separadas, la de la base interna; Oracle **sin puertos publicados** (acceso administrativo bajo demanda, solo en `127.0.0.1`); `sqlnet.ora` con nodos invitados; en la nube solo 22/80/443 con `ufw` y túnel SSH | S19; H01–H04, H19 | Conforme en local; la nube se verifica al desplegar |
| C08 | Protección de datos sensibles | ISO 27002 8.11, 8.12, 8.24; NIST PR.DS | Exposición de datos personales | Enmascaramiento de cédula, teléfono y correo según el rol del usuario final; vista anónima para análisis; solo plantillas de huella sintéticas; hashes de contraseña nunca expuestos ni copiados a la bitácora | S08; pytest (enmascaramiento); H16 | Conforme |
| C09 | Auditoría | ISO 27002 8.15; CIS Oracle (auditoría); NIST DE.CM | Acciones sin rastro | *Unified Auditing* con 8 políticas propias y las predefinidas de Oracle; bitácora funcional con valores anteriores y nuevos | S21, S31–S33; [auditoría](11_auditoria.md) | Conforme |
| C10 | Protección de los registros | ISO 27002 8.15; Security Guide (auditoría) | Borrado de huellas | Rastro en `AUDSYS` en tablespace dedicado; bitácora inmutable por trigger; roles operativos sin acceso de escritura; retención de 365 días | S22–S28 | Conforme, con riesgo residual R1 |
| C11 | Respaldo y recuperación | ISO 27002 8.13, 8.14; NIST PR.DS-11, RC.RP | Pérdida de información | `ARCHIVELOG`, RMAN completo/incremental/archivelog, Data Pump, Flashback; recuperación ensayada | S20; [recuperacion.txt](../evidencias/pruebas/recuperacion.txt) | Conforme, con riesgo residual R3 |
| C12 | Integridad | ISO 27002 8.26, 8.28; Security Guide | Operaciones inconsistentes o falseadas | PK, FK, UK, `CHECK`, triggers; cargas inmutables; precios fijados por la base | S29, S30; verificación de datos | Conforme |
| C13 | Endurecimiento de la instancia | ISO 27002 8.9; CIS Oracle (parámetros y `PUBLIC`); NIST PR.PS-01 | Abuso de funciones peligrosas y valores por defecto | Revocado `EXECUTE` a `PUBLIC` en paquetes de red, archivos, SQL dinámico y planificación; `SYSTEM` y `PDBADMIN` bloqueadas; `sql92_security`, sin banner, sin criptografía débil | S15–S18 | Conforme |
| C14 | Endurecimiento de contenedores | CIS Docker; ISO 27002 8.9 | Escape o modificación del contenedor | API y web con raíz de solo lectura, sin capacidades y sin escalada; API sin root; imagen de Oracle fijada por *digest* y resto por versión | H13–H15 | Conforme, con riesgo residual R5 |
| C15 | Gestión de secretos | ISO 27002 5.17, 8.24; NIST PR.AA-01 | Publicación de credenciales | Generación local aleatoria; *secrets* de Docker; `.gitignore`; ninguna clave en código, variables de entorno ni evidencias | H16–H18 | Conforme |
| C16 | Superficie de la interfaz | ISO 27002 8.26; OWASP | Inyección, *clickjacking*, fuga de información | SQL con variables de enlace; CSP y cabeceras de seguridad; límite de 64 KB; documentación de la API deshabilitada; errores internos no se muestran | H08–H11; pytest | Conforme |

## 4. Modelo de cuentas y roles

| Cuenta | Tipo | Rol | Puede | No puede |
|--------|------|-----|-------|----------|
| `COMBUSTIBLE` | Esquema | — | Ser dueño de los objetos | Iniciar sesión |
| `APP_COMBUSTIBLE` | Servicio | `R_APLICACION` | Ejecutar la API PL/SQL y leer vistas | Leer `PERSONA`, escribir en tablas, DDL |
| `DASH_LECTOR` | Servicio | `R_ANALISTA` | Analizar hechos sin identidad | Escribir, ver datos personales |
| `AUD_LECTOR` | Servicio | `R_AUDITOR`, `AUDIT_VIEWER` | Consultar auditoría y bitácora | Modificar o depurar |
| `MON_MONITOR` | Servicio | `R_MONITOREO` | Leer vistas `V$` concretas | Leer datos del negocio |
| `OPE_ESTACION01` | Persona | `R_OPERADOR` | Consultar lo necesario en surtidor | Ver transacciones, fijar contexto |
| `SEC_AUDITADMIN` | Persona | `AUDIT_ADMIN` | Gestionar políticas de auditoría | Leer datos del negocio |
| `DBA_ADMIN` | Persona | `DBA` | Administrar y entrar por *proxy* al esquema | Actuar sin quedar auditado |

La matriz de roles de la aplicación web se aplica dos veces: en la API y de nuevo
en cada paquete (`pkg_contexto.pr_exigir_rol`, `pr_exigir_sucursal`).

| Función | Administrador | Analista | Inspector | Operador |
|---------|:---:|:---:|:---:|:---:|
| Cuentas, maestros, cupos, reglas y precios | ✔ | | | |
| Dashboard, reportes y consulta global | ✔ | ✔ | ✔ | |
| Alertas, anulaciones, inspecciones y auditoría | ✔ | | ✔ | |
| Registrar cargas y recibir despachos | ✔ | | | ✔ (su estación) |
| Mediciones y reclamos | ✔ | | ✔ | ✔ (su estación) |
| Ver cédula y contactos sin enmascarar | ✔ | | ✔ | |

## 5. Riesgos residuales

| Id | Riesgo | Por qué permanece | Mitigación actual | Mejora recomendada |
|----|--------|-------------------|-------------------|--------------------|
| R1 | `DBA_ADMIN` puede desactivar una política de auditoría | El rol `DBA` incluye `AUDIT SYSTEM` | El `NOAUDIT` queda registrado (S27); toda acción del DBA se audita | Sustituir `DBA` por un rol a medida sin privilegios de auditoría; revisar `NOAUDIT` periódicamente |
| R2 | Quien controla el host o Docker obtiene `SYSDBA` | Autenticación por sistema operativo dentro del contenedor | Acceso al servidor restringido a llaves SSH nominales; `SYSDBA` tiene auditoría obligatoria | Enviar el rastro a un colector externo |
| R3 | Datos y respaldos en el mismo disco y sin cifrado en reposo | Un solo servidor; no se configuró TDE ni cifrado de RMAN | Respaldos en volumen separado; acceso restringido | Copia externa cifrada; cifrado de disco del proveedor |
| R4 | Si se comprometiera el proceso del backend, podría fijar el contexto de cualquier usuario | La aplicación usa una cuenta de servicio compartida | Contenedor de solo lectura sin capacidades; dashboard y auditoría usan cuentas de solo lectura; todo queda auditado | Autenticación *proxy* por usuario final o rol de aplicación seguro |
| R5 | `cadvisor` y `node-exporter` montan el sistema de archivos del host | Lo necesitan para medir | Solo lectura, red de monitoreo aislada y perfil opcional | Desactivar el perfil si no se monitorea |
| R6 | El tráfico Oracle Net interno no exige cifrado nativo | El modo *thin* del controlador no lo implementa | No sale de la red interna del host; acceso remoto por SSH | TLS en el listener |
| R7 | La bitácora funcional contiene valores personales | Es necesario para reconstruir cambios | Solo `R_AUDITOR`; nunca hashes ni plantillas | Enmascarar en la vista según rol |
| R8 | Revocación de sesiones y límite por IP en memoria | Diseño de un solo proceso | Vigencia de la cuenta se reconfirma en la base cada minuto | Almacén compartido si se escala |
| R9 | Con la puerta de administración encendida, otros contenedores del host pueden alcanzar el puerto 1530 | Docker permite llegar a puertos publicados desde otras redes | Encendida solo durante la administración; exige credenciales, con bloqueo y auditoría; H19 avisa si quedó abierta | Reglas `DOCKER-USER` en el servidor o VPN de administración |

## 6. Oracle DBSAT

**Estado: no ejecutable por falta de contrato de soporte.** El 8 de diciembre
de 2026 el equipo intentó descargar DBSAT 26.1 desde la página oficial de Oracle.
La descarga se publica en My Oracle Support y, después de crear la cuenta de
Oracle e iniciar sesión, el portal exige registrar un identificador de soporte
(*User group ID*, *Subscription ID* o *Registration key*), que solo se entrega a
clientes con contrato vigente. El equipo no lo tiene, por lo que DBSAT no pudo
ejecutarse.

Las áreas que DBSAT evalúa se cubren con las verificaciones propias del proyecto,
todas conformes (33 pruebas en la base y 19 controles en el servidor):

| Área que revisa DBSAT | Control equivalente | Pruebas |
|---|---|---|
| Cuentas de usuario | C01, C03 | S01, S13–S16 |
| Privilegios y roles | C02, C05 | S02–S12, S24 |
| Control de autorización y acceso fino | C06, C08 | S03–S05, S08–S10; pytest |
| Auditoría | C09, C10 | S21–S28, S31–S33 |
| Protección de datos | C08, C15 | S08; H16–H18 |
| Configuración de la base | C13 | S15–S18 |
| Configuración de red | C07 | S19; H01–H04, H19; [evidencia en la nube](../evidencias/cloud/05_puertos_red.txt) |
| Sistema operativo y contenedores | C14 | H13–H15 |

Cada prueba intenta la acción prohibida y comprueba el rechazo. Las mejoras que
DBSAT podría sugerir y que no aplican a Oracle Free o a un solo nodo figuran en
los riesgos residuales (sección 5).

Procedimiento previsto si en el futuro se obtiene acceso:

1. Descargar y descomprimir DBSAT en una carpeta fuera del repositorio.
2. Con la solución en marcha:
   `dbsat collect dba_admin@//localhost:1530/FREEPDB1 informe_comb`
3. `dbsat report informe_comb`
4. Revisar los hallazgos; copiar a `evidencias/seguridad/dbsat/` solo un resumen
   **sin** nombres de equipo, rutas ni otros datos sensibles.
5. Para cada hallazgo, anotar si se corrige, se acepta (con motivo) o no aplica.

## 7. Operación segura

* Rotar las contraseñas de servicio al menos una vez al año y las de personas
  según el perfil.
* Revisar semanalmente intentos fallidos, denegaciones y `NOAUDIT`
  (módulo *Auditoría*).
* Aplicar actualizaciones de las imágenes y volver a ejecutar las pruebas.
* Borrar `secrets/claves_iniciales.csv` una vez entregadas las claves.
