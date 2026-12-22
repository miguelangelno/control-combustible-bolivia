// Gráficos en SVG/HTML sin dependencias externas. Reglas aplicadas: un solo eje
// por gráfico, colores asignados a la entidad (no a la posición), leyenda con
// dos o más series, globo de datos al pasar o enfocar y vista de tabla.
import { el, vaciar, tabla, num, compacto } from "./ui.js";

export const COLOR_COMBUSTIBLE = { GASOLINA: "var(--serie-1)", DIESEL: "var(--serie-2)", GAS: "var(--serie-3)" };
export const COLOR_SEVERIDAD = { BAJA: "var(--apagado)", MEDIA: "var(--aviso)", ALTA: "var(--serio)", CRITICA: "var(--critico)" };

const SVG = "http://www.w3.org/2000/svg";
function s(etiqueta, atributos = {}, texto) {
  const n = document.createElementNS(SVG, etiqueta);
  for (const [k, v] of Object.entries(atributos)) n.setAttribute(k, v);
  if (texto !== undefined) n.textContent = texto;
  return n;
}

// ---------------------------------------------------------------- globo
const globo = () => document.getElementById("globo");
function mostrar(ev, titulo, filas) {
  const g = globo();
  vaciar(g).append(el("div", { class: "tenue" }, titulo), ...filas.map((f) => {
    const clave = el("i", {});
    if (f.color) clave.style.background = f.color;
    return el("div", { class: "fila" }, f.color ? clave : null, el("b", {}, f.valor), el("span", { class: "tenue" }, f.nombre ?? ""));
  }));
  g.hidden = false;
  const caja = ev.target.getBoundingClientRect?.();
  const x = ev.clientX ?? caja.left;
  const y = ev.clientY ?? caja.top;
  g.style.left = `${Math.min(x + 14, window.innerWidth - g.offsetWidth - 8)}px`;
  g.style.top = `${Math.max(8, y - g.offsetHeight - 10)}px`;
}
export const ocultar = () => { globo().hidden = true; };
function conGlobo(nodo, titulo, filas) {
  nodo.addEventListener("pointermove", (ev) => mostrar(ev, titulo, filas));
  nodo.addEventListener("focus", (ev) => mostrar(ev, titulo, filas));
  nodo.addEventListener("pointerleave", ocultar);
  nodo.addEventListener("blur", ocultar);
  return nodo;
}

export function leyenda(series, linea = false) {
  return el("div", { class: "leyenda" }, series.map((x) => {
    const marca = el("i", { class: linea ? "linea" : "" });
    marca.style.background = x.color;
    return el("span", {}, marca, x.nombre);
  }));
}

/** Tarjeta de indicador con su pregunta y la vista de tabla equivalente. */
export function indicador(titulo, pregunta, grafico, columnasTabla, filasTabla) {
  const cuerpo = el("div", {}, grafico);
  let enTabla = false;
  const alternar = columnasTabla && el("button", {
    class: "boton secundario mini", type: "button",
    onclick: () => {
      enTabla = !enTabla;
      alternar.textContent = enTabla ? "Ver gráfico" : "Ver tabla";
      ocultar();
      vaciar(cuerpo).append(enTabla ? tabla(columnasTabla, filasTabla) : grafico);
    },
  }, "Ver tabla");
  return el("section", { class: "tarjeta" },
    el("div", { class: "tarjeta-cabecera" }, el("div", {}, el("h2", {}, titulo), el("div", { class: "tenue pequeno" }, pregunta)), alternar),
    cuerpo);
}

const sinDatos = () => el("div", { class: "vacio" }, "Sin datos para los filtros elegidos.");

/** Barras horizontales ordenadas. series: [{clave, nombre, color}]; con `apilado` se
 *  muestran como segmentos de un total (separados por 2 px). */
