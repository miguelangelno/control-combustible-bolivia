# Manual técnico de instalación, despliegue y operación

Entregable 16. Para la nube, vea además [09_despliegue_cloud.md](09_despliegue_cloud.md).

## 1. Requisitos

| Recurso | Mínimo |
|---------|--------|
| Sistema | Windows 10/11 con Docker Desktop (WSL 2) o Linux con Docker Engine |
| Docker Compose | v2.24 o posterior |
| Memoria libre para Docker | 6 GB (8 GB con monitoreo) |
| Disco libre | 25 GB |
| Consola | Bash. En Windows use **Git Bash**: PowerShell 5 altera la codificación al redirigir salidas a un archivo |
| Opcional (pruebas y generadores) | Python 3.12 |

En Git Bash, ejecute una vez por sesión `export MSYS_NO_PATHCONV=1` para que no
reescriba las rutas internas de los contenedores.

## 2. Estructura del repositorio

```
backend/        API (FastAPI) y pruebas
frontend/       Interfaz web
db/             Guiones SQL y PL/SQL (00 a 05), modelo, consultas y pruebas
docker/         Imagen de Oracle, proxy web y monitoreo
scripts/        Secretos, verificaciones, generadores y nube
docs/           Documentación
evidencias/     Resultados de las pruebas
secrets/        Se genera localmente. Nunca se versiona
```

## 3. Instalación local desde cero

```bash
git clone <URL-del-repositorio> tbd-combustible
cd tbd-combustible
export MSYS_NO_PATHCONV=1                       # solo Git Bash

cp .env.example .env                            # 1. variables no sensibles
bash scripts/generar_secretos.sh                # 2. contraseñas aleatorias en ./secrets

docker compose up -d --build --wait oracle      # 3. base (la primera descarga tarda)
docker compose exec oracle bash /opt/proyecto/db/instalar.sh --reconstruir   # 4. estructura, datos y seguridad

docker compose up -d --build backend web        # 5. aplicación
docker compose exec -T backend python -m app.herramientas.inicializar_claves \
    > secrets/claves_iniciales.csv              # 6. claves temporales de la aplicación

docker compose --profile monitoreo up -d        # 7. monitoreo
```

El paso 4 debe terminar con `INSTALACIÓN COMPLETADA` y las dos verificaciones
conformes (datos y modelo). Registro: `/opt/oracle/backup/logs/` dentro del
contenedor.

| Servicio | Dirección | Credenciales |
|----------|-----------|--------------|
| Aplicación | http://127.0.0.1:8088 | `secrets/claves_iniciales.csv` (cambio obligatorio) |
| Grafana | http://127.0.0.1:3300 | `admin` y el contenido de `secrets/grafana_admin` |
| Prometheus | http://127.0.0.1:9095 | — (solo local) |
| Oracle (con la puerta abierta) | `127.0.0.1:1530/FREEPDB1` | `secrets/cuentas_bd.env` |

Si un puerto está ocupado, cámbielo en `.env`.

La base **no publica puertos**. Para conectarse desde el host (SQL Developer,
pruebas de la API, generador de documentación) abra la puerta de administración y
ciérrela al terminar:

```bash
docker compose --profile admin up -d acceso-bd     # abrir
docker compose --profile admin rm -sf acceso-bd    # cerrar
```

## 4. Verificación posterior

| Qué | Orden |
|-----|-------|
| Salud | `docker compose --profile monitoreo ps` y `curl http://127.0.0.1:8088/api/salud` |
| Seguridad en la base (33) | `docker compose exec oracle bash /opt/proyecto/db/pruebas/seguridad.sh` |
| Seguridad desde el host (19) | `bash scripts/verificar_seguridad_host.sh` |
| Auditoría | `docker compose exec oracle bash /opt/proyecto/db/pruebas/auditoria.sh` |
| Rendimiento | `docker compose exec -T -e NLS_LANG=AMERICAN_AMERICA.AL32UTF8 oracle sqlplus -s -L / as sysdba @/opt/proyecto/db/pruebas/rendimiento.sql` |
| Persistencia | `bash scripts/probar_persistencia.sh` |
| Recuperación | `docker compose exec oracle /opt/proyecto/bin/prueba_recuperacion.sh` |
| API (54, con la puerta abierta) | `cd backend && python -m venv .venv && . .venv/Scripts/activate && pip install -r requirements-dev.txt && python -m pytest -q` |

En Linux el entorno virtual se activa con `. .venv/bin/activate`. Las pruebas de
la API registran datos: reconstruya la base después si necesita el estado limpio.

## 5. Operación diaria

| Acción | Orden |
|--------|-------|
| Iniciar | `docker compose --profile monitoreo up -d` |
| Detener (conserva datos) | `docker compose --profile monitoreo --profile admin down` |
| Registros | `docker compose logs --tail 100 backend` |
| Consola SQL como dueño del esquema | `docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh` |
| Consola SQL como SYSDBA | `docker compose exec oracle sqlplus / as sysdba` y `ALTER SESSION SET CONTAINER=FREEPDB1;` |
| Conexión desde SQL Developer | Abrir la puerta de administración; usuario `dba_admin[combustible]`, host `127.0.0.1`, puerto `1530`, servicio `FREEPDB1` |

> **Nunca** use `docker compose down -v` sobre un entorno con información: borra
> los volúmenes.

## 6. Respaldo

```bash
docker compose exec oracle /opt/proyecto/bin/respaldo_rman.sh completo
docker compose exec oracle /opt/proyecto/bin/respaldo_rman.sh incremental
docker compose exec oracle /opt/proyecto/bin/respaldo_rman.sh archivelog
docker compose exec oracle /opt/proyecto/bin/respaldo_logico.sh --retener 7
docker cp tbd-oracle:/opt/oracle/backup ./respaldo-externo     # copia fuera del contenedor
```

