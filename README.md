# Sistema inteligente de control y análisis del abastecimiento de combustibles

Proyecto final de **Taller de Base de Datos** (UMSS, II-2026). Diseña, implementa
y administra sobre **Oracle AI Database 26ai Free** un sistema que registra el
abastecimiento de combustibles en Bolivia, controla cupos subvencionados, detecta
comportamientos irregulares, audita las operaciones y presenta indicadores de
gestión.

**Grupo 4:** Novillo Becerras Miguel Angel · Felipe Ochoa Esthefani ·
Vallejos Medrano Thalia.

> **Datos:** todos son sintéticos y ficticios. No hay datos personales reales ni
> huellas biométricas reales. Ninguna contraseña forma parte del repositorio.

## Qué incluye

| Área | Contenido |
|------|-----------|
| Modelo de datos | 23 tablas ([DBML](db/modelo/control_combustible_v2.dbml)), verificadas contra la base instalada |
| Programación en la base | Paquetes, funciones, procedimientos, triggers, vistas y vistas materializadas |
| Datos sintéticos | Generador reproducible: más de 1.300 personas, 1.650 vehículos, 30 estaciones y unas 75.000 cargas en siete meses |
| Aplicación | API (FastAPI) e interfaz web con cuatro roles |
| Dashboard | 18 indicadores en seis secciones |
| Seguridad | Mínimo privilegio, auditoría unificada y bitácora inmutable, endurecimiento con pruebas verificables |
| Operación | Docker Compose, respaldo RMAN y Data Pump, recuperación ensayada, Prometheus y Grafana |

## Inicio rápido

Requisitos: Docker con Compose v2.24 o posterior, 8 GB de memoria y 25 GB de
disco libres, y Bash (en Windows, Git Bash).

```bash
export MSYS_NO_PATHCONV=1                         # solo Git Bash
cp .env.example .env
bash scripts/generar_secretos.sh                  # contraseñas aleatorias en ./secrets

docker compose up -d --build --wait oracle
docker compose exec oracle bash /opt/proyecto/db/instalar.sh --reconstruir

docker compose up -d --build backend web
docker compose exec -T backend python -m app.herramientas.inicializar_claves > secrets/claves_iniciales.csv
docker compose --profile monitoreo up -d
```

* Aplicación: http://127.0.0.1:8088 (usuarios y claves temporales en
  `secrets/claves_iniciales.csv`).
* Grafana: http://127.0.0.1:3300 (`admin`; clave en `secrets/grafana_admin`).
* La base **no publica puertos**. Para SQL Developer:
  `docker compose --profile admin up -d acceso-bd` y, al terminar,
  `docker compose --profile admin rm -sf acceso-bd`.

Detalle en el [manual técnico](docs/14_manual_tecnico.md) y el
[manual de usuario](docs/15_manual_usuario.md).

## Entregables

| N.º | Entregable | Ubicación |
|----:|------------|-----------|
| 1 | Relevamiento y especificación de requerimientos | [docs/01_requerimientos.md](docs/01_requerimientos.md) |
| 2 | Diseño de base de datos | [docs/02_diseno_base_datos.md](docs/02_diseno_base_datos.md) |
| 3 | Modelos E-R, lógico y físico | [conceptual](docs/diagramas/modelo_conceptual.md) · [lógico](docs/diagramas/modelo_logico.md) · [físico](docs/diagramas/modelo_fisico.md) |
| 4 | Diccionario de datos | [docs/04_diccionario_datos.md](docs/04_diccionario_datos.md) |
| 5 | Scripts de creación | [db/00_admin](db/00_admin) · [db/01_estructura](db/01_estructura) · [db/instalar.sh](db/instalar.sh) |
| 6 | Generación y carga de datos | [db/03_datos](db/03_datos) · [descripción](docs/07_datos_sinteticos.md) |
| 7 | Código PL/SQL | [db/02_logica](db/02_logica) · [descripción](docs/05_sql_plsql.md) |
| 8 | Arquitectura Docker | [docs/06_docker_arquitectura.md](docs/06_docker_arquitectura.md) · [docker-compose.yml](docker-compose.yml) · [docker/](docker) |
| 9 | Despliegue Cloud y costos | [docs/09_despliegue_cloud.md](docs/09_despliegue_cloud.md) · [scripts/nube](scripts/nube) — **ver «Pendiente»** |
| 10 | Aplicación gráfica | [backend/](backend) · [frontend/](frontend) · [capturas](evidencias/interfaz) |
| 11 | Dashboard gerencial | [docs/08_aplicacion_y_dashboard.md](docs/08_aplicacion_y_dashboard.md) |
| 12 | Matriz de seguridad y hardening | [docs/10_seguridad.md](docs/10_seguridad.md) · [evidencias/seguridad](evidencias/seguridad) |
| 13 | Auditoría | [docs/11_auditoria.md](docs/11_auditoria.md) · [evidencias/auditoria](evidencias/auditoria) |
| 14 | Monitoreo y optimización | [evidencias/monitoreo](evidencias/monitoreo) · [evidencias/rendimiento](evidencias/rendimiento) |
| 15 | Informe de pruebas | [pruebas de integridad](db/pruebas/integridad.sql) · [evidencias/pruebas](evidencias/pruebas) |
| 16 | Manual técnico | [docs/14_manual_tecnico.md](docs/14_manual_tecnico.md) |
| 17 | Manual de usuario | [docs/15_manual_usuario.md](docs/15_manual_usuario.md) |
| 18 | Repositorio GitHub | <https://github.com/miguelangelno/control-combustible-bolivia> |

## Pendiente del equipo

Estas tareas requieren cuentas, pagos o autoría personal y **no están hechas**:

- [x] Desplegar en la nube (AWS EC2, <https://18-224-196-32.sslip.io>) y
      recolectar las evidencias de [09_despliegue_cloud.md](docs/09_despliegue_cloud.md)
      en [evidencias/cloud](evidencias/cloud). Falta la evidencia 8 (cuenta SSH
      de cada integrante) y el comprobante del gasto de comprobación.
- [x] Publicar el proyecto en GitHub.
- [ ] Cada integrante contribuye con su propia cuenta
      ([CONTRIBUTING.md](CONTRIBUTING.md)).
- [x] Oracle DBSAT: no ejecutable sin contrato de soporte de Oracle; sus áreas se
      cubren con las pruebas propias ([10_seguridad.md](docs/10_seguridad.md#6-oracle-dbsat)).
- [ ] Preparar la defensa individual con
      [02_desafios_defensa.sql](db/consultas/02_desafios_defensa.sql).

## Estructura

```
backend/      API (FastAPI) y pruebas automatizadas
frontend/     Interfaz web sin dependencias externas
db/           Instalador, SQL y PL/SQL, datos, seguridad, consultas y pruebas
docker/       Imagen de Oracle, proxy web y monitoreo
scripts/      Secretos, verificaciones, generadores y despliegue en la nube
docs/         Documentación y diagramas
evidencias/   Resultados de las pruebas e imágenes
```

## Seguridad

No suba nunca `.env`, `secrets/`, respaldos ni registros. Antes de publicar,
ejecute `bash scripts/verificar_seguridad_host.sh`: el control H16 busca las
contraseñas vigentes en todos los archivos del repositorio.
