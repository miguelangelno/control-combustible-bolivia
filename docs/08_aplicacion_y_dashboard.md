# Aplicación gráfica y dashboard gerencial

Entregables 10 y 11 (secciones 3.7 y 3.8 del enunciado). El uso paso a paso está
en el [manual de usuario](15_manual_usuario.md).

## 1. Aplicación

Interfaz web en español que opera **solo sobre datos de Oracle**. Capas:
presentación (`frontend/`), API y lógica de aplicación (`backend/app/api`,
`servicios`), persistencia (`backend/app/repositorios`) y reglas en la base.

| Elemento exigido | Módulo | Roles |
|------------------|--------|-------|
| Autenticación de usuarios | Inicio de sesión, cambio de contraseña | Todos |
| Gestión de usuarios y propietarios | Usuarios del sistema; Propietarios | Administrador (propietarios: también inspector) |
| Registro y administración de vehículos | Vehículos (ficha, cupos) | Administrador; consulta: analista e inspector |
| Gestión de estaciones | Estaciones (tanques, surtidores, despachos, mediciones, inspecciones) | Según acción |
| Registro y consulta de operaciones | Operaciones | Operador, administrador; consulta: analista e inspector |
| Historiales de consumo | Ficha de vehículo y Reportes | Administrador, analista, inspector |
| Visualización y seguimiento de alertas | Alertas | Administrador, inspector; consulta: analista |
| Información estadística | Dashboard y Reportes | Administrador, analista, inspector |
| Reportes | Reportes (historial, estadístico, alertas), exportación CSV | Administrador, analista, inspector |
| Adicionales | Reclamos de calidad, Auditoría, Reglas y precios | Según rol |

Verificación: 54 pruebas de la API
([pytest.txt](../evidencias/pruebas/pytest.txt)) y recorrido en navegador con los
cuatro roles ([capturas](../evidencias/interfaz/)).

## 2. Dashboard

* Seis secciones, dos por integrante, con **tres indicadores cada una (18)**.
* Filtros comunes: fechas (con atajos de 7, 30, 90 días y 6 meses), estación,
  categoría y placa. Cada sección indica cuáles le aplican.
* Comparación con el periodo anterior de igual duración, rankings, tendencias,
  tablas de detalle («Ver tabla») y señalización de situaciones críticas.
* Se calcula en Oracle con la cuenta de solo lectura `DASH_LECTOR`.
* Los umbrales se leen de las reglas vigentes: si la regla cambia, el indicador
  cambia.

Son tres integrantes y cada uno responde por dos secciones (seis indicadores) y
debe poder explicar sus consultas.

Código: [backend/app/repositorios/dashboard.py](../backend/app/repositorios/dashboard.py)
(una función por indicador).

### Novillo Becerras Miguel Angel · Consumo vehicular

| Indicador | Pregunta y cálculo | Por qué importa | Decisiones posibles | Técnica SQL |
|-----------|--------------------|-----------------|---------------------|-------------|
| I1.1 Consumo excesivo | Vehículos cuyo real supera al esperado por categoría en más del umbral (50 %) | Señal directa de acopio o reventa | Investigar al vehículo; revisar o suspender su cupo | Vista materializada, `LEFT JOIN`, umbral parametrizado |
| I1.2 Consumo por cilindrada | Promedio diario real y esperado por rango de motor | Valida si el consumo esperado es realista | Recalibrar `consumo_esperado_litros_dia`; ajustar cupos | `CASE` para rangos, agregación |
| I1.3 Real y estimado por categoría | Diferencia, índice y variación frente al periodo anterior | Detecta cambios de comportamiento por grupo | Orientar controles hacia una categoría; planificar abastecimiento | Dos agregaciones por periodo |

### Novillo Becerras Miguel Angel · Abastecimiento irregular

| Indicador | Pregunta y cálculo | Por qué importa | Decisiones posibles | Técnica SQL |
|-----------|--------------------|-----------------|---------------------|-------------|
| I2.1 Exceso de capacidad | Alertas por acumular o pedir más de lo que admite el tanque; cargas rechazadas | Físicamente imposible sin trasvase | Bloquear el vehículo; inspeccionar la estación | Serie semanal, orden por severidad |
| I2.2 Abastecimiento cruzado | Estaciones incompatibles en distancia y tiempo, con km/h implícitos | Indica placas o etiquetas clonadas | Verificar el RFID; denunciar suplantación | `LAG` y distancia geográfica (en el motor de alertas) |
| I2.3 Concentración por persona | Personas que cargan en 3 o más vehículos y su volumen | Uso de terceros para acaparar | Revisar titularidad de cupos; investigar | `HAVING COUNT(DISTINCT)`, subconsulta correlacionada |

