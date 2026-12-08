# Relevamiento y especificación de requerimientos

Sistema inteligente para el control y análisis del abastecimiento de combustibles
en Bolivia · Taller de Base de Datos · Entregable 1 (sección 3.1 del enunciado)

> Todos los datos que usa el sistema son **sintéticos**. Estaciones, empresas,
> personas, placas, precios y umbrales son valores de simulación y no
> representan a ninguna entidad real.

## 1. Descripción y delimitación del problema

El control del abastecimiento de carburantes se apoya en operaciones aisladas:
cada despacho se registra por separado y nadie relaciona sistemáticamente quién
carga, para qué vehículo, en qué estación, cuánto había consumido antes y si el
combustible que salió de la estación coincide con el que entró. Eso deja sin
detectar el acopio, las cargas repetitivas, la reventa, el contrabando, las
diferencias de volumen y la adulteración, y limita la fiscalización a revisiones
posteriores y manuales.

### 1.1 Dentro del alcance

* Registro de personas, huellas (plantillas sintéticas), vehículos y su identificación por placa.
* Estaciones, surtidores, tanques, despachos desde plantas de YPFB y mediciones físicas.
* Registro de cargas en vehículo y en bidón, con reparto entre litros
  subvencionados y a precio internacional según cupo, titularidad y reglas vigentes.
* Detección automática de ocho tipos de comportamiento irregular y su seguimiento.
* Reclamos de calidad por estación y lote, e inspecciones de la ANH.
* Reportes, dashboard gerencial, seguridad, auditoría, monitoreo, respaldo y despliegue.

### 1.2 Fuera del alcance

* Integración con lectores biométricos o RFID físicos (la identificación se simula
  con la cédula y el dedo registrado).
* Integración con sistemas reales de YPFB, ANH, RUAT o SEGIP.
* Facturación fiscal y cobro.
* Imágenes de huellas: solo se guarda una plantilla sintética cifrada.

## 2. Necesidades identificadas

| Id | Necesidad | Situación de la problemática que la origina |
|----|-----------|---------------------------------------------|
| N1 | Relacionar personas, propietarios, vehículos, estaciones y cargas en un solo modelo | Control basado en operaciones individuales |
| N2 | Detectar acumulación de combustible y cargas repetitivas | Acopio, cargas repetitivas |
| N3 | Identificar patrones de reventa y desvío (bidones, múltiples vehículos, desplazamientos imposibles) | Reventa ilegal, contrabando |
| N4 | Controlar la coherencia entre lo recibido, lo vendido y lo medido | Inconsistencias en volúmenes despachados |
| N5 | Rastrear la calidad por estación y lote | Adulteración de carburantes |
| N6 | Conservar la historia de cada operación sin alteraciones | Deficiencias de trazabilidad |
| N7 | Dar a los fiscalizadores alertas priorizadas, seguimiento e indicadores | Fiscalización limitada |
| N8 | Proteger los datos personales y el acceso al sistema | Información sensible de ciudadanos |
| N9 | Mantener el servicio operativo y recuperable | Operación continua en estaciones |

## 3. Objetivos

**Objetivo general.** Diseñar, implementar y desplegar un sistema de información
sobre Oracle Database, Docker y servicios Cloud que gestione el abastecimiento de
combustibles, aplique controles de seguridad, identifique comportamientos
irregulares y entregue información estratégica mediante SQL, PL/SQL y
visualización.

**Objetivos específicos.**

1. Modelar en tercera forma normal las entidades del abastecimiento y su subsidio (N1).
2. Aplicar las reglas de negocio dentro de la base, de modo que ningún canal pueda saltárselas (N2, N3, N6).
3. Generar alertas automáticas con severidad y ciclo de seguimiento (N2–N4, N7).
4. Calcular balances volumétricos y autonomía por tanque (N4, N9).
5. Relacionar reclamos con despachos y lotes (N5).
6. Auditar la actividad en el motor y en una bitácora funcional protegida (N6, N8).
7. Aplicar mínimo privilegio, enmascaramiento y endurecimiento de la base (N8).
8. Garantizar persistencia, respaldo, recuperación y monitoreo (N9).
9. Presentar 18 indicadores analíticos filtrables para la toma de decisiones (N7).

## 4. Actores

