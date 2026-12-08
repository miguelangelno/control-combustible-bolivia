#!/usr/bin/env python3
"""Genera el diccionario de datos y los diagramas del modelo desde Oracle.

Lee el diccionario de la base en ejecución (no el DBML), de modo que la
documentación describe exactamente lo implementado.

    pip install oracledb
    docker compose --profile admin up -d acceso-bd
    python scripts/generar_documentacion_modelo.py

Salidas:
    docs/04_diccionario_datos.md
    docs/diagramas/modelo_conceptual.md
    docs/diagramas/modelo_logico.md
    docs/diagramas/modelo_fisico.md

La contraseña se lee de secrets/cuentas_bd.env y no se imprime.
"""
from __future__ import annotations

import re
import sys
from collections import defaultdict
from pathlib import Path

import oracledb

RAIZ = Path(__file__).resolve().parent.parent
DOCS = RAIZ / "docs"
ESQUEMA = "COMBUSTIBLE"

# Agrupación funcional (la misma de los TableGroup del modelo)
GRUPOS = [
    ("Personas y seguridad de la aplicación", ["persona", "huella_digital", "rol", "usuario_sistema"]),
    ("Vehículos", ["categoria_vehiculo", "modelo_vehiculo", "vehiculo"]),
    ("Reglas, precios y subsidio", ["regla_negocio", "precio_combustible", "subvencion_vehiculo"]),
    ("Estaciones de servicio", ["localidad", "sucursal", "surtidor", "tanque_estacion", "medicion_tanque"]),
    ("YPFB y ANH", ["planta_ypfb", "despacho_ypfb", "inspeccion_anh", "reclamo_calidad"]),
    ("Operaciones de abastecimiento", ["transaccion_carga", "carga_bidon"]),
    ("Control y auditoría", ["alerta_fraude", "auditoria_operacion"]),
]
TABLAS = [t for _, ts in GRUPOS for t in ts]

# Nombre de cada relación, leído desde la tabla padre hacia la hija
VERBOS = {
    ("huella_digital", "id_persona"): "registra",
    ("usuario_sistema", "id_persona"): "tiene cuenta",
    ("usuario_sistema", "id_rol"): "clasifica",
    ("usuario_sistema", "id_sucursal"): "emplea",
    ("modelo_vehiculo", "id_categoria"): "agrupa",
    ("vehiculo", "id_modelo"): "describe",
    ("vehiculo", "id_persona"): "es propietaria de",
    ("subvencion_vehiculo", "id_persona"): "es titular de",
    ("subvencion_vehiculo", "id_vehiculo"): "recibe",
    ("subvencion_vehiculo", "id_regla"): "fija litros de",
    ("sucursal", "id_localidad"): "ubica",
    ("surtidor", "id_sucursal"): "dispone de",
    ("tanque_estacion", "id_sucursal"): "almacena en",
    ("medicion_tanque", "id_tanque"): "se mide con",
    ("medicion_tanque", "id_usuario"): "registra",
    ("despacho_ypfb", "id_sucursal"): "recibe",
    ("despacho_ypfb", "id_planta"): "envía",
    ("inspeccion_anh", "id_sucursal"): "es inspeccionada en",
    ("reclamo_calidad", "id_sucursal"): "recibe",
    ("reclamo_calidad", "id_despacho"): "es cuestionado en",
    ("reclamo_calidad", "id_persona"): "presenta",
    ("reclamo_calidad", "id_vehiculo"): "es afectado en",
    ("transaccion_carga", "id_surtidor"): "despacha",
    ("transaccion_carga", "id_huella"): "autoriza",
    ("transaccion_carga", "id_vehiculo"): "es abastecido en",
    ("transaccion_carga", "id_subvencion"): "se consume en",
    ("carga_bidon", "id_transaccion"): "se detalla en",
    ("alerta_fraude", "id_transaccion"): "origina",
    ("alerta_fraude", "id_sucursal"): "acumula",
    ("alerta_fraude", "id_persona"): "acumula",
    ("alerta_fraude", "id_vehiculo"): "acumula",
    ("alerta_fraude", "id_regla"): "es incumplida en",
    ("alerta_fraude", "id_usuario_revisor"): "revisa",
}


def clave_dba() -> str:
    texto = (RAIZ / "secrets" / "cuentas_bd.env").read_text(encoding="utf-8")
    m = re.search(r"^PWD_DBA='(.*)'\s*$", texto, re.M)
    if not m:
        sys.exit("No se encontró PWD_DBA en secrets/cuentas_bd.env")
    return m.group(1)


