// Componentes de interfaz. Todo el texto se inserta con textContent: los datos
// provenientes de la base nunca se interpretan como HTML.
import { icono } from "./iconos.js";

const sinMovimiento = () => window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;

export function el(etiqueta, propiedades = {}, ...hijos) {
  const nodo = document.createElement(etiqueta);
  for (const [clave, valor] of Object.entries(propiedades || {})) {
    if (valor === undefined || valor === null || valor === false) continue;
    if (clave === "class") nodo.className = valor;
    else if (clave.startsWith("on")) nodo.addEventListener(clave.slice(2), valor);
    else if (clave in nodo && typeof valor !== "string") nodo[clave] = valor;
    else nodo.setAttribute(clave, valor === true ? "" : valor);
  }
  agregar(nodo, hijos);
  return nodo;
}

export function agregar(nodo, hijos) {
  for (const h of [hijos].flat(Infinity)) {
    if (h === undefined || h === null || h === false) continue;
    nodo.append(h instanceof Node ? h : document.createTextNode(String(h)));
  }
  return nodo;
}

export const vaciar = (nodo) => { nodo.replaceChildren(); return nodo; };

// ---------------------------------------------------------------- formatos
const nf = (dec) => new Intl.NumberFormat("es-BO", { maximumFractionDigits: dec });
export const num = (v, dec = 2) => (v === null || v === undefined ? "—" : nf(dec).format(v));
export const compacto = (v) => (v === null || v === undefined ? "—"
  : Math.abs(v) >= 10000 ? new Intl.NumberFormat("es-BO", { notation: "compact", maximumFractionDigits: 1 }).format(v)
    : num(v, 1));
export const bs = (v) => (v === null || v === undefined ? "—" : `Bs ${num(v, 2)}`);
const dos = (n) => String(n).padStart(2, "0");
export function dia(v) {
  if (!v) return "—";
  const [a, m, d] = String(v).slice(0, 10).split("-");
  return `${d}/${m}/${a}`;
}
export const fecha = (v) => (v ? `${dia(v)} ${String(v).slice(11, 16)}` : "—");
export function hoyISO(desplazarDias = 0) {
  const f = new Date();
  f.setDate(f.getDate() + desplazarDias);
  return `${f.getFullYear()}-${dos(f.getMonth() + 1)}-${dos(f.getDate())}`;
}
// Códigos de la base que necesitan tildes o una redacción propia
const NOMBRES = {
  CRITICA: "Crítica", CRITICO: "Crítico", ATENCION: "Atención", EN_REVISION: "En revisión", EN_ANALISIS: "En análisis",
  UBICACION_IMPOSIBLE: "Ubicación imposible", EXCEDE_CAPACIDAD_TANQUE: "Excede la capacidad del tanque",
  USO_BIDON_SOSPECHOSO: "Uso sospechoso de bidón", CONCENTRACION_PROPIETARIO: "Concentración por propietario",
  DIFERENCIA_VOLUMETRICA: "Diferencia volumétrica", VENTAS_INUSUALES_ESTACION: "Ventas inusuales en estación",
  ADMIN: "Administrador", INSPECTOR_ANH: "Inspector ANH", OPERADOR_ESTACION: "Operador de estación",
  EXITO: "Éxito", FALLO_CLAVE: "Contraseña incorrecta", CIERRE_SESION: "Cierre de sesión",
  VEHICULO: "Vehículo", BIDON: "Bidón", CARGA_EN_BIDON: "Carga en bidón", VEHICULO_SIN_SUBVENCION: "Vehículo sin subvención",
  LIMITE_VEHICULOS_EXCEDIDO: "Límite de vehículos excedido", INDICE_DERECHO: "Índice derecho", INDICE_IZQUIERDO: "Índice izquierdo",
};
export const humano = (v) => (v ? NOMBRES[v] ?? String(v).replaceAll("_", " ").toLowerCase().replace(/^./, (c) => c.toUpperCase()) : "—");
export const siNo = (v) => (v === 1 || v === true || v === "S" ? "Sí" : "No");

