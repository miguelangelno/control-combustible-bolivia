// Vehículos y cupos de combustible subvencionado.
import { api } from "../api.js";
import { el, tabla, listado, filtros, formulario, tarjeta, pestanas, dialogo, datos, fichas, avisar, confirmar, activo, estado, num, hoyISO } from "../ui.js";
import { catalogos, tiene, opCategorias, opModelos, CONTROL } from "../estado.js";
import { verCarga } from "./operaciones.js";
import { verAlerta } from "./alertas.js";
import { verPersona } from "./personas.js";

function formularioVehiculo(c, v, alGuardar) {
  const f = formulario([
    { nombre: "placa", etiqueta: "Placa", requerido: true, largo: 12, valor: v?.placa },
    { nombre: "id_modelo", etiqueta: "Modelo", tipo: "select", opciones: opModelos(c), requerido: true, vacio: "Elija…", numerico: true, valor: v?.id_modelo, ancho: true },
    { nombre: "ci", etiqueta: "Cédula del propietario", requerido: !v, largo: 15, ejemplo: v ? "Sin cambios" : "" },
    { nombre: "nro_chasis", etiqueta: "Número de chasis", largo: 17, valor: v?.nro_chasis },
    { nombre: "color", etiqueta: "Color", largo: 30, valor: v?.color },
    { nombre: "activo", etiqueta: "Activo", tipo: "checkbox", valor: v ? v.activo === 1 : true },
  ], {
    alEnviar: async ({ ci, ...d }) => {
      let idPersona = v?.id_propietario;
      if (ci) {
        const r = await api.get("/personas", { texto: ci, tamano: 10 });
        const persona = r.filas.find((p) => p.ci === ci.toUpperCase());
        if (!persona) throw new Error(`No hay una persona registrada con cédula ${ci}.`);
        idPersona = persona.id_persona;
      }
      const cuerpo = { ...d, id_persona: idPersona };
      const r = await (v ? api.put(`/vehiculos/${v.id_vehiculo}`, cuerpo) : api.post("/vehiculos", cuerpo));
      avisar("Vehículo guardado.", "exito");
      alGuardar(r.id_vehiculo);
    },
  });
  return f;
}

