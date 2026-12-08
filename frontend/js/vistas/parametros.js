// Precios de combustible y reglas de negocio configurables.
import { api } from "../api.js";
import { el, tabla, formulario, tarjeta, pestanas, avisar, confirmar, estado, humano } from "../ui.js";
import { catalogos, tiene, CONSULTA } from "../estado.js";

async function precios() {
  const [filas, c] = await Promise.all([api.get("/catalogos/precios"), catalogos()]);
  const zona = el("div", {});
  const dibujar = (lista) => zona.replaceChildren(tabla([
    { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "tipo_precio", titulo: "Tipo de precio", tipo: "humano" },
    { clave: "precio_unidad", titulo: "Precio por litro", tipo: "bs" }, { clave: "vigente_desde", titulo: "Desde", tipo: "fecha" },
    { clave: "vigente_hasta", titulo: "Hasta", tipo: "fecha" }, { titulo: "Situación", ver: (f) => (f.vigente === "S" ? estado("VIGENTE") : "Histórico") },
  ], lista));
  dibujar(filas);
  const partes = [tarjeta("Precios", zona)];
  if (tiene("ADMIN")) {
    partes.push(tarjeta("Publicar un precio nuevo", formulario([
      { nombre: "tipo_combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, requerido: true, vacio: "Elija…" },
      { nombre: "tipo_precio", etiqueta: "Tipo", tipo: "select", opciones: c.tipos_precio, requerido: true, vacio: "Elija…" },
      { nombre: "precio", etiqueta: "Precio por litro (Bs)", tipo: "number", min: 0.01, max: 1000, paso: "0.01", requerido: true },
      { nombre: "vigente_desde", etiqueta: "Vigente desde (vacío = ahora)", tipo: "datetime-local" },
    ], { limpiar: true, alEnviar: async (d) => { await api.post("/configuracion/precios", d); avisar("Precio publicado. El anterior queda en el historial.", "exito"); dibujar(await api.get("/catalogos/precios")); } })));
  }
  return el("div", { class: "pila" }, partes);
}

async function reglas() {
  const [filas, c] = await Promise.all([api.get("/catalogos/reglas"), catalogos()]);
  const zona = el("div", {});
  const refrescar = async () => dibujar(await api.get("/catalogos/reglas"));
  const alternar = (f) => async () => {
    if (!(await confirmar(`¿${f.activa === 1 ? "Desactivar" : "Activar"} la regla ${f.codigo}?`))) return;
    try { await api.put(`/configuracion/reglas/${f.id_regla}`, { activa: f.activa !== 1 }); await refrescar(); } catch (e) { avisar(e.message, "error"); }
  };
  function dibujar(lista) {
    zona.replaceChildren(tabla([
      { clave: "codigo", titulo: "Código" }, { clave: "descripcion", titulo: "Descripción" }, { titulo: "Combustible", ver: (f) => (f.tipo_combustible ? humano(f.tipo_combustible) : "Todos") },
      { clave: "valor_numerico", titulo: "Valor", tipo: "num", dec: 4 }, { clave: "vigente_desde", titulo: "Desde", tipo: "fecha" }, { clave: "vigente_hasta", titulo: "Hasta", tipo: "fecha" },
      { clave: "activa", titulo: "Estado", tipo: "activo" },
      ...(tiene("ADMIN") ? [{ titulo: "", ver: (f) => el("button", { class: "boton secundario mini", type: "button", onclick: alternar(f) }, f.activa === 1 ? "Desactivar" : "Activar") }] : []),
    ], lista));
  }
  dibujar(filas);
  const partes = [tarjeta("Reglas de negocio", zona, { subtitulo: "Los umbrales de detección se leen de esta tabla: cambiarlos no requiere modificar código." })];
  if (tiene("ADMIN")) {
    partes.push(tarjeta("Fijar un valor nuevo", formulario([
      { nombre: "codigo", etiqueta: "Código", tipo: "select", requerido: true, vacio: "Elija…", opciones: [...new Set(filas.map((f) => f.codigo))].map((x) => [x, x]) },
      { nombre: "tipo_combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, vacio: "Todos" },
      { nombre: "valor", etiqueta: "Valor", tipo: "number", min: 0, requerido: true },
      { nombre: "descripcion", etiqueta: "Descripción", largo: 255, ancho: true },
    ], { limpiar: true, alEnviar: async (d) => { await api.post("/configuracion/reglas", d); avisar("Regla actualizada. El valor anterior queda cerrado en el historial.", "exito"); await refrescar(); } })));
  }
  return el("div", { class: "pila" }, partes);
}

export default async function parametros() {
  const definiciones = [["Precios", precios]];
  if (tiene(...CONSULTA)) definiciones.push(["Reglas de negocio", reglas]);
  return pestanas(definiciones);
}
