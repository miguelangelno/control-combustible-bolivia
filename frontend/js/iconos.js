// Íconos de línea propios (24 × 24), logotipo e ilustración de la pantalla de
// acceso. Todo se construye como SVG en el DOM: sin estilos en línea ni recursos
// externos, de modo que se respeta la política de seguridad de contenido (CSP).
const SVG = "http://www.w3.org/2000/svg";
const XLINK = "http://www.w3.org/1999/xlink";

function n(etiqueta, atributos = {}, ...hijos) {
  const nodo = document.createElementNS(SVG, etiqueta);
  for (const [k, v] of Object.entries(atributos)) nodo.setAttribute(k, String(v));
  nodo.append(...hijos.flat().filter(Boolean));
  return nodo;
}

const p = (d) => ["path", { d }];
const c = (cx, cy, r) => ["circle", { cx, cy, r }];
const r = (x, y, width, height, rx) => ["rect", { x, y, width, height, rx }];

const FORMAS = {
  inicio: [p("M3 10.6 12 3l9 7.6"), p("M5.5 8.8V20a1 1 0 0 0 1 1H10v-5.5a2 2 0 0 1 4 0V21h3.5a1 1 0 0 0 1-1V8.8")],
  dashboard: [r(3, 3, 7.5, 9, 2), r(13.5, 3, 7.5, 5.5, 2), r(13.5, 11.5, 7.5, 9.5, 2), r(3, 15, 7.5, 6, 2)],
  operaciones: [p("M3 21h12"), p("M4.5 21V5.5A2.5 2.5 0 0 1 7 3h4a2.5 2.5 0 0 1 2.5 2.5V21"), r(7, 6, 4, 4, 1),
    p("M13.5 11h1.75A1.75 1.75 0 0 1 17 12.75v3.5a1.75 1.75 0 0 0 3.5 0V8.5L18 6")],
  estaciones: [p("M12 21.5s-7-6.1-7-11.7a7 7 0 0 1 14 0c0 5.6-7 11.7-7 11.7z"), c(12, 9.8, 2.6)],
  vehiculos: [p("M5 17.5H3.75a.75.75 0 0 1-.75-.75V13l2.1-5.1A2 2 0 0 1 6.95 6.6h10.1a2 2 0 0 1 1.85 1.3L21 13v3.75a.75.75 0 0 1-.75.75H19"),
    p("M9 17.5h6"), c(7, 17.5, 2), c(17, 17.5, 2), p("M3.5 12.5h17")],
  personas: [c(9, 8, 3.5), p("M2.5 20.5a6.5 6.5 0 0 1 13 0"), p("M15.5 4.6a3.5 3.5 0 0 1 0 6.8"), p("M18 14.3a6.5 6.5 0 0 1 3.5 6.2")],
  alertas: [p("M10.3 4.2 2.6 17.6A2 2 0 0 0 4.3 20.6h15.4a2 2 0 0 0 1.7-3L13.7 4.2a2 2 0 0 0-3.4 0z"), p("M12 9.5v4"), p("M12 17h.01")],
  reclamos: [p("M20.5 11.5a8.5 8.5 0 0 1-12.4 7.6L3.5 20.5l1.4-4.4A8.5 8.5 0 1 1 20.5 11.5z"), p("M8.5 11.5h.01"), p("M12 11.5h.01"), p("M15.5 11.5h.01")],
  reportes: [p("M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"), p("M14 3v5h5"), p("M9 17.5v-3"), p("M12 17.5v-6"), p("M15 17.5v-4.5")],
  auditoria: [p("M12 3 4.5 5.8v5.7c0 4.6 3.1 8.5 7.5 9.5 4.4-1 7.5-4.9 7.5-9.5V5.8z"), p("m8.8 12 2.2 2.2 4.3-4.4")],
  usuarios: [r(3, 4.5, 18, 15, 2.5), c(9, 10.5, 2.3), p("M5.8 16a3.4 3.4 0 0 1 6.4 0"), p("M14.5 9.5h3.5"), p("M14.5 13h3.5")],
  parametros: [p("M4 6.5h9"), p("M17 6.5h3"), c(15, 6.5, 2), p("M4 12h3"), p("M11 12h9"), c(9, 12, 2), p("M4 17.5h11"), p("M19 17.5h1"), c(17, 17.5, 2)],
  clave: [c(7.5, 15.5, 4), p("m10.4 12.6 9.1-9.1"), p("m16 6 2.5 2.5"), p("m13.6 8.4 2 2")],
  salir: [p("M9.5 20.5H6a2 2 0 0 1-2-2v-13a2 2 0 0 1 2-2h3.5"), p("m15.5 16.5 4.5-4.5-4.5-4.5"), p("M20 12H9.5")],
  menu: [p("M4 7h16"), p("M4 12h16"), p("M4 17h16")],
  calendario: [r(3.5, 5, 17, 15.5, 2.5), p("M3.5 10h17"), p("M8 3v4"), p("M16 3v4")],
  exito: [p("m5 12.5 4.5 4.5L19 7.5")],
  error: [p("M12 7.5v5.5"), p("M12 16.5h.01")],
  info: [p("M12 11v5.5"), p("M12 7.6h.01")],
};

