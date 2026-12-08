// Reclamos de calidad del combustible.
import { api } from "../api.js";
import { el, listado, filtros, formulario, tarjeta, avisar, estado, hoyISO } from "../ui.js";
import { catalogos, sesion, tiene, opEstaciones, CONTROL } from "../estado.js";

const SIGUIENTES = { ABIERTO: [["EN_ANALISIS", "Analizar"], ["RECHAZADO", "Rechazar"]], EN_ANALISIS: [["RESUELTO", "Resolver"], ["RECHAZADO", "Rechazar"]] };

export default async function reclamos() {
  const c = await catalogos();
  const operador = sesion.usuario.rol === "OPERADOR_ESTACION";
  const barra = filtros([
    { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(-179) },
    { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
    ...(operador ? [] : [{ nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true }]),
    { nombre: "estado", etiqueta: "Estado", tipo: "select", opciones: c.estados_reclamo, vacio: "Todos" },
  ], () => lista.recargar());
  const avanzar = (f, nuevo) => async () => {
    try { const r = await api.post(`/reclamos/${f.id_reclamo}/estado`, { estado: nuevo }); avisar(r.mensaje, "exito"); lista.recargar(false); } catch (e) { avisar(e.message, "error"); }
  };
  const lista = listado([
    { clave: "fecha_reclamo", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" }, { clave: "descripcion", titulo: "Descripción" },
    { clave: "nro_lote", titulo: "Lote" }, { clave: "planta", titulo: "Planta de origen" }, { clave: "placa", titulo: "Placa" }, { clave: "persona", titulo: "Persona" },
    { titulo: "Estado", ver: (f) => estado(f.estado) }, { clave: "fecha_resolucion", titulo: "Resolución", tipo: "fecha" },
    ...(tiene(...CONTROL) ? [{ titulo: "", ver: (f) => el("div", { class: "acciones" }, (SIGUIENTES[f.estado] ?? []).map(([e, t]) => el("button", { class: "boton secundario mini", type: "button", onclick: avanzar(f, e) }, t))) }] : []),
  ], (pagina, tamano) => api.get("/reclamos", { ...barra.valores(), pagina, tamano }), { nombre: "reclamos" });
  const partes = [barra, tarjeta("Reclamos registrados", lista)];

  if (tiene("ADMIN", "OPERADOR_ESTACION", "INSPECTOR_ANH")) {
    const lotes = el("select", { name: "id_despacho" }, el("option", { value: "" }, "Sin identificar"));
    const cargarLotes = async (idSucursal) => {
      lotes.replaceChildren(el("option", { value: "" }, "Sin identificar"));
      if (!idSucursal) return;
      const r = await api.get("/despachos", { id_sucursal: idSucursal, desde: hoyISO(-29), hasta: hoyISO(), tamano: 30 });
      lotes.append(...r.filas.map((x) => el("option", { value: String(x.id_despacho) }, `${x.nro_lote ?? "sin lote"} · ${x.tipo_combustible} · ${x.fecha_hora.slice(0, 10)} · ${x.planta}`)));
    };
    const f = formulario([
      ...(operador ? [] : [{ nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), requerido: true, vacio: "Elija…", numerico: true }]),
      { nombre: "ci", etiqueta: "Cédula del reclamante", largo: 15 },
      { nombre: "placa", etiqueta: "Placa", largo: 12 },
      { nombre: "descripcion", etiqueta: "Descripción (mínimo 10 caracteres)", requerido: true, minimo: 10, largo: 255, ancho: true },
    ], {
      boton: "Registrar reclamo", limpiar: true,
      alEnviar: async (d) => {
        await api.post("/reclamos", { id_sucursal: sesion.usuario.id_sucursal ?? undefined, ...d, id_despacho: lotes.value ? Number(lotes.value) : undefined });
        avisar("Reclamo registrado.", "exito");
        lista.recargar();
      },
    });
    f.querySelector(".error-formulario").before(el("label", { class: "campo ancho" }, el("span", {}, "Lote recibido (últimos 30 días)"), lotes));
    f.controles.id_sucursal?.addEventListener("change", (ev) => cargarLotes(ev.target.value).catch((e) => avisar(e.message, "error")));
    if (operador) await cargarLotes(sesion.usuario.id_sucursal);
    partes.push(tarjeta("Nuevo reclamo", f));
  }
  return el("div", { class: "pila" }, partes);
}