const TONOS = {
  APROBADA: "bueno", ANULADA: "", RECHAZADA: "critico",
  ABIERTA: "serio", EN_REVISION: "aviso", ATENDIDA: "bueno", DESCARTADA: "",
  BAJA: "", MEDIA: "aviso", ALTA: "serio", CRITICA: "critico",
  ABIERTO: "serio", EN_ANALISIS: "aviso", RESUELTO: "bueno", RECHAZADO: "",
  VIGENTE: "bueno", AGOTADA: "aviso", SUSPENDIDA: "serio",
  CONFORME: "bueno", OBSERVADA: "aviso", PRECINTADA: "critico",
  CRITICO: "critico", ATENCION: "aviso", NORMAL: "bueno",
  EXITO: "bueno", FALLO_CLAVE: "serio", CUENTA_BLOQUEADA: "critico", USUARIO_INEXISTENTE: "serio", CUENTA_INACTIVA: "aviso",
};
export const estado = (v) => (v ? el("span", { class: `estado ${TONOS[v] ?? ""}` }, humano(v)) : "—");
export const activo = (v) => el("span", { class: `estado ${v === 1 ? "bueno" : ""}` }, v === 1 ? "Activo" : "Inactivo");

// ---------------------------------------------------------------- avisos
export function avisar(mensaje, tipo = "info") {
  const nodo = el("div", { class: `aviso ${tipo}`, role: "status" },
    el("span", { class: "aviso-icono" }, icono(tipo === "exito" || tipo === "error" ? tipo : "info")),
    el("span", { class: "aviso-texto" }, mensaje));
  document.getElementById("avisos").append(nodo);
  const duracion = tipo === "error" ? 9000 : 6000;
  setTimeout(() => nodo.classList.add("saliendo"), duracion - 300);
  setTimeout(() => nodo.remove(), duracion);
}
export const avisarError = (e) => avisar(e.message || String(e), "error");

// ---------------------------------------------------------------- tablas
const PLACA = /^\d{3,4}[A-Z]{3}$/;

/** columnas: [{clave, titulo, tipo: "num"|"fecha"|"dia"|"estado"|"activo"|"bs"|"humano", ver(fila)}] */
export function tabla(columnas, filas, { alElegir, vacio = "Sin registros para los filtros elegidos." } = {}) {
  if (!filas?.length) return el("div", { class: "vacio" }, vacio);
  const valor = (c, f) => {
    if (c.ver) return c.ver(f);
    const v = f[c.clave];
    switch (c.tipo) {
      case "num": return num(v, c.dec ?? 2);
      case "bs": return bs(v);
      case "fecha": return fecha(v);
      case "dia": return dia(v);
      case "estado": return estado(v);
      case "activo": return activo(v);
      case "humano": return humano(v);
      default: return v ?? "—";
    }
  };
  const clase = (c) => (["num", "bs"].includes(c.tipo) ? "num" : ["fecha", "dia", "estado", "activo"].includes(c.tipo) ? "corto" : "");
  // Las placas se muestran como una pequeña matrícula (solo presentación)
  const celda = (c, f) => {
    const v = valor(c, f);
    return c.clave === "placa" && typeof v === "string" && PLACA.test(v) ? el("span", { class: "placa" }, v) : v;
  };
  return el("div", { class: "tabla-marco" }, el("table", {},
    el("thead", {}, el("tr", {}, columnas.map((c) => el("th", { class: clase(c) === "num" ? "num" : "", scope: "col" }, c.titulo)))),
    el("tbody", {}, filas.map((f) => el("tr", alElegir ? {
      class: "activable", tabindex: "0",
      onclick: (ev) => { if (!ev.target.closest("button,a")) alElegir(f); },
      onkeydown: (ev) => { if (ev.key === "Enter" && ev.target.tagName === "TR") alElegir(f); },
    } : {}, columnas.map((c) => el("td", { class: clase(c) }, celda(c, f))))))));
}

