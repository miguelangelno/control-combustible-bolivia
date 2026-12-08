// Reportes: historial de consumo por vehículo, estadístico y de alertas.
import { api } from "../api.js";
import { el, vaciar, montar, tabla, filtros, tarjeta, pestanas, datos, fichas, variacion, csv, num, compacto, bs, dia, humano, hoyISO } from "../ui.js";
import { indicador, barras, lineas, COLOR_SEVERIDAD } from "../graficas.js";
import { catalogos, opEstaciones } from "../estado.js";
import { verCarga } from "./operaciones.js";
import { verAlerta } from "./alertas.js";

function tablaExportable(titulo, nombre, columnasTabla, filas, opciones) {
  const exportables = columnasTabla.filter((c) => c.clave);
  return tarjeta(titulo, tabla(columnasTabla, filas, opciones), {
    acciones: filas.length ? el("button", { class: "boton secundario mini no-imprimir", type: "button", onclick: () => csv(nombre, exportables, filas) }, "Exportar CSV") : null,
  });
}

/** Barra de filtros + zona de resultados que se recalcula al aplicar. */
function reporte(campos, consultar, { automatico = true, ayuda } = {}) {
  const zona = el("div", { class: "pila" }, ayuda ? el("div", { class: "vacio" }, ayuda) : null);
  const barra = filtros(campos, () => pintar());
  barra.querySelector(".envio").append(el("button", { class: "boton secundario", type: "button", onclick: () => window.print() }, "Imprimir / PDF"));
  function pintar() { vaciar(zona); montar(zona, () => consultar(barra.valores())); }
  if (automatico) pintar();
  return el("div", {}, barra, zona);
}

const periodoInicial = (dias) => [
  { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(1 - dias), requerido: true },
  { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO(), requerido: true },
];

