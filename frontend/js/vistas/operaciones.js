// Registro y consulta de operaciones de abastecimiento.
import { api } from "../api.js";
import { el, vaciar, tabla, listado, filtros, formulario, tarjeta, pestanas, dialogo, datos, estado, avisar, ponerOpciones, num, bs, fecha, humano, hoyISO } from "../ui.js";
import { catalogos, sesion, tiene, opEstaciones, opCategorias, opSurtidores, CONTROL } from "../estado.js";

export const COLUMNAS_CARGA = [
  { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" },
  { clave: "placa", titulo: "Placa", ver: (f) => f.placa ?? "Bidón" }, { clave: "persona_carga", titulo: "Persona" },
  { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "litros_total", titulo: "Litros", tipo: "num" },
  { clave: "litros_subvencionados", titulo: "Subvencionados", tipo: "num" }, { clave: "monto_total", titulo: "Importe", tipo: "bs" },
  { clave: "estado", titulo: "Estado", tipo: "estado" },
];

const plegado = (v) => (v ? el("details", {}, el("summary", {}, "Ver"), el("pre", {}, v)) : "—");

export function historialCambios(filas) {
  return tabla([
    { clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "operacion", titulo: "Operación" },
    { clave: "usuario_app", titulo: "Usuario" }, { clave: "usuario_bd", titulo: "Cuenta BD" },
    { titulo: "Antes", ver: (f) => plegado(f.valores_anteriores) },
    { titulo: "Después", ver: (f) => plegado(f.valores_nuevos) },
  ], filas, { vacio: "Sin cambios registrados en la bitácora." });
}

export function verCarga(id, alCambiar) {
  dialogo(`Carga ${id}`, async (d) => {
    const c = await api.get(`/operaciones/${id}`);
    const partes = [
      datos([
        ["Estado", estado(c.estado)], ["Fecha", fecha(c.fecha_hora)], ["Estación", `${c.codigo_anh} · ${c.sucursal}`],
        ["Surtidor", `${c.surtidor_numero} · ${c.tipo_combustible}`], ["Tipo", humano(c.tipo_carga)], ["Placa", c.placa ?? "—"],
        ["Persona que cargó", c.persona_carga], ["Litros", num(c.litros_total)],
        ["Subvencionados", `${num(c.litros_subvencionados)} L a ${bs(c.precio_subvencionado)}`],
        ["A precio internacional", `${num(c.litros_internacionales)} L a ${bs(c.precio_internacional)}`],
        ["Importe", bs(c.monto_total)], ["Motivo de precio internacional", humano(c.motivo_precio_internacional)],
        ...(c.tipo_carga === "BIDON" ? [["Bidones", `${c.cantidad_bidones} × ${num(c.capacidad_bidon_litros)} L`], ["Uso declarado", c.uso_declarado]] : []),
      ]),
    ];
    if (c.alertas.length) {
      partes.push(el("h3", {}, "Alertas asociadas"), tabla([
        { clave: "tipo_alerta", titulo: "Tipo", tipo: "humano" }, { clave: "severidad", titulo: "Severidad", tipo: "estado" },
        { clave: "estado", titulo: "Estado", tipo: "estado" }, { clave: "descripcion", titulo: "Descripción" },
      ], c.alertas));
    }
    if (tiene(...CONTROL) && c.estado === "APROBADA") {
      partes.push(el("h3", {}, "Anular la carga"), formulario([
        { nombre: "motivo", etiqueta: "Motivo (mínimo 10 caracteres)", requerido: true, minimo: 10, largo: 200, ancho: true },
      ], {
        boton: "Anular",
        alEnviar: async (v) => { const r = await api.post(`/operaciones/${id}/anular`, v); avisar(r.mensaje, "exito"); d.close(); alCambiar?.(); },
      }));
    }
    if (c.historial) partes.push(el("h3", {}, "Historial en la bitácora"), historialCambios(c.historial));
    return el("div", {}, partes);
  });
}

async function consulta() {
  const c = await catalogos();
  const operador = sesion.usuario.rol === "OPERADOR_ESTACION";
  const barra = filtros([
    { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(-6) },
    { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
    ...(operador ? [] : [{ nombre: "id_sucursal", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), vacio: "Todas", numerico: true }]),
    { nombre: "placa", etiqueta: "Placa", largo: 12 },
    { nombre: "combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, vacio: "Todos" },
    { nombre: "id_categoria", etiqueta: "Categoría", tipo: "select", opciones: opCategorias(c), vacio: "Todas", numerico: true },
    { nombre: "tipo_carga", etiqueta: "Tipo", tipo: "select", opciones: ["VEHICULO", "BIDON"], vacio: "Todos" },
    { nombre: "estado", etiqueta: "Estado", tipo: "select", opciones: c.estados_carga, vacio: "Todos" },
  ], () => lista.recargar());
  const lista = listado(COLUMNAS_CARGA, (pagina, tamano) => api.get("/operaciones", { ...barra.valores(), pagina, tamano }),
    { alElegir: (f) => verCarga(f.id_transaccion, () => lista.recargar(false)), nombre: "operaciones" });
  return el("div", {}, barra, tarjeta(null, lista));
}

async function registro() {
  const c = await catalogos();
  const operador = sesion.usuario.rol === "OPERADOR_ESTACION";
  const resultado = el("div", { "aria-live": "polite" });
  const campos = [
    ...(operador ? [] : [{ nombre: "estacion", etiqueta: "Estación", tipo: "select", opciones: opEstaciones(c), requerido: true, vacio: "Elija…", numerico: true }]),
    { nombre: "id_surtidor", etiqueta: "Surtidor", tipo: "select", opciones: operador ? opSurtidores(c) : [], requerido: true, vacio: "Elija…", numerico: true },
    { nombre: "ci", etiqueta: "Cédula del usuario", requerido: true, largo: 15 },
    { nombre: "dedo", etiqueta: "Dedo (huella simulada)", tipo: "select", opciones: c.dedos, vacio: "Cualquiera registrado" },
    { nombre: "placa", etiqueta: "Placa (vacía = carga en bidón)", largo: 12 },
    { nombre: "litros", etiqueta: "Litros", tipo: "number", min: 0.01, max: 5000, paso: "0.01", requerido: true },
    { nombre: "tanque_lleno", etiqueta: "Llenó el tanque", tipo: "checkbox" },
    { nombre: "capacidad_bidon_litros", etiqueta: "Capacidad del bidón (L)", tipo: "number", min: 1, max: 200 },
    { nombre: "cantidad_bidones", etiqueta: "Cantidad de bidones", tipo: "number", min: 1, max: 100, paso: 1 },
    { nombre: "uso_declarado", etiqueta: "Uso declarado", largo: 100 },
    ...(sesion.usuario.rol === "ADMIN" ? [{ nombre: "fecha_hora", etiqueta: "Fecha diferida (opcional)", tipo: "datetime-local" }] : []),
  ];
  const sinEstacion = (d) => { const { estacion, ...resto } = d; return resto; };
  const f = formulario(campos, {
    boton: "Registrar carga",
    alEnviar: async (d) => {
      const r = await api.post("/operaciones", sinEstacion(d));
      avisar(r.mensaje, r.estado === "APROBADA" && !r.alertas ? "exito" : "error");
      vaciar(resultado).append(datos([["Resultado", estado(r.estado)], ["Carga", r.id_transaccion], ["Alertas generadas", r.alertas], ["Detalle", r.mensaje]]),
        el("button", { class: "boton secundario mini", type: "button", onclick: () => verCarga(r.id_transaccion) }, "Ver detalle"));
      f.controles.litros.value = "";
    },
    extra: el("button", {
      class: "boton secundario", type: "button",
      onclick: async () => {
        try {
          const { id_surtidor, ci, placa, litros } = f.leer();
          const q = await api.post("/operaciones/cotizar", { id_surtidor, ci, placa, litros });
          vaciar(resultado).append(datos([
            ["Subvencionados", `${num(q.litros_subvencionados)} L a ${bs(q.precio_subvencionado)}`],
            ["Precio internacional", `${num(q.litros_internacionales)} L a ${bs(q.precio_internacional)}`],
            ["Importe", bs(q.monto_total)], ["Motivo", humano(q.motivo_precio_internacional)],
          ]));
        } catch (e) { vaciar(resultado).append(el("div", { class: "error-formulario" }, e.message)); }
      },
    }, "Cotizar sin registrar"),
  });
  f.controles.estacion?.addEventListener("change", (ev) => ponerOpciones(f.controles.id_surtidor, opSurtidores(c, ev.target.value || -1), { vacio: "Elija…" }));
  // Verificación del vehículo en el surtidor (sin datos personales)
  const ficha = el("div", { class: "tenue pequeno" });
  f.controles.placa.addEventListener("change", async () => {
    const placa = f.controles.placa.value.replaceAll(" ", "").toUpperCase();
    ficha.textContent = "";
    if (placa.length < 5 || sesion.usuario.rol === "ANALISTA") return;
    try {
      const v = await api.get(`/vehiculos/verificar/${encodeURIComponent(placa)}`);
      ficha.textContent = `${v.marca} ${v.modelo} · ${v.categoria} · ${v.tipo_combustible} · tanque ${num(v.capacidad_tanque_litros)} L${v.activo === 1 ? "" : " · INACTIVO"}`;
    } catch (e) { ficha.textContent = e.message; }
  });
  return el("div", { class: "pila" }, tarjeta("Nueva carga", el("div", {}, f, ficha), { subtitulo: "La identificación biométrica se simula con las huellas sintéticas registradas." }), tarjeta("Resultado", resultado));
}

export default async function operaciones() {
  const definiciones = [["Consulta", consulta]];
  if (tiene("ADMIN", "OPERADOR_ESTACION")) definiciones.push(["Registrar carga", registro]);
  return pestanas(definiciones, sesion.usuario.rol === "OPERADOR_ESTACION" ? 1 : 0);
}
