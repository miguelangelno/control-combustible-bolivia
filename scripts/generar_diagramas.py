#!/usr/bin/env python3
"""Dibuja en alta resolución los modelos E-R, lógico y físico (PNG a 300 ppp).

Lee los diagramas «completos» de docs/diagramas/*.md (generados desde la base
instalada) y produce imágenes imprimibles. No usa servicios externos.

    pip install pillow
    python scripts/generar_diagramas.py

Salidas en docs/diagramas/img/:
    entidad_relacion.png   (hoja carta horizontal)
    modelo_logico.png      (hoja doble carta horizontal)
    modelo_fisico.png      (hoja doble carta horizontal)
"""
from __future__ import annotations

import heapq
import math
import random
import re
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

RAIZ = Path(__file__).resolve().parent.parent
DIAGRAMAS = RAIZ / "docs" / "diagramas"
SALIDA = DIAGRAMAS / "img"
SS = 2                                      # sobremuestreo para suavizar los trazos

AREAS = [
    ("Personas y seguridad", "#1F4E79", ["persona", "huella_digital", "rol", "usuario_sistema"]),
    ("Vehículos", "#2E7D32", ["categoria_vehiculo", "modelo_vehiculo", "vehiculo"]),
    ("Reglas, precios y subsidio", "#7B3FA0", ["regla_negocio", "precio_combustible", "subvencion_vehiculo"]),
    ("Estaciones de servicio", "#B45309", ["localidad", "sucursal", "surtidor", "tanque_estacion", "medicion_tanque"]),
    ("YPFB y ANH", "#00707A", ["planta_ypfb", "despacho_ypfb", "inspeccion_anh", "reclamo_calidad"]),
    ("Operaciones de abastecimiento", "#B3261E", ["transaccion_carga", "carga_bidon"]),
    ("Control y auditoría", "#475569", ["alerta_fraude", "auditoria_operacion"]),
]
COLOR = {t: c for _, c, tablas in AREAS for t in tablas}


def fuente(px: int, negrita: bool = False):
    for nombre in (("calibrib.ttf" if negrita else "calibri.ttf"),
                   ("DejaVuSans-Bold.ttf" if negrita else "DejaVuSans.ttf")):
        for ruta in (Path("C:/Windows/Fonts") / nombre, Path("/usr/share/fonts/truetype/dejavu") / nombre):
            if ruta.exists():
                return ImageFont.truetype(str(ruta), px)
    sys.exit("No se encontró una fuente TrueType.")


def ancho_texto(texto: str, px: int, negrita: bool = False) -> float:
    return fuente(px, negrita).getlength(texto)


# --------------------------------------------------------------------------- lectura
def leer(archivo: str, seccion: str):
    texto = (DIAGRAMAS / archivo).read_text(encoding="utf-8").replace("\r", "")
    bloque = texto.split(f"## {seccion}", 1)[1].split("```mermaid", 1)[1].split("```", 1)[0]
    tablas: dict[str, list] = {}
    relaciones, actual = [], None
    for linea in bloque.split("\n"):
        s = linea.strip()
        if not s or s == "erDiagram":
            continue
        if actual:
            if s == "}":
                actual = None
                continue
            m = re.match(r'(\S+)\s+(\w+)\s*([A-Z, ]*?)\s*(?:"([^"]*)")?$', s)
            tipo, nombre, claves, nota = m.groups()
            tablas[actual].append((nombre.lower(), tipo, claves.replace(" ", ""), nota or ""))
            continue
        m = re.match(r'(\w+)\s+([|o}{]{2})--([|o}{]{2})\s+(\w+)\s*:\s*"([^"]*)"', s)
        if m:
            padre, cp, ch, hija, verbo = m.groups()
            padre, hija = padre.lower(), hija.lower()
            tablas.setdefault(padre, [])
            tablas.setdefault(hija, [])
            relaciones.append((padre, hija, cp, ch, verbo))
        elif s.endswith("{"):
            actual = s[:-1].strip().lower()
            tablas.setdefault(actual, [])
        elif re.fullmatch(r"\w+", s):
            tablas.setdefault(s.lower(), [])
    if len(tablas) != 23 or len(relaciones) != 33:
        sys.exit(f"{archivo}: se esperaban 23 tablas y 33 relaciones; hay {len(tablas)} y {len(relaciones)}.")
    return tablas, relaciones


