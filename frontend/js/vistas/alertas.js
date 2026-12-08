// Alertas de comportamiento irregular y su seguimiento.
import { api } from "../api.js";
import { el, listado, filtros, formulario, tarjeta, dialogo, datos, fichas, avisar, estado, num, fecha, humano, hoyISO } from "../ui.js";
import { catalogos, tiene, opEstaciones, CONTROL } from "../estado.js";
import { verCarga, historialCambios } from "./operaciones.js";

const SIGUIENTES = { ABIERTA: ["EN_REVISION", "ATENDIDA", "DESCARTADA"], EN_REVISION: ["ABIERTA", "ATENDIDA", "DESCARTADA"] };

export function verAlerta(id, alCambiar) {
  dialogo(`Alerta ${id}`, async (d) => {
    const a = await api.get(`/alertas/${id}`);
    const reabrir = () => { d.close(); alCambiar?.(); verAlerta(id, alCambiar); };
    const partes = [
      datos([["Tipo", humano(a.tipo_alerta)], ["Severidad", estado(a.severidad)], ["Estado", estado(a.estado)], ["Fecha", fecha(a.fecha_alerta)],
        ["Estación", a.sucursal], ["Placa", a.placa], ["Persona", a.persona], ["Revisor", a.revisor],
        ["Fecha de revisión", fecha(a.fecha_revision)], ["Días de gestión", num(a.dias_gestion, 1)],
        ["Regla aplicada", a.regla_codigo ? `${a.regla_codigo} = ${num(a.regla_valor)}` : "—"],
        ...(a.distancia_km !== null && a.distancia_km !== undefined ? [["Distancia", `${num(a.distancia_km, 1)} km`], ["Tiempo transcurrido", `${num(a.tiempo_transcurrido_min, 0)} min`]] : [])]),
      el("p", {}, a.descripcion),
      a.resolucion ? el("p", {}, el("b", {}, "Resolución: "), a.resolucion) : null,
      a.id_transaccion ? el("button", { class: "boton secundario mini", type: "button", onclick: () => verCarga(a.id_transaccion) }, "Ver la carga asociada") : null,
    ];
    if (tiene(...CONTROL)) {
      if (SIGUIENTES[a.estado]) {
        partes.push(el("h3", {}, "Cambiar el estado"), formulario([
          { nombre: "estado", etiqueta: "Nuevo estado", tipo: "select", opciones: SIGUIENTES[a.estado], requerido: true, vacio: "Elija…" },
          { nombre: "resolucion", etiqueta: "Resolución (obligatoria al cerrar)", largo: 255, ancho: true },
        ], { boton: "Actualizar", alEnviar: async (v) => { const r = await api.post(`/alertas/${id}/estado`, v); avisar(r.mensaje, "exito"); reabrir(); } }));
        const revisores = await api.get("/usuarios/revisores");
        partes.push(el("h3", {}, "Asignar revisor"), formulario([
          { nombre: "id_usuario", etiqueta: "Revisor", tipo: "select", numerico: true, requerido: true, vacio: "Elija…", opciones: revisores.map((u) => [u.id_usuario, `${u.nombre_completo} (${humano(u.rol)})`]) },
        ], { boton: "Asignar", alEnviar: async (v) => { const r = await api.post(`/alertas/${id}/asignar`, v); avisar(r.mensaje, "exito"); reabrir(); } }));
      }
      if (a.seguimiento) partes.push(el("h3", {}, "Seguimiento registrado en la bitácora"), historialCambios(a.seguimiento));
    }
    return el("div", {}, partes);
  });
}

export default async function alertas(resto = []) {
  const c = await catalogos();
  const cabecera = el("div", {});
  const resumir = async () => {
    const r = await api.get("/alertas/resumen");
    cabecera.replaceChildren(fichas(c.estados_alerta.map((e) => {
      const x = r.find((f) => f.estado === e);
      return { etiqueta: humano(e), valor: num(x?.alertas ?? 0, 0), delta: `${num(x?.altas_criticas ?? 0, 0)} altas o críticas` };
    })));
  };
  await resumir();
  const barra = filtros([
    { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(-89) },
    { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
    { nombre: "estado", etiqueta: "Estado", tipo: "select", opciones: c.estados_alerta, vacio: "Todos" },
    { nombre: "severidad", etiqueta: "Severidad", tipo: "select", opciones: c.severidades, vacio: "Todas" },
    { nombre: "tipo", etiqueta: "Tipo", tipo: "select", opciones: c.tipos_alerta, vacio: "Todos" },
    { nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true },
    { nombre: "placa", etiqueta: "Placa", largo: 12 },
    { nombre: "orden", etiqueta: "Orden", tipo: "select", requerido: true, opciones: [["fecha_desc", "Más recientes"], ["severidad", "Severidad"], ["antiguedad", "Más antiguas"]] },
  ], () => lista.recargar());
  const lista = listado([
    { clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "tipo_alerta", titulo: "Tipo", tipo: "humano" },
    { clave: "severidad", titulo: "Severidad", tipo: "estado" }, { clave: "estado", titulo: "Estado", tipo: "estado" },
    { clave: "placa", titulo: "Placa" }, { clave: "sucursal", titulo: "Estación" }, { clave: "revisor", titulo: "Revisor" },
    { clave: "dias_gestion", titulo: "Días", tipo: "num", dec: 1 },
  ], (pagina, tamano) => api.get("/alertas", { ...barra.valores(), pagina, tamano }),
  { alElegir: (f) => verAlerta(f.id_alerta, () => { lista.recargar(false); resumir(); }), nombre: "alertas" });
  const partes = [cabecera, barra, tarjeta("Seguimiento de alertas", lista)];
  if (tiene(...CONTROL)) {
    partes.push(tarjeta("Ejecutar el análisis de reglas", formulario([
      { nombre: "desde", etiqueta: "Desde", tipo: "date", requerido: true, valor: hoyISO(-6) },
      { nombre: "hasta", etiqueta: "Hasta", tipo: "date", requerido: true, valor: hoyISO() },
    ], { boton: "Analizar", alEnviar: async (v) => { const r = await api.post("/alertas/analisis", v); avisar(r.mensaje, "exito"); lista.recargar(); resumir(); } }),
    { subtitulo: "Evalúa todas las reglas sobre el periodo (máximo 92 días) sin duplicar alertas ya generadas." }));
  }
  if (resto[0]) verAlerta(Number(resto[0]));
  return el("div", { class: "pila" }, partes);
}
