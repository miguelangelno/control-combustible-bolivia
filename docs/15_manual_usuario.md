# Manual de usuario

Entregable 17. Explica cómo usar la aplicación web. Para instalarla vea el
[manual técnico](14_manual_tecnico.md).

> Todos los datos del sistema son **sintéticos**. La huella digital está
> **simulada**: se elige el dedo registrado; no se usa ningún lector real.

## 1. Ingresar y salir

1. Abra la dirección de la aplicación (en la instalación local,
   `http://127.0.0.1:8088`).
2. Escriba **Usuario** y **Contraseña** y pulse **Ingresar**.
3. La primera vez el sistema exige cambiar la contraseña temporal: entre 10 y 64
   caracteres, con mayúsculas, minúsculas, dígitos y al menos un símbolo.

* Tras **5 intentos fallidos** la cuenta se bloquea **15 minutos**. Un
  administrador puede desbloquearla antes.
* La sesión caduca tras **30 minutos sin actividad**.
* Abajo a la izquierda están **Cambiar contraseña** y **Cerrar sesión**.

## 2. Qué ve cada rol

| Menú | Administrador | Analista | Inspector ANH | Operador de estación |
|------|:---:|:---:|:---:|:---:|
| Inicio | ✔ | ✔ | ✔ | ✔ (su estación) |
| Dashboard | ✔ | ✔ | ✔ | |
| Operaciones | consultar y registrar | consultar | consultar y anular | consultar y registrar |
| Estaciones | ✔ | consultar | inspecciones y mediciones | despachos y mediciones |
| Vehículos | administrar | consultar | consultar | |
| Propietarios | administrar | | consultar | |
| Alertas | gestionar | consultar | gestionar | |
| Reclamos | gestionar | consultar | gestionar | registrar |
| Reportes | ✔ | ✔ | ✔ | |
| Auditoría | ✔ | | ✔ | |
| Usuarios del sistema | ✔ | | | |
| Reglas y precios | modificar | consultar | consultar | solo precios |

El operador solo ve y registra información de **su** estación.

## 3. Elementos comunes

* **Filtros:** complete los campos y pulse **Aplicar**.
* **Tablas:** se muestran 20 registros por página (**‹ Anterior**,
  **Siguiente ›**). **Exportar CSV** descarga la página visible.
* **Detalle:** pulse una fila para abrir su ficha; **Cerrar** vuelve a la lista.
* **Avisos:** el resultado de cada acción aparece abajo a la derecha; los errores
  de un formulario se muestran debajo de él.
* Los campos con `*` son obligatorios.

## 4. Operaciones (cargas de combustible)

### 4.1 Registrar una carga (operador o administrador)

Pestaña **Registrar carga**:

| Campo | Qué poner |
|-------|-----------|
| Estación | Solo el administrador la elige |
| Surtidor | Define el combustible |
| Cédula del usuario | De la persona que carga |
| Dedo (huella simulada) | «Cualquiera registrado» o un dedo concreto |
| Placa | Déjela vacía si carga en bidón |
| Litros | Volumen pedido |
| Llenó el tanque | Márquelo si el tanque quedó lleno |
| Capacidad del bidón, Cantidad de bidones, Uso declarado | Solo para bidones |
| Fecha diferida | Solo administrador; normalmente vacía |

* Al escribir la placa aparece la ficha del vehículo para verificarlo.
* **Cotizar sin registrar** muestra cuántos litros serían subvencionados, cuántos
  a precio internacional y el importe. Úselo antes de confirmar.
* **Registrar carga** guarda la operación. El panel **Resultado** indica el
  estado, el número de carga y las alertas generadas.

| Resultado | Significado |
|-----------|-------------|
| Aprobada, sin alertas | Carga normal |
| Aprobada, con alertas | Se registró, pero una regla detectó algo que revisar |
| Rechazada | Se pidió más del 110 % de lo que admite el tanque; queda como evidencia y genera alerta |
| Mensaje de error | No se registró nada (saldo insuficiente, huella inexistente, combustible incompatible, datos incompletos…) |

La carga pasa a **precio internacional**, total o parcialmente, cuando es en
bidón, el vehículo no tiene cupo, quien carga no es el titular, se excede el
número de vehículos subvencionados o el cupo se agotó. El motivo se muestra en la
cotización y en el detalle.

### 4.2 Consultar y anular

Pestaña **Consulta**: filtre por fechas, estación, placa, combustible, categoría,
tipo o estado. Pulse una fila para ver precios aplicados, alertas asociadas e
historial de cambios. El administrador y el inspector pueden **Anular** una carga
aprobada escribiendo un motivo de al menos 10 caracteres. Las cargas no se
borran.

## 5. Estaciones

| Pestaña | Para qué | Quién registra |
|---------|----------|----------------|
| Estaciones | Saldo, nivel y autonomía; la ficha muestra tanques y surtidores. **Nueva estación**, nuevo surtidor y nuevo tanque | Administrador |
| Despachos de planta | **Registrar recepción**: planta, combustible, lote, litros, cisterna | Operador, administrador |
| Mediciones | **Registrar medición**: tanque y litros medidos. El sistema informa la diferencia con el saldo estimado y alerta si supera la tolerancia | Operador, inspector, administrador |
| Inspecciones | **Registrar inspección**: estación, inspector, resultado, observaciones | Inspector, administrador |

