# Despliegue en la nube, acceso remoto y costos

Estado de este documento: la arquitectura y los guiones están preparados y
probados localmente (configuración de Compose validada). La **contratación del
servidor y la ejecución en la nube las debe realizar el equipo**, porque
requieren una cuenta propia y un medio de pago. La tabla de evidencias del
final indica qué capturar una vez desplegado.

## 1. Arquitectura en la nube

```
 Internet
    │  80/443 (TLS)                     22 (SSH, solo llaves)
    ▼                                        ▼
┌──────────────────────── Servidor Ubuntu LTS ─────────────────────────┐
│  tbd-web (Caddy, TLS) ──► tbd-api (FastAPI) ──► tbd-oracle (1521)    │
│        red_web                     red_bd                            │
│                                                                      │
│  Solo en 127.0.0.1 (túnel SSH): Grafana 3300 · Prometheus 9095 ·     │
│  Oracle 1530 (únicamente con la puerta de administración encendida)  │
│  Volúmenes: oradata · respaldos · prometheus · grafana · certificados│
└──────────────────────────────────────────────────────────────────────┘
```

La base de datos **no se expone a Internet**: el puerto del listener solo está
publicado en la interfaz local del servidor y, además, `sqlnet.ora` rechaza
nodos ajenos a la red interna de Docker.

## 2. Recursos necesarios

| Recurso | Mínimo | Recomendado | Motivo |
|---|---|---|---|
| vCPU / OCPU | 2 | 4 | Oracle Free usa como máximo 2 hilos de CPU; el resto atiende aplicación y monitoreo |
| Memoria RAM | 8 GB | 12 GB | Contenedor Oracle limitado a 4 GB, más aplicación (~0,3 GB) y monitoreo (~0,8 GB) |
| Disco | 60 GB | 100 GB | Imágenes (~12 GB), datafiles, área de recuperación (hasta 15 GB) y respaldos |
| Sistema operativo | Ubuntu 22.04 LTS | Ubuntu 24.04 LTS | Soportado por `preparar_servidor.sh` |

La imagen base de Oracle está fijada por un *digest* multiplataforma
(`linux/amd64` y `linux/arm64`).

## 3. Opciones y estimación de costo

Precios de lista consultados en diciembre de 2026; **verifíquelos en la
calculadora del proveedor antes de contratar** y guarde la captura como
evidencia.