def puerto() -> str:
    env = RAIZ / ".env"
    if env.exists():
        m = re.search(r"^ORACLE_PUERTO_LOCAL=(\d+)", env.read_text(encoding="utf-8"), re.M)
        if m:
            return m.group(1)
    return "1530"


def filas(cx, sql: str, **binds):
    with cx.cursor() as cur:
        cur.execute(sql, binds)
        nombres = [d[0].lower() for d in cur.description]
        return [dict(zip(nombres, f)) for f in cur.fetchall()]


def tipo(c: dict) -> str:
    t = c["data_type"]
    if t == "NUMBER":
        if c["data_precision"] is None:
            return "NUMBER"
        escala = c["data_scale"] or 0
        return f"NUMBER({c['data_precision']},{escala})" if escala else f"NUMBER({c['data_precision']})"
    if t == "VARCHAR2":
        return f"VARCHAR2({c['char_length']})"
    return re.sub(r"\(6\)$", "", t)


def md(texto) -> str:
    return re.sub(r"\s+", " ", str(texto or "")).replace("|", "\\|").strip()


def cargar(cx) -> dict:
    o = {"o": ESQUEMA}
    columnas = defaultdict(list)
    for c in filas(cx, """SELECT table_name, column_name, data_type, data_precision, data_scale,
                                 char_length, nullable, data_default, identity_column, column_id
                            FROM all_tab_columns WHERE owner = :o ORDER BY table_name, column_id""", **o):
        columnas[c["table_name"].lower()].append(c)
    com_tabla = {f["table_name"].lower(): f["comments"] for f in
                 filas(cx, "SELECT table_name, comments FROM all_tab_comments WHERE owner = :o", **o)}
    com_col = {(f["table_name"].lower(), f["column_name"]): f["comments"] for f in
               filas(cx, "SELECT table_name, column_name, comments FROM all_col_comments WHERE owner = :o", **o)}
    restr = defaultdict(dict)
    for f in filas(cx, """SELECT c.table_name, c.constraint_name, c.constraint_type, c.search_condition,
                                 r.table_name AS destino, cc.column_name, cc.position
                            FROM all_constraints c
                            JOIN all_cons_columns cc ON cc.owner = c.owner AND cc.constraint_name = c.constraint_name
                            LEFT JOIN all_constraints r ON r.owner = c.r_owner AND r.constraint_name = c.r_constraint_name
                           WHERE c.owner = :o AND c.constraint_type IN ('P', 'U', 'R', 'C')
                           ORDER BY c.table_name, c.constraint_name, cc.position""", **o):
        t = f["table_name"].lower()
        d = restr[t].setdefault(f["constraint_name"], {"tipo": f["constraint_type"], "cond": f["search_condition"],
                                                       "destino": (f["destino"] or "").lower(), "cols": []})
        d["cols"].append(f["column_name"].lower())
    indices = defaultdict(dict)
    for f in filas(cx, """SELECT i.table_name, i.index_name, i.uniqueness, i.tablespace_name, c.column_name
                            FROM all_indexes i
                            JOIN all_ind_columns c ON c.index_owner = i.owner AND c.index_name = i.index_name
                           WHERE i.table_owner = :o AND i.index_type <> 'LOB'
                           ORDER BY i.table_name, i.index_name, c.column_position""", **o):
        d = indices[f["table_name"].lower()].setdefault(
            f["index_name"], {"unico": f["uniqueness"] == "UNIQUE", "ts": f["tablespace_name"], "cols": []})
        d["cols"].append(f["column_name"].lower())
    tablas = {f["table_name"].lower(): f for f in
              filas(cx, "SELECT table_name, tablespace_name FROM all_tables WHERE owner = :o", **o)}
    conteos = {}
    for t in TABLAS:
        conteos[t] = filas(cx, f"SELECT COUNT(*) AS n FROM {ESQUEMA}.{t}")[0]["n"]
    vistas = filas(cx, """SELECT v.view_name, c.comments FROM all_views v
                            LEFT JOIN all_tab_comments c ON c.owner = v.owner AND c.table_name = v.view_name
                           WHERE v.owner = :o ORDER BY v.view_name""", **o)
    mvs = filas(cx, """SELECT m.mview_name, c.comments FROM all_mviews m
                         LEFT JOIN all_mview_comments c ON c.owner = m.owner AND c.mview_name = m.mview_name
                        WHERE m.owner = :o ORDER BY m.mview_name""", **o)
    objetos = filas(cx, """SELECT object_type, object_name, status FROM all_objects
                            WHERE owner = :o AND object_type IN ('PACKAGE', 'FUNCTION', 'PROCEDURE', 'TRIGGER')
                            ORDER BY object_type, object_name""", **o)
    miembros = defaultdict(list)
    for f in filas(cx, """SELECT object_name, procedure_name FROM all_procedures
                           WHERE owner = :o AND object_type = 'PACKAGE' AND procedure_name IS NOT NULL
                           ORDER BY object_name, subprogram_id""", **o):
        miembros[f["object_name"]].append(f["procedure_name"].lower())
    disparadores = filas(cx, """SELECT trigger_name, table_name, trigger_type, triggering_event
                                  FROM all_triggers WHERE owner = :o ORDER BY table_name, trigger_name""", **o)
    secuencias = filas(cx, """SELECT table_name, column_name, sequence_name FROM all_tab_identity_cols
                               WHERE owner = :o ORDER BY table_name""", **o)
    return dict(columnas=columnas, com_tabla=com_tabla, com_col=com_col, restr=restr, indices=indices,
                tablas=tablas, conteos=conteos, vistas=vistas, mvs=mvs, objetos=objetos, miembros=miembros,
                disparadores=disparadores, secuencias=secuencias)


