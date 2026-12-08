// Estado compartido: usuario autenticado y catálogos.
import { api } from "./api.js";

export const sesion = { usuario: null };
export const tiene = (...roles) => roles.includes(sesion.usuario?.rol);
export const CONSULTA = ["ADMIN", "ANALISTA", "INSPECTOR_ANH"];
export const CONTROL = ["ADMIN", "INSPECTOR_ANH"];

let cache = null;
export async function catalogos() {
  cache ??= api.get("/catalogos").catch((e) => { cache = null; throw e; });
  return cache;
}
export const olvidarCatalogos = () => { cache = null; };

export const opEstaciones = (c) => c.estaciones.map((e) => [e.id_sucursal, `${e.codigo_anh} · ${e.nombre} (${e.ciudad})`]);
export const opCategorias = (c) => c.categorias.map((x) => [x.id_categoria, x.nombre]);
export const opModelos = (c) => c.modelos.map((m) => [m.id_modelo, `${m.marca} ${m.nombre} ${m.anio_modelo} · ${m.cilindrada_cc} cc · ${m.tipo_combustible}`]);
export const opLocalidades = (c) => c.localidades.map((l) => [l.id_localidad, `${l.departamento} · ${l.ciudad}`]);
export const opPlantas = (c) => c.plantas.map((p) => [p.id_planta, p.nombre]);
export const opSurtidores = (c, idSucursal) => c.surtidores
  .filter((s) => s.activo === 1 && (!idSucursal || s.id_sucursal === Number(idSucursal)))
  .map((s) => [s.id_surtidor, `Surtidor ${s.numero} · ${s.tipo_combustible}`]);
