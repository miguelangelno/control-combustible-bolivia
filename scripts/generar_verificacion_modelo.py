#!/usr/bin/env python3
"""Genera db/03_datos/05_verificacion_modelo.sql a partir del modelo DBML.

El script SQL resultante compara el diccionario de datos de Oracle con
db/modelo/control_combustible_v2.dbml (tablas, columnas, tipos, nulos,
columnas identidad, PK/únicos, claves foráneas, índices y enumeraciones) y
aborta la instalación ante cualquier diferencia.

Uso:  python scripts/generar_verificacion_modelo.py
"""
import re
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
MODELO = RAIZ / "db" / "modelo" / "control_combustible_v2.dbml"
SALIDA = RAIZ / "db" / "03_datos" / "05_verificacion_modelo.sql"


def bloques(texto, palabra):
    """Devuelve (nombre, cuerpo) de cada bloque 'palabra nombre { ... }'."""
    for m in re.finditer(rf"^{palabra}\s+(\w+)\s*\{{(.*?)^\}}", texto, re.M | re.S):
        yield m.group(1), m.group(2)


def analizar(texto):
    enums = {n: [v for v in c.split() if re.fullmatch(r"\w+", v)] for n, c in bloques(texto, "Enum")}
    tablas, claves, indices, foraneas = {}, [], [], []
    for tabla, cuerpo in bloques(texto, "Table"):
        columnas = []
        m_idx = re.search(r"indexes\s*\{(.*?)\}", cuerpo, re.S)
        if m_idx:
            for linea in m_idx.group(1).strip().splitlines():
                m = re.match(r"\s*(?:\(([^)]*)\)|(\w+))\s*(\[unique\])?", linea)
                cols = tuple(c.strip() for c in (m.group(1) or m.group(2)).split(","))
                (claves if m.group(3) else indices).append((tabla, cols))
            cuerpo = cuerpo[: m_idx.start()] + cuerpo[m_idx.end():]
        for linea in cuerpo.splitlines():
            m = re.match(r"\s{2}(\w+)\s+(\w+(?:\([\d,\s]+\))?)\s*(\[.*\])?\s*$", linea)
            if not m:
                continue
            nombre, tipo, atributos = m.group(1), m.group(2), m.group(3) or ""
            sin_notas = re.sub(r"note:\s*'(?:[^'\\]|\\.)*'", "", atributos)
            pk = bool(re.search(r"\bpk\b", sin_notas))
            columnas.append({
                "nombre": nombre, "tipo": tipo,
                "nulo": "N" if pk or "not null" in sin_notas else "Y",
                "identidad": "YES" if "increment" in sin_notas else "NO",
            })
            if pk:
                claves.append((tabla, (nombre,)))
            if re.search(r"\bunique\b", sin_notas):
                claves.append((tabla, (nombre,)))
            r = re.search(r"ref:\s*[<>\-]\s*(\w+)\.(\w+)", sin_notas)
            if r:
                foraneas.append((tabla, nombre, r.group(1)))
        tablas[tabla] = columnas
    return enums, tablas, claves, indices, foraneas


def tipo_oracle(tipo, enums):
    if tipo in enums:
        return "VARCHAR2"
    fijos = {"integer": "NUMBER(10,0)", "bigint": "NUMBER(19,0)", "boolean": "NUMBER(1,0)",
             "timestamp": "TIMESTAMP(6)", "date": "DATE", "blob": "BLOB", "clob": "CLOB"}
    if tipo in fijos:
        return fijos[tipo]
    m = re.fullmatch(r"varchar\((\d+)\)", tipo)
    if m:
        return f"VARCHAR2({m.group(1)})"
    m = re.fullmatch(r"decimal\((\d+),\s*(\d+)\)", tipo)
    if m:
        return f"NUMBER({m.group(1)},{m.group(2)})"
    sys.exit(f"Tipo no contemplado en el modelo: {tipo}")


def union(filas, alias):
    lineas = []
    for i, fila in enumerate(filas):
        campos = ", ".join(f"'{v}'" + (f" AS {a}" if i == 0 else "") for v, a in zip(fila, alias))
        lineas.append(f"    SELECT {campos} FROM dual")
    return " UNION ALL\n".join(lineas)