| Actor | Tipo | Responsabilidad | Alcance de datos |
|-------|------|-----------------|------------------|
| Administrador (`ADMIN`) | Usuario de la aplicación | Datos maestros, cuentas, cupos, reglas y precios | Total |
| Analista (`ANALISTA`) | Usuario de la aplicación | Dashboard, reportes y consultas | Global, personas enmascaradas |
| Inspector ANH (`INSPECTOR_ANH`) | Usuario de la aplicación | Alertas, anulaciones, inspecciones, reclamos y auditoría | Global, con datos personales |
| Operador de estación (`OPERADOR_ESTACION`) | Usuario de la aplicación | Cargas, recepción de despachos, mediciones y reclamos | Solo su estación |
| Persona que abastece | Externo (sin cuenta) | Se identifica con cédula y huella en el surtidor | — |
| DBA | Administrador de base | Instalación, respaldo, recuperación, rendimiento | Motor Oracle |
| Administrador de auditoría (`sec_auditadmin`) | Administrador de base | Políticas de auditoría (separado de la operación) | Auditoría |
| Planta YPFB | Externo | Origen de los despachos | — |
| Motor de alertas (`DBMS_SCHEDULER`) | Proceso interno | Análisis periódico y refresco de vistas materializadas | Interno |

## 5. Requerimientos funcionales

| Id | Requerimiento | Necesidad | Prioridad |
|----|---------------|-----------|-----------|
| RF01 | Autenticar usuarios con usuario y contraseña, bloquear tras intentos fallidos y obligar a cambiar la clave temporal | N8 | Alta |
| RF02 | Administrar cuentas, roles y estación asignada | N8 | Alta |
| RF03 | Registrar y actualizar personas y sus huellas | N1, N8 | Alta |
| RF04 | Registrar y actualizar vehículos (modelo, propietario, placa, RFID, chasis) | N1 | Alta |
| RF05 | Asignar, generar por mes, suspender y dar de baja cupos subvencionados | N1, N2 | Alta |
| RF06 | Administrar estaciones, surtidores, tanques y plantas | N1, N4 | Media |
| RF07 | Cotizar una carga antes de registrarla (reparto y precio) | N1 | Media |
| RF08 | Registrar cargas en vehículo o bidón validando surtidor, combustible, huella, saldo y capacidad | N1, N2, N6 | Alta |
| RF09 | Anular una carga con motivo, sin borrar ni alterar el hecho original | N6 | Alta |
| RF10 | Registrar la recepción de despachos con lote y cisterna | N4, N5 | Alta |
| RF11 | Registrar mediciones físicas y compararlas con el saldo estimado | N4 | Alta |
| RF12 | Detectar automáticamente irregularidades al cargar, al medir y en un análisis periódico | N2, N3, N4 | Alta |
| RF13 | Consultar alertas, asignar revisor y cambiar su estado exigiendo resolución al cerrar | N7 | Alta |
| RF14 | Registrar reclamos de calidad ligados a estación, lote y vehículo, y seguir su estado | N5 | Media |
| RF15 | Registrar inspecciones de la ANH y su resultado | N5, N7 | Media |
| RF16 | Consultar el historial de consumo de un vehículo y compararlo con lo esperado | N1, N2 | Alta |
| RF17 | Emitir reportes estadísticos y de alertas por periodo | N7 | Media |
| RF18 | Mostrar un dashboard con 18 indicadores y filtros por fecha, estación, vehículo y categoría | N7 | Alta |
| RF19 | Versionar reglas de negocio y precios sin modificar código ni perder la historia | N2, N6 | Media |
| RF20 | Consultar la auditoría del motor, la bitácora funcional y los accesos | N6, N8 | Alta |

## 6. Requerimientos no funcionales