def es_not_null(cond: str) -> bool:
    return bool(re.fullmatch(r'"\w+" IS NOT NULL', (cond or "").strip()))


def relaciones(m: dict):
    for t in TABLAS:
        unicas = [r["cols"] for r in m["restr"][t].values() if r["tipo"] in "PU"]
        for r in m["restr"][t].values():
            if r["tipo"] != "R":
                continue
            col = r["cols"][0]
            nulo = next(c["nullable"] for c in m["columnas"][t] if c["column_name"].lower() == col) == "Y"
            uno_a_uno = [col] in unicas
            yield r["destino"], t, col, nulo, uno_a_uno


def linea_relacion(padre, hija, col, nulo, uno) -> str:
    izquierda = "|o" if nulo else "||"
    derecha = "o|" if uno else "o{"
    return f'    {padre.upper()} {izquierda}--{derecha} {hija.upper()} : "{VERBOS.get((hija, col), col)}"'


def claves(m: dict, t: str, col: str) -> list[str]:
    marcas = []
    for r in m["restr"][t].values():
        if col in r["cols"]:
            marca = {"P": "PK", "R": "FK", "U": "UK"}.get(r["tipo"])
            if marca and marca not in marcas:
                marcas.append(marca)
    return sorted(marcas, key=["PK", "FK", "UK"].index)


def diagrama_er(m: dict, tablas: list[str], atributos: str) -> str:
    """atributos: 'ninguno' (conceptual), 'logico' o 'fisico'."""
    salida = ["```mermaid", "erDiagram"]
    rels = [r for r in relaciones(m) if r[1] in tablas]
    salida += [linea_relacion(*r) for r in rels]
    conectadas = {r[0] for r in rels} | {r[1] for r in rels}
    for t in tablas:
        if atributos == "ninguno":
            if t not in conectadas:
                salida.append(f"    {t.upper()}")
            continue
        salida.append(f"    {t.upper()} {{")
        for c in m["columnas"][t]:
            col = c["column_name"].lower()
            marcas = ", ".join(claves(m, t, col))
            if atributos == "logico":
                base = {"NUMBER": "numero", "VARCHAR2": "texto", "DATE": "fecha", "BLOB": "binario",
                        "CLOB": "texto_largo"}.get(c["data_type"], "fecha_hora")
                salida.append(f"        {base} {col} {marcas}".rstrip())
            else:
                base = re.sub(r"\(.*", "", c["data_type"])
                nulo = "" if c["nullable"] == "Y" else " NOT NULL"
                clave = f" {marcas}" if marcas else ""
                salida.append(f'        {base} {col.upper()}{clave} "{tipo(c)}{nulo}"')
        salida.append("    }")
    salida.append("```")
    return "\n".join(salida)


AVISO = ("<!-- Generado por scripts/generar_documentacion_modelo.py a partir del diccionario de Oracle. "
         "No editar a mano. -->\n")