export function verVehiculo(id, alCambiar) {
  dialogo("Ficha del vehículo", async (d) => {
    const [v, c] = await Promise.all([api.get(`/vehiculos/${id}`), catalogos()]);
    const reabrir = () => { d.close(); alCambiar?.(); verVehiculo(id, alCambiar); };
    const consumo = v.consumo ?? {};
    const propietario = tiene(...CONTROL)
      ? el("button", { class: "boton secundario mini", type: "button", onclick: () => verPersona(v.id_propietario) }, v.propietario)
      : v.propietario;
    const partes = [
      datos([["Placa", v.placa], ["Vehículo", `${v.marca} ${v.modelo} ${v.anio_modelo}`], ["Categoría", v.categoria],
        ["Combustible", v.tipo_combustible], ["Cilindrada", `${num(v.cilindrada_cc, 0)} cc`], ["Tanque", `${num(v.capacidad_tanque_litros)} L`],
        ["Rendimiento", `${num(v.consumo_km_por_litro)} km/L`], ["Autonomía con tanque lleno", `${num(v.autonomia_horas_tanque_lleno, 1)} h`],
        ["Consumo esperado por día", `${num(v.consumo_esperado_litros_dia)} L`], ["Color", v.color], ["Chasis", v.nro_chasis],
        ["RFID", v.codigo_rfid], ["Propietario", propietario], ["Estado", activo(v.activo)]]),
      el("h3", {}, "Consumo de los últimos 30 días frente al esperado"),
      fichas([
        { etiqueta: "Esperado", valor: `${num(consumo.esperado_30d, 1)} L` },
        { etiqueta: "Real", valor: `${num(consumo.real_30d, 1)} L` },
        { etiqueta: "Diferencia", valor: `${num(consumo.diferencia_litros, 1)} L` },
        { etiqueta: "Índice real / esperado", valor: num(consumo.indice_consumo), delta: `${num(consumo.cargas_30d, 0)} cargas` },
      ]),
      el("h3", {}, "Cupos subvencionados"),
      tabla([{ clave: "periodo_inicio", titulo: "Desde", tipo: "dia" }, { clave: "periodo_fin", titulo: "Hasta", tipo: "dia" }, { clave: "titular", titulo: "Titular" },
        { clave: "litros_asignados", titulo: "Asignados", tipo: "num" }, { clave: "litros_consumidos", titulo: "Consumidos", tipo: "num" },
        { clave: "litros_disponibles", titulo: "Disponibles", tipo: "num" }, { clave: "estado", titulo: "Estado", tipo: "estado" }],
      v.subvenciones, { vacio: "Sin cupos asignados." }),
      el("h3", {}, "Últimas cargas"),
      tabla([{ clave: "fecha_hora", titulo: "Fecha", tipo: "fecha" }, { clave: "sucursal", titulo: "Estación" },
        { clave: "litros_total", titulo: "Litros", tipo: "num" }, { clave: "litros_subvencionados", titulo: "Subvencionados", tipo: "num" },
        { clave: "monto_total", titulo: "Importe", tipo: "bs" }, { clave: "estado", titulo: "Estado", tipo: "estado" }],
      v.cargas, { alElegir: (f) => verCarga(f.id_transaccion), vacio: "Sin cargas." }),
      el("h3", {}, "Alertas"),
      tabla([{ clave: "fecha_alerta", titulo: "Fecha", tipo: "fecha" }, { clave: "tipo_alerta", titulo: "Tipo", tipo: "humano" },
        { clave: "severidad", titulo: "Severidad", tipo: "estado" }, { clave: "estado", titulo: "Estado", tipo: "estado" }],
      v.alertas, { alElegir: (f) => verAlerta(f.id_alerta), vacio: "Sin alertas." }),
    ];
    if (tiene("ADMIN")) partes.push(el("h3", {}, "Editar vehículo"), formularioVehiculo(c, v, reabrir));
    return el("div", {}, partes);
  });
}

async function lista() {
  const c = await catalogos();
  const barra = filtros([
    { nombre: "placa", etiqueta: "Placa (inicio)", largo: 12 },
    { nombre: "id_categoria", etiqueta: "Categoría", tipo: "select", opciones: opCategorias(c), vacio: "Todas", numerico: true },
    { nombre: "combustible", etiqueta: "Combustible", tipo: "select", opciones: c.tipos_combustible, vacio: "Todos" },
    { nombre: "activo", etiqueta: "Estado", tipo: "select", opciones: [["true", "Activos"], ["false", "Inactivos"]], vacio: "Todos" },
  ], () => filas.recargar());
  const filas = listado([
    { clave: "placa", titulo: "Placa" }, { clave: "marca", titulo: "Marca" }, { clave: "modelo", titulo: "Modelo" }, { clave: "anio_modelo", titulo: "Año" },
    { clave: "categoria", titulo: "Categoría" }, { clave: "tipo_combustible", titulo: "Combustible" },
    { clave: "cilindrada_cc", titulo: "Cilindrada", tipo: "num", dec: 0 }, { clave: "capacidad_tanque_litros", titulo: "Tanque (L)", tipo: "num" },
    { clave: "propietario", titulo: "Propietario" }, { clave: "activo", titulo: "Estado", tipo: "activo" },
  ], (pagina, tamano) => api.get("/vehiculos", { ...barra.valores(), pagina, tamano }),
  { alElegir: (f) => verVehiculo(f.id_vehiculo, () => filas.recargar(false)), nombre: "vehiculos" });
  const nuevo = tiene("ADMIN") ? el("button", { class: "boton", type: "button", onclick: () => dialogo("Nuevo vehículo", (d) => formularioVehiculo(c, null, (id) => { d.close(); filas.recargar(); verVehiculo(id); })) }, "Nuevo vehículo") : null;
  return el("div", {}, barra, tarjeta(null, filas, { acciones: nuevo }));
}

