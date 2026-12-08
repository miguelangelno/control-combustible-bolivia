// Consulta de auditoría (solo lectura): motor Oracle, bitácora funcional y accesos.
import { api } from "../api.js";
import { el, vaciar, montar, tabla, listado, filtros, tarjeta, pestanas, estado, num, fecha, dia, hoyISO } from "../ui.js";

const periodo = (dias) => [
  { nombre: "desde", etiqueta: "Desde", tipo: "date", valor: hoyISO(1 - dias) },
  { nombre: "hasta", etiqueta: "Hasta", tipo: "date", valor: hoyISO() },
];
const largo = (v) => (v ? el("details", {}, el("summary", {}, "Ver"), el("pre", {}, v)) : "—");

function consultaPaginada(ruta, campos, columnas, titulo, nombre, subtitulo) {
  const barra = filtros(campos, () => lista.recargar());
  const lista = listado(columnas, (pagina, tamano) => api.get(ruta, { ...barra.valores(), pagina, tamano }), { nombre });
  return el("div", {}, barra, tarjeta(titulo, lista, { subtitulo }));
}

function eventos() {
  return consultaPaginada("/auditoria/eventos", [
    ...periodo(7),
    { nombre: "usuario", etiqueta: "Usuario (BD o aplicación)", largo: 128 },
    { nombre: "accion", etiqueta: "Acción (p. ej. LOGON, UPDATE)", largo: 64 },
    { nombre: "objeto", etiqueta: "Objeto", largo: 128 },
    { nombre: "politica", etiqueta: "Política", largo: 128 },
    { nombre: "solo_fallidos", etiqueta: "Solo fallidos", tipo: "checkbox" },
  ], [
    { clave: "fecha_hora", titulo: "Cuándo", tipo: "fecha" }, { clave: "usuario_bd", titulo: "Cuenta BD" }, { clave: "usuario_proxy", titulo: "Vía proxy" },
    { clave: "usuario_app", titulo: "Usuario de la aplicación" }, { clave: "accion", titulo: "Acción" }, { clave: "objeto", titulo: "Objeto" },
    { clave: "codigo_retorno", titulo: "Código de retorno" }, { clave: "politicas", titulo: "Política" }, { clave: "equipo", titulo: "Equipo" },
    { clave: "sql_texto", titulo: "Sentencia", ver: (f) => largo(f.sql_texto) },
  ], "Auditoría unificada de Oracle", "auditoria_unificada",
  "Sesiones, cambios en tablas críticas, privilegios, actividad administrativa y accesos denegados. Código 0 = acción permitida.");
}

function bitacora() {
  return consultaPaginada("/auditoria/bitacora", [
    ...periodo(30),
    { nombre: "tabla", etiqueta: "Tabla", largo: 50 },
    { nombre: "operacion", etiqueta: "Operación", tipo: "select", opciones: ["INSERT", "UPDATE", "DELETE"], vacio: "Todas" },
    { nombre: "usuario", etiqueta: "Usuario", largo: 60 },
    { nombre: "id_registro", etiqueta: "Id de registro", tipo: "number", min: 1, paso: 1 },
  ], [
    { clave: "fecha_hora", titulo: "Cuándo", tipo: "fecha" }, { clave: "tabla_afectada", titulo: "Tabla" }, { clave: "id_registro", titulo: "Registro" },
    { clave: "operacion", titulo: "Operación" }, { clave: "usuario_app", titulo: "Usuario" }, { clave: "usuario_bd", titulo: "Cuenta BD" }, { clave: "terminal", titulo: "Terminal" },
    { clave: "valores_anteriores", titulo: "Valores anteriores", ver: (f) => largo(f.valores_anteriores) },
    { clave: "valores_nuevos", titulo: "Valores nuevos", ver: (f) => largo(f.valores_nuevos) },
  ], "Bitácora funcional", "bitacora", "Quién cambió qué, con los valores antes y después. La tabla rechaza modificaciones y borrados.");
}

