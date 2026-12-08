// Usuarios del servicio y propietarios de vehículos.
import { api } from "../api.js";
import { el, tabla, listado, filtros, formulario, tarjeta, dialogo, datos, avisar, activo, num, bs, dia, fecha } from "../ui.js";
import { catalogos, tiene } from "../estado.js";
import { verVehiculo } from "./vehiculos.js";

export function formularioPersona(p, alGuardar) {
  return formulario([
    { nombre: "ci", etiqueta: "Cédula de identidad", requerido: true, largo: 15, valor: p?.ci },
    { nombre: "nombres", etiqueta: "Nombres", requerido: true, largo: 100, valor: p?.nombres },
    { nombre: "apellidos", etiqueta: "Apellidos", requerido: true, largo: 100, valor: p?.apellidos },
    { nombre: "fecha_nacimiento", etiqueta: "Fecha de nacimiento", tipo: "date", valor: p?.fecha_nacimiento?.slice(0, 10) },
    { nombre: "telefono", etiqueta: "Teléfono", largo: 15, valor: p?.telefono },
    { nombre: "correo", etiqueta: "Correo", tipo: "email", largo: 120, valor: p?.correo },
    { nombre: "activa", etiqueta: "Activa", tipo: "checkbox", valor: p ? p.activa === 1 : true },
  ], {
    alEnviar: async (d) => {
      const r = await (p ? api.put(`/personas/${p.id_persona}`, d) : api.post("/personas", d));
      avisar("Persona guardada.", "exito");
      alGuardar(r.id_persona);
    },
  });
}

export function verPersona(id, alCambiar) {
  dialogo("Ficha del usuario / propietario", async (d) => {
    const [p, c] = await Promise.all([api.get(`/personas/${id}`), catalogos()]);
    const reabrir = () => { d.close(); alCambiar?.(); verPersona(id, alCambiar); };
    const consumo = p.consumo;
    const partes = [
      datos([["Nombre", p.nombre_completo], ["Cédula", p.ci], ["Nacimiento", dia(p.fecha_nacimiento)], ["Teléfono", p.telefono], ["Correo", p.correo], ["Estado", activo(p.activa)]]),
      el("h3", {}, "Consumo como propietario"),
      consumo ? datos([["Vehículos", num(consumo.vehiculos, 0)], ["Cargas", num(consumo.operaciones, 0)], ["Litros totales", num(consumo.litros_total, 0)],
        ["Litros (30 días)", num(consumo.litros_30d, 0)], ["Importe (30 días)", bs(consumo.monto_30d)], ["Última carga", fecha(consumo.ultima_carga)]])
        : el("div", { class: "tenue" }, "No tiene vehículos registrados."),
      el("h3", {}, "Vehículos"),
      tabla([{ clave: "placa", titulo: "Placa" }, { clave: "marca", titulo: "Marca" }, { clave: "modelo", titulo: "Modelo" }, { clave: "categoria", titulo: "Categoría" },
        { clave: "tipo_combustible", titulo: "Combustible" }, { clave: "activo", titulo: "Estado", tipo: "activo" }],
      p.lista_vehiculos, { alElegir: (v) => verVehiculo(v.id_vehiculo), vacio: "Sin vehículos." }),
      el("h3", {}, "Huellas (plantillas sintéticas)"),
      tabla([{ clave: "dedo", titulo: "Dedo", tipo: "humano" }, { clave: "fecha_registro", titulo: "Registro", tipo: "fecha" }, { clave: "activa", titulo: "Estado", tipo: "activo" },
        ...(tiene("ADMIN") ? [{ titulo: "", ver: (h) => el("button", { class: "boton secundario mini", type: "button", onclick: async () => { await api.put(`/huellas/${h.id_huella}`, { activa: h.activa !== 1 }); reabrir(); } }, h.activa === 1 ? "Desactivar" : "Activar") }] : [])],
      p.lista_huellas, { vacio: "Sin huellas registradas." }),
      el("h3", {}, "Cupos subvencionados"),
      tabla([{ clave: "placa", titulo: "Placa" }, { clave: "periodo_inicio", titulo: "Desde", tipo: "dia" }, { clave: "periodo_fin", titulo: "Hasta", tipo: "dia" },
        { clave: "litros_asignados", titulo: "Asignados", tipo: "num" }, { clave: "litros_consumidos", titulo: "Consumidos", tipo: "num" }, { clave: "estado", titulo: "Estado", tipo: "estado" }],
      p.subvenciones, { vacio: "Sin cupos asignados." }),
    ];
    if (tiene("ADMIN")) {
      partes.push(el("h3", {}, "Registrar huella"), formulario([{ nombre: "dedo", etiqueta: "Dedo", tipo: "select", opciones: c.dedos, requerido: true, vacio: "Elija…" }],
        { boton: "Registrar", alEnviar: async (v) => { await api.post(`/personas/${id}/huellas`, v); reabrir(); } }),
      el("h3", {}, "Editar datos"), formularioPersona(p, reabrir));
    }
    return el("div", {}, partes);
  });
}

export default async function personas() {
  const barra = filtros([
    { nombre: "texto", etiqueta: "Nombre o cédula", largo: 80 },
    { nombre: "solo_propietarios", etiqueta: "Solo propietarios", tipo: "checkbox" },
    { nombre: "orden", etiqueta: "Orden", tipo: "select", opciones: [["nombre", "Nombre"], ["vehiculos", "Más vehículos"], ["registro", "Registro reciente"]], requerido: true },
  ], () => lista.recargar());
  const lista = listado([
    { clave: "ci", titulo: "Cédula" }, { clave: "nombre_completo", titulo: "Nombre" }, { clave: "telefono", titulo: "Teléfono" },
    { clave: "vehiculos", titulo: "Vehículos", tipo: "num", dec: 0 }, { clave: "huellas", titulo: "Huellas", tipo: "num", dec: 0 },
    { clave: "fecha_registro", titulo: "Registro", tipo: "dia" }, { clave: "activa", titulo: "Estado", tipo: "activo" },
  ], (pagina, tamano) => api.get("/personas", { ...barra.valores(), pagina, tamano }), { alElegir: (f) => verPersona(f.id_persona, () => lista.recargar(false)), nombre: "personas" });
  const nueva = tiene("ADMIN") ? el("button", { class: "boton", type: "button", onclick: () => dialogo("Nueva persona", (d) => formularioPersona(null, (id) => { d.close(); lista.recargar(); verPersona(id); })) }, "Nueva persona") : null;
  return el("div", {}, barra, tarjeta(null, lista, { acciones: nueva }));
}