# --------------------------------------------------------------------------- disposición
def cruzan(a, b, c, e) -> bool:
    def o(p, q, r):
        v = (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
        return (v > 0) - (v < 0)
    return o(a, b, c) * o(a, b, e) < 0 and o(c, e, a) * o(c, e, b) < 0


def pasa_por(a, b, caja) -> bool:
    x0, y0, x1, y1 = caja
    for k in range(1, 20):
        x = a[0] + (b[0] - a[0]) * k / 20
        y = a[1] + (b[1] - a[1]) * k / 20
        if x0 < x < x1 and y0 < y < y1:
            return True
    return False


def recocido(estado, coste, mover, iteraciones, semilla):
    azar = random.Random(semilla)
    actual = coste(estado)
    mejor, mejor_estado = actual, [list(x) for x in estado]
    t0 = actual * 0.05
    for i in range(iteraciones):
        t = t0 * (1 - i / iteraciones) + 1
        nuevo = mover([list(x) for x in estado], azar)
        c = coste(nuevo)
        if c < actual or azar.random() < math.exp((actual - c) / t):
            estado, actual = nuevo, c
            if c < mejor:
                mejor, mejor_estado = c, [list(x) for x in nuevo]
    return mejor_estado, mejor


def disponer_rejilla(tablas, relaciones, W, H, bw, bh, ncol, nfil, semilla):
    """E-R: cada tabla ocupa una casilla de una rejilla."""
    nombres = list(tablas)
    celdas = nombres + [""] * (ncol * nfil - len(nombres))
    pasox, pasoy = (W - bw) / (ncol - 1), (H - bh) / (nfil - 1)

    def posiciones(e):
        return {n: (i % ncol * pasox, i // ncol * pasoy) for i, n in enumerate(e[0]) if n}

    def coste(e):
        p = posiciones(e)
        centro = {n: (x + bw / 2, y + bh / 2) for n, (x, y) in p.items()}
        seg = [(centro[a], centro[b], a, b) for a, b, *_ in relaciones]
        c = 0.0
        for pa, pb, a, b in seg:
            dx, dy = abs(pa[0] - pb[0]) / pasox, abs(pa[1] - pb[1]) / pasoy
            c += 100 * (dx + dy) + 60 * max(0, dx - 1) ** 2 + 60 * max(0, dy - 1) ** 2
            for n, (x, y) in p.items():
                if n not in (a, b) and pasa_por(pa, pb, (x, y, x + bw, y + bh)):
                    c += 220
        for i in range(len(seg)):
            for j in range(i + 1, len(seg)):
                if cruzan(seg[i][0], seg[i][1], seg[j][0], seg[j][1]):
                    c += 90
        return c

    def mover(e, azar):
        i, j = azar.sample(range(len(e[0])), 2)
        e[0][i], e[0][j] = e[0][j], e[0][i]
        return e

    mejor, valor = recocido([celdas], coste, mover, 14000, semilla)
    return {n: (x, y, x + bw, y + bh) for n, (x, y) in posiciones(mejor).items()}, valor


def disponer_columnas(tablas, relaciones, W, H, tam, ncol, separacion, semilla):
    """Lógico y físico: columnas de cajas de distinta altura."""
    nombres = sorted(tablas, key=lambda n: -tam[n][1])
    cols = [[] for _ in range(ncol)]
    for n in nombres:
        min(cols, key=lambda c: sum(tam[x][1] + separacion for x in c)).append(n)

    def posiciones(e):
        anchos = [max((tam[n][0] for n in c), default=0) for c in e]
        canal = (W - sum(anchos)) / (ncol - 1)
        p, x = {}, 0.0
        for c, a in zip(e, anchos):
            alto = sum(tam[n][1] for n in c)
            hueco = (H - alto) / (len(c) - 1) if len(c) > 1 else 0
            y = 0.0 if len(c) > 1 else (H - alto) / 2
            for n in c:
                p[n] = (x, y, x + a, y + tam[n][1])
                y += tam[n][1] + hueco
            x += a + canal
        return p, canal

    def coste(e):
        p, canal = posiciones(e)
        c = 0.0
        for col in e:
            exceso = sum(tam[n][1] for n in col) + separacion * max(len(col) - 1, 0) - H
            if exceso > 0:
                c += 40000 + 400 * exceso
        if canal < separacion:
            c += 40000 + 400 * (separacion - canal)
        indice = {n: i for i, col in enumerate(e) for n in col}
        centro = {n: ((b[0] + b[2]) / 2, (b[1] + b[3]) / 2) for n, b in p.items()}
        seg = []
        for a, b, *_ in relaciones:
            d = abs(indice[a] - indice[b])
            c += 700 * d + 900 * max(0, d - 1) ** 2 + 0.55 * abs(centro[a][1] - centro[b][1])
            seg.append((centro[a], centro[b]))
        for i in range(len(seg)):
            for j in range(i + 1, len(seg)):
                if cruzan(*seg[i], *seg[j]):
                    c += 260
        return c

    def mover(e, azar):
        if azar.random() < 0.55:                                # intercambiar dos tablas
            a, b = azar.sample(nombres, 2)
            return [[b if x == a else a if x == b else x for x in col] for col in e]
        origen = azar.choice([c for c in e if len(c) > 1])      # mover a otra posición
        n = origen.pop(azar.randrange(len(origen)))
        destino = azar.choice(e)
        destino.insert(azar.randrange(len(destino) + 1), n)
        return e

    mejor, valor = recocido(cols, coste, mover, 22000, semilla)
    alturas_ok = all(sum(tam[n][1] for n in c) + separacion * max(len(c) - 1, 0) <= H for c in mejor)
    p, canal = posiciones(mejor)
    return p, alturas_ok and canal >= separacion, valor


# --------------------------------------------------------------------------- trazado de relaciones
DIRS = [(1, 0), (-1, 0), (0, 1), (0, -1)]
OPUESTA = [1, 0, 3, 2]


def trazar(cajas, relaciones, W, H, margen, G, tallo):
    """Rutas ortogonales (A*) que rodean las cajas y evitan superponerse."""
    nx, ny = int((W + 2 * margen) / G) + 1, int((H + 2 * margen) / G) + 1
    pix = lambda i, j: (i * G - margen, j * G - margen)
    celda = lambda x, y: (round((x + margen) / G), round((y + margen) / G))
    libre = [[True] * ny for _ in range(nx)]
    holgura = tallo - G * 1.2
    for x0, y0, x1, y1 in cajas.values():
        for i in range(max(0, celda(x0 - holgura, 0)[0]), min(nx, celda(x1 + holgura, 0)[0] + 1)):
            for j in range(max(0, celda(0, y0 - holgura)[1]), min(ny, celda(0, y1 + holgura)[1] + 1)):
                libre[i][j] = False

    puertos = {}
    paso = G * 3
    for n, (x0, y0, x1, y1) in cajas.items():
        lista = []
        for lado, d in ((x1, 0), (x0, 1)):
            for k in range(int((y1 - y0 - paso) / paso) + 1):
                y = y0 + paso / 2 + k * paso + ((y1 - y0 - paso) % paso) / 2
                fin = celda(lado + (tallo if d == 0 else -tallo), y)
                lista.append(((lado, pix(0, fin[1])[1]), fin, d))
        for lado, d in ((y1, 2), (y0, 3)):
            for k in range(int((x1 - x0 - paso) / paso) + 1):
                x = x0 + paso / 2 + k * paso + ((x1 - x0 - paso) % paso) / 2
                fin = celda(x, lado + (tallo if d == 2 else -tallo))
                lista.append(((pix(fin[0], 0)[0], lado), fin, d))
        puertos[n] = [p for p in lista if 0 <= p[1][0] < nx and 0 <= p[1][1] < ny]

    uso: dict[tuple, set] = {}

    def distancia(r):
        a, b = cajas[r[0]], cajas[r[1]]
        return abs(a[0] + a[2] - b[0] - b[2]) + abs(a[1] + a[3] - b[1] - b[3])

    rutas = {}
    for idx in sorted(range(len(relaciones)), key=lambda k: distancia(relaciones[k])):
        padre, hija = relaciones[idx][:2]
        metas = {(p[1], OPUESTA[p[2]]): p for p in puertos[hija]}
        celdas_meta = {p[1] for p in puertos[hija]}
        gx = [c[0] for c in celdas_meta]
        gy = [c[1] for c in celdas_meta]
        lim = (min(gx), max(gx), min(gy), max(gy))
        h = lambda i, j: max(lim[0] - i, 0, i - lim[1]) + max(lim[2] - j, 0, j - lim[3])
        cola, coste, previo = [], {}, {}
        for p in puertos[padre]:
            e = (p[1][0], p[1][1], p[2])
            coste[e] = 0.0
            previo[e] = (None, p)
            heapq.heappush(cola, (h(*p[1]), 0.0, e))
        final = None
        while cola:
            _, c, e = heapq.heappop(cola)
            if c > coste[e]:
                continue
            i, j, d = e
            if ((i, j), d) in metas:
                final = e
                break
            for nd, (dx, dy) in enumerate(DIRS):
                if nd == OPUESTA[d]:
                    continue
                a, b = i + dx, j + dy
                if not (0 <= a < nx and 0 <= b < ny) or not (libre[a][b] or (a, b) in celdas_meta):
                    continue
                extra = 1.0
                if nd != d:
                    extra += 5 + (10 if (i, j) in uso else 0)
                eje = 0 if nd < 2 else 1
                if (a, b) in uso:
                    extra += 22 if eje in uso[(a, b)] else 3
                for s in (-1, 1):                               # pegado a otra línea paralela
                    v = (a, b + s) if eje == 0 else (a + s, b)
                    if eje in uso.get(v, ()):
                        extra += 5
                nc = c + extra
                ne = (a, b, nd)
                if nc < coste.get(ne, 1e18):
                    coste[ne] = nc
                    previo[ne] = (e, None)
                    heapq.heappush(cola, (nc + h(a, b), nc, ne))
        if final is None:
            sys.exit(f"No se pudo trazar {padre} - {hija}")
        camino, e = [], final
        while e is not None:
            camino.append(e)
            ant, origen = previo[e]
            if ant is None:
                p_origen = origen
            e = ant
        camino.reverse()
        p_destino = metas[((final[0], final[1]), final[2])]
        for k, (i, j, d) in enumerate(camino):
            uso.setdefault((i, j), set()).add(0 if d < 2 else 1)
            if k + 1 < len(camino):
                uso[(i, j)].add(0 if camino[k + 1][2] < 2 else 1)
        puntos = [p_origen[0]] + [pix(i, j) for i, j, _ in camino] + [p_destino[0]]
        limpios = [puntos[0]]
        for k in range(1, len(puntos) - 1):
            a, b, c = limpios[-1], puntos[k], puntos[k + 1]
            if not ((abs(a[0] - b[0]) < 1 and abs(b[0] - c[0]) < 1) or (abs(a[1] - b[1]) < 1 and abs(b[1] - c[1]) < 1)):
                limpios.append(b)
        limpios.append(puntos[-1])
        rutas[idx] = (limpios, p_origen[2], p_destino[2])
        for n, p in ((padre, p_origen), (hija, p_destino)):
            puertos[n] = [q for q in puertos[n]
                          if not (q[2] == p[2] and abs(q[0][0] - p[0][0]) + abs(q[0][1] - p[0][1]) < paso * 1.5)]
    return rutas


# --------------------------------------------------------------------------- dibujo
class Lienzo:
    def __init__(self, ancho, alto, margen):
        self.m = margen
        self.img = Image.new("RGB", (ancho * SS, alto * SS), "white")
        self.d = ImageDraw.Draw(self.img)
        self.tam = (ancho, alto)

    def p(self, x, y):
        return ((x + self.m) * SS, (y + self.m) * SS)

    def linea(self, puntos, color, grosor=3):
        self.d.line([self.p(*q) for q in puntos], fill=color, width=int(grosor * SS), joint="curve")

    def caja(self, x0, y0, x1, y1, relleno=None, borde=None, grosor=2, radio=0):
        self.d.rounded_rectangle([self.p(x0, y0), self.p(x1, y1)], radius=radio * SS,
                                 fill=relleno, outline=borde, width=int(grosor * SS))

    def circulo(self, x, y, r, color):
        self.d.ellipse([self.p(x - r, y - r), self.p(x + r, y + r)], fill="white", outline=color, width=3 * SS)

    def texto(self, x, y, s, px, color="#111111", negrita=False, ancla="lm"):
        self.d.text(self.p(x, y), s, font=fuente(px * SS, negrita), fill=color, anchor=ancla)

    def guardar(self, ruta):
        self.img.resize(self.tam, Image.LANCZOS).save(ruta, optimize=True, dpi=(300, 300))


def extremo(l: Lienzo, punto, d, simbolo, color, k=1.0):
    """Notación de pata de gallo en el borde de la caja; d apunta hacia fuera."""
    x, y = punto
    ux, uy = DIRS[d]
    px, py = -uy, ux
    q = lambda a, b: (x + ux * a * k + px * b * k, y + uy * a * k + py * b * k)
    barra = lambda a: l.linea([q(a, -13), q(a, 13)], color, 3)
    if simbolo == "||":
        barra(13)
        barra(23)
    elif simbolo in ("|o", "o|"):
        barra(13)
        l.circulo(*q(31, 0), 8 * k, color)
    else:                                                       # cero o muchos
        l.linea([q(0, -14), q(24, 0), q(0, 14)], color, 3)
        l.circulo(*q(35, 0), 8 * k, color)


def relaciones_dibujo(l, relaciones, rutas, k=1.0):
    for idx, (puntos, d0, d1) in rutas.items():
        padre, hija, cp, ch, _ = relaciones[idx]
        l.linea(puntos, COLOR[padre], 3.2)
    for idx, (puntos, d0, d1) in rutas.items():
        padre, hija, cp, ch, _ = relaciones[idx]
        extremo(l, puntos[0], d0, cp, COLOR[padre], k)
        extremo(l, puntos[-1], d1, ch, COLOR[padre], k)


def etiquetas(l, relaciones, rutas, cajas, px, W, H):
    ocupadas = list(cajas.values())
    for puntos, d0, d1 in rutas.values():                       # no tapar la notación de los extremos
        for (x, y), d in ((puntos[0], d0), (puntos[-1], d1)):
            ux, uy = DIRS[d]
            xs, ys = (x, x + ux * 44), (y, y + uy * 44)
            ex, ey = abs(uy) * 14, abs(ux) * 14
            ocupadas.append((min(xs) - ex, min(ys) - ey, max(xs) + ex, max(ys) + ey))

    def choca(r):
        return any(r[0] < o[2] + 4 and r[2] > o[0] - 4 and r[1] < o[3] + 4 and r[3] > o[1] - 4 for o in ocupadas)

    for idx, (puntos, *_) in sorted(rutas.items(), key=lambda kv: len(kv[1][0])):
        padre, *_, verbo = relaciones[idx]
        w, h = ancho_texto(verbo, px) + 14, px + 8
        segmentos = sorted(zip(puntos, puntos[1:]),
                           key=lambda s: -(abs(s[0][0] - s[1][0]) * 1.6 + abs(s[0][1] - s[1][1])))
        mejor = None
        for a, b in segmentos:
            for f in (0.5, 0.35, 0.65, 0.25, 0.75, 0.15, 0.85):
                cx, cy = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
                cx = min(max(cx, w / 2 - l.m + 6), W + l.m - w / 2 - 6)
                if abs(a[1] - b[1]) < 1:                        # tramo horizontal: sobre la línea, arriba o abajo
                    desv = [(0, 0), (0, -h / 2 - 20), (0, h / 2 + 20)]
                else:
                    desv = [(0, 0), (w / 2 + 4, 0), (-w / 2 - 4, 0)]
                for dx, dy in desv:
                    r = (cx + dx - w / 2, cy + dy - h / 2, cx + dx + w / 2, cy + dy + h / 2)
                    if not choca(r):
                        mejor = r
                        break
                if mejor:
                    break
            if mejor:
                break
        if not mejor:
            a, b = segmentos[0]
            cx, cy = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            mejor = (cx - w / 2, cy - h / 2, cx + w / 2, cy + h / 2)
        ocupadas.append(mejor)
        l.caja(*mejor, relleno="white", borde=COLOR[padre], grosor=1, radio=8)
        l.texto((mejor[0] + mejor[2]) / 2, (mejor[1] + mejor[3]) / 2, verbo, px, COLOR[padre], ancla="mm")


def leyenda(l, y, ancho, px, nota):
    x = 0.0
    for nombre, color, _ in AREAS:
        l.caja(x, y, x + px, y + px, relleno=color, radio=4)
        l.texto(x + px * 1.35, y + px / 2, nombre, px)
        x += px * 1.35 + ancho_texto(nombre, px) + px * 1.8
    l.texto(0, y + px * 1.95, nota, px, "#444444")


# --------------------------------------------------------------------------- diagramas
def entidad_relacion():
    tablas, rel = leer("modelo_conceptual.md", "Vista general")
    ancho, alto, margen = 2880, 1700, 55
    W, H = ancho - 2 * margen, alto - 2 * margen - 105
    bw, bh = 330, 92
    pos, _ = min((disponer_rejilla(tablas, rel, W, H, bw, bh, 6, 5, s) for s in (3, 11, 29, 47)), key=lambda r: r[1])
    rutas = trazar(pos, rel, W, H, margen - 8, 11, 50)
    l = Lienzo(ancho, alto, margen)
    relaciones_dibujo(l, rel, rutas, 1.0)
    for n, (x0, y0, x1, y1) in pos.items():
        l.caja(x0, y0, x1, y1, relleno=COLOR[n], radio=14)
        px = 34
        while ancho_texto(n.upper(), px, True) > bw - 22:
            px -= 1
        l.texto((x0 + x1) / 2, (y0 + y1) / 2, n.upper(), px, "white", True, "mm")
    etiquetas(l, rel, rutas, pos, 27, W, H)
    leyenda(l, H + 55, W, 28, "Notación:  dos barras = exactamente uno  ·  barra y círculo = cero o uno  ·  "
                               "círculo y pata de gallo = cero o muchos.  PRECIO_COMBUSTIBLE y AUDITORIA_OPERACION no tienen relaciones.")
    l.guardar(SALIDA / "entidad_relacion.png")


def con_atributos(archivo, salida, fisico):
    tablas, rel = leer(archivo, "Modelo completo (todas las tablas y relaciones)")
    ancho, alto, margen = 4720, 2700, 55
    W, H = ancho - 2 * margen, alto - 2 * margen - 120

    def filas(n):
        r = []
        for nombre, tipo, claves, nota in tablas[n]:
            if fisico:
                t = nota.replace(" NOT NULL", "")
                r.append((claves.replace(",", " "), nombre, t, "NN" if "NOT NULL" in nota else ""))
            else:
                r.append((claves.replace(",", " "), nombre, tipo.replace("_", " y ") if tipo == "fecha_hora" else tipo, ""))
        return r

    def medidas(px):
        tam, cols = {}, {}
        for n in tablas:
            f = filas(n)
            c = [max(ancho_texto(x[k], px if k != 0 else px - 6, k == 0) for x in f) for k in range(4)]
            w = c[0] + c[1] + c[2] + c[3] + px * (2.6 if fisico else 2.0)
            w = max(w, ancho_texto(n.upper(), px + 3, True) + px * 1.5)
            tam[n] = (w, px * 1.65 + len(f) * px * 1.18 + 14)
            cols[n] = c
        return tam, cols

    elegido = None
    for px in range(42, 22, -2):
        tam, cols = medidas(px)
        for ncol in (5, 6):
            if sum(sorted((t[0] for t in tam.values()), reverse=True)[:ncol]) > W - 100 * (ncol - 1) + 260:
                continue
            pruebas = [disponer_columnas(tablas, rel, W, H, tam, ncol, 108, s) for s in (5, 17)]
            validas = [p for p in pruebas if p[1]]
            if validas:
                elegido = (px, min(validas, key=lambda p: p[2])[0], cols)
                break
        if elegido:
            break
    if not elegido:
        sys.exit(f"{archivo}: no cabe en la hoja")
    px, pos, cols = elegido
    rutas = trazar(pos, rel, W, H, margen - 8, 12, 50)
    l = Lienzo(ancho, alto, margen)
    relaciones_dibujo(l, rel, rutas, 1.0)
    for n, (x0, y0, x1, y1) in pos.items():
        color = COLOR[n]
        cab = px * 1.65
        l.caja(x0, y0, x1, y1, relleno="white", borde=color, grosor=3, radio=10)
        l.caja(x0, y0, x1, y0 + cab, relleno=color, radio=10)
        l.caja(x0, y0 + cab - 12, x1, y0 + cab, relleno=color)
        l.texto((x0 + x1) / 2, y0 + cab / 2, n.upper(), px + 3, "white", True, "mm")
        c = cols[n]
        y = y0 + cab + 7 + px * 0.59
        for i, (clave, nombre, tipo, nn) in enumerate(filas(n)):
            if i % 2:
                l.caja(x0 + 3, y - px * 0.59, x1 - 3, y + px * 0.59, relleno="#F1F4F9")
            x = x0 + px * 0.45
            tinta = "#B45309" if clave.startswith("PK") else "#1F4E79"
            l.texto(x, y, clave, px - 6, tinta, True)
            x += c[0] + px * 0.5
            l.texto(x, y, nombre, px, "#111111", clave.startswith("PK"))
            if fisico:
                l.texto(x1 - px * 0.45, y, nn, px - 4, "#777777", False, "rm")
                l.texto(x1 - px * 0.45 - c[3] - px * 0.5, y, tipo, px, "#555555", False, "rm")
            else:
                l.texto(x1 - px * 0.45, y, tipo, px, "#555555", False, "rm")
            y += px * 1.18
    pie = ("PK clave primaria  ·  FK clave foránea  ·  UK única (en claves compuestas, en cada columna)  ·  "
           + ("NN no admite nulos  ·  Tipos de Oracle  ·  " if fisico else "Tipos lógicos  ·  ")
           + "dos barras = exactamente uno, barra y círculo = cero o uno, pata de gallo = cero o muchos")
    leyenda(l, H + 62, W, 34, pie)
    l.guardar(SALIDA / salida)
    print(f"{salida}: letra de {px * 72 / 300:.1f} pt a tamaño real")


def main() -> None:
    SALIDA.mkdir(exist_ok=True)
    entidad_relacion()
    print("entidad_relacion.png")
    con_atributos("modelo_logico.md", "modelo_logico.png", False)
    con_atributos("modelo_fisico.md", "modelo_fisico.png", True)


if __name__ == "__main__":
    main()