/** Ícono de línea; hereda el color del texto (currentColor). */
export function icono(nombre, clase = "icono") {
  return n("svg", { class: clase, viewBox: "0 0 24 24", "aria-hidden": "true", focusable: "false" },
    (FORMAS[nombre] ?? FORMAS.info).map(([etiqueta, atributos]) => n(etiqueta, atributos)));
}

// ---------------------------------------------------------------- marca
const GOTA = "M16 4.5c5.6 7.1 9 11.2 9 15.2a9 9 0 0 1-18 0c0-4 3.4-8.1 9-15.2z";
const REFLEJO = "M12.2 20.4a4.3 4.3 0 0 0 3.4 4.1";
let serie = 0;

function degradadoGota(id) {
  return n("linearGradient", { id, x1: 0, y1: 0, x2: 0, y2: 1 },
    n("stop", { offset: 0, "stop-color": "#ffd36b" }),
    n("stop", { offset: 0.55, "stop-color": "#ff9a3d" }),
    n("stop", { offset: 1, "stop-color": "#f2542d" }));
}

/** Gota de combustible con degradado cálido: el logotipo del sistema. */
export function logo() {
  const id = `gota-${++serie}`;
  return n("svg", { class: "logo", viewBox: "0 0 32 32", "aria-hidden": "true", focusable: "false" },
    n("defs", {}, degradadoGota(id)),
    n("path", { d: GOTA, fill: `url(#${id})` }),
    n("path", { d: REFLEJO, fill: "none", stroke: "#fff", "stroke-opacity": 0.85, "stroke-width": 1.8, "stroke-linecap": "round" }));
}

// ---------------------------------------------------------------- acceso
// Red de estaciones alrededor de una gota que emite ondas: decorativa
// (aria-hidden), sin texto ni datos.
const NODOS = [[105, 175], [455, 120], [535, 420], [430, 660], [150, 610], [70, 400]];
const ANILLO = "M105 175C210 110 340 90 455 120C540 200 575 320 535 420C510 520 480 600 430 660"
  + "C340 700 230 680 150 610C95 560 60 480 70 400C70 300 80 230 105 175Z";

export function arteAcceso() {
  const quieto = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches;
  const k = ++serie;
  const brillo = (id, desvio) => n("filter", { id, x: "-60%", y: "-60%", width: "220%", height: "220%" },
    n("feGaussianBlur", { stdDeviation: desvio, result: "difuso" }),
    n("feMerge", {}, n("feMergeNode", { in: "difuso" }), n("feMergeNode", { in: "SourceGraphic" })));

  const ondas = [0, 1, 2].map((i) => {
    const o = n("circle", { class: "onda", cx: 300, cy: 372, r: 64 });
    o.style.animationDelay = `${i * 1.3}s`;
    return o;
  });
  const estaciones = NODOS.map(([x, y], i) => {
    const g = n("g", { class: "estacion" }, n("circle", { class: "halo", cx: x, cy: y, r: 7 }), n("circle", { class: "nodo", cx: x, cy: y, r: 5 }));
    g.style.setProperty("--retraso", `${i * 0.55}s`);
    return g;
  });
  const viajeros = quieto ? [] : [0, 1].map((i) => {
    const ruta = n("mpath", { href: `#anillo-${k}` });
    ruta.setAttributeNS(XLINK, "xlink:href", `#anillo-${k}`);
    return n("circle", { class: "viajero", r: 4, filter: `url(#brillo-${k})` },
      n("animateMotion", { dur: "16s", repeatCount: "indefinite", begin: `${-i * 8}s` }, ruta));
  });

  const svg = n("svg", { class: "red", viewBox: "0 0 600 800", preserveAspectRatio: "xMidYMid slice", focusable: "false" },
    n("defs", {},
      n("linearGradient", { id: `flujo-${k}`, x1: 0, y1: 0, x2: 1, y2: 1 },
        n("stop", { offset: 0, "stop-color": "#5aa9ff" }), n("stop", { offset: 1, "stop-color": "#2fd4c0" })),
      degradadoGota(`gota-grande-${k}`),
      brillo(`brillo-${k}`, 3.5),
      brillo(`aura-${k}`, 9),
      n("path", { id: `anillo-${k}`, d: ANILLO })),
    n("path", { class: "ruta", d: ANILLO }),
    n("path", { class: "flujo", d: ANILLO, stroke: `url(#flujo-${k})` }),
    ondas,
    n("g", { transform: "translate(300 360) scale(5.4) translate(-16 -16.6)" },
      n("g", { class: "gota-grande", filter: `url(#aura-${k})` },
        n("path", { d: GOTA, fill: `url(#gota-grande-${k})` }),
        n("path", { d: REFLEJO, fill: "none", stroke: "#fff", "stroke-opacity": 0.85, "stroke-width": 1.5, "stroke-linecap": "round" }))),
    estaciones,
    viajeros);

  const arte = document.createElement("aside");
  arte.className = "acceso-arte";
  arte.setAttribute("aria-hidden", "true");
  for (const clase of ["orbe uno", "orbe dos", "orbe tres"]) {
    const orbe = document.createElement("div");
    orbe.className = clase;
    arte.append(orbe);
  }
  arte.append(svg);
  return arte;
}