def main():
    enums, tablas, claves, indices, foraneas = analizar(MODELO.read_text(encoding="utf-8"))
    columnas = [(t.upper(), c["nombre"].upper(), tipo_oracle(c["tipo"], enums), c["nulo"], c["identidad"])
                for t, cols in tablas.items() for c in cols]
    f_claves = sorted({(t.upper(), ",".join(sorted(c.upper() for c in cols))) for t, cols in claves})
    f_indices = sorted({(t.upper(), ",".join(c.upper() for c in cols)) for t, cols in indices})
    f_foraneas = sorted((t.upper(), c.upper(), r.upper()) for t, c, r in foraneas)
    f_enums = sorted((t.upper(), c["nombre"].upper(), v)
                     for t, cols in tablas.items() for c in cols if c["tipo"] in enums
                     for v in enums[c["tipo"]])

    sql = f"""-- =====================================================================
--  03_datos/05_verificacion_modelo.sql   (GENERADO: no editar a mano)
--  Fuente  : db/modelo/control_combustible_v2.dbml
--  Generador: scripts/generar_verificacion_modelo.py
--  Compara el diccionario de datos con el modelo: {len(tablas)} tablas,
--  {len(columnas)} columnas, {len(f_claves)} claves primarias/únicas, {len(f_foraneas)} claves foráneas,
--  {len(f_indices)} índices y {len(f_enums)} valores de enumeración.
--  Cualquier diferencia aborta la instalación.
-- =====================================================================
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 200 FEEDBACK OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
PROMPT >> Verificación modelo DBML <-> base de datos

DECLARE
    v_errores PLS_INTEGER := 0;
    v_tablas  PLS_INTEGER;
    PROCEDURE falla (p_msg IN VARCHAR2) IS
    BEGIN
        v_errores := v_errores + 1;
        DBMS_OUTPUT.PUT_LINE('   DIFERENCIA: ' || p_msg);
    END falla;
BEGIN
    -- 1. Columnas, tipos, nulos e identidad (en ambos sentidos)
    FOR r IN (
        WITH modelo AS (
{union(columnas, ["tabla", "columna", "tipo", "nulo", "identidad"])}
        ), base AS (
            SELECT c.table_name AS tabla, c.column_name AS columna,
                   CASE c.data_type
                        WHEN 'NUMBER'   THEN 'NUMBER(' || c.data_precision || ',' || c.data_scale || ')'
                        WHEN 'VARCHAR2' THEN 'VARCHAR2(' || c.char_length || ')'
                        ELSE c.data_type END AS tipo,
                   c.nullable AS nulo, c.identity_column AS identidad
              FROM user_tab_columns c
              JOIN user_tables t ON t.table_name = c.table_name
             WHERE NOT EXISTS (SELECT 1 FROM user_mviews m WHERE m.mview_name = c.table_name)
        )
        SELECT NVL(m.tabla, b.tabla) AS tabla, NVL(m.columna, b.columna) AS columna,
               m.tipo AS tipo_m, b.tipo AS tipo_b, m.nulo AS nulo_m, b.nulo AS nulo_b,
               m.identidad AS ide_m, b.identidad AS ide_b
          FROM modelo m
          FULL JOIN base b ON b.tabla = m.tabla AND b.columna = m.columna
         WHERE m.tabla IS NULL OR b.tabla IS NULL
            OR (m.tipo <> b.tipo AND NOT (m.tipo = 'VARCHAR2' AND b.tipo LIKE 'VARCHAR2(%'))
            OR m.nulo <> b.nulo OR m.identidad <> b.identidad)
    LOOP
        falla(r.tabla || '.' || r.columna || '  modelo=' || NVL(r.tipo_m, '(no existe)') || '/' || r.nulo_m || '/' || r.ide_m ||
              '  base=' || NVL(r.tipo_b, '(no existe)') || '/' || r.nulo_b || '/' || r.ide_b);
    END LOOP;

    -- 2. Claves primarias y únicas
    FOR r IN (
        WITH modelo AS (
{union(f_claves, ["tabla", "columnas"])}
        ), base AS (
            SELECT c.table_name AS tabla,
                   LISTAGG(cc.column_name, ',') WITHIN GROUP (ORDER BY cc.column_name) AS columnas
              FROM user_constraints c
              JOIN user_cons_columns cc ON cc.constraint_name = c.constraint_name
             WHERE c.constraint_type IN ('P', 'U')
               AND NOT EXISTS (SELECT 1 FROM user_mviews m WHERE m.mview_name = c.table_name)
             GROUP BY c.table_name, c.constraint_name
        )
        SELECT 'falta en la base' AS que, tabla, columnas FROM (SELECT * FROM modelo MINUS SELECT * FROM base)
        UNION ALL
        SELECT 'no está en el modelo', tabla, columnas FROM (SELECT * FROM base MINUS SELECT * FROM modelo))
    LOOP
        falla('clave única ' || r.tabla || ' (' || r.columnas || ') ' || r.que);
    END LOOP;

    -- 3. Claves foráneas
    FOR r IN (
        WITH modelo AS (
{union(f_foraneas, ["tabla", "columna", "referencia"])}
        ), base AS (
            SELECT c.table_name AS tabla, cc.column_name AS columna, p.table_name AS referencia
              FROM user_constraints c
              JOIN user_cons_columns cc ON cc.constraint_name = c.constraint_name
              JOIN user_constraints p   ON p.constraint_name = c.r_constraint_name
             WHERE c.constraint_type = 'R'
        )
        SELECT 'falta en la base' AS que, tabla, columna, referencia FROM (SELECT * FROM modelo MINUS SELECT * FROM base)
        UNION ALL
        SELECT 'no está en el modelo', tabla, columna, referencia FROM (SELECT * FROM base MINUS SELECT * FROM modelo))
    LOOP
        falla('clave foránea ' || r.tabla || '.' || r.columna || ' -> ' || r.referencia || ' ' || r.que);
    END LOOP;

    -- 4. Índices declarados en el modelo (se admite un índice que empiece con esas columnas)
    FOR r IN (
        WITH modelo AS (
{union(f_indices, ["tabla", "columnas"])}
        ), base AS (
            SELECT table_name AS tabla,
                   LISTAGG(column_name, ',') WITHIN GROUP (ORDER BY column_position) AS columnas
              FROM user_ind_columns
             GROUP BY table_name, index_name
        )
        SELECT m.tabla, m.columnas
          FROM modelo m
         WHERE NOT EXISTS (SELECT 1 FROM base b
                            WHERE b.tabla = m.tabla AND INSTR(b.columnas || ',', m.columnas || ',') = 1))
    LOOP
        falla('índice ' || r.tabla || ' (' || r.columnas || ') no existe');
    END LOOP;

    -- 5. Enumeraciones implementadas como CHECK
    FOR r IN (
        WITH modelo AS (
{union(f_enums, ["tabla", "columna", "valor"])}
        )
        SELECT m.tabla, m.columna, m.valor
          FROM modelo m
         WHERE NOT EXISTS (SELECT 1
                             FROM user_constraints c
                             JOIN user_cons_columns cc ON cc.constraint_name = c.constraint_name
                            WHERE c.constraint_type = 'C' AND c.table_name = m.tabla AND cc.column_name = m.columna
                              AND INSTR(c.search_condition_vc, '''' || m.valor || '''') > 0))
    LOOP
        falla('enumeración ' || r.tabla || '.' || r.columna || ': falta el valor ' || r.valor);
    END LOOP;

    SELECT COUNT(*) INTO v_tablas FROM user_tables t
     WHERE NOT EXISTS (SELECT 1 FROM user_mviews m WHERE m.mview_name = t.table_name);
    IF v_tablas <> {len(tablas)} THEN
        falla('el esquema tiene ' || v_tablas || ' tablas y el modelo {len(tablas)}');
    END IF;

    IF v_errores > 0 THEN
        RAISE_APPLICATION_ERROR(-20000, v_errores || ' diferencia(s) entre el modelo y la base.');
    END IF;
    DBMS_OUTPUT.PUT_LINE('   CONFORME: {len(tablas)} tablas, {len(columnas)} columnas, {len(f_claves)} claves PK/únicas, '
                         || '{len(f_foraneas)} claves foráneas, {len(f_indices)} índices y {len(f_enums)} valores de enumeración.');
END;
/
SET FEEDBACK ON
"""
    SALIDA.write_text(sql, encoding="utf-8", newline="\n")
    print(f"{SALIDA.relative_to(RAIZ)}: {len(tablas)} tablas, {len(columnas)} columnas, "
          f"{len(f_claves)} claves, {len(f_foraneas)} FK, {len(f_indices)} índices, {len(f_enums)} valores enum")


if __name__ == "__main__":
    main()
