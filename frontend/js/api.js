// Acceso a la API REST. La sesión viaja en una cookie HttpOnly: este código
// nunca ve ni guarda el token. La cabecera X-Requested-With es la defensa CSRF.

export class ErrorApi extends Error {
  constructor(estado, datos) {
    super(datos?.detalle || `Error ${estado}`);
    this.estado = estado;
    this.codigo = datos?.codigo;
    this.errores = datos?.errores;
  }
}

let alPerderSesion = () => {};
export function definirPerdidaSesion(fn) { alPerderSesion = fn; }

export function consulta(parametros = {}) {
  const q = new URLSearchParams();
  for (const [k, v] of Object.entries(parametros)) {
    if (v !== undefined && v !== null && v !== "") q.set(k, v);
  }
  const texto = q.toString();
  return texto ? `?${texto}` : "";
}

// Barra de actividad: html.ocupado mientras haya solicitudes en curso (solo presentación)
let pendientes = 0;
function actividad(cambio) {
  pendientes = Math.max(0, pendientes + cambio);
  document.documentElement.classList.toggle("ocupado", pendientes > 0);
}

async function pedir(metodo, ruta, cuerpo) {
  actividad(1);
  try {
    return await solicitar(metodo, ruta, cuerpo);
  } finally {
    actividad(-1);
  }
}

async function solicitar(metodo, ruta, cuerpo) {
  let respuesta;
  try {
    respuesta = await fetch(`/api${ruta}`, {
      method: metodo,
      credentials: "same-origin",
      headers: { "X-Requested-With": "XMLHttpRequest", ...(cuerpo ? { "Content-Type": "application/json" } : {}) },
      body: cuerpo ? JSON.stringify(cuerpo) : undefined,
    });
  } catch {
    throw new ErrorApi(0, { detalle: "No hay conexión con el servidor." });
  }
  const datos = await respuesta.json().catch(() => null);
  if (!respuesta.ok) {
    if (respuesta.status === 401 && ruta !== "/auth/login") alPerderSesion();
    throw new ErrorApi(respuesta.status, datos);
  }
  return datos;
}

export const api = {
  get: (ruta, parametros) => pedir("GET", ruta + consulta(parametros)),
  post: (ruta, cuerpo) => pedir("POST", ruta, cuerpo ?? {}),
  put: (ruta, cuerpo) => pedir("PUT", ruta, cuerpo),
};