async function subvenciones() {
  const c = await catalogos();
  const mesActual = hoyISO().slice(0, 7);
  const barra = filtros([
    { nombre: "mes", etiqueta: "Mes", tipo: "month", valor: mesActual },
    { nombre: "placa", etiqueta: "Placa", largo: 12 },
    { nombre: "estado", etiqueta: "Estado", tipo: "select", opciones: c.estados_subvencion, vacio: "Todos" },
  ], () => filas.recargar());
  const consulta = () => { const { mes, ...resto } = barra.valores(); return { ...resto, mes: mes ? `${mes}-01` : undefined }; };
  const cambiar = (f, nuevo) => async () => {
    if (!(await confirmar(`¿Cambiar el cupo de ${f.placa} a ${nuevo}?`))) return;
    try { await api.put(`/subvenciones/${f.id_subvencion}`, { estado: nuevo }); filas.recargar(false); } catch (e) { avisar(e.message, "error"); }
  };
  const boton = (f, texto, nuevo) => el("button", { class: "boton secundario mini", type: "button", onclick: cambiar(f, nuevo) }, texto);
  const filas = listado([
    { clave: "placa", titulo: "Placa" }, { clave: "titular", titulo: "Titular" },
    { clave: "periodo_inicio", titulo: "Desde", tipo: "dia" }, { clave: "periodo_fin", titulo: "Hasta", tipo: "dia" },
    { clave: "litros_asignados", titulo: "Asignados", tipo: "num" }, { clave: "litros_consumidos", titulo: "Consumidos", tipo: "num" },
    { clave: "litros_disponibles", titulo: "Disponibles", tipo: "num" }, { titulo: "Estado", ver: (f) => estado(f.estado) },
    ...(tiene("ADMIN") ? [{ titulo: "", ver: (f) => el("div", { class: "acciones" },
      f.estado === "VIGENTE" ? boton(f, "Suspender", "SUSPENDIDA") : null,
      f.estado === "SUSPENDIDA" ? boton(f, "Reactivar", "VIGENTE") : null,
      f.estado !== "BAJA" ? boton(f, "Dar de baja", "BAJA") : null) }] : []),
  ], (pagina, tamano) => api.get("/subvenciones", { ...consulta(), pagina, tamano }), { nombre: "subvenciones" });
  const partes = [barra, tarjeta("Cupos del mes", filas)];
  if (tiene("ADMIN")) {
    partes.push(tarjeta("Generar los cupos de un mes", formulario([
      { nombre: "mes", etiqueta: "Mes", tipo: "month", requerido: true, valor: mesActual },
    ], { boton: "Generar", alEnviar: async ({ mes }) => { const r = await api.post("/subvenciones/generar", { mes: `${mes}-01` }); avisar(r.mensaje, "exito"); filas.recargar(); } }),
    { subtitulo: "Asigna el cupo reglamentario a los vehículos activos que todavía no lo tienen." }),
    tarjeta("Asignar un cupo individual", formulario([
      { nombre: "placa", etiqueta: "Placa", requerido: true, largo: 12 },
      { nombre: "periodo_inicio", etiqueta: "Desde", tipo: "date", requerido: true },
      { nombre: "periodo_fin", etiqueta: "Hasta", tipo: "date", requerido: true },
      { nombre: "litros", etiqueta: "Litros (vacío = regla vigente)", tipo: "number", min: 1 },
    ], {
      limpiar: true,
      alEnviar: async ({ placa, ...d }) => {
        const buscada = placa.replaceAll(" ", "").toUpperCase();
        const r = await api.get("/vehiculos", { placa: buscada, tamano: 10 });
        const v = r.filas.find((x) => x.placa === buscada);
        if (!v) throw new Error(`No existe un vehículo con placa ${buscada}.`);
        await api.post("/subvenciones", { ...d, id_vehiculo: v.id_vehiculo, id_persona: v.id_propietario });
        avisar("Cupo asignado al propietario del vehículo.", "exito");
        filas.recargar();
      },
    })));
  }
  return el("div", { class: "pila" }, partes);
}

export default async function vehiculos() {
  return pestanas([["Vehículos", lista], ["Cupos subvencionados", subvenciones]]);
}