export function csv(nombre, columnas, filas) {
  const celda = (v) => {
    let t = v === null || v === undefined ? "" : String(v);
    if (/^[=+\-@]/.test(t) && Number.isNaN(Number(t))) t = `'${t}`;   // evita fórmulas en hojas de cálculo
    return `"${t.replaceAll('"', '""')}"`;
  };
  const lineas = [columnas.map((c) => celda(c.titulo)).join(";"),
    ...filas.map((f) => columnas.map((c) => celda(f[c.clave])).join(";"))];
  const url = URL.createObjectURL(new Blob([String.fromCharCode(0xFEFF) + lineas.join("\r\n")], { type: "text/csv;charset=utf-8" }));
  el("a", { href: url, download: `${nombre}.csv` }).click();
  URL.revokeObjectURL(url);
}

/** Tabla paginada en el servidor. cargar(pagina, tamano) -> {total, filas} */
export function listado(columnas, cargar, opciones = {}) {
  const tamano = opciones.tamano ?? 20;
  let pagina = 1;
  const raiz = el("div", {});
  async function pintar() {
    raiz.classList.add("cargando");
    try {
      const r = await cargar(pagina, tamano);
      const paginas = Math.max(1, Math.ceil(r.total / tamano));
      vaciar(raiz).append(
        tabla(columnas, r.filas, opciones),
        el("div", { class: "paginador" },
          el("span", { class: "tenue pequeno" }, `${num(r.total, 0)} registros · página ${pagina} de ${num(paginas, 0)}`),
          el("div", { class: "acciones" },
            el("button", { class: "boton secundario mini", type: "button", disabled: !r.filas.length, onclick: () => csv(opciones.nombre ?? "listado", columnas, r.filas) }, "Exportar CSV"),
            el("button", { class: "boton secundario mini", type: "button", disabled: pagina <= 1, onclick: () => { pagina -= 1; pintar(); } }, "‹ Anterior"),
            el("button", { class: "boton secundario mini", type: "button", disabled: pagina >= paginas, onclick: () => { pagina += 1; pintar(); } }, "Siguiente ›"))));
    } catch (e) {
      vaciar(raiz).append(el("div", { class: "vacio" }, e.message));
    } finally {
      raiz.classList.remove("cargando");
    }
  }
  pintar();
  raiz.recargar = (desdeElInicio = true) => { if (desdeElInicio) pagina = 1; return pintar(); };
  return raiz;
}

// ---------------------------------------------------------------- formularios
function control(c) {
  const comun = { name: c.nombre, required: c.requerido, autocomplete: c.autocompletar ?? "off" };
  if (c.tipo === "select") {
    const s = el("select", comun);
    ponerOpciones(s, c.opciones ?? [], c);
    if (c.valor !== undefined && c.valor !== null) s.value = String(c.valor);
    return s;
  }
  if (c.tipo === "textarea") return el("textarea", { ...comun, maxlength: c.largo }, c.valor ?? "");
  const entrada = el("input", {
    ...comun, type: c.tipo ?? "text", min: c.min, max: c.max, maxlength: c.largo, minlength: c.minimo,
    step: c.paso ?? (c.tipo === "number" ? "any" : undefined), pattern: c.patron, placeholder: c.ejemplo, list: c.lista,
  });
  if (c.tipo === "checkbox") entrada.checked = Boolean(c.valor);
  else if (c.valor !== undefined && c.valor !== null) entrada.value = c.valor;
  return entrada;
}

export function ponerOpciones(select, opciones, { vacio, requerido } = {}) {
  vaciar(select);
  if (vacio !== undefined || !requerido) select.append(el("option", { value: "" }, vacio ?? "—"));
  for (const o of opciones) {
    const [v, t] = Array.isArray(o) ? o : [o, humano(o)];
    select.append(el("option", { value: String(v) }, t));
  }
}

export function campo(c) {
  const entrada = control(c);
  const casilla = c.tipo === "checkbox";
  const caja = el("label", { class: `campo ${c.ancho ? "ancho" : ""} ${casilla ? "casilla" : ""}` },
    casilla ? [entrada, el("span", {}, c.etiqueta)] : [el("span", {}, c.etiqueta + (c.requerido ? " *" : "")), entrada]);
  caja.entrada = entrada;
  return caja;
}

export function leer(campos, controles) {
  const datos = {};
  for (const c of campos) {
    const e = controles[c.nombre];
    if (c.tipo === "checkbox") datos[c.nombre] = e.checked;
    else if (e.value === "") continue;
    else if (c.tipo === "number" || c.numerico) datos[c.nombre] = Number(e.value);
    else datos[c.nombre] = c.tipo === "password" ? e.value : e.value.trim();
  }
  return datos;
}

