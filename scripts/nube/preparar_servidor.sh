#!/usr/bin/env bash
# =====================================================================
#  preparar_servidor.sh - Preparación de un servidor Ubuntu 22.04/24.04
#  LTS recién creado: actualizaciones, Docker, cortafuegos, SSH
#  endurecido, fail2ban y memoria de intercambio.
#
#  Uso (en el servidor, con un usuario con sudo y acceso por llave SSH):
#     sudo bash scripts/nube/preparar_servidor.sh
#
#  Además del cortafuegos del sistema, el grupo de seguridad del
#  proveedor debe permitir de entrada ÚNICAMENTE: 22/tcp (idealmente solo
#  desde las IP del equipo), 80/tcp y 443/tcp+udp.
# =====================================================================
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Ejecute con sudo." >&2; exit 1; }
. /etc/os-release
[[ "$ID" == "ubuntu" ]] || { echo "Este guion está preparado para Ubuntu (detectado: $ID)." >&2; exit 1; }
export DEBIAN_FRONTEND=noninteractive

# No desactivar el acceso por contraseña si nadie tiene llave: se perdería el acceso
USUARIO="${SUDO_USER:-root}"
CASA="$(getent passwd "$USUARIO" | cut -d: -f6)"
[[ -s "$CASA/.ssh/authorized_keys" ]] \
    || { echo "El usuario $USUARIO no tiene llaves en $CASA/.ssh/authorized_keys; agregue una antes." >&2; exit 1; }

echo ">> Actualizando el sistema"
apt-get update -qq
apt-get upgrade -y -qq
apt-get install -y -qq ca-certificates curl gnupg ufw fail2ban unattended-upgrades git

echo ">> Instalando Docker Engine desde el repositorio oficial"
if ! command -v docker > /dev/null; then
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
        > /etc/apt/sources.list.d/docker.list
    apt-get update -qq
    apt-get install -y -qq docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker
usermod -aG docker "$USUARIO"

echo ">> Memoria de intercambio (4 GB) si el servidor no tiene"
if [[ "$(swapon --show --noheadings | wc -l)" -eq 0 ]]; then
    fallocate -l 4G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile > /dev/null
    swapon /swapfile
    grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo ">> Cortafuegos del sistema (entrada denegada salvo SSH y web)"
# Nota: Docker publica puertos saltándose ufw; por eso los servicios internos
# se publican solo en 127.0.0.1 (docker-compose.yml).
ufw default deny incoming
ufw default allow outgoing
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443
ufw --force enable

echo ">> SSH: solo llaves, sin acceso directo de root"
cat > /etc/ssh/sshd_config.d/00-endurecimiento.conf <<'CONF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
MaxAuthTries 3
X11Forwarding no
AllowTcpForwarding local
CONF
sshd -t
systemctl reload ssh

echo ">> fail2ban y actualizaciones de seguridad automáticas"
cat > /etc/fail2ban/jail.d/sshd.local <<'CONF'
[sshd]
enabled  = true
maxretry = 5
bantime  = 1h
CONF
systemctl enable --now fail2ban
systemctl restart fail2ban
dpkg-reconfigure -f noninteractive unattended-upgrades

echo
echo "Servidor preparado. Cierre la sesión y vuelva a entrar para usar docker sin sudo."