export function barras(filas, { etiqueta, series, formato = (v) => num(v, 1), colorFila, detalle, maximo, alElegir, apilado = false }) {
  if (!filas.length) return sinDatos();
  const total = (f) => series.reduce((t, x) => t + (f[x.clave] ?? 0), 0);
  const tope = maximo ?? Math.max(1e-9, ...(apilado ? filas.map(total)
    : filas.flatMap((f) => series.map((x) => Math.abs(f[x.clave] ?? 0)))));
  const rejilla = el("div", { class: "barras" });
  let orden = 0;
  for (const f of filas) {
    const nombre = typeof etiqueta === "function" ? etiqueta(f) : f[etiqueta];
    const visibles = apilado ? series.filter((x) => (f[x.clave] ?? 0) > 0) : series;
    const clase = apilado ? "apilada" : series.length > 1 ? "doble" : "";
    const pista = el("div", { class: `pista ${clase}` }, visibles.map((x) => {
      const b = el("div", { class: "barra" });
      b.style.width = `${(Math.abs(f[x.clave] ?? 0) * 100) / tope}%`;
      b.style.background = colorFila ? colorFila(f) : x.color;
      return b;
    }));
    const marcable = el("div", { class: "marcable", tabindex: "0" }, pista);
    marcable.style.setProperty("--i", String(Math.min(orden++, 14)));   // escalonado de la animación de entrada
    if (alElegir) { marcable.style.cursor = "pointer"; marcable.addEventListener("click", () => alElegir(f)); }
    conGlobo(marcable, String(nombre), [
      ...series.map((x) => ({ color: colorFila ? colorFila(f) : x.color, valor: formato(f[x.clave]), nombre: x.nombre })),
      ...(apilado ? [{ valor: formato(total(f)), nombre: "Total" }] : []),
      ...(detalle ? detalle(f) : []),
    ]);
    rejilla.append(el("div", { class: "nombre" }, nombre), marcable,
      el("div", { class: "cifra" }, formato(apilado ? total(f) : f[series[0].clave])));
  }
  return el("div", {}, series.length > 1 ? leyenda(series) : null, rejilla);
}

function escalaLimpia(maximo) {
  if (maximo <= 0) return { tope: 1, paso: 1 };
  const bruto = maximo / 4;
  const potencia = 10 ** Math.floor(Math.log10(bruto));
  const paso = [1, 2, 2.5, 5, 10].map((m) => m * potencia).find((p) => p >= bruto);
  return { tope: Math.ceil(maximo / paso) * paso, paso };
}

/** Redibuja al cambiar el ancho. dibujar(ancho, primera): `primera` indica el
 *  primer dibujo, el único que se anima (al redimensionar no se repite). */
function adaptable(dibujar) {
  const caja = el("div", { class: "grafico" });
  let ancho = 0;
  let primera = true;
  new ResizeObserver((entradas) => {
    const w = Math.floor(entradas[0].contentRect.width);
    if (w > 0 && w !== ancho) { ancho = w; vaciar(caja).append(dibujar(w, primera)); primera = false; }
  }).observe(caja);
  return caja;
}