export function formulario(campos, { boton = "Guardar", alEnviar, extra, limpiar = false } = {}) {
  const cajas = campos.map(campo);
  const controles = Object.fromEntries(campos.map((c, i) => [c.nombre, cajas[i].entrada]));
  const error = el("div", { class: "error-formulario", role: "alert" });
  const enviar = el("button", { class: "boton", type: "submit" }, boton);
  const f = el("form", { class: "formulario" }, cajas, error, el("div", { class: "envio" }, enviar, extra));
  f.addEventListener("submit", async (ev) => {
    ev.preventDefault();
    error.textContent = "";
    enviar.disabled = true;
    try {
      await alEnviar(leer(campos, controles), controles);
      if (limpiar) f.reset();
    } catch (e) {
      error.textContent = e.message;
    } finally {
      enviar.disabled = false;
    }
  });
  f.controles = controles;
  f.leer = () => leer(campos, controles);
  return f;
}

/** Barra de filtros: aplica al enviar y devuelve los valores actuales con .valores() */
export function filtros(campos, alAplicar) {
  const f = formulario(campos, { boton: "Aplicar", alEnviar: async (d) => alAplicar(d) });
  f.className = "filtros";
  f.valores = f.leer;
  return f;
}

// ---------------------------------------------------------------- contenedores
export function tarjeta(titulo, cuerpo, { subtitulo, acciones } = {}) {
  return el("section", { class: "tarjeta" },
    titulo || acciones ? el("div", { class: "tarjeta-cabecera" },
      el("div", {}, titulo ? el("h2", {}, titulo) : null, subtitulo ? el("div", { class: "tenue pequeno" }, subtitulo) : null),
      acciones ? el("div", { class: "acciones" }, acciones) : null) : null,
    cuerpo);
}

export function datos(pares) {
  return el("dl", { class: "datos" }, pares.map(([t, v]) => el("div", {}, el("dt", {}, t), el("dd", {}, v ?? "—"))));
}

export function fichas(lista) {
  return el("div", { class: "fichas" }, lista.map((f) => el("div", { class: "ficha" },
    el("div", { class: "etiqueta" }, f.etiqueta),
    contar(el("div", { class: "valor" }, f.valor)),
    f.delta !== undefined && f.delta !== null ? el("div", { class: `delta ${f.tono ?? "tenue"}` }, f.delta) : null)));
}

// Animación de conteo para las cifras de las fichas: parte de cero y termina
// exactamente en el texto original (mismo formato es-BO, prefijo y unidad).
const CIFRA = /^(\D*?)(-?\d+(?:\.\d{3})*(?:,\d+)?)(\D*)$/;
function contar(nodo) {
  const texto = nodo.textContent;
  const m = CIFRA.exec(texto);
  if (!m || nodo.children.length || sinMovimiento()) return nodo;
  const [, antes, cifra, despues] = m;
  const decimales = cifra.split(",")[1]?.length ?? 0;
  const meta = Number(cifra.replaceAll(".", "").replace(",", "."));
  if (!Number.isFinite(meta) || meta === 0) return nodo;
  const formato = new Intl.NumberFormat("es-BO", { minimumFractionDigits: decimales, maximumFractionDigits: decimales });
  const espera = 160;
  const duracion = 950;
  let inicio;
  const paso = (t) => {
    inicio ??= t;
    const avance = Math.min(1, Math.max(0, (t - inicio - espera) / duracion));
    nodo.textContent = avance < 1 ? `${antes}${formato.format(meta * (1 - (1 - avance) ** 3))}${despues}` : texto;
    if (avance < 1) requestAnimationFrame(paso);
  };
  nodo.textContent = `${antes}${formato.format(0)}${despues}`;
  requestAnimationFrame(paso);
  return nodo;
}