function accesos() {
  return consultaPaginada("/auditoria/accesos", [
    ...periodo(30),
    { nombre: "usuario", etiqueta: "Usuario", largo: 60 },
    { nombre: "resultado", etiqueta: "Resultado", tipo: "select", opciones: ["EXITO", "FALLO_CLAVE", "USUARIO_INEXISTENTE", "CUENTA_BLOQUEADA", "CUENTA_INACTIVA"], vacio: "Todos" },
    { nombre: "ip", etiqueta: "Dirección IP", largo: 45 },
  ], [
    { clave: "fecha_hora", titulo: "Cuándo", tipo: "fecha" }, { clave: "username_intentado", titulo: "Usuario" }, { clave: "nombre_completo", titulo: "Nombre" },
    { clave: "rol", titulo: "Rol", tipo: "humano" }, { clave: "ip_origen", titulo: "IP" }, { titulo: "Resultado", clave: "resultado", tipo: "estado" },
    { clave: "detalle", titulo: "Detalle" }, { clave: "agente", titulo: "Navegador" },
  ], "Inicios de sesión de la aplicación", "accesos");
}

function resumen() {
  const zona = el("div", {});
  const barra = filtros(periodo(30), () => pintar());
  function pintar() {
    vaciar(zona);
    montar(zona, async () => {
      const r = await api.get("/auditoria/resumen", barra.valores());
      return el("div", { class: "pila" },
        tarjeta("Eventos por acción", tabla([{ clave: "accion", titulo: "Acción" }, { clave: "eventos", titulo: "Eventos", tipo: "num", dec: 0 }, { clave: "fallidos", titulo: "Fallidos", tipo: "num", dec: 0 }], r.por_accion)),
        tarjeta("Actividad por usuario de base de datos", tabla([{ clave: "usuario", titulo: "Usuario" }, { clave: "eventos", titulo: "Eventos", tipo: "num", dec: 0 }, { clave: "fallidos", titulo: "Fallidos", tipo: "num", dec: 0 }, { clave: "ultimo", titulo: "Último", tipo: "fecha" }], r.por_usuario)),
        tarjeta("Inicios de sesión fallidos en la base de datos", tabla([{ titulo: "Día", ver: (f) => dia(f.dia) }, { clave: "usuario_bd", titulo: "Cuenta" }, { clave: "equipo", titulo: "Equipo" }, { clave: "codigo_retorno", titulo: "Error ORA" }, { clave: "intentos", titulo: "Intentos", tipo: "num", dec: 0 }], r.fallos_login)),
        tarjeta("Accesos denegados", tabla([{ titulo: "Cuándo", ver: (f) => fecha(f.fecha_hora) }, { clave: "usuario_bd", titulo: "Cuenta" }, { clave: "usuario_app", titulo: "Usuario de la aplicación" }, { clave: "accion", titulo: "Acción" }, { clave: "objeto", titulo: "Objeto" }, { clave: "codigo_retorno", titulo: "Error ORA" }], r.denegaciones)),
        tarjeta("Ingresos a la aplicación", tabla([{ titulo: "Resultado", ver: (f) => estado(f.resultado) }, { clave: "intentos", titulo: "Intentos", tipo: "num", dec: 0 }, { titulo: "Cuentas (suma diaria)", ver: (f) => num(f.cuentas, 0) }, { clave: "max_ips_dia", titulo: "Máx. IP por día", tipo: "num", dec: 0 }], r.accesos_aplicacion)));
    });
  }
  pintar();
  return el("div", {}, barra, zona);
}

async function politicas() {
  const filas = await api.get("/auditoria/politicas");
  return tarjeta("Políticas de auditoría habilitadas", tabla([
    { clave: "politica", titulo: "Política" }, { clave: "opcion", titulo: "Alcance" }, { clave: "entidad", titulo: "Usuario o rol" },
    { clave: "tipo_entidad", titulo: "Tipo" }, { clave: "exito", titulo: "Audita éxitos" }, { clave: "fallo", titulo: "Audita fallos" },
  ], filas));
}

export default async function auditoria() {
  return pestanas([["Auditoría de Oracle", eventos], ["Resumen", resumen], ["Bitácora funcional", bitacora], ["Ingresos a la aplicación", accesos], ["Políticas", politicas]]);
}