function historial() {
  return reporte([{ nombre: "placa", etiqueta: "Placa", requerido: true, largo: 12 }, ...periodoInicial(90)], async (f) => {
    const r = await api.get("/reportes/historial", f);
    const v = r.resumen[0];
    const columnasCargas = [
      { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" }, { clave: "ciudad", titulo: "Ciudad" },
      { clave: "litros_total", titulo: "Litros", tipo: "num" }, { clave: "litros_subvencionados", titulo: "Subvencionados", tipo: "num" },
      { clave: "litros_internacionales", titulo: "Internacionales", tipo: "num" }, { clave: "monto_total", titulo: "Importe", tipo: "bs" },
      { clave: "horas_previa", titulo: "Horas desde la anterior", tipo: "num", dec: 1 }, { clave: "km_previa", titulo: "km desde la anterior", tipo: "num", dec: 1 },
      { clave: "acumulado_24h", titulo: "Litros en 24 h", tipo: "num" }, { clave: "acumulado_periodo", titulo: "Acumulado", tipo: "num" },
      { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }, { clave: "estado", titulo: "Estado", tipo: "estado" },
    ];
    return [
      tarjeta(`${v.placa} · ${v.vehiculo} ${v.anio_modelo}`, datos([
        ["Categoría", v.categoria], ["Combustible", v.tipo_combustible], ["Cilindrada", `${num(v.cilindrada_cc, 0)} cc`], ["Tanque", `${num(v.capacidad_tanque_litros)} L`],
        ["Propietario", v.propietario], ["Estaciones usadas", num(v.estaciones, 0)], ["Personas que cargaron", num(v.personas_que_cargaron, 0)],
        ["Intervalo promedio", `${num(v.intervalo_promedio_horas, 1)} h`], ["Carga promedio", `${num(v.promedio_carga_litros)} L`], ["Carga máxima", `${num(v.max_carga_litros)} L`],
        ["Máximo en 24 h", `${num(v.max_24h_litros)} L (${num(v.max_24h_en_tanques)} tanques)`], ["Cargas no aprobadas", num(v.no_aprobadas, 0)],
        ["Riesgo (90 días)", humano(v.nivel_riesgo_90d)],
        ["Cupo vigente", v.cupo_vigente_litros === null ? "Sin cupo" : `${num(v.cupo_consumido_litros)} de ${num(v.cupo_vigente_litros)} L (${humano(v.cupo_estado)})`],
      ]), { subtitulo: `Periodo de ${num(v.dias_periodo, 0)} días` }),
      fichas([
        { etiqueta: "Cargas aprobadas", valor: num(v.operaciones, 0) },
        { etiqueta: "Litros", valor: compacto(v.litros), delta: `${num(v.litros_subvencionados, 0)} subvencionados` },
        { etiqueta: "Importe", valor: bs(v.monto) },
        { etiqueta: "Consumo esperado", valor: `${compacto(v.consumo_esperado_litros)} L`, delta: `diferencia ${num(v.diferencia_litros, 1)} L` },
        { etiqueta: "Índice real / esperado", valor: num(v.indice_consumo) },
      ]),
      indicador("Litros por carga", "Evolución cronológica de las cargas aprobadas del vehículo.", (() => {
        const aprobadas = r.operaciones.filter((o) => o.estado === "APROBADA").reverse();
        return lineas(aprobadas.map((o) => dia(o.fecha_hora).slice(0, 5)), [{ nombre: "Litros", color: "var(--serie-1)", valores: aprobadas.map((o) => o.litros_total) }], { formato: (x) => `${num(x, 1)} L` });
      })()),
      tablaExportable("Cargas del periodo", `historial_${v.placa}`, columnasCargas, r.operaciones, { alElegir: (o) => verCarga(o.id_transaccion) }),
      tablaExportable("Alertas del periodo", `alertas_${v.placa}`, [
        { clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "tipo_alerta", titulo: "Tipo", tipo: "humano" },
        { clave: "severidad", titulo: "Severidad", tipo: "estado" }, { clave: "estado", titulo: "Estado", tipo: "estado" },
        { clave: "sucursal", titulo: "Estación" }, { clave: "descripcion", titulo: "Descripción" },
      ], r.alertas, { alElegir: (a) => verAlerta(a.id_alerta), vacio: "Sin alertas en el periodo." }),
    ];
  }, { automatico: false, ayuda: "Escriba una placa y pulse Aplicar." });
}

async function estadistico() {
  const c = await catalogos();
  return reporte([...periodoInicial(30), { nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true }], async (f) => {
    const r = await api.get("/reportes/estadistico", f);
    const total = r.ventas.find((x) => x.nivel === "TOTAL");
    const cerrados = r.tendencia.filter((x) => String(x.dia).slice(0, 10) !== hoyISO());
    return [
      fichas(r.comparacion.map((x) => ({ etiqueta: `${humano(x.tipo_combustible)} (litros)`, valor: compacto(x.litros_actual), ...variacion(x.litros_actual, x.litros_anterior, { subirEsBueno: null }) }))
        .concat(total ? [{ etiqueta: "Importe total", valor: bs(total.monto), delta: `${num(total.operaciones, 0)} cargas` }] : [])),
      indicador("Tendencia diaria y media móvil", "¿Cuál es la dirección de la demanda una vez suavizado el ruido diario?",
        lineas(cerrados.map((x) => dia(x.dia).slice(0, 5)), [
          { nombre: "Litros del día", color: "var(--serie-1)", valores: cerrados.map((x) => x.litros) },
          { nombre: "Media móvil de 7 días", color: "var(--serie-2)", valores: cerrados.map((x) => x.media_movil_7d) },
        ], { formato: (x) => `${compacto(x)} L` }),
        [{ clave: "dia", titulo: "Día", tipo: "dia" }, { clave: "operaciones", titulo: "Cargas", tipo: "num", dec: 0 }, { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 },
          { clave: "media_movil_7d", titulo: "Media 7 días", tipo: "num", dec: 0 }, { clave: "litros_semana_anterior", titulo: "Mismo día, semana anterior", tipo: "num", dec: 0 },
          { clave: "variacion_pct", titulo: "Variación %", tipo: "num", dec: 1 }], r.tendencia),
      tablaExportable("Comparación con el periodo anterior", "comparacion", [
        { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "litros_actual", titulo: "Litros", tipo: "num", dec: 0 }, { clave: "litros_anterior", titulo: "Litros anteriores", tipo: "num", dec: 0 },
        { clave: "operaciones_actual", titulo: "Cargas", tipo: "num", dec: 0 }, { clave: "operaciones_anterior", titulo: "Cargas anteriores", tipo: "num", dec: 0 },
        { clave: "monto_actual", titulo: "Importe", tipo: "bs" }, { clave: "monto_anterior", titulo: "Importe anterior", tipo: "bs" }, { clave: "variacion_pct", titulo: "Variación %", tipo: "num", dec: 1 },
      ], r.comparacion),
      tablaExportable("Ventas por departamento, estación y combustible", "ventas", [
        { clave: "nivel", titulo: "Nivel", tipo: "humano" }, { clave: "departamento", titulo: "Departamento" }, { clave: "sucursal", titulo: "Estación" }, { clave: "tipo_combustible", titulo: "Combustible" },
        { clave: "operaciones", titulo: "Cargas", tipo: "num", dec: 0 }, { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 },
        { clave: "litros_subvencionados", titulo: "Subvencionados", tipo: "num", dec: 0 }, { clave: "litros_internacionales", titulo: "Internacionales", tipo: "num", dec: 0 },
        { clave: "monto", titulo: "Importe", tipo: "bs" }, { clave: "vehiculos", titulo: "Vehículos", tipo: "num", dec: 0 }, { clave: "promedio_carga", titulo: "Litros por carga", tipo: "num", dec: 1 },
        { clave: "participacion_pct", titulo: "Participación %", tipo: "num" }, { clave: "puesto", titulo: "Puesto", tipo: "num", dec: 0 },
      ], r.ventas),
      tablaExportable("Vehículos con mayor consumo", "ranking", [
        { clave: "puesto", titulo: "Puesto", tipo: "num", dec: 0 }, { clave: "placa", titulo: "Placa" }, { clave: "categoria", titulo: "Categoría" },
        { clave: "cilindrada_cc", titulo: "Cilindrada", tipo: "num", dec: 0 }, { clave: "cargas", titulo: "Cargas", tipo: "num", dec: 0 },
        { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 }, { clave: "indice_consumo", titulo: "Índice", tipo: "num" }, { clave: "cuartil", titulo: "Cuartil", tipo: "num", dec: 0 },
      ], r.ranking),
    ];
  });
}

function deAlertas() {
  return reporte(periodoInicial(90), async (f) => {
    const r = await api.get("/reportes/alertas", f);
    const severidades = Object.keys(COLOR_SEVERIDAD).map((k) => ({ clave: k.toLowerCase(), nombre: humano(k), color: COLOR_SEVERIDAD[k] }));
    const celdas = [];
    const franjas = ["h00_06", "h06_12", "h12_18", "h18_24"];
    const columnasTipo = [{ clave: "tipo_alerta", titulo: "Tipo", tipo: "humano" }, ...severidades.map((s) => ({ clave: s.clave, titulo: s.nombre, tipo: "num", dec: 0 })), { clave: "total", titulo: "Total", tipo: "num", dec: 0 }];
    return [
      fichas(r.por_estado.map((e) => ({ etiqueta: humano(e.estado), valor: num(e.alertas, 0), delta: `${num(e.porcentaje, 1)} % · ${num(e.dias_promedio_gestion, 1)} días de gestión` }))),
      indicador("Alertas por tipo y severidad", "Clasificación de las alertas del periodo.",
        barras(r.por_tipo.filter((x) => x.tipo_alerta && x.tipo_alerta !== "TOTAL"), { etiqueta: (x) => humano(x.tipo_alerta), series: severidades, apilado: true, formato: (x) => num(x, 0) }),
        columnasTipo, r.por_tipo),
      tablaExportable("Vehículos reincidentes", "reincidentes", [
        { clave: "placa", titulo: "Placa" }, { clave: "alertas", titulo: "Alertas", tipo: "num", dec: 0 }, { clave: "tipos_distintos", titulo: "Reglas", tipo: "num", dec: 0 },
        { clave: "semanas", titulo: "Semanas", tipo: "num", dec: 0 }, { clave: "tipos", titulo: "Detalle" }, { clave: "ultima_alerta", titulo: "Última", tipo: "fecha" },
        { clave: "nivel_riesgo_90d", titulo: "Riesgo", tipo: "humano" },
      ], r.reincidentes),
      tablaExportable("Distribución por día y franja horaria", "temporal", [
        { clave: "dia", titulo: "Día" }, { clave: franjas[0], titulo: "00–06", tipo: "num", dec: 0 }, { clave: franjas[1], titulo: "06–12", tipo: "num", dec: 0 },
        { clave: franjas[2], titulo: "12–18", tipo: "num", dec: 0 }, { clave: franjas[3], titulo: "18–24", tipo: "num", dec: 0 }, { clave: "total", titulo: "Total", tipo: "num", dec: 0 },
      ], r.temporal),
    ];
  });
}

export default async function reportes() {
  const boton = el("div", { class: "acciones no-imprimir" }, el("button", {
    class: "boton secundario mini", type: "button",
    onclick: async (ev) => {
      const b = ev.target;
      b.disabled = true;
      try { await api.post("/reportes/refrescar"); b.textContent = "Resúmenes actualizados"; } catch (e) { b.textContent = e.message; }
    },
  }, "Actualizar resúmenes (vistas materializadas)"));
  return el("div", {}, boton, pestanas([["Historial de consumo", historial], ["Estadístico", estadistico], ["Alertas", deAlertas]]));
}

