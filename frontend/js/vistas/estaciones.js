// Estaciones, tanques, despachos desde planta, mediciones e inspecciones.
import { api } from "../api.js";
import { el, tabla, listado, filtros, formulario, tarjeta, pestanas, dialogo, datos, avisar, activo, num, hoyISO } from "../ui.js";
import { catalogos, olvidarCatalogos, sesion, tiene, opEstaciones, opLocalidades, opPlantas, CONSULTA, CONTROL } from "../estado.js";

const operador = () => sesion.usuario.rol === "OPERADOR_ESTACION";

function formularioEstacion(c, e, alGuardar) {
  return formulario([
    { nombre: "codigo_anh", etiqueta: "Código ANH", requerido: true, largo: 30, valor: e?.codigo_anh },
    { nombre: "nombre", etiqueta: "Nombre", requerido: true, largo: 120, valor: e?.nombre },
    { nombre: "empresa", etiqueta: "Empresa", requerido: true, largo: 150, valor: e?.empresa },
    { nombre: "id_localidad", etiqueta: "Localidad", tipo: "select", opciones: opLocalidades(c), requerido: true, vacio: "Elija…", numerico: true, valor: e?.id_localidad },
    { nombre: "zona", etiqueta: "Zona", largo: 60, valor: e?.zona },
    { nombre: "direccion", etiqueta: "Dirección", largo: 200, valor: e?.direccion },
    { nombre: "latitud", etiqueta: "Latitud", tipo: "number", min: -23, max: -9.5, requerido: true, valor: e?.latitud },
    { nombre: "longitud", etiqueta: "Longitud", tipo: "number", min: -70, max: -57, requerido: true, valor: e?.longitud },
    { nombre: "activa", etiqueta: "Activa", tipo: "checkbox", valor: e ? e.activa === 1 : true },
  ], {
    alEnviar: async (d) => {
      await (e ? api.put(`/estaciones/${e.id_sucursal}`, d) : api.post("/estaciones", d));
      olvidarCatalogos();
      avisar("Estación guardada.", "exito");
      alGuardar();
    },
  });
}

