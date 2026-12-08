// Punto de entrada: sesión, navegación por rol y enrutamiento por fragmento (#/ruta).
import { api, definirPerdidaSesion } from "./api.js";
import { el, vaciar, montar, formulario, avisar, avisarError, humano } from "./ui.js";
import { sesion, tiene, olvidarCatalogos, CONSULTA, CONTROL } from "./estado.js";
import { ocultar } from "./graficas.js";
import inicio from "./vistas/inicio.js";
import operaciones from "./vistas/operaciones.js";
import estaciones from "./vistas/estaciones.js";
import personas from "./vistas/personas.js";
import vehiculos from "./vistas/vehiculos.js";
import alertas from "./vistas/alertas.js";
import reclamos from "./vistas/reclamos.js";
import reportes from "./vistas/reportes.js";
import dashboard from "./vistas/dashboard.js";
import auditoria from "./vistas/auditoria.js";
import usuarios from "./vistas/usuarios.js";
import parametros from "./vistas/parametros.js";

const TODOS = ["ADMIN", "ANALISTA", "INSPECTOR_ANH", "OPERADOR_ESTACION"];
const RUTAS = [
  ["inicio", "Inicio", TODOS, inicio],
  ["dashboard", "Dashboard", CONSULTA, dashboard],
  ["operaciones", "Operaciones", TODOS, operaciones],
  ["estaciones", "Estaciones", TODOS, estaciones],
  ["vehiculos", "Vehículos", CONSULTA, vehiculos],
  ["personas", "Propietarios", CONTROL, personas],
  ["alertas", "Alertas", CONSULTA, alertas],
  ["reclamos", "Reclamos", TODOS, reclamos],
  ["reportes", "Reportes", CONSULTA, reportes],
  ["auditoria", "Auditoría", CONTROL, auditoria],
  ["usuarios", "Usuarios del sistema", ["ADMIN"], usuarios],
  ["parametros", "Reglas y precios", TODOS, parametros],
];

const raiz = document.getElementById("app");

function pantallaAcceso(...contenido) {
  ocultar();
  vaciar(raiz).append(el("div", { class: "acceso" }, el("section", { class: "tarjeta" }, contenido)));
}

function mostrarIngreso() {
  sesion.usuario = null;
  olvidarCatalogos();
  document.querySelectorAll("dialog").forEach((d) => d.close());
  pantallaAcceso(
    el("h1", {}, "Control de abastecimiento de combustibles"),
    el("div", { class: "tenue" }, "Ingrese con su cuenta del sistema."),
    formulario([
      { nombre: "username", etiqueta: "Usuario", requerido: true, autocompletar: "username" },
      { nombre: "clave", etiqueta: "Contraseña", tipo: "password", requerido: true, autocompletar: "current-password" },
    ], {
      boton: "Ingresar",
      alEnviar: async (d) => {
        const r = await api.post("/auth/login", d);
        entrar(r.usuario);
      },
    }));
}

function formularioClave(alTerminar) {
  return formulario([
    { nombre: "actual", etiqueta: "Contraseña actual", tipo: "password", requerido: true, autocompletar: "current-password" },
    { nombre: "nueva", etiqueta: "Nueva contraseña", tipo: "password", requerido: true, minimo: 10, largo: 64, autocompletar: "new-password" },
    { nombre: "repetida", etiqueta: "Repita la nueva contraseña", tipo: "password", requerido: true, autocompletar: "new-password" },
  ], {
    boton: "Cambiar contraseña",
    alEnviar: async ({ actual, nueva, repetida }) => {
      if (nueva !== repetida) throw new Error("Las contraseñas nuevas no coinciden.");
      await api.post("/auth/cambiar-clave", { actual, nueva });
      avisar("Contraseña actualizada.", "exito");
      alTerminar();
    },
  });
}

const REQUISITOS = "Entre 10 y 64 caracteres, con mayúsculas, minúsculas, dígitos y al menos un símbolo.";

function entrar(usuario) {
  sesion.usuario = usuario;
  if (usuario.debe_cambiar_clave) {
    pantallaAcceso(el("h1", {}, "Cambie su contraseña temporal"), el("div", { class: "tenue" }, REQUISITOS),
      formularioClave(async () => { const r = await api.get("/auth/yo"); entrar(r.usuario); }));
    return;
  }
  dibujarMarco();
}

async function salir() {
  try { await api.post("/auth/logout"); } catch (e) { avisarError(e); }
  location.hash = "";
  mostrarIngreso();
}

let contenido = null;
let enlaces = [];

function dibujarMarco() {
  const u = sesion.usuario;
  const disponibles = RUTAS.filter(([, , roles]) => tiene(...roles));
  enlaces = disponibles.map(([id, titulo]) => el("a", { href: `#/${id}` }, titulo));
  contenido = el("main", { id: "contenido" });
  const cambiar = el("a", { href: "#/clave" }, "Cambiar contraseña");
  vaciar(raiz).append(el("div", { class: "marco" },
    el("nav", { class: "lateral", "aria-label": "Principal" },
      el("div", { class: "titulo" }, "Abastecimiento de combustibles"),
      enlaces,
      el("div", { class: "pie" },
        el("div", {}, u.nombre_completo), el("div", {}, humano(u.rol)), u.estacion ? el("div", {}, u.estacion) : null,
        cambiar,
        el("button", { class: "boton mini", type: "button", onclick: salir }, "Cerrar sesión"))),
    contenido));
  navegar();
}

function navegar() {
  if (!sesion.usuario || sesion.usuario.debe_cambiar_clave) return;
  ocultar();
  document.querySelectorAll("dialog").forEach((d) => d.close());
  const [id, ...resto] = location.hash.replace(/^#\//, "").split("/");
  let ruta = RUTAS.find(([r, , roles]) => r === id && tiene(...roles)) ?? RUTAS[0];
  if (id === "clave") ruta = ["clave", "Cambiar contraseña", TODOS, () => el("section", { class: "tarjeta" },
    el("p", { class: "tenue" }, REQUISITOS), formularioClave(() => { location.hash = "#/inicio"; }))];
  const [clave, titulo, , vista] = ruta;
  enlaces.forEach((a) => {
    if (a.getAttribute("href") === `#/${clave}`) a.setAttribute("aria-current", "page");
    else a.removeAttribute("aria-current");
  });
  document.title = `${titulo} · Combustibles`;
  vaciar(contenido).append(el("div", { class: "cabecera" }, el("h1", {}, titulo)));
  const cuerpo = el("div", {});
  contenido.append(cuerpo);
  montar(cuerpo, () => vista(resto));
}

definirPerdidaSesion(() => {
  if (sesion.usuario) { avisar("La sesión terminó. Ingrese nuevamente.", "error"); mostrarIngreso(); }
});
window.addEventListener("hashchange", navegar);

api.get("/auth/yo").then((r) => entrar(r.usuario)).catch(() => mostrarIngreso());
