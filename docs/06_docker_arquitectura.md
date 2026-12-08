# Arquitectura Docker y Oracle Database

Entregable 8 (sección 3.3 del enunciado). Los pasos de instalación están en el
[manual técnico](14_manual_tecnico.md) y el despliegue en la nube en
[09_despliegue_cloud.md](09_despliegue_cloud.md).

## 1. Arquitectura física

```mermaid
flowchart TB
    U([Navegador]) -->|"127.0.0.1:8088 · nube: 80/443 TLS"| WEB
    DBA([DBA]) -.->|"127.0.0.1:1530 bajo demanda · nube: túnel SSH"| ADM
    OBS([Observador]) -->|"127.0.0.1:3300 · 9095"| GRA

    subgraph HOST["Host Docker (equipo local o servidor Ubuntu)"]
        subgraph RW["red_web 10.89.20.0/24"]
            WEB["tbd-web<br/>Caddy 2.10"]
        end
        API["tbd-api<br/>FastAPI · uid 10001"]
        ADM["tbd-acceso-bd<br/>perfil admin"]
        subgraph RB["red_bd 10.89.10.0/24 · interna"]
            ORA[("tbd-oracle · 10.89.10.10<br/>Oracle AI Database 26ai Free<br/>PDB FREEPDB1")]
            EXP["tbd-exportador-oracle"]
        end
        subgraph RM["red_monitoreo 10.89.30.0/24"]
            PRO["tbd-prometheus"]
            GRA["tbd-grafana"]
            NOD["tbd-node-exporter"]
            CAD["tbd-cadvisor"]
        end
        V1[/"volumen oradata<br/>datafiles, redo, FRA"/]
        V2[/"volumen respaldos<br/>RMAN, Data Pump, registros"/]
        V3[/"volúmenes prometheus, grafana, caddy"/]
    end

    WEB -->|/api| API
    API -->|1521| ORA
    ADM -.->|1521| ORA
    EXP -->|1521| ORA
    PRO --> EXP
    PRO --> NOD
    PRO --> CAD
    GRA --> PRO
    ORA --- V1
    ORA --- V2
    PRO --- V3
```

`tbd-api` pertenece a `red_web` y `red_bd`: es el único puente entre el proxy y
la base. El exportador pertenece a `red_bd` y `red_monitoreo`. La base no publica
puertos; `tbd-acceso-bd` (en `red_admin` y `red_bd`) existe solo mientras un
administrador necesita conectarse desde el host.

## 2. Arquitectura lógica

```mermaid
flowchart TB
    subgraph P["Presentación"]
        FE["Interfaz web (HTML, CSS, JavaScript sin dependencias)"]
    end
    subgraph A["API (FastAPI)"]
        R["api/: rutas, validación de entrada, roles"]
        S["servicios/: autenticación, periodos, dashboard"]
        Q["repositorios/: SQL parametrizado y llamadas PL/SQL"]
    end
    subgraph B["Oracle · esquema COMBUSTIBLE"]
        V["Vistas protegidas y materializadas"]
        K["Paquetes PL/SQL (casos de uso)"]
        T["Triggers y restricciones (integridad y bitácora)"]
        D[("23 tablas")]
        UA["Unified Auditing"]
    end
    FE -->|"JSON sobre HTTP · cookie de sesión"| R --> S --> Q
    Q -->|app_combustible: operar| K
    Q -->|dash_lector: solo lectura| V
    Q -->|aud_lector: auditoría| UA
    K --> T --> D
    V --> D
```

| Capa | Decide | No decide |
|------|--------|-----------|
| Presentación | Cómo se muestra | Permisos ni reglas |
| API | Quién entra, qué ruta, formato | Reglas de negocio |
| Base | Qué es válido, quién puede, qué queda registrado | Presentación |

## 3. Instalación y configuración de Docker

| Entorno | Procedimiento |
|---------|---------------|
| Windows 10/11 | Instalar Docker Desktop con el motor WSL 2; asignar al menos 8 GB de memoria |
| Ubuntu 22.04/24.04 | `sudo bash scripts/nube/preparar_servidor.sh` (repositorio oficial de Docker, firewall, SSH) |

Requisitos: Docker Engine 24 o posterior con el complemento Compose v2.24 o
posterior, y 25 GB libres como mínimo.

## 4. Contenedores