def conceptual(m: dict) -> str:
    s = [AVISO, "# Modelo conceptual (Entidad-Relación)", "",
         "Entidades y relaciones con su cardinalidad, sin detalle de implementación.",
         "Notación: `||` exactamente uno · `|o` cero o uno · `o{` cero o muchos.", "",
         "## Vista general", "", diagrama_er(m, TABLAS, "ninguno"), "",
         "`AUDITORIA_OPERACION` no tiene relaciones a propósito: la bitácora debe sobrevivir a los registros que describe.", ""]
    s += ["## Cardinalidades", "", "| Relación | Lectura | Cardinalidad | Participación de la hija |",
          "|---|---|---|---|"]
    for padre, hija, col, nulo, uno in relaciones(m):
        card = "1 : 1" if uno else "1 : N"
        part = "opcional" if nulo else "obligatoria"
        s.append(f"| {padre} — {hija} | {padre} *{VERBOS.get((hija, col), col)}* {hija} (`{col}`) | {card} | {part} |")
    return "\n".join(s) + "\n"


def logico(m: dict) -> str:
    s = [AVISO, "# Modelo lógico relacional", "",
         "Atributos con tipos lógicos y claves. PK primaria · FK foránea · UK única", "(en claves compuestas la marca aparece en cada columna).", ""]
    s += ["## Modelo completo (todas las tablas y relaciones)", "",
          diagrama_er(m, TABLAS, "logico"), "", "Debajo, el mismo modelo dividido por áreas.", ""]
    for nombre, tablas in GRUPOS:
        s += [f"## {nombre}", "", diagrama_er(m, tablas, "logico"), ""]
    s += ["## Esquema relacional", "", "Clave primaria en **negrita**, foráneas en *cursiva*.", ""]
    for t in TABLAS:
        cols = []
        for c in m["columnas"][t]:
            col = c["column_name"].lower()
            k = claves(m, t, col)
            texto = col
            if "FK" in k:
                texto = f"*{texto}*"
            if "PK" in k:
                texto = f"**{texto}**"
            cols.append(texto)
        s.append(f"* `{t.upper()}` ({', '.join(cols)})")
    return "\n".join(s) + "\n"


def fisico(m: dict) -> str:
    s = [AVISO, "# Modelo físico (Oracle Database Free)", "",
         f"Esquema `{ESQUEMA}`. Datos en `TS_COMB_DATOS`, índices en `TS_COMB_IDX`.", "",
         "## Tablas, almacenamiento y volumen", "",
         "| Tabla | Tablespace | Filas | Índices |", "|---|---|---:|---:|"]
    for t in TABLAS:
        ts = m["tablas"][t]["tablespace_name"]
        s.append(f"| {t.upper()} | {ts} | {m['conteos'][t]:,} | {len(m['indices'][t])} |".replace(",", "."))
    s += ["", "## Modelo completo (todas las tablas y relaciones)", "",
          diagrama_er(m, TABLAS, "fisico"), "", "Debajo, el mismo modelo dividido por áreas."]
    for nombre, tablas in GRUPOS:
        s += ["", f"## {nombre}", "", diagrama_er(m, tablas, "fisico")]
    s += ["", "## Índices", "", "| Tabla | Índice | Columnas | Único | Tablespace |", "|---|---|---|---|---|"]
    for t in TABLAS:
        for n, i in sorted(m["indices"][t].items()):
            if n.startswith("SYS_"):
                continue
            s.append(f"| {t.upper()} | {n} | {', '.join(i['cols'])} | {'Sí' if i['unico'] else 'No'} | {i['ts']} |")
    return "\n".join(s) + "\n"


