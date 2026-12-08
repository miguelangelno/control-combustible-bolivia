#!/usr/bin/env bash
# =====================================================================
#  crear_integrante.sh - Acceso colaborativo: una cuenta SSH personal por
#  integrante (nunca cuentas compartidas, para que la actividad quede
#  atribuida a cada persona).
#
#  Uso:  sudo bash scripts/nube/crear_integrante.sh <usuario> <llave.pub> [--operador]
#
#  Sin --operador la cuenta solo puede abrir túneles SSH hacia la
#  aplicación, Grafana y Oracle. Con --operador obtiene además sudo y
#  docker (equivale a administrador del servidor: otorgar con criterio).
# =====================================================================
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecute con sudo." >&2; exit 1; }
USUARIO="${1:?falta el nombre de usuario}"
LLAVE="${2:?falta el archivo de llave pública}"
NIVEL="${3:-}"
[[ "$USUARIO" =~ ^[a-z][a-z0-9_-]{2,30}$ ]] || { echo "Nombre de usuario no válido." >&2; exit 1; }
ssh-keygen -l -f "$LLAVE" > /dev/null || { echo "La llave pública no es válida." >&2; exit 1; }

id "$USUARIO" > /dev/null 2>&1 || adduser --disabled-password --gecos "" "$USUARIO"
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
install -d -m 700 -o "$USUARIO" -g "$USUARIO" "$CASA/.ssh"

if [[ "$NIVEL" == "--operador" ]]; then
    install -m 600 -o "$USUARIO" -g "$USUARIO" "$LLAVE" "$CASA/.ssh/authorized_keys"
    usermod -aG sudo,docker "$USUARIO"
    # Cuenta sin contraseña (solo llave): sudo sin clave, como la cuenta inicial
    # de las imágenes cloud. sudo registra cada orden con el usuario que la ejecutó.
    echo "$USUARIO ALL=(ALL) NOPASSWD:ALL" > "/etc/sudoers.d/90-$USUARIO"
    chmod 440 "/etc/sudoers.d/90-$USUARIO"
    visudo -cf "/etc/sudoers.d/90-$USUARIO" > /dev/null
else
    # restrict + port-forwarding: sin consola, solo los túneles permitidos
    { printf 'restrict,port-forwarding,permitopen="127.0.0.1:1530",permitopen="127.0.0.1:3300",permitopen="127.0.0.1:9095" '
      cat "$LLAVE"; } > "$CASA/.ssh/authorized_keys"
    chown "$USUARIO:$USUARIO" "$CASA/.ssh/authorized_keys"
    chmod 600 "$CASA/.ssh/authorized_keys"
fi
echo "Cuenta $USUARIO lista (${NIVEL:-solo túneles})."