/** Líneas con cursor vertical. x: etiquetas; series: [{nombre, color, valores}] */
export function lineas(x, series, { formato = (v) => num(v, 0), alto = 230 } = {}) {
  if (!x.length) return sinDatos();
  const dibujo = adaptable((ancho, animar) => {
    const m = { i: 46, d: 12, a: 8, b: 22 };
    const w = ancho - m.i - m.d;
    const h = alto - m.a - m.b;
    const { tope, paso } = escalaLimpia(Math.max(0, ...series.flatMap((q) => q.valores.filter((v) => v !== null))));
    const px = (i) => m.i + (x.length === 1 ? w / 2 : (i * w) / (x.length - 1));
    const py = (v) => m.a + h - (v * h) / tope;
    const svg = s("svg", { viewBox: `0 0 ${ancho} ${alto}`, height: alto, role: "img", "aria-label": series.map((q) => q.nombre).join(", ") });
    for (let v = 0; v <= tope + 1e-9; v += paso) {
      svg.append(s("line", { x1: m.i, x2: ancho - m.d, y1: py(v), y2: py(v), stroke: v === 0 ? "var(--eje)" : "var(--linea)", "stroke-width": 1 }),
        s("text", { x: m.i - 6, y: py(v) + 4, "text-anchor": "end" }, compacto(v)));
    }
    const cada = Math.max(1, Math.ceil(x.length / Math.max(2, Math.floor(w / 76))));
    x.forEach((t, i) => {
      if (i % cada === 0) svg.append(s("text", { x: px(i), y: alto - 6, "text-anchor": i === 0 ? "start" : "middle" }, t));
    });
    series.forEach((q, j) => {
      let trazo = "";
      let abierto = false;
      q.valores.forEach((v, i) => {
        if (v === null || v === undefined) { abierto = false; return; }
        trazo += `${abierto ? "L" : "M"}${px(i).toFixed(1)},${py(v).toFixed(1)}`;
        abierto = true;
      });
      const linea = s("path", { d: trazo, fill: "none", stroke: q.color, "stroke-width": 2, "stroke-linejoin": "round", "stroke-linecap": "round",
        ...(animar ? { pathLength: 1, class: "trazo-animado" } : {}) });
      if (animar) linea.style.animationDelay = `${0.1 + j * 0.18}s`;
      svg.append(linea);
    });
    const cursor = s("line", { y1: m.a, y2: m.a + h, stroke: "var(--eje)", "stroke-width": 1, visibility: "hidden" });
    const puntos = series.map((q) => s("circle", { r: 4, fill: q.color, stroke: "var(--superficie)", "stroke-width": 2, visibility: "hidden" }));
    const zona = s("rect", { x: m.i, y: m.a, width: Math.max(1, w), height: h, fill: "transparent", tabindex: "0" });
    let foco = x.length - 1;
    const enfocar = (i, ev) => {
      foco = Math.max(0, Math.min(x.length - 1, i));
      cursor.setAttribute("x1", px(foco)); cursor.setAttribute("x2", px(foco)); cursor.setAttribute("visibility", "visible");
      series.forEach((q, j) => {
        const v = q.valores[foco];
        puntos[j].setAttribute("visibility", v === null || v === undefined ? "hidden" : "visible");
        if (v !== null && v !== undefined) { puntos[j].setAttribute("cx", px(foco)); puntos[j].setAttribute("cy", py(v)); }
      });
      mostrar(ev, x[foco], series.map((q) => ({ color: q.color, valor: formato(q.valores[foco]), nombre: q.nombre })));
    };
    const salir = () => { cursor.setAttribute("visibility", "hidden"); puntos.forEach((p) => p.setAttribute("visibility", "hidden")); ocultar(); };
    zona.addEventListener("pointermove", (ev) => {
      const r = svg.getBoundingClientRect();
      enfocar(Math.round(((ev.clientX - r.left - m.i) / Math.max(1, w)) * (x.length - 1)), ev);
    });
    zona.addEventListener("pointerleave", salir);
    zona.addEventListener("blur", salir);
    zona.addEventListener("focus", (ev) => enfocar(foco, ev));
    zona.addEventListener("keydown", (ev) => {
      if (ev.key === "ArrowLeft" || ev.key === "ArrowRight") { ev.preventDefault(); enfocar(foco + (ev.key === "ArrowLeft" ? -1 : 1), { target: zona }); }
    });
    svg.append(cursor, ...puntos, zona);
    return svg;
  });
  return el("div", {}, series.length > 1 ? leyenda(series, true) : null, dibujo);
}

