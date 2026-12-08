# Generación y carga de datos sintéticos

Entregable 6 (sección 3.4 del enunciado).

**Ningún dato es real.** Nombres, cédulas, placas, teléfonos, correos, huellas,
estaciones, empresas, precios y operaciones son generados.

## 1. Guiones

| Orden | Guion | Contenido |
|------:|-------|-----------|
| 1 | `db/00_admin/` | Tablespaces, perfiles, cuentas e instancia |
| 2 | `db/01_estructura/` | **Creación de la estructura**: 23 tablas, índices y comentarios |
| 3 | `db/02_logica/` | Funciones, vistas, paquetes, triggers, vistas materializadas y tareas |
| 4 | `db/03_datos/01_catalogos.sql` | **Población** de catálogos: roles, estaciones, tanques, surtidores, modelos, reglas, precios, plantas y cuentas |
| 5 | `db/03_datos/02_generador.sql` | Paquete generador |
| 6 | `db/03_datos/03_generar.sql` | Ejecuta el generador y **lo elimina** al terminar |
| 7 | `db/03_datos/04_verificacion.sql` | Volúmenes mínimos y controles de coherencia (falla si algo no cumple) |
| 8 | `db/03_datos/05_verificacion_modelo.sql` | Conformidad con el modelo de 23 tablas |
| 9 | `db/04_seguridad/`, `db/05_finalizar.sql` | Privilegios, auditoría, endurecimiento y activación de tareas |

Reconstrucción completa desde cero (aproximadamente 2 minutos en el equipo de
desarrollo):

```bash
docker compose exec oracle bash /opt/proyecto/db/instalar.sh --reconstruir
```

## 2. Cómo se logra la coherencia

* **Reproducible.** Semilla fija (`20261`): la misma semilla produce los mismos
  datos, con fechas relativas al día de ejecución. El periodo cubre los 7 meses
  anteriores al mes en curso y los días transcurridos de este.
* **Pasa por las reglas.** Las cargas se insertan en orden cronológico a través de
  los triggers de validación, no esquivándolos. Solo se relajan las
  comprobaciones de fecha reciente, mediante una marca que ningún rol puede activar.
* **Consumo plausible.** Cada vehículo carga según el consumo esperado de su
  categoría, con variación individual; horas del día ponderadas y estaciones de su
  localidad compatibles con su combustible.
* **Inventario cerrado.** Se genera un despacho cuando el tanque baja del 30 % y
  una medición diaria de cierre; el saldo nunca es negativo ni supera la capacidad.
* **Cupos.** El reparto entre litros subvencionados y a precio internacional sigue
  el cupo, el titular y el límite de vehículos vigentes en cada fecha.
* **Sin tablas auxiliares.** El plan de eventos vive en memoria (colecciones
  PL/SQL); el modelo sigue teniendo 23 tablas.
* **El generador no queda instalado**: un paquete capaz de insertar con fechas
  pasadas no debe existir en el despliegue.

## 3. Volumen obtenido

| Requisito del enunciado | Mínimo | Obtenido |
|-------------------------|-------:|---------:|
| Usuarios (personas registradas en el servicio) | 1.000 | 1.337 |
| Vehículos | 1.500 | 1.650 |
| Estaciones de servicio | 20 | 30 |
| Operaciones de abastecimiento | 50.000 | 75.183 |
| Historial | 6 meses | 7,1 meses |

Se interpreta «usuarios» como las personas que usan el servicio de
abastecimiento. Las cuentas con acceso a la aplicación son 37 (administrador,
analistas, inspectores y un operador por estación).

Otras filas: 1.528 huellas, 12.168 cupos mensuales, 161 surtidores, 71 tanques,
15.336 mediciones, 344 despachos, 1.044 cargas en bidón, 374 alertas, 159
reclamos, 90 inspecciones. Las cifras exactas pueden variar levemente según el
día en que se ejecute la carga.

## 4. Variedad cubierta

| Aspecto exigido | Cómo se cubre |
|-----------------|---------------|
| Categorías, marcas, modelos y cilindradas | 8 categorías y 40 modelos, de 125 cc a 12.800 cc; gasolina, diésel y GNV |
| Capacidades de tanque | De 12 L (moto) a 600 L (tractocamión) |
| Propietarios con uno o varios vehículos | 1.650 vehículos entre particulares y propietarios de flota |
| Estaciones en distintas zonas | 30 estaciones en 9 departamentos; 7 en Cochabamba (ciudad, Quillacollo, Sacaba y Villa Tunari) |
| Días y horarios | Siete meses, con horas punta ponderadas y operación nocturna |
| Volúmenes | Desde pocos litros en moto o bidón hasta cargas completas de camión |
| Abastecimiento y despacho | Cargas, despachos con lote y cisterna, y mediciones |
| Historiales | Consultables por vehículo, persona y estación |
| Casos normales y anómalos | Comportamiento normal más escenarios anómalos sembrados |

## 5. Casos anómalos sembrados y efectividad de la detección

El generador siembra escenarios para cada regla y, tras ejecutar el análisis,
mide cuántos produjeron su alerta:

| Tipo de alerta | Sembrados | Detectados |
|----------------|----------:|-----------:|
| Exceso de capacidad del tanque | 89 | 89 |
| Frecuencia excedida | 44 | 44 |
| Uso sospechoso de bidón | 36 | 36 |
| Consumo excesivo | 32 | 32 |
| Ubicación imposible | 24 | 24 |
| Diferencia volumétrica | 24 | 24 |
| Concentración en una persona | 23 | 23 |
| Ventas inusuales en estación | 10 | 10 |
| **Total** | **282** | **282** |

**Cómo leer este 100 %.** Demuestra que las reglas implementadas detectan los
patrones para los que fueron diseñadas. No es una medida de precisión en el mundo
real: los escenarios se construyeron a partir de las mismas definiciones. Además,
el total de alertas (374) supera a los casos sembrados, porque un mismo escenario
puede activar más de una regla y el comportamiento simulado normal también cruza
umbrales ocasionalmente; esos casos son los que el inspector revisa y descarta.
Con datos reales habría que calibrar los umbrales de `regla_negocio`.

## 6. Verificación de coherencia

`04_verificacion.sql` detiene la instalación si alguno de estos controles da
distinto de cero; en la carga documentada todos dieron 0:

* cupos cuyo consumo no coincide con sus cargas aprobadas;
* cargas cuyo combustible difiere del que usa el vehículo;
* cargas aprobadas con monto distinto de litros × precio;
* cargas subvencionadas a quien no es titular;
* cargas en bidón sin detalle o con litros distintos;
* tanques con saldo negativo o mayor que la capacidad;
* vistas materializadas que no cuadran con las cargas;
* cargas con fecha futura.