| Id | Categoría | Requerimiento | Necesidad |
|----|-----------|---------------|-----------|
| RNF01 | Tecnología | Oracle Database Free en contenedor Docker como único motor | N9 |
| RNF02 | Integridad | Las reglas críticas se aplican en la base (restricciones, triggers, paquetes) | N6 |
| RNF03 | Seguridad | Contraseñas de aplicación con hash y sal; secretos fuera del repositorio | N8 |
| RNF04 | Seguridad | La base no se expone a Internet; puertos administrativos solo en `127.0.0.1` | N8 |
| RNF05 | Privacidad | Cédula, teléfono y correo enmascarados para quien no los necesita | N8 |
| RNF06 | Rendimiento | Consultas operativas habituales en menos de 2 s con el volumen de prueba | N7 |
| RNF07 | Volumen | ≥ 1.000 personas, ≥ 1.500 vehículos, ≥ 20 estaciones, ≥ 50.000 cargas, ≥ 6 meses | N1 |
| RNF08 | Disponibilidad | Reinicio automático de contenedores y datos persistentes en volúmenes | N9 |
| RNF09 | Recuperabilidad | RPO ≤ 4 h en el despliegue; recuperación probada y documentada | N9 |
| RNF10 | Mantenibilidad | Separación en capas: presentación, API, servicios, repositorios y base | N1 |
| RNF11 | Reproducibilidad | La base se reconstruye y repuebla desde cero con un solo guion | N9 |
| RNF12 | Observabilidad | Métricas de infraestructura y de Oracle visibles en tableros | N9 |
| RNF13 | Usabilidad | Interfaz web en español, mensajes de error comprensibles y adaptable a móvil | N7 |

## 7. Reglas de negocio

Los valores se guardan en `regla_negocio` con vigencia, por lo que cambiarlos no
requiere tocar código.

| Id | Regla | Código / valor inicial | Se aplica en | Necesidad |
|----|-------|------------------------|--------------|-----------|
| RN01 | Cada vehículo tiene un cupo mensual subvencionado según combustible | `LITROS_SUBVENCION`: gasolina 250 L, diésel 900 L, GNV 400 m³ | `pkg_cargas`, trigger | N2 |
| RN02 | Solo el titular de la subvención accede al precio subvencionado | — | `trg_carga_validar` | N3 |
| RN03 | Un titular subvenciona como máximo 3 vehículos | `MAX_VEHICULOS_SUBVENCIONADOS` = 3 | `pkg_cargas` | N3 |
| RN04 | Lo que excede el cupo se cobra a precio internacional, con motivo | — | `pkg_cargas`, `CHECK` | N2 |
| RN05 | El combustible en bidón se vende a precio internacional | — | `trg_carga_validar` | N3 |
| RN06 | El combustible del surtidor debe coincidir con el del vehículo | — | `trg_carga_validar` | N6 |
| RN07 | Un pedido mayor al 110 % de la capacidad del tanque se rechaza y genera alerta | — | `pkg_cargas` | N2 |
| RN08 | No se vende más de lo que el saldo del tanque permite | — | `pkg_cargas` | N4 |
| RN09 | Más de 3 cargas en 24 h generan alerta de frecuencia | `MAX_CARGAS_PERIODO` = 3, `VENTANA_HORAS_FRECUENCIA` = 24 | `pkg_alertas` | N2 |
| RN10 | Acumular más de 2 tanques en 24 h genera alerta | `MAX_TANQUES_24H` = 2 | `pkg_alertas` | N2 |
| RN11 | Cargar en estaciones incompatibles con el tiempo transcurrido genera alerta | `VELOCIDAD_MAX_KMH` = 120 | `pkg_alertas` | N3 |
| RN12 | Superar 120 L en bidón en 7 días genera alerta | `MAX_LITROS_BIDON_SEMANA` = 120 | `pkg_alertas` | N3 |
| RN13 | Cargar en más de 3 vehículos en una semana genera alerta de concentración | `MAX_VEHICULOS_PERSONA_SEMANA` = 3 | `pkg_alertas` | N3 |
| RN14 | Consumir en un mes más del 50 % sobre lo esperado genera alerta | `UMBRAL_EXCESO_CONSUMO_PCT` = 50 (antes 60) | `pkg_alertas` | N2 |
| RN15 | Una variación no explicada mayor al 1 % de la capacidad del tanque genera alerta | `UMBRAL_DIFERENCIA_VOLUMETRICA_PCT` = 1 | `pkg_alertas` | N4 |
| RN16 | Un día con ventas 80 % sobre el promedio de 28 días (y al menos 400 L más) genera alerta | `UMBRAL_VENTAS_INUSUALES_PCT` = 80, `MIN_LITROS_VENTAS_INUSUALES` = 400 | `pkg_alertas` | N4 |
| RN17 | Una carga registrada no se modifica ni se borra; solo se anula con motivo | — | `trg_carga_inmutable`, `pkg_cargas` | N6 |
| RN18 | Precios y montos los calcula el sistema, nunca el cliente | — | `trg_carga_validar` | N6 |
| RN19 | Una alerta cerrada no se reabre ni se borra; cerrarla exige resolución | — | `trg_alerta_estado`, `trg_alerta_no_borrar` | N6, N7 |
| RN20 | No pueden coexistir dos versiones activas solapadas de una regla o un precio | — | `trg_regla_vigencia`, `trg_precio_vigencia` | N6 |
| RN21 | La bitácora de auditoría no admite actualización ni borrado | — | `trg_auditoria_inmutable`, privilegios | N6, N8 |