export function variacion(actual, anterior, { subirEsBueno = true } = {}) {
  if (!anterior) return { delta: "sin periodo anterior comparable" };
  const p = ((actual - anterior) * 100) / anterior;
  const sube = p >= 0;
  return {
    delta: `${sube ? "▲ +" : "▼ "}${num(p, 1)} % frente al periodo anterior`,
    tono: subirEsBueno === null ? "tenue" : sube === subirEsBueno ? "sube" : "baja",
  };
}

export function pestanas(definiciones, inicial = 0) {
  const cuerpo = el("div", { class: "pestanas-cuerpo" });
  const botones = definiciones.map(([titulo], i) => el("button", { type: "button", role: "tab", onclick: () => elegir(i) }, titulo));
  const lista = deslizador(el("div", { class: "pestanas", role: "tablist" }, botones));
  function elegir(i) {
    botones.forEach((b, j) => b.setAttribute("aria-selected", String(i === j)));
    lista.ubicar();
    vaciar(cuerpo);
    montar(cuerpo, definiciones[i][1]);
  }
  const raiz = el("div", {}, lista, cuerpo);
  elegir(inicial);
  return raiz;
}

/** Indicador que se desliza hasta la pestaña elegida. Llame a lista.ubicar()
 *  después de cambiar aria-selected; también se reubica al cambiar el tamaño. */
export function deslizador(lista) {
  const marca = el("span", { class: "pestanas-marca", "aria-hidden": "true" });
  lista.append(marca);
  lista.ubicar = () => {
    const activa = lista.querySelector('[aria-selected="true"]');
    if (!activa || !activa.offsetWidth) { marca.classList.remove("visible"); return; }
    marca.style.setProperty("--x", `${activa.offsetLeft}px`);
    marca.style.setProperty("--y", `${activa.offsetTop + activa.offsetHeight}px`);
    marca.style.setProperty("--w", `${activa.offsetWidth}px`);
    if (!marca.classList.contains("visible")) { void marca.offsetWidth; marca.classList.add("visible"); }
    // En pantallas angostas la fila se desplaza: mantiene la pestaña activa a la vista
    if (lista.scrollWidth > lista.clientWidth) {
      const inicio = activa.offsetLeft - 24;
      const fin = activa.offsetLeft + activa.offsetWidth + 24 - lista.clientWidth;
      const destino = inicio < lista.scrollLeft ? inicio : fin > lista.scrollLeft ? fin : null;
      if (destino !== null) lista.scrollTo({ left: Math.max(0, destino), behavior: sinMovimiento() ? "auto" : "smooth" });
    }
  };
  const vigilar = new ResizeObserver(() => lista.ubicar());
  vigilar.observe(lista);
  lista.querySelectorAll("button").forEach((b) => vigilar.observe(b));
  return lista;
}

/** Ejecuta una función (posiblemente asíncrona) y coloca su resultado. */
export function montar(destino, fabrica) {
  const marcador = el("div", { class: "vacio cargador" }, "Cargando…");
  destino.append(marcador);
  Promise.resolve()
    .then(fabrica)
    .then((nodo) => marcador.replaceWith(...[nodo].flat().filter(Boolean)))
    .catch((e) => { marcador.classList.remove("cargador"); marcador.textContent = e.message; });
}

export function dialogo(titulo, contenido) {
  const cuerpo = el("div", { class: "dialogo-cuerpo" });
  const d = el("dialog", {},
    el("div", { class: "dialogo-cabecera" }, el("h2", {}, titulo),
      el("button", { class: "boton secundario mini", type: "button", onclick: () => d.close() }, "Cerrar")),
    cuerpo);
  d.addEventListener("close", () => d.remove());
  document.body.append(d);
  montar(cuerpo, typeof contenido === "function" ? () => contenido(d) : () => contenido);
  d.showModal();
  return d;
}

export function confirmar(mensaje) {
  return new Promise((resolver) => {
    let respuesta = false;
    const d = dialogo("Confirmar", el("div", { class: "pila" }, el("p", {}, mensaje), el("div", { class: "acciones" },
      el("button", { class: "boton", type: "button", onclick: () => { respuesta = true; d.close(); } }, "Sí, continuar"),
      el("button", { class: "boton secundario", type: "button", onclick: () => d.close() }, "Cancelar"))));
    d.addEventListener("close", () => resolver(respuesta));
  });
}