## 6. Vehículos y cupos

* **Vehículos:** busque por inicio de placa. La ficha muestra datos técnicos,
  consumo de 30 días frente al esperado, cupos, últimas cargas y alertas. El
  administrador usa **Nuevo vehículo** (el propietario se indica por su cédula) y
  edita desde la ficha.
* **Cupos subvencionados:** consulte por mes, placa y estado. El administrador
  puede **Generar** los cupos de un mes, asignar un cupo individual y
  **Suspender**, **Reactivar** o **Dar de baja**.

## 7. Propietarios

Busque por nombre o cédula. La ficha reúne vehículos, consumo, huellas y cupos.
El administrador registra personas (**Nueva persona**), añade huellas simuladas,
las activa o desactiva y edita los datos.

## 8. Alertas

1. Filtre por fechas, estado, severidad, tipo, estación o placa y ordene.
2. Abra la alerta: verá la descripción, la regla aplicada con su umbral y la
   carga asociada.
3. Administrador o inspector: **Asignar** un revisor y **Actualizar** el estado.

| Estado | Puede pasar a |
|--------|---------------|
| Abierta | En revisión, Atendida, Descartada |
| En revisión | Abierta, Atendida, Descartada |
| Atendida o Descartada | Estado final |

Para cerrar una alerta es obligatorio escribir la **Resolución**.
**Ejecutar el análisis de reglas** revisa un periodo de hasta 92 días sin
duplicar alertas.

> Una alerta es un **indicio**, no una prueba: revise las cargas y la evidencia
> antes de decidir.

## 9. Reclamos de calidad

Registre estación, descripción (mínimo 10 caracteres) y, si los conoce, cédula,
placa y **lote recibido**. El administrador o inspector avanza el reclamo:
**Analizar** y luego **Resolver**, o **Rechazar**.

## 10. Dashboard

1. Elija **Desde** y **Hasta** (o **7 días**, **30 días**, **90 días**,
   **6 meses**), y opcionalmente **Estación**, **Categoría** y **Placa**.
2. Pulse **Aplicar** y recorra las seis pestañas. Cada una indica qué filtros le
   corresponden y con qué periodo anterior compara.
3. **Ver tabla** muestra los datos de un gráfico; pasar el cursor muestra el
   valor exacto.

El significado de cada indicador está en
[08_aplicacion_y_dashboard.md](08_aplicacion_y_dashboard.md#2-dashboard).

## 11. Reportes

| Pestaña | Contenido |
|---------|-----------|
| Historial de consumo | Escriba la **Placa** y pulse **Aplicar**: resumen, gráfico, cargas y alertas |
| Estadístico | Tendencia, comparación con el periodo anterior, ventas por departamento y estación, vehículos con mayor consumo |
| Alertas | Por tipo y severidad, reincidentes, distribución por día y hora |

* **Exportar CSV** descarga una tabla; **Imprimir / PDF** usa la impresión del
  navegador.
* **Actualizar resúmenes (vistas materializadas)** fuerza el recálculo; de lo
  contrario ocurre cada 15 minutos.

## 12. Auditoría (administrador e inspector)

| Pestaña | Responde |
|---------|----------|
| Auditoría de Oracle | Quién ejecutó qué sobre la base y con qué resultado |
| Resumen | Totales, ingresos fallidos y accesos denegados |
| Bitácora funcional | Qué fila cambió, con valores anteriores y nuevos |
| Ingresos a la aplicación | Intentos de acceso por usuario e IP |
| Políticas | Políticas de auditoría habilitadas |

## 13. Usuarios del sistema (administrador)

* **Nueva cuenta:** requiere una persona ya registrada (por cédula), un rol y, si
  es operador, la estación. Se muestra **una sola vez** una contraseña temporal:
  entréguela por un medio seguro.
* En la ficha puede cambiar rol, estación y estado, **Restablecer contraseña** o
  **Desbloquear**. Nadie puede modificar su propia cuenta.

## 14. Reglas y precios

* **Precios:** vigentes e históricos. Publicar uno nuevo cierra el anterior; las
  cargas pasadas conservan su precio.
* **Reglas de negocio:** umbrales de cupos y alertas. El administrador fija un
  valor nuevo o activa y desactiva una regla; el cambio se aplica a las
  operaciones siguientes.

## 15. Recorrido sugerido para una demostración

1. Como administrador, abra **Vehículos**, elija uno activo y anote placa,
   combustible, tanque y la cédula del propietario (ficha del propietario).
2. **Operaciones → Registrar carga:** elija una estación y un surtidor de ese
   combustible y pulse **Cotizar sin registrar**.
3. Pulse **Registrar carga** con pocos litros: resultado aprobado.
4. Repita pidiendo el doble de la capacidad del tanque: resultado rechazado y
   una alerta.
5. En **Alertas**, abra la nueva alerta, asigne un revisor y ciérrela con una
   resolución.
6. En **Auditoría → Bitácora funcional**, localice los cambios realizados.

Estas acciones modifican los datos. Para volver al estado inicial se reconstruye
la base (manual técnico).

## 16. Capturas de pantalla

En [../evidencias/interfaz/](../evidencias/interfaz/).