## 8. Restricciones operativas y tecnológicas

* Modelo de datos fijado en 23 tablas (`db/modelo/control_combustible_v2.dbml`);
  la implementación puede añadir vistas, vistas materializadas e índices, pero no
  modifica las tablas.
* Oracle Database Free: hasta 2 hilos de CPU, 2 GB de memoria de instancia y 12 GB
  de datos de usuario. No incluye Data Guard ni las opciones *Diagnostics* y
  *Tuning Pack*; el monitoreo usa vistas dinámicas (`V$`).
* Un solo nodo: no hay alta disponibilidad con conmutación automática.
* El presupuesto de nube es mínimo; la arquitectura debe caber en una instancia pequeña.
* No se publican credenciales, claves, configuraciones sensibles ni datos personales reales.
* El operador de estación necesita conectividad con el servidor para registrar cargas.

## 9. Casos de uso

```mermaid
flowchart LR
    OP([Operador de estación])
    IN([Inspector ANH])
    AN([Analista])
    AD([Administrador])
    JOB([Programador de tareas])

    OP --> CU01[CU01 Registrar carga]
    OP --> CU02[CU02 Recibir despacho]
    OP --> CU03[CU03 Medir tanque]
    OP --> CU04[CU04 Registrar reclamo]
    IN --> CU05[CU05 Gestionar alertas]
    IN --> CU06[CU06 Anular carga]
    IN --> CU07[CU07 Inspeccionar estación]
    IN --> CU10[CU10 Consultar auditoría]
    AN --> CU08[CU08 Consultar dashboard y reportes]
    IN --> CU08
    AD --> CU08
    AD --> CU09[CU09 Administrar maestros, cupos, reglas y cuentas]
    AD --> CU10
    JOB --> CU11[CU11 Ejecutar análisis periódico]
    CU01 -. genera .-> CU05
    CU03 -. genera .-> CU05
    CU11 -. genera .-> CU05
```

### CU01 Registrar una carga

| Campo | Contenido |
|-------|-----------|
| Actor | Operador de estación (o administrador) |
| Precondiciones | Sesión activa; surtidor y estación activos; persona con huella activa |
| Flujo principal | 1) Elige surtidor. 2) Ingresa cédula, placa y litros. 3) Cotiza y ve el reparto. 4) Confirma. 5) El sistema valida, bloquea el tanque, registra la carga, actualiza el cupo, evalúa reglas y confirma la transacción |
| Alternativos | A1: sin placa → carga en bidón. A2: litros > 110 % del tanque → carga `RECHAZADA` y alerta. A3: combustible distinto, saldo insuficiente o huella inactiva → se rechaza con mensaje y no se registra |
| Postcondiciones | Carga persistida, auditada y evaluada; cupo actualizado |

### CU05 Gestionar alertas

| Campo | Contenido |
|-------|-----------|
| Actor | Inspector ANH o administrador |
| Flujo principal | 1) Filtra alertas por estado, tipo, severidad y fecha. 2) Abre el detalle con la carga y la regla incumplida. 3) Asigna revisor (`EN_REVISION`). 4) Cierra como `ATENDIDA` o `DESCARTADA` indicando la resolución |
| Alternativos | Intentar reabrir o borrar una alerta cerrada es rechazado por la base |
| Postcondiciones | Estado, revisor, fecha y resolución quedan registrados en la bitácora |

### Resumen de los demás casos