| Opción | Recursos | Costo estimado por mes | Observaciones |
|---|---|---|---|
| A. Oracle Cloud *Always Free* (Ampere A1, ARM) | 2 OCPU, 12 GB, hasta 200 GB de bloque, 10 TB de salida | USD 0 | Límite vigente según la [documentación oficial](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm). Oracle puede reclamar instancias inactivas (CPU, red y memoria por debajo del 20 % durante 7 días) y la disponibilidad de A1 varía por región |
| B. DigitalOcean *Basic* 8 GB | 4 vCPU, 8 GB, 160 GB SSD | ≈ USD 48 | [Precios oficiales](https://www.digitalocean.com/pricing/droplets) |
| C. Azure `Standard_B2ms` (East US) + disco de 128 GB | 2 vCPU, 8 GB | ≈ USD 61 (cómputo) + ≈ USD 10 (disco) | Apagar (*deallocate*) fuera de horario reduce el cómputo; ver [referencia de precio](https://cloudprice.net/vm/Standard_B2ms) |

Estimación para el periodo del proyecto (opción B encendida 6 semanas):
48 × 1,5 ≈ **USD 72**. Con la opción A el costo de cómputo es USD 0.

Control de gasto (obligatorio configurar antes de desplegar):

1. Crear un presupuesto mensual en el proveedor con alertas al 50 %, 80 % y 100 %.
2. Etiquetar los recursos (`proyecto=tbd-combustible`).
3. Al terminar la evaluación: respaldar, descargar el respaldo y **eliminar**
   instancia, discos e IP reservada (apagar no siempre detiene el cobro).

## 4. Procedimiento

### 4.1 Crear el servidor

1. Crear la instancia Ubuntu LTS con los recursos de la sección 2 y **su llave SSH pública**.
2. En el grupo de seguridad / lista de seguridad permitir de entrada solo:
   `22/tcp` (idealmente restringido a las IP del equipo), `80/tcp`, `443/tcp` y `443/udp`.
3. Reservar una IP pública fija.
4. Dominio: usar uno propio con un registro `A` a la IP, o un nombre automático
   como `203-0-113-10.sslip.io` (reemplazando por la IP), que permite emitir el
   certificado TLS sin comprar dominio.

### 4.2 Preparar y desplegar

```bash
ssh ubuntu@<IP>
git clone <URL-del-repositorio> tbd-combustible && cd tbd-combustible
sudo bash scripts/nube/preparar_servidor.sh
exit                                   # volver a entrar para usar docker
ssh ubuntu@<IP> && cd tbd-combustible
bash scripts/nube/desplegar.sh <dominio>
```

`desplegar.sh` genera secretos nuevos en el propio servidor, construye las
imágenes, instala la base completa (estructura, lógica, datos sintéticos,
seguridad y auditoría), levanta aplicación y monitoreo y programa los respaldos.

En una instancia ARM, el firewall de la imagen de Oracle Cloud trae reglas
`iptables` propias: si 80/443 no responden, revise `sudo iptables -L INPUT -n`.

### 4.3 Entregar las claves

`secrets/claves_iniciales.csv` contiene contraseñas **temporales** (la
aplicación obliga a cambiarlas en el primer ingreso). Entregue cada una por un
canal privado y borre el archivo. Nunca lo suba al repositorio.

## 5. Conectividad remota segura

La base no publica puertos. Para administrarla, primero encienda la puerta de
administración **en el servidor** (y apáguela al terminar):

```bash
docker compose --profile admin up -d acceso-bd     # abre 127.0.0.1:1530
docker compose --profile admin rm -sf acceso-bd    # lo cierra
```

Desde la computadora de un integrante:

```bash
ssh -N -L 1530:127.0.0.1:1530 -L 3300:127.0.0.1:3300 -L 9095:127.0.0.1:9095 usuario@<IP>
```

| Servicio | Dirección local mientras el túnel está abierto |
|---|---|
| Oracle (SQL Developer / SQLcl) | `localhost:1530`, servicio `FREEPDB1` |
| Grafana | http://localhost:3300 |
| Prometheus | http://localhost:9095 |

El listener solo admite la red interna de la base y el propio contenedor. La red
`red_bd` es interna y la única entrada administrativa es la puerta descrita
arriba (ver [06_docker_arquitectura.md](06_docker_arquitectura.md#6-redes-y-puertos)).

## 6. Acceso colaborativo

Cada integrante usa **su propia cuenta** (nunca compartida):

```bash
# en el servidor
sudo bash scripts/nube/crear_integrante.sh ana   ana.pub              # solo túneles
sudo bash scripts/nube/crear_integrante.sh luis  luis.pub --operador  # administra el servidor
```

En la aplicación, cada integrante recibe un usuario propio con el rol que le
corresponde (módulo *Usuarios*), de modo que la auditoría identifica quién hizo
cada operación.

## 7. Persistencia y disponibilidad

* Todos los datos están en volúmenes de Docker; `restart: unless-stopped`
  levanta los contenedores tras un reinicio del servidor.
* Prueba: `bash scripts/probar_persistencia.sh` (destruye y recrea el
  contenedor de Oracle y compara las 23 tablas) y luego `sudo reboot`.
* Respaldos programados por `scripts/nube/programar_respaldos.sh`
  (RPO ≤ 4 horas). Copie periódicamente el volumen de respaldos fuera del
  servidor: un respaldo en el mismo disco no protege contra la pérdida del disco.

```bash
docker cp tbd-oracle:/opt/oracle/backup ./respaldo-externo
```

* Durante la evaluación: no apagar la instancia, vigilar el tablero de Grafana
  y revisar `docker compose ps`.

## 8. Operación diaria

| Acción | Orden (en el servidor, dentro del repositorio) |
|---|---|
| Estado | `docker compose ps` |
| Detener todo (conserva datos) | `docker compose down` |
| Iniciar | `docker compose up -d` |
| Actualizar tras `git pull` | `bash scripts/nube/desplegar.sh <dominio>` |
| Registros | `docker compose logs --tail 100 backend` |

> **Nunca** ejecute `docker compose down -v`: la opción `-v` borra los volúmenes
> y con ellos la base de datos.

## 9. Evidencias a recolectar tras el despliegue

| N.º | Demostración exigida | Evidencia sugerida | Estado |
|---|---|---|---|
| 1 | Servidor operativo | Captura de la consola del proveedor con la instancia *Running* | Conforme: [ev01](../evidencias/cloud/ev01_instancia_running.png), [IP fija](../evidencias/cloud/ev01b_ip_elastica.png) |
| 2 | SO y recursos | Salida de `lsb_release -a; nproc; free -h; df -h` | Conforme: [02_so_recursos.txt](../evidencias/cloud/02_so_recursos.txt) |
| 3 | Docker funcionando | `docker version` y `docker compose ps` | Conforme: [03_docker.txt](../evidencias/cloud/03_docker.txt) |
| 4 | Oracle desplegado | `docker compose exec oracle sqlplus / as sysdba` → `select banner_full from v$version;` | Conforme: [04_oracle.txt](../evidencias/cloud/04_oracle.txt) |
| 5 | Conectividad remota segura | Túnel SSH + SQL Developer conectado; `nmap -p 1521,1530 <IP>` mostrando puertos cerrados, también con la puerta de administración encendida | Conforme con la puerta de administración apagada: [05_puertos_red.txt](../evidencias/cloud/05_puertos_red.txt), [reglas](../evidencias/cloud/ev05_reglas_entrada.png) |
| 6 | Aplicación desde Internet | Navegador en `https://<dominio>` desde otra red | Conforme: [web](../evidencias/cloud/ev06_aplicacion_web.png), [celular](../evidencias/cloud/ev06b_aplicacion_celular.png) |
| 7 | Persistencia | Salida de `probar_persistencia.sh` en el servidor y tras `reboot` | Conforme: [07a](../evidencias/cloud/07a_persistencia_recrear.txt), [07b](../evidencias/cloud/07b_persistencia_reinicio.txt) |
| 8 | Acceso colaborativo | `last` / `journalctl -u ssh` con los usuarios de los integrantes | Pendiente |
| 9 | Disponibilidad | Gráfica de Grafana/Prometheus del periodo de evaluación | Parcial: [ev09](../evidencias/cloud/ev09_grafana.png) (repetir al final de la evaluación) |
| 10 | Costo | Captura de la facturación y del presupuesto con alertas | Conforme: [ev10](../evidencias/cloud/ev10_presupuesto.png) |

Guarde las capturas en `evidencias/cloud/` **tapando IP privadas de los
integrantes, identificadores de cuenta y datos de pago**.