| Contenedor | Imagen | Función | Memoria máx. | Endurecimiento |
|------------|--------|---------|-------------:|----------------|
| `tbd-oracle` | Propia sobre `database/free` fijada por *digest* | Base de datos | 4 GB | Usuario `oracle`, `no-new-privileges` |
| `tbd-api` | Propia sobre `python:3.12-slim` | API REST | 512 MB | Raíz de solo lectura, sin capacidades, usuario sin privilegios |
| `tbd-web` | `caddy:2.10-alpine` | Proxy y archivos estáticos | 128 MB | Raíz de solo lectura, solo `NET_BIND_SERVICE` |
| `tbd-exportador-oracle` | `database/observability-exporter:2.0.2` | Métricas de Oracle | 256 MB | Sin capacidades |
| `tbd-prometheus` | `prom/prometheus:v3.5.0` | Series de tiempo y reglas de alerta | 512 MB | Sin capacidades |
| `tbd-grafana` | `grafana/grafana:12.1.0` | Tableros | 512 MB | Sin acceso anónimo |
| `tbd-node-exporter` | `prom/node-exporter:v1.9.1` | CPU, memoria, disco y red del host | 128 MB | Raíz del host en solo lectura |
| `tbd-cadvisor` | `cadvisor:0.55.1` | Métricas por contenedor | 256 MB | Montajes en solo lectura |
| `tbd-acceso-bd` | `caddy:2.10-alpine` (solo `nc`) | Puerta de administración a la base | 64 MB | Raíz de solo lectura, sin capacidades, usuario sin privilegios |

Del exportador a cAdvisor pertenecen al perfil `monitoreo` y `tbd-acceso-bd` al
perfil `admin`. Los demás y los de monitoreo reinician automáticamente
(`unless-stopped`); la puerta de administración no. Todos rotan sus registros
(3 × 10 MB).

## 5. Configuración de Oracle

* Imagen derivada ([docker/oracle/Dockerfile](../docker/oracle/Dockerfile)): añade
  el punto de montaje de respaldos, el guion de arranque de red y los guiones
  operativos. No contiene contraseñas.
* `db/00_admin/`: tablespaces `TS_COMB_DATOS`, `TS_COMB_IDX` y de auditoría;
  perfiles y cuentas; modo `ARCHIVELOG`; área de recuperación rápida (15 GB) y
  papelera habilitada.
* `sqlnet.ora`: solo admite conexiones desde la subred `red_bd` y el propio
  contenedor.
* Zona horaria `America/La_Paz`.

## 6. Redes y puertos

| Puerto en el host | Servicio | Interfaz local | En la nube |
|------------------:|----------|----------------|------------|
| 8088 | Interfaz web | `127.0.0.1` | Se sustituye por 80/443 públicos con TLS |
| 1530 | Puerta de administración a Oracle (solo cuando se enciende) | `127.0.0.1` | `127.0.0.1` (túnel SSH) |
| 3300 | Grafana | `127.0.0.1` | `127.0.0.1` (túnel SSH) |
| 9095 | Prometheus | `127.0.0.1` | `127.0.0.1` (túnel SSH) |

| Red | Subred | Miembros | Observación |
|-----|--------|----------|-------------|
| `red_bd` | 10.89.10.0/24 | Oracle, API, exportador | Interna (`internal: true`): sin rutas hacia o desde fuera |
| `red_web` | 10.89.20.0/24 | Proxy web, API | |
| `red_monitoreo` | 10.89.30.0/24 | Prometheus, Grafana, exportadores | |
| `red_admin` | 10.89.40.0/24 | Puerta de administración | Existe solo con el perfil `admin` |

**Por qué Oracle no publica puertos.** Al probar la segmentación se comprobó que
Docker permite alcanzar un puerto publicado desde otras redes de contenedores, y
que esas conexiones llegan a la base con la dirección de la puerta de enlace de
`red_bd`, por lo que la lista de nodos invitados las aceptaba. Con el puerto
publicado, el proxy web y Grafana podían abrir sesión de red con el listener. La
solución es no publicarlo y abrirlo solo cuando hace falta:

```bash
docker compose --profile admin up -d acceso-bd     # abre 127.0.0.1:1530
docker compose --profile admin rm -sf acceso-bd    # lo cierra
```

La segmentación se comprueba con `scripts/verificar_seguridad_host.sh` (H02–H04 y
H19): el backend alcanza el listener; el proxy web y Grafana **no**.

Comunicación entre componentes: el backend usa `python-oracledb` en modo *thin*
con el descriptor `oracle-bd:1521/FREEPDB1` y tres *pools* de conexiones, uno por
cuenta (`app_combustible`, `dash_lector`, `aud_lector`).

## 7. Persistencia

| Volumen | Contenido |
|---------|-----------|
| `tbd-combustible-oradata` | Datafiles, redo, control files, área de recuperación |
| `tbd-combustible-respaldos` | Respaldos RMAN y Data Pump y registros de operación |
| `tbd-combustible-prometheus`, `-grafana` | Métricas y configuración de Grafana |
| `tbd-combustible-caddy-datos`, `-config` | Certificados TLS |

