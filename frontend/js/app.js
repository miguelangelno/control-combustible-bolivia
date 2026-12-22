// Punto de entrada: sesión, navegación por rol y enrutamiento por fragmento (#/ruta).
import { api, definirPerdidaSesion } from "./api.js";
import { el, vaciar, montar, formulario, avisar, avisarError, humano } from "./ui.js";
import { sesion, tiene, olvidarCatalogos, CONSULTA, CONTROL } from "./estado.js";
import { ocultar } from "./graficas.js";
import { icono, logo, arteAcceso } from "./iconos.js";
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

// Agrupación del menú lateral (solo presentación; los permisos siguen en RUTAS)
const GRUPOS = [
  ["General", ["inicio", "dashboard"]],
  ["Operación", ["operaciones", "estaciones", "vehiculos", "personas"]],
  ["Control", ["alertas", "reclamos", "reportes", "auditoria"]],
  ["Administración", ["usuarios", "parametros"]],
];
const grupoDe = (id) => GRUPOS.find(([, ids]) => ids.includes(id))?.[0] ?? null;
const MARCA = "Abastecimiento de combustibles";

const raiz = document.getElementById("app");

function pantallaAcceso(...contenido) {
  ocultar();
  vaciar(raiz).append(el("div", { class: "acceso" },
    arteAcceso(),
    el("div", { class: "acceso-panel" },
      el("div", { class: "acceso-contenido" },
        el("div", { class: "acceso-marca" }, el("span", { class: "marca-icono" }, logo()), el("span", {}, MARCA)),
        el("section", { class: "tarjeta" }, contenido)))));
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
let marco = null;
let botonMenu = null;
let marcaMenu = null;

const iniciales = (nombre) => (String(nombre ?? "").trim().split(/\s+/).filter(Boolean)
  .slice(0, 2).map((p) => p[0]).join("") || "?").toUpperCase();

const FECHA_LARGA = new Intl.DateTimeFormat("es-BO", { weekday: "long", day: "numeric", month: "long", year: "numeric" });
function hoyLargo() {
  const t = FECHA_LARGA.format(new Date());
  return t.charAt(0).toUpperCase() + t.slice(1);
}

/** Menú lateral en pantallas angostas: se abre como panel deslizante. */
function alternarMenu(abrir) {
  if (!marco) return;
  const abierto = marco.classList.toggle("menu-abierto", abrir);
  botonMenu?.setAttribute("aria-expanded", String(abierto));
}

/** Coloca el resaltado deslizante del menú bajo el enlace de la página actual. */
function ubicarMarca() {
  if (!marcaMenu) return;
  const activo = enlaces.find((a) => a.hasAttribute("aria-current"));
  if (!activo || !activo.offsetHeight) { marcaMenu.classList.remove("visible"); return; }
  marcaMenu.style.setProperty("--y", `${activo.offsetTop}px`);
  marcaMenu.style.setProperty("--h", `${activo.offsetHeight}px`);
  if (!marcaMenu.classList.contains("visible")) { void marcaMenu.offsetWidth; marcaMenu.classList.add("visible"); }
}

function dibujarMarco() {
  const u = sesion.usuario;
  const disponibles = RUTAS.filter(([, , roles]) => tiene(...roles));
  enlaces = disponibles.map(([id, titulo]) => el("a", { href: `#/${id}` }, icono(id), el("span", {}, titulo)));
  const porId = new Map(disponibles.map(([id], i) => [id, enlaces[i]]));
  const agrupados = new Set(GRUPOS.flatMap(([, ids]) => ids));
  marcaMenu = el("span", { class: "menu-marca", "aria-hidden": "true" });
  const menu = el("div", { class: "menu" }, marcaMenu,
    GRUPOS.map(([nombre, ids]) => {
      const propios = ids.map((id) => porId.get(id)).filter(Boolean);
      return propios.length ? [el("div", { class: "menu-grupo" }, nombre), propios] : null;
    }),
    disponibles.filter(([id]) => !agrupados.has(id)).map(([id]) => porId.get(id)));
  contenido = el("main", { id: "contenido" });
  botonMenu = el("button", {
    class: "boton-menu", type: "button", "aria-label": "Abrir el menú", "aria-expanded": "false", "aria-controls": "menu-principal",
    onclick: () => alternarMenu(),
  }, icono("menu"));
  const nav = el("nav", { class: "lateral", id: "menu-principal", "aria-label": "Principal" },
    el("div", { class: "lateral-marca" }, el("span", { class: "marca-icono" }, logo()), el("div", { class: "titulo" }, MARCA)),
    menu,
    el("div", { class: "pie" },
      el("div", { class: "usuario" },
        el("span", { class: "avatar", "aria-hidden": "true" }, iniciales(u.nombre_completo)),
        el("div", { class: "usuario-datos" },
          el("div", { class: "usuario-nombre" }, u.nombre_completo),
          el("div", { class: "usuario-rol" }, humano(u.rol)),
          u.estacion ? el("div", { class: "usuario-rol" }, u.estacion) : null)),
      el("div", { class: "pie-acciones" },
        el("a", { href: "#/clave" }, icono("clave"), el("span", {}, "Cambiar contraseña")),
        el("button", { type: "button", onclick: salir }, icono("salir"), el("span", {}, "Cerrar sesión")))));
  nav.addEventListener("click", (ev) => { if (ev.target.closest("a")) alternarMenu(false); });
  marco = el("div", { class: "marco" },
    el("header", { class: "barra-movil" }, botonMenu, el("span", { class: "marca-icono" }, logo()), el("span", { class: "titulo" }, MARCA)),
    nav,
    el("div", { class: "velo", onclick: () => alternarMenu(false) }),
    contenido);
  vaciar(raiz).append(marco);
  const vigilar = new ResizeObserver(ubicarMarca);
  vigilar.observe(menu);
  enlaces.forEach((a) => vigilar.observe(a));
  navegar();
}

function navegar() {
  if (!sesion.usuario || sesion.usuario.debe_cambiar_clave) return;
  ocultar();
  alternarMenu(false);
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
  ubicarMarca();
  document.title = `${titulo} · Combustibles`;
  const grupo = grupoDe(clave);
  vaciar(contenido).append(el("header", { class: "cabecera" },
    el("div", { class: "cabecera-titulo" },
      el("span", { class: "cabecera-icono" }, icono(clave)),
      el("div", {}, grupo ? el("div", { class: "miga" }, grupo) : null, el("h1", {}, titulo))),
    el("div", { class: "cabecera-fecha" }, icono("calendario"), el("span", {}, hoyLargo()))));
  const cuerpo = el("div", { class: "cuerpo" });
  contenido.append(cuerpo);
  montar(cuerpo, () => vista(resto));
}

definirPerdidaSesion(() => {
  if (sesion.usuario) { avisar("La sesión terminó. Ingrese nuevamente.", "error"); mostrarIngreso(); }
});
window.addEventListener("hashchange", navegar);
document.addEventListener("keydown", (ev) => {
  if (ev.key === "Escape" && marco?.classList.contains("menu-abierto")) alternarMenu(false);
});

api.get("/auth/yo").then((r) => entrar(r.usuario)).catch(() => mostrarIngreso());
