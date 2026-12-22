// Dashboard gerencial: 6 secciones (una por integrante) con 3 indicadores cada una.
// Una sola fila de filtros gobierna todos los indicadores de la pestaña activa.
import { api } from "../api.js";
import { el, vaciar, montar, tabla, filtros, tarjeta, fichas, variacion, estado, num, compacto, dia, humano, hoyISO, deslizador } from "../ui.js";
import { indicador, barras, lineas, columnas, calor, ocultar, COLOR_COMBUSTIBLE, COLOR_SEVERIDAD } from "../graficas.js";
import { catalogos, opEstaciones, opCategorias } from "../estado.js";
import { verAlerta } from "./alertas.js";
import { verVehiculo } from "./vehiculos.js";

const corto = (v) => `${String(v).slice(8, 10)}/${String(v).slice(5, 7)}`;
const mes = (v) => `${String(v).slice(5, 7)}/${String(v).slice(0, 4)}`;
const entero = (v) => num(v, 0);
const litros = (v) => `${compacto(v)} L`;
const rejilla = (...hijos) => el("div", { class: "rejilla" }, hijos);
const abrirAlerta = (f) => verAlerta(f.id_alerta);

const COLUMNAS_ALERTA = [
  { clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "placa", titulo: "Placa" }, { clave: "sucursal", titulo: "Estación" },
  { clave: "severidad", titulo: "Severidad", tipo: "estado" }, { clave: "estado", titulo: "Estado", tipo: "estado" },
];

// ---------------------------------------------------------------- 1. Consumo
function consumo(d) {
  const x = d.consumo_excesivo;
  const columnasExceso = [
    { clave: "placa", titulo: "Placa" }, { clave: "categoria", titulo: "Categoría" }, { clave: "cilindrada_cc", titulo: "Cilindrada", tipo: "num", dec: 0 },
    { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "cargas", titulo: "Cargas", tipo: "num", dec: 0 },
    { clave: "esperado_l", titulo: "Esperado (L)", tipo: "num", dec: 1 }, { clave: "real_l", titulo: "Real (L)", tipo: "num", dec: 1 },
    { clave: "indice", titulo: "Índice", tipo: "num" },
  ];
  const comparacion = [{ clave: "real_l", nombre: "Consumo real", color: "var(--serie-1)" }, { clave: "esperado_l", nombre: "Consumo esperado", color: "var(--apagado)" }];
  const porDia = [{ clave: "real_l_dia", nombre: "Real por día", color: "var(--serie-1)" }, { clave: "esperado_l_dia", nombre: "Esperado por día", color: "var(--apagado)" }];
  return el("div", { class: "pila" },
    fichas([
      { etiqueta: "Vehículos con cargas", valor: entero(x.kpi.vehiculos_activos) },
      { etiqueta: "Vehículos con consumo excesivo", valor: entero(x.kpi.vehiculos_exceso), delta: `índice mayor a ${num(x.kpi.umbral_indice)}`, tono: x.kpi.vehiculos_exceso ? "baja" : "sube" },
      { etiqueta: "Litros por encima de lo esperado", valor: litros(x.kpi.litros_en_exceso) },
    ]),
    indicador("Vehículos con consumo excesivo", "¿Qué vehículos consumen mucho más de lo que su categoría y cilindrada justifican?",
      barras(x.detalle, { etiqueta: "placa", series: [{ clave: "indice", nombre: "Índice real / esperado", color: "var(--serie-1)" }], formato: (v) => num(v, 2), alElegir: (f) => verVehiculo(f.id_vehiculo),
        detalle: (f) => [{ valor: litros(f.real_l), nombre: "real" }, { valor: litros(f.esperado_l), nombre: "esperado" }] }),
      columnasExceso, x.detalle),
    rejilla(
      indicador("Consumo diario por cilindrada", "¿Cómo se comporta el consumo promedio por vehículo según el tamaño del motor?",
        barras(d.consumo_por_cilindrada, { etiqueta: "rango", series: porDia, formato: (v) => `${num(v, 2)} L`, detalle: (f) => [{ valor: entero(f.vehiculos), nombre: "vehículos" }] }),
        [{ clave: "rango", titulo: "Cilindrada" }, { clave: "vehiculos", titulo: "Vehículos", tipo: "num", dec: 0 }, { clave: "real_l_dia", titulo: "Real (L/día)", tipo: "num" }, { clave: "esperado_l_dia", titulo: "Esperado (L/día)", tipo: "num" }],
        d.consumo_por_cilindrada),
      indicador("Consumo real y esperado por categoría", "¿Qué categorías se desvían del consumo estimado y cómo cambiaron frente al periodo anterior?",
        barras(d.consumo_por_categoria, { etiqueta: "categoria", series: comparacion, formato: litros,
          detalle: (f) => [{ valor: num(f.indice), nombre: "índice" }, { valor: `${num(f.variacion_pct, 1)} %`, nombre: "vs. periodo anterior" }] }),
        [{ clave: "categoria", titulo: "Categoría" }, { clave: "vehiculos", titulo: "Vehículos", tipo: "num", dec: 0 }, { clave: "esperado_l", titulo: "Esperado (L)", tipo: "num", dec: 0 },
          { clave: "real_l", titulo: "Real (L)", tipo: "num", dec: 0 }, { clave: "diferencia_l", titulo: "Diferencia (L)", tipo: "num", dec: 0 }, { clave: "indice", titulo: "Índice", tipo: "num", dec: 3 },
          { clave: "real_anterior_l", titulo: "Periodo anterior (L)", tipo: "num", dec: 0 }, { clave: "variacion_pct", titulo: "Variación %", tipo: "num", dec: 1 }],
        d.consumo_por_categoria)));
}