Prueba: `bash scripts/probar_persistencia.sh` detiene el backend, cuenta las 23
tablas, **destruye y vuelve a crear** el contenedor de Oracle y compara.
Evidencia: [../evidencias/pruebas/persistencia.txt](../evidencias/pruebas/persistencia.txt).

## 8. Variables de entorno y configuración segura

* Las variables **no sensibles** van en `.env` (plantilla: [.env.example](../.env.example)).
* Las contraseñas y la clave de firma de sesiones se generan con
  `scripts/generar_secretos.sh` en `./secrets` (excluido de Git) y se entregan como
  *secrets* de Compose en `/run/secrets`. No aparecen en variables de entorno, en
  la línea de órdenes ni en las imágenes.

## 9. Inicio, detención y recuperación de servicios

| Acción | Orden |
|--------|-------|
| Iniciar base y aplicación | `docker compose up -d` |
| Iniciar con monitoreo | `docker compose --profile monitoreo up -d` |
| Estado y salud | `docker compose --profile monitoreo ps` |
| Registros | `docker compose logs --tail 100 <servicio>` |
| Reiniciar un servicio | `docker compose restart <servicio>` |
| Detener sin perder datos | `docker compose --profile monitoreo down` |
| Parada ordenada de Oracle antes de apagar el equipo | `docker compose stop oracle` |

> `docker compose down -v` **borra los volúmenes**, es decir, la base y sus respaldos.

| Si… | Entonces |
|-----|----------|
| Un contenedor cae | Docker lo reinicia; la API reintenta la conexión al arrancar |
| El equipo se reinicia | Los contenedores arrancan con el motor de Docker |
| Oracle no abre | Revisar `docker compose logs oracle`; restaurar con RMAN (sección 10) |

## 10. Respaldo y recuperación

| Tipo | Orden (dentro de `docker compose exec oracle …`) | Protege contra | Frecuencia en la nube |
|------|----------------------------------------------------|----------------|------------------------|
| Físico completo (RMAN nivel 0) + validación | `/opt/proyecto/bin/respaldo_rman.sh completo` | Pérdida de archivos o de la base | Domingo 02:00 |
| Incremental (nivel 1) | `… respaldo_rman.sh incremental` | Ídem, más rápido | Lunes a sábado |
| Archivelogs | `… respaldo_rman.sh archivelog` | Acota la pérdida de datos | Cada 4 horas |
| Lógico (Data Pump) | `/opt/proyecto/bin/respaldo_logico.sh --retener 7` | Errores de usuario, copia portable | Diario 03:00 |

Las tareas se programan con `scripts/nube/programar_respaldos.sh`. **RPO** ≤ 4
horas ante pérdida del volumen de datos (siempre que sobreviva el de respaldos);
casi nulo ante errores lógicos dentro de la retención de *undo* y redo.

| Incidente | Recuperación | Ensayada en |
|-----------|--------------|-------------|
| `UPDATE` erróneo | Flashback Query (`AS OF`) | R2 |
| `DELETE` masivo | `FLASHBACK TABLE … TO SCN` | R3 |
| `DROP TABLE` | `FLASHBACK TABLE … TO BEFORE DROP` | R4 |
| Pérdida de un datafile | RMAN `RESTORE` / `RECOVER` del tablespace | R5 |
| Pérdida de datos de aplicación | Data Pump a un esquema `COMB_REC` y reposición selectiva | R1 |
| Pérdida de la base | `/opt/proyecto/bin/restaurar_completo.sh --confirmar` | [restauracion_completa.txt](../evidencias/pruebas/restauracion_completa.txt) |

Ensayo completo y repetible:
`docker compose exec oracle /opt/proyecto/bin/prueba_recuperacion.sh`
([resultado](../evidencias/pruebas/recuperacion.txt)).

**Límite conocido.** En el equipo local y en una sola instancia de nube, los
respaldos comparten disco físico con los datos. Para sobrevivir a la pérdida del
disco hay que copiarlos fuera (`docker cp tbd-oracle:/opt/oracle/backup <destino>`
o sincronizarlos a un almacenamiento de objetos).

## 11. Consideraciones de Oracle Database Free

| Límite | Efecto en el diseño |
|--------|---------------------|
| 2 hilos de CPU y 2 GB de memoria de instancia | Vistas materializadas e índices medidos para el dashboard |
| 12 GB de datos de usuario | Suficiente: el conjunto de prueba ocupa una fracción |
| Sin Data Guard | Disponibilidad basada en reinicio automático y recuperación |
| Sin *Diagnostics* / *Tuning Pack* | Monitoreo con vistas `V$`, no con AWR/ASH |