/** Columnas (apiladas si hay varias series), con separación de 2 px entre marcas. */
export function columnas(x, series, { formato = (v) => num(v, 0), alto = 220 } = {}) {
  if (!x.length) return sinDatos();
  const dibujo = adaptable((ancho, animar) => {
    const m = { i: 46, d: 8, a: 8, b: 22 };
    const w = ancho - m.i - m.d;
    const h = alto - m.a - m.b;
    const totales = x.map((_, i) => series.reduce((t, q) => t + (q.valores[i] ?? 0), 0));
    const { tope, paso } = escalaLimpia(Math.max(0, ...totales));
    const banda = w / x.length;
    const grosor = Math.max(1, Math.min(24, banda - 2));
    const py = (v) => m.a + h - (v * h) / tope;
    const svg = s("svg", { viewBox: `0 0 ${ancho} ${alto}`, height: alto, role: "img", "aria-label": series.map((q) => q.nombre).join(", ") });
    for (let v = 0; v <= tope + 1e-9; v += paso) {
      svg.append(s("line", { x1: m.i, x2: ancho - m.d, y1: py(v), y2: py(v), stroke: v === 0 ? "var(--eje)" : "var(--linea)", "stroke-width": 1 }),
        s("text", { x: m.i - 6, y: py(v) + 4, "text-anchor": "end" }, compacto(v)));
    }
    const cada = Math.max(1, Math.ceil(x.length / Math.max(2, Math.floor(w / 70))));
    x.forEach((t, i) => {
      const cx = m.i + banda * i + banda / 2;
      let base = 0;
      const visibles = series.filter((q) => (q.valores[i] ?? 0) > 0);
      // Cada columna (con sus segmentos) en un grupo, para que crezca entera desde la base
      const columna = s("g", animar ? { class: "columna-animada" } : {});
      if (animar) columna.style.setProperty("--i", String(Math.min(i, 40)));
      for (const q of visibles) {
        const v = q.valores[i];
        const arriba = py(base + v);
        const abajo = py(base) - (base > 0 ? 2 : 0);
        const altura = Math.max(0.5, abajo - arriba);
        const ultimo = q === visibles[visibles.length - 1];
        const r = ultimo ? Math.min(4, grosor / 2, altura) : 0;
        const x0 = cx - grosor / 2;
        columna.append(s("path", {
          d: `M${x0},${arriba + altura}V${arriba + r}Q${x0},${arriba} ${x0 + r},${arriba}H${x0 + grosor - r}Q${x0 + grosor},${arriba} ${x0 + grosor},${arriba + r}V${arriba + altura}Z`,
          fill: q.color,
        }));
        base += v;
      }
      svg.append(columna);
      if (i % cada === 0) svg.append(s("text", { x: cx, y: alto - 6, "text-anchor": "middle" }, t));
      const zona = s("rect", { x: m.i + banda * i, y: m.a, width: banda, height: h, fill: "transparent", tabindex: "0" });
      conGlobo(zona, t, [...series.map((q) => ({ color: q.color, valor: formato(q.valores[i] ?? 0), nombre: q.nombre })),
        ...(series.length > 1 ? [{ valor: formato(totales[i]), nombre: "Total" }] : [])]);
      svg.append(zona);
    });
    return svg;
  });
  return el("div", {}, series.length > 1 ? leyenda(series) : null, dibujo);
}

/** Mapa de calor día de semana × hora (un solo tono: más intenso = más casos). */
export function calor(celdas) {
  if (!celdas.length) return sinDatos();
  const dias = ["Lun", "Mar", "Mié", "Jue", "Vie", "Sáb", "Dom"];
  const mapa = new Map(celdas.map((c) => [`${c.dia_semana}-${c.hora}`, c.alertas]));
  const maximo = Math.max(...celdas.map((c) => c.alertas));
  const rejilla = el("div", { class: "calor" }, el("span", {}));
  for (let h = 0; h < 24; h += 1) rejilla.append(el("span", { class: "hora" }, h % 3 === 0 ? String(h) : ""));
  dias.forEach((nombre, d) => {
    rejilla.append(el("span", {}, nombre));
    for (let h = 0; h < 24; h += 1) {
      const v = mapa.get(`${d + 1}-${h}`) ?? 0;
      const relleno = el("i", {});
      relleno.style.opacity = v ? String(0.18 + (0.82 * v) / maximo) : "0";
      relleno.style.setProperty("--i", String(d * 2 + h));   // onda diagonal al aparecer
      const celda = el("div", { class: "celda", tabindex: v ? "0" : "-1" }, relleno);
      conGlobo(celda, `${nombre} ${String(h).padStart(2, "0")}:00`, [{ valor: num(v, 0), nombre: "alertas" }]);
      rejilla.append(celda);
    }
  });
  return el("div", {}, rejilla, el("div", { class: "tenue pequeno" }, `Intensidad: de 0 a ${maximo} alertas por franja.`));
}