La carpeta copiada contiene datos de la base: guárdela fuera del repositorio.

## 7. Recuperación

Elija el método menos invasivo que resuelva el incidente. Antes, anote la hora
del error y detenga la aplicación: `docker compose stop backend`.

### 7.1 Datos modificados o borrados hace poco (Flashback)

```sql
-- Ver cómo estaban hace 15 minutos
SELECT * FROM vehiculo AS OF TIMESTAMP (SYSTIMESTAMP - INTERVAL '15' MINUTE) WHERE id_vehiculo = 10;
-- Devolver una tabla a ese momento
ALTER TABLE medicion_tanque ENABLE ROW MOVEMENT;
FLASHBACK TABLE medicion_tanque TO TIMESTAMP (SYSTIMESTAMP - INTERVAL '15' MINUTE);
ALTER TABLE medicion_tanque DISABLE ROW MOVEMENT;
-- Tabla eliminada
FLASHBACK TABLE nombre_tabla TO BEFORE DROP;
```

La ventana depende del *undo* disponible: actúe pronto.

### 7.2 Desde un respaldo lógico, sin tocar producción

```bash
docker compose exec oracle /opt/proyecto/bin/restaurar_logico.sh          # importa en COMB_REC
```

```sql
-- Ejemplo: reponer los colores de vehículos alterados por error
MERGE INTO combustible.vehiculo v
USING comb_rec.vehiculo r ON (v.id_vehiculo = r.id_vehiculo)
 WHEN MATCHED THEN UPDATE SET v.color = r.color
      WHERE DECODE(v.color, r.color, 0, 1) = 1;
```

Los valores corregidos pasan por los triggers y quedan en la bitácora. La
reposición de **filas borradas** requiere más cuidado (columnas de identidad,
claves foráneas y validaciones): prefiera Flashback o la restauración completa.
Al terminar: `restaurar_logico.sh --eliminar`.

### 7.3 Archivo de datos perdido o dañado (RMAN)

```
RMAN> ALTER TABLESPACE ts_comb_datos OFFLINE IMMEDIATE;   -- conectado a FREEPDB1
RMAN> RESTORE TABLESPACE FREEPDB1:ts_comb_datos;
RMAN> RECOVER TABLESPACE FREEPDB1:ts_comb_datos;
RMAN> ALTER TABLESPACE ts_comb_datos ONLINE;
```

El procedimiento completo, automatizado sobre un tablespace de ensayo, está en
`docker/oracle/bin/prueba_recuperacion.sh` (escenario R5).

### 7.4 Pérdida de la base

```bash
docker compose stop backend
docker compose exec oracle /opt/proyecto/bin/restaurar_completo.sh --confirmar
docker compose up -d backend
```

### 7.5 Último recurso

Reconstruir desde los guiones (`instalar.sh --reconstruir`) recrea la base con
datos sintéticos; **no** recupera operaciones registradas.

## 8. Rotación de contraseñas de servicio

1. Conectado como `dba_admin`: `ALTER USER app_combustible IDENTIFIED BY "<nueva>";`
2. Actualizar `secrets/pwd_app` (y la línea correspondiente de `secrets/cuentas_bd.env`).
3. `docker compose up -d --force-recreate backend`.

Igual para `dash_lector` (`pwd_dash`), `aud_lector` (`pwd_aud`) y `mon_monitor`
(`pwd_mon` y `exportador_oracle.yaml`; recrear `exportador-oracle`).

`scripts/generar_secretos.sh --forzar` regenera **todo** y solo debe usarse antes
de una instalación sobre volúmenes nuevos.

## 9. Documentación generada

| Documento | Generador |
|-----------|-----------|
| Diccionario y diagramas | `python scripts/generar_documentacion_modelo.py` (requiere `oracledb` y la puerta abierta) |
| Verificación modelo ↔ base | `python scripts/generar_verificacion_modelo.py` |
| Tableros de Grafana | `python scripts/generar_tableros_grafana.py` |

## 10. Solución de problemas

| Síntoma | Causa probable | Acción |
|---------|----------------|--------|
| Oracle no llega a *healthy* | Poca memoria o disco | `docker compose logs oracle`; ampliar recursos de Docker |
| Conexión rechazada en `127.0.0.1:1530` | Puerta de administración cerrada | `docker compose --profile admin up -d acceso-bd` |
| `ORA-12537` o conexión cerrada al conectar | Cliente fuera de las redes admitidas | Usar la puerta de administración |
| La API responde 503 | La base aún no abrió | Esperar; revisar `docker compose ps` |
| `ORA-28000` | Cuenta bloqueada por intentos fallidos | Esperar 15 minutos o `ALTER USER … ACCOUNT UNLOCK` |
| `ORA-28001` | Contraseña caducada | `ALTER USER … IDENTIFIED BY …` y actualizar el secreto |
| Grafana sin datos de Oracle | Exportador sin credencial vigente | `docker compose logs exportador-oracle`; recrearlo |
| Fechas desfasadas | Zona horaria | Revisar `TZ` en `.env` |
| Error de ruta en Git Bash | Conversión de rutas | `export MSYS_NO_PATHCONV=1` |
| El acceso a la web pide clave y no la hay | Cuentas sin inicializar | Paso 6 de la instalación |

## 11. Desinstalación

```bash
docker compose --profile monitoreo down        # conserva los datos
docker compose --profile monitoreo down -v     # ELIMINA también base y respaldos
```