| Id | Caso | Resultado esperado |
|----|------|--------------------|
| CU02 | Recibir despacho | Aumenta el saldo estimado; queda el lote para trazabilidad |
| CU03 | Medir tanque | Se compara con el saldo estimado y, si excede la tolerancia, se alerta |
| CU04 | Registrar reclamo | Reclamo `ABIERTO` ligado a estación y, si se conoce, a despacho y vehículo |
| CU06 | Anular carga | Estado `ANULADA` con motivo; se devuelve el cupo; el hecho se conserva |
| CU07 | Inspeccionar estación | Resultado `CONFORME`, `OBSERVADA` o `PRECINTADA` |
| CU08 | Dashboard y reportes | Indicadores calculados en Oracle según filtros |
| CU09 | Administración | Cambios controlados por paquetes PL/SQL y auditados |
| CU10 | Auditoría | Quién, cuándo, qué objeto y qué operación |
| CU11 | Análisis periódico | Alertas de consumo, volumen y ventas sin duplicados |

## 10. Escenarios de operación

| Id | Escenario | Comportamiento esperado | Se demuestra en |
|----|-----------|-------------------------|-----------------|
| E01 | Carga normal del titular dentro del cupo | Precio subvencionado, sin alertas | Pruebas de API; interfaz |
| E02 | Carga que supera el cupo disponible | Reparto subvencionado/internacional, motivo `CUPO_AGOTADO` | Pruebas de API |
| E03 | Carga por alguien que no es titular | Todo a precio internacional, `NO_ES_TITULAR` | Datos sintéticos y paquete |
| E04 | Cuarta carga del vehículo en 24 h | Aprobada con alerta `FRECUENCIA_EXCEDIDA` | Datos sintéticos |
| E05 | Mismo vehículo en dos departamentos en una hora | Alerta `UBICACION_IMPOSIBLE` con distancia y minutos | Datos sintéticos |
| E06 | Pedido mayor que el tanque | `RECHAZADA` + `EXCEDE_CAPACIDAD_TANQUE` | Pruebas de API |
| E07 | Compras repetidas en bidón | Alerta `USO_BIDON_SOSPECHOSO` | Datos sintéticos |
| E08 | Faltante en un tanque | Alerta `DIFERENCIA_VOLUMETRICA` | Datos sintéticos |
| E09 | Estación que dispara sus ventas | Alerta `VENTAS_INUSUALES_ESTACION` | Datos sintéticos |
| E10 | Operador intenta ver otra estación | Rechazado por la API y por la base | `db/pruebas`, pytest |
| E11 | Credenciales erróneas repetidas | Bloqueo temporal y registro de auditoría | Pruebas de seguridad |
| E12 | Caída o recreación del contenedor Oracle | Los datos se conservan | `scripts/probar_persistencia.sh` |
| E13 | Borrado accidental de filas o tabla | Recuperación con Flashback o Data Pump | `prueba_recuperacion.sh` |
| E14 | Pérdida de un archivo de datos | Restauración con RMAN | `prueba_recuperacion.sh` |

## 11. Requerimientos de seguridad, auditoría y disponibilidad

| Id | Requerimiento | Necesidad |
|----|---------------|-----------|
| RS01 | Cuentas diferenciadas por responsabilidad; el propietario del esquema no inicia sesión directamente | N8 |
| RS02 | Roles con mínimo privilegio; la cuenta de la aplicación no accede a tablas sensibles sin vista | N8 |
| RS03 | Política de contraseñas, bloqueo y caducidad en la base y en la aplicación | N8 |
| RS04 | Sesión web con cookie `HttpOnly`, `SameSite`, protección CSRF y expiración | N8 |
| RS05 | Listener restringido a la red interna; puertos solo locales; TLS en la nube | N8 |
| RA01 | Auditar sesiones, fallos de autenticación, DML crítico, DDL, usuarios, privilegios, actividad administrativa y lectura sensible | N6 |
| RA02 | Identificar quién, cuándo, qué objeto y qué operación, incluido el usuario final de la aplicación | N6 |
| RA03 | Los usuarios operativos no pueden alterar ni borrar la auditoría | N6, N8 |
| RD01 | Reinicio automático y verificación de salud de los servicios | N9 |
| RD02 | Respaldo lógico diario y físico semanal/incremental, con archivelogs cada 4 h en el despliegue | N9 |
| RD03 | Procedimiento de recuperación ensayado | N9 |

El detalle de la implementación está en [10_seguridad.md](10_seguridad.md),
[11_auditoria.md](11_auditoria.md) y [06_docker_arquitectura.md](06_docker_arquitectura.md).