function verEstacion(id, alCambiar) {
  dialogo("Estación de servicio", async (d) => {
    const [e, c] = await Promise.all([api.get(`/estaciones/${id}`), catalogos()]);
    const reabrir = () => { d.close(); alCambiar?.(); verEstacion(id, alCambiar); };
    const partes = [
      datos([["Código ANH", e.codigo_anh], ["Nombre", e.nombre], ["Empresa", e.empresa], ["Ubicación", `${e.ciudad}, ${e.departamento}`],
        ["Zona", e.zona], ["Dirección", e.direccion], ["Coordenadas", `${e.latitud}, ${e.longitud}`], ["Estado", activo(e.activa)]]),
      el("h3", {}, "Tanques: balance volumétrico"),
      tabla([
        { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "capacidad_litros", titulo: "Capacidad", tipo: "num", dec: 0 },
        { clave: "recibido_litros", titulo: "Recibido", tipo: "num", dec: 0 }, { clave: "vendido_litros", titulo: "Vendido", tipo: "num", dec: 0 },
        { clave: "saldo_estimado", titulo: "Saldo estimado", tipo: "num", dec: 0 }, { clave: "nivel_pct", titulo: "Nivel %", tipo: "num", dec: 1 },
        { clave: "autonomia_dias", titulo: "Autonomía (días)", tipo: "num", dec: 1 },
        { clave: "diferencia_acumulada", titulo: "Diferencia medida (L)", tipo: "num", dec: 1 },
        { clave: "mediciones_fuera_rango", titulo: "Fuera de rango", tipo: "num", dec: 0 },
      ], e.tanques),
      el("h3", {}, "Surtidores"),
      tabla([{ clave: "numero", titulo: "Número" }, { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "activo", titulo: "Estado", tipo: "activo" }], e.surtidores),
    ];
    if (tiene("ADMIN")) {
      partes.push(
        el("h3", {}, "Editar estación"), formularioEstacion(c, e, reabrir),
        el("h3", {}, "Nuevo surtidor"), formulario([
          { nombre: "numero", etiqueta: "Número", tipo: "number", min: 1, max: 99, paso: 1, requerido: true },
          { nombre: "tipo_combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, requerido: true, vacio: "Elija…" },
        ], { alEnviar: async (v) => { await api.post("/surtidores", { ...v, id_sucursal: id, activo: true }); olvidarCatalogos(); reabrir(); } }),
        el("h3", {}, "Nuevo tanque"), formulario([
          { nombre: "tipo_combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, requerido: true, vacio: "Elija…" },
          { nombre: "capacidad_litros", etiqueta: "Capacidad (L)", tipo: "number", min: 1, requerido: true },
          { nombre: "stock_inicial_litros", etiqueta: "Stock inicial (L)", tipo: "number", min: 0, requerido: true },
        ], { alEnviar: async (v) => { await api.post("/tanques", { ...v, id_sucursal: id, activo: true }); reabrir(); } }));
    }
    return el("div", {}, partes);
  });
}

async function listaEstaciones() {
  const [filas, c] = await Promise.all([api.get("/estaciones"), catalogos()]);
  const raiz = el("div", { class: "pila" });
  const dibujar = (lista) => tabla([
    { clave: "codigo_anh", titulo: "Código" }, { clave: "nombre", titulo: "Estación" }, { clave: "ciudad", titulo: "Ciudad" },
    { clave: "departamento", titulo: "Departamento" }, { clave: "tanques", titulo: "Tanques", tipo: "num", dec: 0 },
    { clave: "saldo_estimado", titulo: "Saldo (L)", tipo: "num", dec: 0 }, { clave: "nivel_pct", titulo: "Nivel %", tipo: "num", dec: 1 },
    { clave: "autonomia_min_dias", titulo: "Autonomía mínima (días)", tipo: "num", dec: 1 },
    { clave: "mediciones_fuera_rango", titulo: "Mediciones fuera de rango", tipo: "num", dec: 0 }, { clave: "activa", titulo: "Estado", tipo: "activo" },
  ], lista, { alElegir: (f) => verEstacion(f.id_sucursal, refrescar) });
  const zona = el("div", {}, dibujar(filas));
  const refrescar = async () => zona.replaceChildren(dibujar(await api.get("/estaciones")));
  raiz.append(tarjeta(null, zona, { acciones: tiene("ADMIN") ? el("button", { class: "boton", type: "button", onclick: () => dialogo("Nueva estación", (d) => formularioEstacion(c, null, () => { d.close(); refrescar(); })) }, "Nueva estación") : null }));
  return raiz;
}

function filtrosMovimiento(c, alAplicar, dias = 29) {
  return filtros([
    { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(-dias) },
    { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
    ...(operador() ? [] : [{ nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true }]),
    { nombre: "combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, vacio: "Todos" },
  ], alAplicar);
}

async function despachos() {
  const c = await catalogos();
  const barra = filtrosMovimiento(c, () => lista.recargar());
  const lista = listado([
    { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" }, { clave: "planta", titulo: "Planta YPFB" },
    { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "nro_lote", titulo: "Lote" },
    { clave: "litros", titulo: "Litros", tipo: "num", dec: 0 }, { clave: "placa_cisterna", titulo: "Cisterna" },
  ], (pagina, tamano) => api.get("/despachos", { ...barra.valores(), pagina, tamano }), { nombre: "despachos" });
  const partes = [barra, tarjeta("Combustible recibido", lista)];
  if (tiene("ADMIN", "OPERADOR_ESTACION")) {
    partes.push(tarjeta("Registrar recepción", formulario([
      ...(operador() ? [] : [{ nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), requerido: true, vacio: "Elija…", numerico: true }]),
      { nombre: "id_planta", etiqueta: "Planta de origen", tipo: "select", opciones: opPlantas(c), requerido: true, vacio: "Elija…", numerico: true },
      { nombre: "tipo_combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, requerido: true, vacio: "Elija…" },
      { nombre: "nro_lote", etiqueta: "Número de lote", largo: 40 },
      { nombre: "litros", etiqueta: "Litros", tipo: "number", min: 1, requerido: true },
      { nombre: "placa_cisterna", etiqueta: "Placa de la cisterna", largo: 10 },
    ], {
      limpiar: true,
      alEnviar: async (d) => { await api.post("/despachos", { id_sucursal: sesion.usuario.id_sucursal ?? undefined, ...d }); avisar("Recepción registrada.", "exito"); lista.recargar(); },
    })));
  }
  return el("div", { class: "pila" }, partes);
}

async function mediciones() {
  const c = await catalogos();
  const barra = filtrosMovimiento(c, () => lista.recargar());
  const nombres = new Map(c.estaciones.map((e) => [e.id_sucursal, e.nombre]));
  const lista = listado([
    { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { titulo: "Estación", ver: (f) => nombres.get(f.id_sucursal) ?? f.id_sucursal },
    { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "litros_medidos", titulo: "Medido (L)", tipo: "num", dec: 1 },
    { clave: "saldo_estimado", titulo: "Estimado (L)", tipo: "num", dec: 1 }, { clave: "diferencia_litros", titulo: "Diferencia acumulada", tipo: "num", dec: 1 },
    { clave: "diferencia_incremental", titulo: "Diferencia desde la anterior", tipo: "num", dec: 1 },
    { clave: "pct_capacidad", titulo: "% capacidad", tipo: "num", dec: 3 }, { clave: "observaciones", titulo: "Observaciones" },
  ], (pagina, tamano) => api.get("/mediciones", { ...barra.valores(), pagina, tamano }), { nombre: "mediciones" });
  const partes = [barra, tarjeta("Mediciones físicas frente al saldo estimado", lista)];
  if (tiene("ADMIN", "OPERADOR_ESTACION", "INSPECTOR_ANH")) {
    const tanques = el("select", { name: "id_tanque", required: true });
    const cargarTanques = async (id) => {
      tanques.replaceChildren(el("option", { value: "" }, "Elija…"));
      if (!id) return;
      const e = await api.get(`/estaciones/${id}`);
      tanques.append(...e.tanques.map((t) => el("option", { value: String(t.id_tanque) }, `${t.tipo_combustible} · estimado ${num(t.saldo_estimado, 0)} L`)));
    };
    const estacion = operador() ? null : el("select", { onchange: (ev) => cargarTanques(ev.target.value) },
      el("option", { value: "" }, "Elija…"), opEstaciones(c).map(([v, t]) => el("option", { value: String(v) }, t)));
    if (operador()) await cargarTanques(sesion.usuario.id_sucursal);
    const f = formulario([
      { nombre: "litros_medidos", etiqueta: "Litros medidos", tipo: "number", min: 0, requerido: true },
      { nombre: "observaciones", etiqueta: "Observaciones", largo: 255 },
    ], {
      limpiar: true,
      alEnviar: async (d) => {
        if (!tanques.value) throw new Error("Elija el tanque medido.");
        const r = await api.post("/mediciones", { ...d, id_tanque: Number(tanques.value) });
        avisar(`Medición registrada. Diferencia: ${num(r.diferencia_litros)} L (${num(r.diferencia_pct, 3)} % de la capacidad).${r.alertas ? " Se generó una alerta." : ""}`, r.alertas ? "error" : "exito");
        lista.recargar();
      },
    });
    f.prepend(...[estacion && el("label", { class: "campo" }, el("span", {}, "Estación"), estacion), el("label", { class: "campo" }, el("span", {}, "Tanque *"), tanques)].filter(Boolean));
    partes.push(tarjeta("Registrar medición", f));
  }
  return el("div", { class: "pila" }, partes);
}

async function inspecciones() {
  const c = await catalogos();
  const barra = filtros([
    { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(-179) },
    { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
    { nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true },
    { nombre: "resultado", etiqueta: "Resultado", tipo: "select", opciones: c.resultados_inspeccion, vacio: "Todos" },
  ], () => lista.recargar());
  const lista = listado([
    { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" }, { clave: "inspector", titulo: "Inspector" },
    { clave: "resultado", titulo: "Resultado", tipo: "estado" }, { clave: "observaciones", titulo: "Observaciones" },
  ], (pagina, tamano) => api.get("/inspecciones", { ...barra.valores(), pagina, tamano }), { nombre: "inspecciones" });
  const partes = [barra, tarjeta("Inspecciones de la ANH", lista)];
  if (tiene(...CONTROL)) {
    partes.push(tarjeta("Registrar inspección", formulario([
      { nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), requerido: true, vacio: "Elija…", numerico: true },
      { nombre: "inspector", etiqueta: "Inspector", requerido: true, largo: 100, valor: sesion.usuario.nombre_completo },
      { nombre: "resultado", etiqueta: "Resultado", tipo: "select", opciones: c.resultados_inspeccion, requerido: true, vacio: "Elija…" },
      { nombre: "observaciones", etiqueta: "Observaciones", tipo: "textarea", largo: 4000, ancho: true },
    ], { limpiar: true, alEnviar: async (d) => { await api.post("/inspecciones", d); avisar("Inspección registrada.", "exito"); lista.recargar(); } })));
  }
  return el("div", { class: "pila" }, partes);
}

export default async function estaciones() {
  const definiciones = [["Estaciones", listaEstaciones], ["Despachos de planta", despachos], ["Mediciones", mediciones]];
  if (tiene(...CONSULTA)) definiciones.push(["Inspecciones", inspecciones]);
  return pestanas(definiciones);
}
