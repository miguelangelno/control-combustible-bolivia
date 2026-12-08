# SQL avanzado y programación PL/SQL

Entregable 7 (sección 3.9 del enunciado) y guía para la defensa (sección 7).

## 1. Organización del código

| Archivo en `db/02_logica/` | Contenido |
|----------------------------|-----------|
| `01_pkg_contexto_auditoria.sql` | `pkg_contexto` (identidad y rol del usuario final), `pkg_auditoria` (bitácora) |
| `02_funciones.sql` | Funciones de negocio |
| `03_vistas.sql` | Vistas convencionales |
| `04_pkg_alertas.sql` | Motor de detección y seguimiento de alertas |
| `05_triggers.sql` | Triggers de validación, estados e inmutabilidad |
| `05b_triggers_auditoria.sql` | Un trigger de bitácora por tabla auditada |
| `06_vistas_materializadas.sql` | Agregados diarios |
| `07_pkg_cargas.sql` | Cotización, carga, anulación, despacho y medición |
| `08_pkg_gestion.sql` | Datos maestros, cupos, reglas, precios, reclamos e inspecciones |
| `09_pkg_seguridad.sql` | Cuentas de la aplicación y autenticación |
| `10_pkg_reportes.sql` | Reportes analíticos con `SYS_REFCURSOR` |
| `11_jobs.sql` | Tareas `DBMS_SCHEDULER` |