## 12. Criterios de aceptación

| Requerimiento | Criterio de aceptación verificable |
|---------------|-------------------------------------|
| RF01 | Con clave errónea responde 401; tras superar el máximo la cuenta queda bloqueada; con clave temporal solo permite cambiarla |
| RF05, RN01 | `litros_consumidos` nunca supera `litros_asignados` |
| RF08, RN06–RN08 | Un combustible distinto, un saldo insuficiente o una huella inactiva impiden la carga; no queda ningún registro parcial |
| RF09, RN17 | `UPDATE` de litros o `DELETE` sobre `transaccion_carga` devuelve error de la base |
| RF12 | Los casos anómalos sembrados por el generador producen su alerta; repetir el análisis no duplica |
| RF13, RN19 | No se puede cerrar sin resolución ni reabrir |
| RF18 | 18 indicadores calculados sobre los datos almacenados y sensibles a los filtros |
| RF20, RA02 | Cada evento generado en la prueba de auditoría aparece con usuario, hora, objeto y operación |
| RNF07 | La verificación de datos muestra volúmenes iguales o superiores a los mínimos |
| RNF04 | Ningún puerto publicado fuera de `127.0.0.1` en local; en la nube solo 22, 80 y 443 |
| RNF09, RD03 | La prueba de recuperación termina con todos los escenarios conformes |
| RNF11 | `db/instalar.sh --reconstruir` termina sin errores y la verificación del modelo es conforme |

Los resultados obtenidos están en [informe final, sección 6](../Informe_Final_TBD_Combustibles.docx).

## 13. Trazabilidad necesidad → solución → evidencia

| Necesidad | Requerimientos | Componentes | Evidencia |
|-----------|----------------|-------------|-----------|
| N1 | RF03–RF08, RF16 | Modelo de 23 tablas, vistas, `pkg_cargas`, `pkg_gestion` | Diseño, diccionario, interfaz |
| N2 | RF08, RF12, RN07, RN09, RN10, RN14 | `pkg_alertas`, funciones de consumo | Dashboard 1 y 2, consultas |
| N3 | RF12, RN02, RN03, RN05, RN11–RN13 | `pkg_alertas`, triggers | Dashboard 2 |
| N4 | RF10, RF11, RN08, RN15, RN16 | `v_balance_tanque`, `fn_saldo_tanque` | Dashboard 3 |
| N5 | RF14, RF15 | `reclamo_calidad`, `despacho_ypfb`, `inspeccion_anh` | Dashboard 6 |
| N6 | RF09, RF19, RF20, RN17–RN21 | Triggers, `auditoria_operacion`, Unified Auditing | `evidencias/auditoria/` |
| N7 | RF13, RF17, RF18 | Alertas, reportes, dashboard | Interfaz |
| N8 | RF01, RF02, RS01–RS05 | Roles, vistas protegidas, perfiles, endurecimiento | `evidencias/seguridad/` |
| N9 | RNF08, RNF09, RNF12, RD01–RD03 | Docker, RMAN, Data Pump, Prometheus, Grafana | `evidencias/pruebas/`, monitoreo |

## 14. Contribución al control y la fiscalización

| Antes (control por operación) | Con la solución | Decisión que habilita |
|-------------------------------|-----------------|-----------------------|
| Cada carga se mira aislada | Historial por vehículo, persona y estación con consumo esperado | Priorizar a quién investigar |
| La acumulación se descubre tarde | Reglas evaluadas en el instante del despacho | Rechazar o alertar en el surtidor |
| Los faltantes se estiman a mano | Saldo estimado continuo comparado con mediciones | Programar inspecciones y precintar |
| No se sabe de dónde vino el combustible reclamado | Reclamos ligados a despacho y lote | Aislar lotes y avisar a las estaciones afectadas |
| Los registros pueden corregirse sin rastro | Hechos inmutables, bitácora y auditoría del motor | Sustentar sanciones con evidencia |
| Los umbrales están en el código | Reglas versionadas, con vigencia | Ajustar la política sin interrumpir ni reescribir la historia |

Las alertas son **indicios para fiscalizar**, no pruebas de culpabilidad: por eso
el ciclo de seguimiento permite descartarlas con una justificación.
