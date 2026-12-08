// Administración de cuentas de la aplicación (solo ADMIN).
import { api } from "../api.js";
import { el, listado, filtros, formulario, tarjeta, dialogo, datos, avisar, confirmar, activo, estado, num, fecha, humano } from "../ui.js";
import { catalogos, sesion, opEstaciones } from "../estado.js";

/** La contraseña temporal se muestra una sola vez y no se guarda en el navegador. */
function mostrarClave(r, usuario) {
  dialogo("Contraseña temporal", el("div", { class: "pila" },
    datos([["Usuario", usuario], ["Contraseña temporal", el("code", {}, r.clave_temporal)]]),
    el("p", { class: "tenue" }, r.mensaje)));
}

function camposCuenta(c, roles, u) {
  return [
    { nombre: "rol", etiqueta: "Rol", tipo: "select", requerido: true, vacio: "Elija…", opciones: roles.map((r) => [r.codigo, humano(r.codigo)]), valor: u?.rol },
    { nombre: "id_sucursal", etiqueta: "Estación (solo operadores)", tipo: "select", opciones: opEstaciones(c), vacio: "Ninguna", numerico: true, valor: u?.id_sucursal },
  ];
}

function verUsuario(u, c, roles, alCambiar) {
  dialogo(`Cuenta ${u.username}`, (d) => {
    const propia = u.id_usuario === sesion.usuario.id_usuario;
    const accion = (texto, pregunta, ejecutar) => el("button", {
      class: "boton secundario", type: "button",
      onclick: async () => {
        if (!(await confirmar(pregunta))) return;
        try { await ejecutar(); d.close(); alCambiar(); } catch (e) { avisar(e.message, "error"); }
      },
    }, texto);
    return el("div", {},
      datos([["Nombre", u.nombre_completo], ["Correo", u.correo], ["Estado", activo(u.activo)], ["Intentos fallidos", num(u.intentos_fallidos, 0)],
        ["Bloqueada hasta", fecha(u.bloqueado_hasta)], ["Último acceso", fecha(u.ultimo_acceso)], ["Creada", fecha(u.fecha_creacion)],
        ["Debe cambiar la clave", u.debe_cambiar_clave === "S" ? "Sí" : "No"], ["Clave inicializada", u.tiene_clave === "S" ? "Sí" : "No"]]),
      propia ? el("p", { class: "tenue" }, "Es su propia cuenta: otro administrador debe modificarla.") : [
        el("h3", {}, "Rol y estado"),
        formulario([...camposCuenta(c, roles, u), { nombre: "activo", etiqueta: "Cuenta activa", tipo: "checkbox", valor: u.activo === 1 }], {
          alEnviar: async (v) => { await api.put(`/usuarios/${u.id_usuario}`, v); avisar("Cuenta actualizada.", "exito"); d.close(); alCambiar(); },
        }),
        el("h3", {}, "Credenciales"),
        el("div", { class: "acciones" },
          accion("Restablecer contraseña", `¿Restablecer la contraseña de ${u.username}?`, async () => mostrarClave(await api.post(`/usuarios/${u.id_usuario}/restablecer-clave`), u.username)),
          accion("Desbloquear", `¿Desbloquear la cuenta ${u.username}?`, async () => { const r = await api.post(`/usuarios/${u.id_usuario}/desbloquear`); avisar(r.mensaje, "exito"); })),
      ]);
  });
}

export default async function usuarios() {
  const [c, roles] = await Promise.all([catalogos(), api.get("/usuarios/roles")]);
  const barra = filtros([
    { nombre: "texto", etiqueta: "Usuario o nombre", largo: 60 },
    { nombre: "rol", etiqueta: "Rol", tipo: "select", opciones: roles.map((r) => [r.codigo, humano(r.codigo)]), vacio: "Todos" },
    { nombre: "activo", etiqueta: "Estado", tipo: "select", opciones: [["true", "Activas"], ["false", "Inactivas"]], vacio: "Todas" },
  ], () => lista.recargar());
  const lista = listado([
    { clave: "username", titulo: "Usuario" }, { clave: "nombre_completo", titulo: "Nombre" }, { clave: "rol", titulo: "Rol", tipo: "humano" },
    { clave: "sucursal", titulo: "Estación" }, { clave: "ultimo_acceso", titulo: "Último acceso", tipo: "fecha" },
    { titulo: "Bloqueo", ver: (f) => (f.bloqueado_hasta && new Date(f.bloqueado_hasta) > new Date() ? estado("CUENTA_BLOQUEADA") : "—") },
    { clave: "activo", titulo: "Estado", tipo: "activo" },
  ], (pagina, tamano) => api.get("/usuarios", { ...barra.valores(), pagina, tamano }),
  { alElegir: (u) => verUsuario(u, c, roles, () => lista.recargar(false)), nombre: "usuarios" });
  const nueva = formulario([
    { nombre: "username", etiqueta: "Nombre de usuario", requerido: true, largo: 50, patron: "[a-z][a-z0-9._]{2,49}", ejemplo: "nombre.apellido" },
    { nombre: "ci", etiqueta: "Cédula de la persona registrada", requerido: true, largo: 15 },
    ...camposCuenta(c, roles),
  ], {
    boton: "Crear cuenta", limpiar: true,
    alEnviar: async ({ ci, ...d }) => {
      const r = await api.get("/personas", { texto: ci, tamano: 10 });
      const persona = r.filas.find((p) => p.ci === ci.toUpperCase());
      if (!persona) throw new Error(`No hay una persona registrada con cédula ${ci}. Regístrela primero en Propietarios.`);
      const creada = await api.post("/usuarios", { ...d, id_persona: persona.id_persona });
      mostrarClave(creada, d.username);
      lista.recargar();
    },
  });
  return el("div", { class: "pila" }, barra, tarjeta("Cuentas", lista),
    tarjeta("Roles", el("dl", { class: "datos" }, roles.map((r) => el("div", {}, el("dt", {}, humano(r.codigo)), el("dd", {}, r.descripcion))))),
    tarjeta("Nueva cuenta", nueva, { subtitulo: "Se genera una contraseña temporal que deberá cambiarse en el primer ingreso." }));
}