// ---------------------------------------------------------------- 2. Irregularidades
function semanal(serie) {
  return columnas(serie.map((f) => corto(f.semana)), [{ nombre: "Alertas por semana", color: "var(--serie-1)", valores: serie.map((f) => f.alertas) }], { formato: entero, alto: 190 });
}

function irregulares(d) {
  const cap = d.exceso_capacidad;
  const cruz = d.abastecimiento_cruzado;
  const personas = d.concentracion_personas;
  return el("div", { class: "pila" },
    fichas([
      { etiqueta: "Alertas por exceso de capacidad", valor: entero(cap.kpi.alertas), delta: `${entero(cap.kpi.vehiculos)} vehículos · ${entero(cap.kpi.abiertas)} sin cerrar` },
      { etiqueta: "Cargas rechazadas", valor: entero(cap.kpi.cargas_rechazadas) },
      { etiqueta: "Ubicaciones imposibles", valor: entero(cruz.kpi.alertas), delta: `${entero(cruz.kpi.vehiculos)} vehículos · ${entero(cruz.kpi.abiertas)} sin cerrar` },
    ]),
    rejilla(
      indicador("Cargas que exceden la capacidad del tanque", "¿Cuándo se intentó cargar más combustible del que admite el vehículo?", semanal(cap.serie),
        [{ clave: "semana", titulo: "Semana", tipo: "dia" }, { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }], cap.serie),
      indicador("Abastecimiento en lugares incompatibles", "¿Qué vehículos aparecen en estaciones demasiado distantes para el tiempo transcurrido?", semanal(cruz.serie),
        [{ clave: "semana", titulo: "Semana", tipo: "dia" }, { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }], cruz.serie)),
    rejilla(
      tarjeta("Casos más graves de exceso de capacidad", tabla(COLUMNAS_ALERTA, cap.detalle, { alElegir: abrirAlerta })),
      tarjeta("Últimos desplazamientos imposibles", tabla([
        { clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "placa", titulo: "Placa" }, { clave: "distancia_km", titulo: "km", tipo: "num", dec: 1 },
        { clave: "tiempo_transcurrido_min", titulo: "Minutos", tipo: "num", dec: 0 }, { clave: "velocidad_kmh", titulo: "km/h implícitos", tipo: "num", dec: 0 },
        { clave: "velocidad_maxima", titulo: "Máximo", tipo: "num", dec: 0 }, { clave: "estado", titulo: "Estado", tipo: "estado" },
      ], cruz.detalle, { alElegir: abrirAlerta }))),
    indicador("Concentración de cargas por persona", "¿Qué personas abastecen tres o más vehículos y acumulan volúmenes elevados?",
      barras(personas, { etiqueta: "persona", series: [{ clave: "litros", nombre: "Litros", color: "var(--serie-1)" }], formato: litros,
        detalle: (f) => [{ valor: entero(f.vehiculos), nombre: "vehículos" }, { valor: entero(f.estaciones), nombre: "estaciones" }, { valor: entero(f.alertas), nombre: "alertas" }] }),
      [{ clave: "persona", titulo: "Persona" }, { clave: "vehiculos", titulo: "Vehículos", tipo: "num", dec: 0 }, { clave: "cargas", titulo: "Cargas", tipo: "num", dec: 0 },
        { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 }, { clave: "litros_subvencionados", titulo: "Subvencionados", tipo: "num", dec: 0 },
        { clave: "estaciones", titulo: "Estaciones", tipo: "num", dec: 0 }, { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }], personas));
}