def diccionario(m: dict) -> str:
    n_col = sum(len(m["columnas"][t]) for t in TABLAS)
    s = [AVISO, "# Diccionario de datos", "",
         f"Esquema `{ESQUEMA}`: {len(TABLAS)} tablas y {n_col} columnas, "
         f"{len(m['vistas'])} vistas y {len(m['mvs'])} vistas materializadas. "
         "Las filas indicadas corresponden a la carga de datos sintéticos.", "", "## Índice", ""]
    for nombre, tablas in GRUPOS:
        s.append(f"* **{nombre}:** " + " · ".join(f"[{t}](#{t})" for t in tablas))
    for nombre, tablas in GRUPOS:
        s += ["", f"## {nombre}"]
        for t in tablas:
            s += ["", f"### {t}", "", f"{md(m['com_tabla'].get(t))} *({m['conteos'][t]} filas)*".strip(), "",
                  "| Columna | Tipo | Nulo | Valor por defecto | Clave | Descripción |",
                  "|---|---|---|---|---|---|"]
            for c in m["columnas"][t]:
                col = c["column_name"].lower()
                marcas = []
                for r in m["restr"][t].values():
                    if col not in r["cols"]:
                        continue
                    if r["tipo"] == "P":
                        marcas.append("PK")
                    elif r["tipo"] == "R":
                        marcas.append(f"FK → {r['destino']}")
                    elif r["tipo"] == "U":
                        marcas.append("UK" if len(r["cols"]) == 1 else f"UK ({', '.join(r['cols'])})")
                defecto = "identidad" if c["identity_column"] == "YES" else md(c["data_default"])
                s.append(f"| {col} | {tipo(c)} | {'sí' if c['nullable'] == 'Y' else 'no'} | {defecto} | "
                         f"{'; '.join(marcas)} | {md(m['com_col'].get((t, c['column_name'])))} |")
            checks = [(n, r["cond"]) for n, r in sorted(m["restr"][t].items())
                      if r["tipo"] == "C" and not es_not_null(r["cond"])]
            if checks:
                s += ["", "Restricciones `CHECK`:", ""]
                s += [f"* `{n}`: `{md(c)}`" for n, c in checks]
            disp = [d for d in m["disparadores"] if (d["table_name"] or "").lower() == t]
            if disp:
                s += ["", "Triggers: " + ", ".join(f"`{d['trigger_name'].lower()}` ({d['triggering_event'].lower()})"
                                                   for d in disp) + "."]
    s += ["", "## Vistas", "", "| Vista | Propósito |", "|---|---|"]
    s += [f"| {v['view_name'].lower()} | {md(v['comments'])} |" for v in m["vistas"]]
    s += ["", "## Vistas materializadas", "", "| Vista materializada | Propósito |", "|---|---|"]
    s += [f"| {v['mview_name'].lower()} | {md(v['comments'])} |" for v in m["mvs"]]
    s += ["", "## Secuencias (columnas de identidad)", "", "| Tabla.columna | Secuencia del sistema |", "|---|---|"]
    s += [f"| {f['table_name'].lower()}.{f['column_name'].lower()} | {f['sequence_name']} |" for f in m["secuencias"]]
    s += ["", "## Paquetes, funciones y procedimientos", "", "| Objeto | Tipo | Estado | Subprogramas públicos |",
          "|---|---|---|---|"]
    for o in m["objetos"]:
        if o["object_type"] == "TRIGGER":
            continue
        sub = ", ".join(dict.fromkeys(m["miembros"].get(o["object_name"], [])))
        s.append(f"| {o['object_name'].lower()} | {o['object_type'].lower()} | {o['status']} | {sub} |")
    n_trg = sum(1 for o in m["objetos"] if o["object_type"] == "TRIGGER")
    invalidos = sum(1 for o in m["objetos"] if o["status"] != "VALID")
    s += ["", f"Triggers: {n_trg} (detallados en cada tabla). Objetos PL/SQL no válidos: {invalidos}."]
    return "\n".join(s) + "\n"


def main() -> None:
    with oracledb.connect(user="dba_admin[combustible]", password=clave_dba(),
                          dsn=f"127.0.0.1:{puerto()}/FREEPDB1") as cx:
        m = cargar(cx)
    faltan = [t for t in TABLAS if t not in m["tablas"]]
    sobran = [t for t in m["tablas"] if t not in TABLAS
              and t.upper() not in {v["mview_name"] for v in m["mvs"]}]
    if faltan or sobran:
        sys.exit(f"El esquema no coincide con el modelo. Faltan: {faltan}. Sobran: {sobran}")
    (DOCS / "diagramas").mkdir(parents=True, exist_ok=True)
    for ruta, texto in {
        DOCS / "04_diccionario_datos.md": diccionario(m),
        DOCS / "diagramas" / "modelo_conceptual.md": conceptual(m),
        DOCS / "diagramas" / "modelo_logico.md": logico(m),
        DOCS / "diagramas" / "modelo_fisico.md": fisico(m),
    }.items():
        ruta.write_text(texto, encoding="utf-8", newline="\n")
        print(f"Generado {ruta.relative_to(RAIZ).as_posix()} ({len(texto.splitlines())} líneas)")


if __name__ == "__main__":
    main()
