// Resumen inicial según el rol.
import { api } from "../api.js";
import { el, tabla, tarjeta, fichas, variacion, num, compacto, bs } from "../ui.js";
import { sesion, tiene, CONSULTA } from "../estado.js";

async function resumenGestion() {
  const [panel, alertas, estaciones] = await Promise.all([
    api.get("/dashboard/operativo"), api.get("/alertas/resumen"), api.get("/estaciones"),
  ]);
  const { actual, anterior } = panel.indicadores.kpis_operativos;
  const abiertas = alertas.filter((a) => ["ABIERTA", "EN_REVISION"].includes(a.estado));
  const criticas = estaciones.filter((e) => (e.autonomia_min_dias !== null && e.autonomia_min_dias < 4) || e.nivel_pct < 30);
  return el("div", { class: "pila" },
    fichas([
      { etiqueta: "Litros despachados (30 días)", valor: compacto(actual.litros), ...variacion(actual.litros, anterior.litros, { subirEsBueno: null }) },
      { etiqueta: "Cargas aprobadas", valor: compacto(actual.operaciones), ...variacion(actual.operaciones, anterior.operaciones, { subirEsBueno: null }) },
      { etiqueta: "Importe (Bs)", valor: compacto(actual.monto), ...variacion(actual.monto, anterior.monto) },
      { etiqueta: "Alertas sin cerrar", valor: num(abiertas.reduce((t, a) => t + a.alertas, 0), 0), delta: `${num(abiertas.reduce((t, a) => t + a.altas_criticas, 0), 0)} altas o críticas` },
      { etiqueta: "Estaciones en atención", valor: num(criticas.length, 0), delta: "autonomía < 4 días o nivel < 30 %" },
    ]),
    tarjeta("Estaciones con menor autonomía", tabla([
      { clave: "codigo_anh", titulo: "Código" }, { clave: "nombre", titulo: "Estación" }, { clave: "ciudad", titulo: "Ciudad" },
      { clave: "saldo_estimado", titulo: "Saldo estimado (L)", tipo: "num", dec: 0 },
      { clave: "nivel_pct", titulo: "Nivel %", tipo: "num", dec: 1 },
      { clave: "autonomia_min_dias", titulo: "Autonomía mínima (días)", tipo: "num", dec: 1 },
    ], [...estaciones].sort((a, b) => (a.autonomia_min_dias ?? 1e9) - (b.autonomia_min_dias ?? 1e9)).slice(0, 8),
    { alElegir: () => { location.hash = "#/estaciones"; } })));
}

async function resumenOperador() {
  const id = sesion.usuario.id_sucursal;
  const [estacion, cargas] = await Promise.all([api.get(`/estaciones/${id}`), api.get("/operaciones", { tamano: 10 })]);
  return el("div", { class: "pila" },
    fichas(estacion.tanques.map((t) => ({
      etiqueta: `Tanque de ${t.tipo_combustible.toLowerCase()}`,
      valor: `${compacto(t.saldo_estimado)} L`,
      delta: `${num(t.nivel_pct, 1)} % · autonomía ${num(t.autonomia_dias, 1)} días`,
    }))),
    tarjeta("Últimas cargas de la estación", tabla([
      { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "placa", titulo: "Placa" },
      { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "litros_total", titulo: "Litros", tipo: "num" },
      { clave: "monto_total", titulo: "Importe", ver: (f) => bs(f.monto_total) }, { clave: "estado", titulo: "Estado", tipo: "estado" },
    ], cargas.filas, { vacio: "No hay cargas en los últimos 7 días." })));
}

export default async function inicio() {
  if (tiene(...CONSULTA)) return resumenGestion();
  return resumenOperador();
}