// ---------------------------------------------------------------- 3. Volumétrico
const SITUACION = { CRITICO: "var(--critico)", ATENCION: "var(--aviso)", NORMAL: "var(--bueno)" };

function claves(lista) {
  return el("div", { class: "leyenda" }, lista.map(([nombre, color]) => {
    const marca = el("i", {});
    marca.style.background = color;
    return el("span", {}, marca, nombre);
  }));
}

function volumetrico(d) {
  const vol = d.control_volumetrico;
  const mayores = [...vol].sort((a, b) => Math.abs(b.diferencia_l) - Math.abs(a.diferencia_l)).slice(0, 12);
  const aut = d.autonomia;
  const inc = d.incremento_ventas;
  const cerrados = inc.serie.filter((f) => String(f.dia).slice(0, 10) !== hoyISO());
  const FALTANTE = "var(--serie-2)";
  const SOBRANTE = "var(--serie-1)";
  return el("div", { class: "pila" },
    fichas([
      { etiqueta: "Combustible recibido", valor: litros(vol.reduce((t, f) => t + f.recibido_l, 0)) },
      { etiqueta: "Combustible vendido", valor: litros(vol.reduce((t, f) => t + f.vendido_l, 0)) },
      { etiqueta: "Mediciones fuera de tolerancia", valor: entero(vol.reduce((t, f) => t + f.mediciones_fuera_rango, 0)) },
      { etiqueta: "Tanques en situación crítica", valor: entero(aut.kpi.criticos), delta: `${entero(aut.kpi.atencion)} en atención de ${entero(aut.kpi.tanques)}` },
    ]),
    rejilla(
      indicador("Diferencias volumétricas por estación", "¿Dónde no cuadra el combustible medido con lo recibido menos lo vendido? (12 mayores)",
        el("div", {}, claves([["Faltante", FALTANTE], ["Sobrante", SOBRANTE]]),
          barras(mayores, { etiqueta: "estacion", series: [{ clave: "diferencia_l", nombre: "Diferencia", color: SOBRANTE }], colorFila: (f) => (f.diferencia_l < 0 ? FALTANTE : SOBRANTE), formato: (v) => `${num(v, 1)} L`,
            detalle: (f) => [{ valor: `${num(f.diferencia_pct_ventas, 3)} %`, nombre: "de las ventas" }, { valor: entero(f.mediciones_fuera_rango), nombre: "mediciones fuera de rango" }] })),
        [{ clave: "codigo_anh", titulo: "Código" }, { clave: "estacion", titulo: "Estación" }, { clave: "recibido_l", titulo: "Recibido (L)", tipo: "num", dec: 0 },
          { clave: "vendido_l", titulo: "Vendido (L)", tipo: "num", dec: 0 }, { clave: "saldo_estimado_l", titulo: "Saldo estimado (L)", tipo: "num", dec: 0 },
          { clave: "diferencia_l", titulo: "Diferencia (L)", tipo: "num", dec: 1 }, { clave: "diferencia_pct_ventas", titulo: "% de ventas", tipo: "num", dec: 3 },
          { clave: "mediciones", titulo: "Mediciones", tipo: "num", dec: 0 }, { clave: "mediciones_fuera_rango", titulo: "Fuera de rango", tipo: "num", dec: 0 }], vol),
      indicador("Autonomía estimada de los tanques", "¿Qué tanques se agotarán primero según el ritmo de venta de los últimos 14 días? (12 menores)",
        el("div", {}, claves([["Crítico (< 2 días o < 15 %)", SITUACION.CRITICO], ["Atención (< 4 días o < 30 %)", SITUACION.ATENCION], ["Normal", SITUACION.NORMAL]]),
          barras(aut.detalle.slice(0, 12), { etiqueta: (f) => `${f.sucursal} · ${humano(f.tipo_combustible)}`, series: [{ clave: "autonomia_dias", nombre: "Días de autonomía", color: SITUACION.NORMAL }],
            colorFila: (f) => SITUACION[f.situacion], formato: (v) => `${num(v, 1)} d`,
            detalle: (f) => [{ valor: humano(f.situacion), nombre: "situación" }, { valor: `${num(f.nivel_pct, 1)} %`, nombre: "nivel" }] })),
        [{ clave: "codigo_anh", titulo: "Código" }, { clave: "sucursal", titulo: "Estación" }, { clave: "tipo_combustible", titulo: "Combustible" },
          { clave: "saldo_estimado", titulo: "Saldo (L)", tipo: "num", dec: 0 }, { clave: "capacidad_litros", titulo: "Capacidad (L)", tipo: "num", dec: 0 },
          { clave: "nivel_pct", titulo: "Nivel %", tipo: "num", dec: 1 }, { clave: "ritmo_diario", titulo: "Venta diaria (L)", tipo: "num", dec: 0 },
          { clave: "autonomia_dias", titulo: "Autonomía (días)", tipo: "num", dec: 1 }, { clave: "situacion", titulo: "Situación", tipo: "estado" }], aut.detalle)),
    indicador("Incrementos inusuales de ventas",
      `¿Las ventas diarias se apartan de su historial? ${inc.estacion ? `Estación mostrada: ${inc.estacion.codigo_anh} · ${inc.estacion.nombre}.` : ""}`,
      lineas(cerrados.map((f) => corto(f.dia)), [
        { nombre: "Litros vendidos en el día", color: "var(--serie-1)", valores: cerrados.map((f) => f.litros) },
        { nombre: "Promedio de los 28 días previos", color: "var(--serie-2)", valores: cerrados.map((f) => f.promedio_28d) },
      ], { formato: litros }),
      [{ clave: "dia", titulo: "Día", tipo: "dia" }, { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 }, { clave: "promedio_28d", titulo: "Promedio 28 días", tipo: "num", dec: 0 }], inc.serie),
    tarjeta("Alertas de ventas inusuales en el periodo", tabla([
      { clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" }, { clave: "severidad", titulo: "Severidad", tipo: "estado" },
      { clave: "estado", titulo: "Estado", tipo: "estado" }, { clave: "descripcion", titulo: "Descripción" },
    ], inc.alertas, { alElegir: abrirAlerta, vacio: "Ninguna estación superó el umbral en el periodo." })));
}

// ---------------------------------------------------------------- 4. Operativo
function operativo(d) {
  const { actual: a, anterior: p } = d.kpis_operativos;
  const t = d.tendencia_volumen;
  const periodos = [...new Set(t.map((f) => f.periodo))].sort();
  const cerrados = periodos.filter((x) => String(x).slice(0, 10) !== hoyISO());
  const tipos = Object.keys(COLOR_COMBUSTIBLE).filter((k) => t.some((f) => f.tipo_combustible === k));
  const valor = new Map(t.map((f) => [`${f.periodo}|${f.tipo_combustible}`, f.litros]));
  const series = tipos.map((k) => ({ nombre: humano(k), color: COLOR_COMBUSTIBLE[k], valores: cerrados.map((x) => valor.get(`${x}|${k}`) ?? 0) }));
  const filasTendencia = periodos.map((x) => ({ periodo: x, ...Object.fromEntries(tipos.map((k) => [k, valor.get(`${x}|${k}`) ?? 0])) }));
  const rank = d.ranking_estaciones;
  const ficha = (etiqueta, clave, formato, subirEsBueno = null) => ({ etiqueta, valor: formato(a[clave]), ...variacion(a[clave], p[clave], { subirEsBueno }) });
  return el("div", { class: "pila" },
    fichas([
      ficha("Litros despachados", "litros", litros, true),
      ficha("Cargas aprobadas", "operaciones", compacto, true),
      ficha("Importe (Bs)", "monto", compacto, true),
      ficha("Vehículos atendidos", "vehiculos", compacto),
      ficha("Litros por carga", "litros_por_carga", (v) => num(v, 1)),
      ficha("% a precio internacional", "pct_internacional", (v) => `${num(v, 1)} %`),
      ficha("Cargas rechazadas o anuladas", "rechazadas_anuladas", entero, false),
    ]),
    indicador("Tendencia del volumen por combustible", "¿Cómo evoluciona la demanda de cada combustible? (en rangos largos se agrupa por semana; las semanas de los extremos pueden estar incompletas; el día en curso solo figura en la tabla)",
      lineas(cerrados.map(corto), series, { formato: litros, alto: 260 }),
      [{ clave: "periodo", titulo: "Periodo", tipo: "dia" }, ...tipos.map((k) => ({ clave: k, titulo: `${humano(k)} (L)`, tipo: "num", dec: 0 }))], filasTendencia),
    indicador("Ranking de estaciones", "¿Qué estaciones despachan más y cuáles crecen o caen frente al periodo anterior? (10 primeras)",
      barras(rank.slice(0, 10), { etiqueta: (f) => `${f.puesto}. ${f.estacion}`, series: [{ clave: "litros", nombre: "Litros", color: "var(--serie-1)" }], formato: litros,
        detalle: (f) => [{ valor: `${num(f.variacion_pct, 1)} %`, nombre: "vs. periodo anterior" }, { valor: `${num(f.participacion_pct, 1)} %`, nombre: "participación" }] }),
      [{ clave: "puesto", titulo: "Puesto", tipo: "num", dec: 0 }, { clave: "codigo_anh", titulo: "Código" }, { clave: "estacion", titulo: "Estación" },
        { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 }, { clave: "monto", titulo: "Importe", tipo: "bs" }, { clave: "operaciones", titulo: "Cargas", tipo: "num", dec: 0 },
        { clave: "litros_anterior", titulo: "Periodo anterior (L)", tipo: "num", dec: 0 }, { clave: "variacion_pct", titulo: "Variación %", tipo: "num", dec: 1 },
        { clave: "participacion_pct", titulo: "Participación %", tipo: "num" }], rank));
}

// ---------------------------------------------------------------- 5. Alertas
function seccionAlertas(d) {
  const porTipo = new Map();
  for (const f of d.alertas_por_tipo) {
    const fila = porTipo.get(f.tipo_alerta) ?? { tipo_alerta: f.tipo_alerta, BAJA: 0, MEDIA: 0, ALTA: 0, CRITICA: 0, total: 0 };
    fila[f.severidad] = f.alertas;
    fila.total += f.alertas;
    porTipo.set(f.tipo_alerta, fila);
  }
  const tipos = [...porTipo.values()].sort((a, b) => b.total - a.total);
  const severidades = Object.keys(COLOR_SEVERIDAD).map((k) => ({ clave: k, nombre: humano(k), color: COLOR_SEVERIDAD[k] }));
  const g = d.gestion_alertas;
  return el("div", { class: "pila" },
    fichas([
      { etiqueta: "Alertas del periodo", valor: entero(tipos.reduce((t, f) => t + f.total, 0)) },
      ...g.por_estado.map((e) => ({ etiqueta: humano(e.estado), valor: entero(e.alertas), delta: e.dias_promedio === null ? null : `${num(e.dias_promedio, 1)} días de gestión en promedio` })),
      { etiqueta: "Vehículos reincidentes", valor: entero(g.vehiculos_reincidentes), delta: "con dos o más alertas" },
    ]),
    indicador("Alertas por regla y severidad", "¿Qué comportamiento irregular es más frecuente y con qué gravedad?",
      barras(tipos, { etiqueta: (f) => humano(f.tipo_alerta), series: severidades, apilado: true, formato: entero }),
      [{ clave: "tipo_alerta", titulo: "Regla", tipo: "humano" }, ...severidades.map((s) => ({ clave: s.clave, titulo: s.nombre, tipo: "num", dec: 0 })), { clave: "total", titulo: "Total", tipo: "num", dec: 0 }], tipos),
    rejilla(
      tarjeta("Gestión: vehículos reincidentes", tabla([
        { clave: "placa", titulo: "Placa" }, { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }, { clave: "tipos", titulo: "Reglas distintas", tipo: "num", dec: 0 },
        { clave: "abiertas", titulo: "Sin cerrar", tipo: "num", dec: 0 }, { clave: "ultima", titulo: "Última", tipo: "fecha" },
      ], g.reincidentes)),
      tarjeta("Situaciones críticas pendientes", tabla([
        { clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "tipo_alerta", titulo: "Regla", tipo: "humano" },
        { clave: "severidad", titulo: "Severidad", tipo: "estado" }, { clave: "estado", titulo: "Estado", tipo: "estado" },
        { clave: "placa", titulo: "Placa" }, { clave: "dias_gestion", titulo: "Días", tipo: "num", dec: 1 },
      ], g.criticas_pendientes, { alElegir: abrirAlerta, vacio: "No hay alertas altas o críticas pendientes." }))),
    indicador("Patrón por día y hora", "¿En qué franjas se concentran las operaciones sospechosas?", calor(d.patron_temporal),
      [{ clave: "dia_semana", titulo: "Día (1 = lunes)", tipo: "num", dec: 0 }, { clave: "hora", titulo: "Hora", tipo: "num", dec: 0 }, { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }], d.patron_temporal));
}

// ---------------------------------------------------------------- 6. Calidad y accesos
const RESULTADOS = [
  ["EXITO", "var(--bueno)"], ["FALLO_CLAVE", "var(--serio)"], ["USUARIO_INEXISTENTE", "var(--aviso)"],
  ["CUENTA_BLOQUEADA", "var(--critico)"], ["CUENTA_INACTIVA", "var(--apagado)"],
];

function calidad(d) {
  const r = d.reclamos_calidad;
  const l = d.trazabilidad_lotes;
  const s = d.seguridad_accesos;
  const dias = [...new Set(s.serie.map((f) => f.dia))].sort();
  const intentos = s.serie.filter((f) => RESULTADOS.some(([k]) => k === f.resultado));
  const valor = new Map(s.serie.map((f) => [`${f.dia}|${f.resultado}`, f.intentos]));
  const series = RESULTADOS.filter(([k]) => s.serie.some((f) => f.resultado === k))
    .map(([k, color]) => ({ clave: k, nombre: humano(k), color, valores: dias.map((x) => valor.get(`${x}|${k}`) ?? 0) }));
  return el("div", { class: "pila" },
    fichas([
      { etiqueta: "Reclamos del periodo", valor: entero(r.kpi.reclamos), delta: `${entero(r.kpi.pendientes)} pendientes` },
      { etiqueta: "Días promedio de resolución", valor: num(r.kpi.dias_resolucion, 1) },
      ...s.totales.filter((t) => RESULTADOS.some(([k]) => k === t.resultado)).map((t) => ({ etiqueta: `Ingresos: ${humano(t.resultado).toLowerCase()}`, valor: entero(t.intentos), delta: `máx. ${entero(t.max_ips_dia)} IP en un día` })),
    ]),
    rejilla(
      indicador("Reclamos de calidad por estación", "¿Qué estaciones concentran los reclamos? (10 primeras)",
        barras(r.por_estacion, { etiqueta: "sucursal", series: [{ clave: "reclamos", nombre: "Reclamos", color: "var(--serie-1)" }], formato: entero, detalle: (f) => [{ valor: entero(f.pendientes), nombre: "pendientes" }] }),
        [{ clave: "sucursal", titulo: "Estación" }, { clave: "reclamos", titulo: "Reclamos", tipo: "num", dec: 0 }, { clave: "pendientes", titulo: "Pendientes", tipo: "num", dec: 0 }], r.por_estacion),
      indicador("Reclamos por mes", "¿La calidad percibida mejora o empeora?",
        columnas(r.por_mes.map((f) => mes(f.mes)), [{ nombre: "Reclamos", color: "var(--serie-1)", valores: r.por_mes.map((f) => f.reclamos) }], { formato: entero }),
        [{ titulo: "Mes", ver: (f) => mes(f.mes) }, { clave: "reclamos", titulo: "Reclamos", tipo: "num", dec: 0 }], r.por_mes)),
    tarjeta("Estado de los reclamos", tabla([{ titulo: "Estado", ver: (f) => estado(f.estado) }, { clave: "reclamos", titulo: "Reclamos", tipo: "num", dec: 0 }], r.por_estado)),
    rejilla(
      indicador("Trazabilidad: reclamos por planta de origen", "¿De qué planta salieron los lotes cuestionados?",
        barras(l.plantas, { etiqueta: "planta", series: [{ clave: "reclamos", nombre: "Reclamos", color: "var(--serie-1)" }], formato: entero }),
        [{ clave: "planta", titulo: "Planta" }, { clave: "reclamos", titulo: "Reclamos", tipo: "num", dec: 0 }], l.plantas),
      indicador("Resultado de las inspecciones ANH", "¿Cuántas inspecciones terminaron observadas o con precinto?",
        barras(l.inspecciones, { etiqueta: (f) => humano(f.resultado), series: [{ clave: "inspecciones", nombre: "Inspecciones", color: "var(--serie-1)" }], formato: entero }),
        [{ clave: "resultado", titulo: "Resultado", tipo: "estado" }, { clave: "inspecciones", titulo: "Inspecciones", tipo: "num", dec: 0 }], l.inspecciones)),
    tarjeta("Lotes con más reclamos", tabla([
      { clave: "nro_lote", titulo: "Lote" }, { clave: "planta", titulo: "Planta" }, { clave: "tipo_combustible", titulo: "Combustible" },
      { clave: "fecha_despacho", titulo: "Despacho", tipo: "dia" }, { clave: "reclamos", titulo: "Reclamos", tipo: "num", dec: 0 },
      { clave: "pendientes", titulo: "Pendientes", tipo: "num", dec: 0 }, { clave: "estaciones", titulo: "Estaciones", tipo: "num", dec: 0 },
    ], l.lotes)),
    indicador("Seguridad: intentos de ingreso a la aplicación", "¿Hay picos de fallos, bloqueos o intentos con usuarios inexistentes?",
      columnas(dias.map(corto), series, { formato: entero }),
      [{ clave: "dia", titulo: "Día", tipo: "dia" }, { clave: "resultado", titulo: "Resultado", tipo: "estado" }, { clave: "intentos", titulo: "Intentos", tipo: "num", dec: 0 }], intentos));
}

const SECCIONES = [
  ["consumo", consumo, "Aplican: fechas, estación, categoría y placa."],
  ["irregulares", irregulares, "Aplican: fechas y estación; la placa filtra las alertas y la categoría filtra la concentración por persona."],
  ["volumetrico", volumetrico, "Aplican: fechas y estación. La autonomía refleja la situación actual."],
  ["operativo", operativo, "Aplican: fechas, estación, categoría y placa (el ranking solo usa fechas y estación)."],
  ["alertas", seccionAlertas, "Aplican: fechas, estación y placa."],
  ["calidad", calidad, "Aplican: fechas y estación (los ingresos a la aplicación solo usan fechas)."],
];

export default async function dashboard(resto = []) {
  const [lista, c] = await Promise.all([api.get("/dashboard"), catalogos()]);
  let actual = Math.max(0, SECCIONES.findIndex(([id]) => id === resto[0]));
  const cuerpo = el("div", {});
  const barra = filtros([
    { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(-29) },
    { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
    { nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true },
    { nombre: "id_categoria", etiqueta: "Categoría", tipo: "select", opciones: opCategorias(c), vacio: "Todas", numerico: true },
    { nombre: "placa", etiqueta: "Placa", largo: 12 },
  ], () => pintar());
  const rapido = (texto, dias) => el("button", {
    class: "boton secundario mini", type: "button",
    onclick: () => { barra.controles.desde.value = hoyISO(1 - dias); barra.controles.hasta.value = hoyISO(); pintar(); },
  }, texto);
  barra.querySelector(".envio").append(el("div", { class: "segmentado", role: "group", "aria-label": "Periodos rápidos" },
    rapido("7 días", 7), rapido("30 días", 30), rapido("90 días", 90), rapido("6 meses", 183)));

  const botones = SECCIONES.map(([id], i) => {
    const s = lista.find((x) => x.seccion === id);
    return el("button", { type: "button", role: "tab", onclick: () => { actual = i; history.replaceState(null, "", `#/dashboard/${id}`); pintar(); } }, `${s.integrante}. ${s.titulo}`);
  });
  const secciones = deslizador(el("div", { class: "pestanas", role: "tablist" }, botones));
  let turno = 0;
  function pintar() {
    ocultar();
    const mio = ++turno;
    botones.forEach((b, j) => b.setAttribute("aria-selected", String(actual === j)));
    secciones.ubicar();
    const [id, dibujar, nota] = SECCIONES[actual];
    const construir = async () => {
      const r = await api.get(`/dashboard/${id}`, barra.valores());
      if (mio !== turno) return null;
      const hasta = barra.controles.hasta.value || hoyISO();
      return el("div", { class: "pila" },
        el("div", { class: "tenue pequeno" }, `Integrante ${r.integrante} · ${r.titulo}. Periodo: ${dia(r.periodo.desde)} a ${dia(hasta)} (${r.periodo.dias} días), comparado desde ${dia(r.periodo.anterior_desde)}. ${nota}`),
        dibujar(r.indicadores));
    };
    // Primera carga: marcador «Cargando…». Recargas: se conserva la vista anterior
    // atenuada hasta que llegan los datos nuevos, sin que la página salte.
    if (!cuerpo.firstElementChild || cuerpo.querySelector(".cargador")) {
      vaciar(cuerpo);
      montar(cuerpo, construir);
      return;
    }
    cuerpo.classList.add("recargando");
    cuerpo.setAttribute("aria-busy", "true");
    construir()
      .then((nodo) => { if (nodo) vaciar(cuerpo).append(nodo); })
      .catch((e) => { if (mio === turno) vaciar(cuerpo).append(el("div", { class: "vacio" }, e.message)); })
      .finally(() => { if (mio === turno) { cuerpo.classList.remove("recargando"); cuerpo.removeAttribute("aria-busy"); } });
  }
  pintar();
  return el("div", {}, barra, secciones, cuerpo);
}