### Felipe Ochoa Estefani · Control volumétrico y disponibilidad

| Indicador | Pregunta y cálculo | Por qué importa | Decisiones posibles | Técnica SQL |
|-----------|--------------------|-----------------|---------------------|-------------|
| I3.1 Balance por estación | Recibido, vendido, saldo y diferencia medida | Faltantes = desvío, fuga o surtidor alterado | Programar inspección; precintar | `WITH` con agregados separados |
| I3.2 Autonomía | Días que dura cada tanque al ritmo de 14 días; crítico < 2 días o < 15 % | Evitar desabastecimiento | Priorizar despachos desde planta | Vista de balance, `CASE` |
| I3.3 Incrementos inusuales | Venta diaria frente al promedio de 28 días de la propia estación | Anticipa acaparamiento zonal | Reforzar control; investigar demanda | Función analítica con `RANGE INTERVAL` |

### Felipe Ochoa Estefani · Rendimiento operativo

| Indicador | Pregunta y cálculo | Por qué importa | Decisiones posibles | Técnica SQL |
|-----------|--------------------|-----------------|---------------------|-------------|
| I4.1 KPIs comparados | Operaciones, litros, importe, vehículos, promedio y % a precio internacional | Estado general y costo del subsidio | Ajustar política de cupos | Agregación condicional en dos periodos |
| I4.2 Tendencia por combustible | Volumen diario o semanal por tipo | Planificación de suministro | Reprogramar despachos | `TRUNC` por día o semana, vista materializada |
| I4.3 Ranking de estaciones | Volumen, participación y variación | Identifica concentración y caídas | Redistribuir capacidad; fiscalizar saltos | `RANK`, `RATIO_TO_REPORT` |

### Vallejos Medrano Thalia · Detección y gestión de alertas

| Indicador | Pregunta y cálculo | Por qué importa | Decisiones posibles | Técnica SQL |
|-----------|--------------------|-----------------|---------------------|-------------|
| I5.1 Alertas por regla y severidad | Cantidad y clasificación | Qué conducta predomina | Asignar inspectores; revisar umbrales | Agrupación doble |
| I5.2 Gestión y reincidencia | Pendientes, atendidas, descartadas, días de gestión, reincidentes y críticas abiertas | Mide la eficacia de la fiscalización | Priorizar reincidentes; corregir cuellos de botella; si abundan las descartadas, calibrar la regla | `HAVING COUNT(*) >= 2`, promedios |
| I5.3 Patrón temporal | Mapa de calor día × hora | Cuándo ocurre lo sospechoso | Programar controles en esas franjas | Agrupación por día ISO y hora |

### Vallejos Medrano Thalia · Calidad y seguridad de acceso

| Indicador | Pregunta y cálculo | Por qué importa | Decisiones posibles | Técnica SQL |
|-----------|--------------------|-----------------|---------------------|-------------|
| I6.1 Reclamos de calidad | Por estación, estado y mes, con tiempo de resolución | Indicio de adulteración | Inspeccionar; exigir plazos | Agregación temporal |
| I6.2 Trazabilidad de lotes | Lotes y plantas ligados a reclamos; resultados de inspección | Aísla el origen del problema | Retirar un lote; avisar a las estaciones que lo recibieron | `JOIN` reclamo–despacho–planta |
| I6.3 Seguridad de accesos | Ingresos exitosos, fallidos, bloqueos e IP | Detecta ataques a cuentas | Bloquear, restablecer claves, revisar origen | Vista sobre la bitácora JSON |

## 3. Cómo leer los indicadores

* Las alertas son indicios: antes de sancionar hay que revisar el detalle y la
  evidencia.
* Con filtro de estación, el indicador de consumo selecciona los vehículos que
  cargaron en ella, pero compara su consumo **total**.
* Las vistas materializadas se refrescan cada 15 minutos; el botón de refresco en
  Reportes lo fuerza.