La lista completa de objetos y su estado está en el
[diccionario de datos](04_diccionario_datos.md#paquetes-funciones-y-procedimientos).

## 2. Capacidades exigidas y dónde se usan

| Capacidad | Dónde verla | Para qué sirve ahí |
|-----------|-------------|--------------------|
| Consultas simples y complejas | `backend/app/repositorios/` | Toda la interfaz |
| `JOIN` de múltiples tablas | `v_transaccion_detalle`, `v_balance_tanque` | Carga → surtidor → estación → localidad; huella → persona |
| Subconsultas | `v_balance_tanque`, desafío D5 | Agregar entradas y salidas por separado |
| Agregación, `GROUP BY` y `HAVING` | Reglas de concentración, desafíos D2 | Personas con demasiados vehículos |
| Funciones analíticas | `pkg_alertas` (`LAG … OVER w`), `v_medicion_diferencia`, desafío D3 (`RANGE BETWEEN`) | Desplazamientos imposibles, acumulados en 24 h, variaciones |
| Vistas | `03_vistas.sql` (20) | Superficie de lectura y enmascaramiento |
| Vistas materializadas | `mv_ventas_diarias`, `mv_consumo_diario_vehiculo` | Dashboard sin recorrer 75 000 cargas por gráfico |
| Funciones almacenadas | `02_funciones.sql` | Consumo, precio, saldo, distancia, severidad |
| Procedimientos y paquetes | `07`–`10` | Casos de uso transaccionales |
| Triggers | 40 en total | Validación, cupo, inmutabilidad, bitácora |
| Bloques PL/SQL | `db/consultas/`, `db/pruebas/` | Demostraciones y pruebas |
| Manejo de excepciones | `RAISE_APPLICATION_ERROR` con códigos `-20xxx`, `NO_DATA_FOUND`, `DUP_VAL_ON_INDEX` | Mensajes de negocio en español, traducidos a HTTP por la API |
| Secuencias | Columnas `GENERATED ALWAYS AS IDENTITY` | Identificadores asignados por la base |
| Control de transacciones | `SAVEPOINT`, `COMMIT`, `ROLLBACK TO`, `SELECT … FOR UPDATE`, transacción autónoma en la bitácora de intentos | Carga atómica; el intento rechazado queda registrado aunque la operación se revierta |
| Restricciones de integridad | `01_estructura/02_tablas.sql` | Ver [diseño](02_diseno_base_datos.md#6-claves-e-integridad) |

## 3. Los diez ejemplos del enunciado

Se ejecutan sobre los datos reales sin dejar cambios:

```bash
docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh 01_ejemplos_plsql.sql
```

Salida obtenida: [../evidencias/pruebas/ejemplos_plsql.txt](../evidencias/pruebas/ejemplos_plsql.txt).

| N.º | Ejemplo pedido | Objeto implementado | Necesidad real que atiende |
|----:|----------------|---------------------|----------------------------|
| 1 | Consumo acumulado de un vehículo | `fn_consumo_acumulado` | Base de los límites por periodo |
| 2 | Analizar el historial | `pkg_reportes.pr_analizar_historial` | Ficha de investigación de un vehículo |
| 3 | Alertas por exceso de consumo | `pkg_alertas.pr_ejecutar_analisis` (regla `CONSUMO_EXCESIVO`) | Detectar acopio |
| 4 | Trigger de modificaciones | `trg_aud_*` | Saber quién cambió qué y desde dónde |
| 5 | Diferencia esperado/real | `fn_diferencia_consumo`, `fn_indice_consumo` | Priorizar desviaciones en litros y en proporción |
| 6 | Consumo por propietario | `v_consumo_propietario` | Concentración de combustible |
| 7 | Diferencias volumétricas | `v_balance_tanque`, `v_medicion_diferencia` | Faltantes y desvíos |
| 8 | Reportes estadísticos | `pkg_reportes.pr_reporte_estadistico` | Gestión y comparación entre periodos |
| 9 | Impedir operaciones inconsistentes | `trg_carga_validar`, `trg_carga_inmutable`, `CHECK`, `FK`, `UNIQUE` | Que ningún canal pueda falsear los hechos |
| 10 | Clasificar alertas | `fn_clasificar_severidad`, `fn_nivel_riesgo_vehiculo` | Ordenar el trabajo del fiscalizador |

### 3.1 Criterios de clasificación

`fn_clasificar_severidad(valor, umbral)` usa la razón valor/umbral:
≥ 2,5 `CRITICA` · ≥ 1,7 `ALTA` · ≥ 1,2 `MEDIA` · resto `BAJA`.

`fn_nivel_riesgo_vehiculo` suma las alertas no descartadas de los últimos 90
días (crítica 8, alta 4, media 2, baja 1): ≥ 12 `ALTO` · ≥ 4 `MEDIO` · > 0
`BAJO` · 0 `SIN_RIESGO`.

## 4. Motor de alertas

| Tipo | Regla | Cuándo se evalúa | Técnica |
|------|-------|------------------|---------|
| `UBICACION_IMPOSIBLE` | `VELOCIDAD_MAX_KMH` | Al cargar | `LAG` por vehículo y distancia entre coordenadas |
| `FRECUENCIA_EXCEDIDA` | `MAX_CARGAS_PERIODO`, `VENTANA_HORAS_FRECUENCIA` | Al cargar | Ventana temporal |
| `EXCEDE_CAPACIDAD_TANQUE` | `MAX_TANQUES_24H` y rechazo > 110 % | Al cargar | Acumulado frente a capacidad |
| `USO_BIDON_SOSPECHOSO` | `MAX_LITROS_BIDON_SEMANA` | Al cargar | Suma semanal por persona |
| `CONCENTRACION_PROPIETARIO` | `MAX_VEHICULOS_PERSONA_SEMANA` | Al cargar | `COUNT(DISTINCT)` semanal |
| `CONSUMO_EXCESIVO` | `UMBRAL_EXCESO_CONSUMO_PCT` | Periódica (mensual) | Real frente a esperado |
| `DIFERENCIA_VOLUMETRICA` | `UMBRAL_DIFERENCIA_VOLUMETRICA_PCT` | Al medir y periódica | Variación no explicada entre mediciones |
| `VENTAS_INUSUALES_ESTACION` | `UMBRAL_VENTAS_INUSUALES_PCT`, `MIN_LITROS_VENTAS_INUSUALES` | Periódica | Promedio móvil de 28 días |

El análisis es **idempotente**: antes de insertar comprueba que no exista una
alerta del mismo tipo y sujeto en la ventana.

## 5. Transacción central: registrar una carga

```
SAVEPOINT
  exigir rol (ADMIN u OPERADOR) y estación del operador
  bloquear el tanque (SELECT … FOR UPDATE)
  identificar huella y vehículo
  si litros > 110 % del tanque → registrar RECHAZADA + alerta → COMMIT
  si litros > saldo            → error (nada queda registrado)
  repartir cupo: subvencionados / internacionales y motivo
  INSERT en transaccion_carga  → trigger valida, fija precios y monto
                               → trigger actualiza el cupo
                               → trigger escribe la bitácora
  si es bidón → INSERT en carga_bidon
  evaluar reglas → alertas
COMMIT          (ante cualquier error: ROLLBACK TO SAVEPOINT)
```

## 6. Guía de estudio para la defensa

[`db/consultas/02_desafios_defensa.sql`](../db/consultas/02_desafios_defensa.sql)
resuelve los diez desafíos de la sección 7, con los parámetros que el docente
podría cambiar declarados al principio (`DEFINE`). Salida:
[../evidencias/pruebas/desafios_defensa.txt](../evidencias/pruebas/desafios_defensa.txt).

| Desafío | Idea que hay que saber explicar | Error frecuente |
|---------|----------------------------------|-----------------|
| D1 Diez vehículos con más consumo | `GROUP BY` + `ORDER BY` + `FETCH FIRST` | Contar cargas rechazadas o anuladas |
| D2 Propietarios con > 3 vehículos en una semana | `TRUNC(fecha,'IW')`, `COUNT(DISTINCT)`, `HAVING` | Confundir propietario (`vehiculo.id_persona`) con quien pone la huella |
| D3 Acumulado > 2 tanques en 24 h | `SUM() OVER (PARTITION BY … RANGE BETWEEN INTERVAL …)` | Usar ventana de filas en vez de tiempo |
| D4 Esperado vs real por cilindrada | Agregar las cargas antes de unir | Multiplicar el esperado por cada carga |
| D5 Balance por estación | Dos subconsultas agregadas (entradas y salidas) | Unir despachos con cargas y multiplicar filas |
| D6 Procedimiento de alertas | Parámetros, `SQL%ROWCOUNT`, no duplicar | Hacer `COMMIT` dentro y quitar el control al que llama |
| D7 Trigger de auditoría | `:OLD`, `:NEW`, `UPDATING`/`DELETING` | Usar `UPDATING` dentro de una sentencia SQL |
| D8 ¿Quién modificó? | Bitácora funcional + `unified_audit_trail` | Confundir la cuenta de base con el usuario final |
| D9 Consulta costosa | Plan, predicados de acceso y de filtro | Aplicar funciones a la columna o comparar `TIMESTAMP` con `SYSTIMESTAMP` |
| D10 Cambiar una regla | Cerrar vigencia e insertar versión nueva | Sobrescribir el valor y perder la historia |

### 6.1 Sesión interactiva

```bash
docker compose exec oracle bash /opt/proyecto/db/consultas/ejecutar.sh
```

Abre SQL*Plus como dueño del esquema sin mostrar la contraseña.

### 6.2 Cómo practicar

Cambie los `DEFINE` (periodo, número de vehículos, múltiplo del tanque, umbral) y
**reescriba** cada consulta sin mirar la solución. El examen es individual: la
guía sirve para entender, no para memorizar.
