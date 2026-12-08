#!/usr/bin/env bash
# =====================================================================
#  configurar_red.sh - Endurecimiento de Oracle Net (sqlnet.ora)
#  Referencias: CIS Oracle Database Benchmark 2.1 (listener / sqlnet),
#  ISO 27002:2022 8.20 y 8.21 (seguridad de redes), NIST CSF PR.IR-01.
#
#  * Solo se aceptan conexiones desde la red interna de Docker de la base
#    (RED_BD_SUBRED) y desde el propio contenedor: lista de nodos invitados.
#  * Cifrado y checksum nativos (AES / SHA-2) negociables: se exige su uso
#    si el cliente lo solicita (ACCEPTED). No se fuerza REQUIRED porque el
#    controlador python-oracledb en modo thin no implementa el cifrado
#    nativo; la confidencialidad del tráfico en la nube se garantiza
#    porque el puerto 1521 nunca sale del host (red interna + 127.0.0.1)
#    y el acceso administrativo remoto se hace por túnel SSH.
#  * Solo verificadores de contraseña 12c (SHA-2 + PBKDF2).
#  * Límite de tiempo para completar la autenticación (anti-DoS).
# =====================================================================
set -euo pipefail

CFG_DIR="${ORACLE_BASE:-/opt/oracle}/oradata/dbconfig/${ORACLE_SID:-FREE}"
SQLNET="${CFG_DIR}/sqlnet.ora"
SUBRED="${RED_BD_SUBRED:-10.89.10.0/24}"

if [[ ! "$SUBRED" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}/[0-9]{1,2}$ ]]; then
    echo "[proyecto] RED_BD_SUBRED inválida: '$SUBRED'" >&2
    exit 1
fi

TMP="$(mktemp "${CFG_DIR}/sqlnet.ora.XXXXXX")"
cat > "$TMP" <<CFG
# Generado por /opt/proyecto/bin/configurar_red.sh en cada arranque.
# NO editar a mano: los cambios se pierden al reiniciar el contenedor.
NAMES.DIRECTORY_PATH = (TNSNAMES, EZCONNECT)
DISABLE_OOB = ON
SQLNET.EXPIRE_TIME = 3

# --- Control de acceso por red (lista blanca) ---
TCP.VALIDNODE_CHECKING = YES
TCP.INVITED_NODES = (127.0.0.1, ${SUBRED})

# --- Tiempos máximos de negociación y autenticación ---
SQLNET.INBOUND_CONNECT_TIMEOUT = 30
TCP.CONNECT_TIMEOUT = 15

# --- Autenticación: solo verificadores 12c ---
SQLNET.ALLOWED_LOGON_VERSION_SERVER = 12a

# --- Cifrado y checksum nativos (algoritmos fuertes) ---
SQLNET.ENCRYPTION_SERVER = ACCEPTED
SQLNET.ENCRYPTION_TYPES_SERVER = (AES256, AES192)
SQLNET.CRYPTO_CHECKSUM_SERVER = ACCEPTED
SQLNET.CRYPTO_CHECKSUM_TYPES_SERVER = (SHA512, SHA384, SHA256)
CFG
chmod 640 "$TMP"
mv -f "$TMP" "$SQLNET"
echo "[proyecto] sqlnet.ora aplicado (nodos invitados: 127.0.0.1, ${SUBRED})."

# La lista de nodos invitados se lee al iniciar el listener: se reinicia y
# se fuerza el registro inmediato de los servicios.
lsnrctl stop  >/dev/null 2>&1 || true
lsnrctl start >/dev/null
sqlplus -s / as sysdba <<'SQL' >/dev/null
ALTER SYSTEM REGISTER;
EXIT
SQL
echo "[proyecto] Listener reiniciado con la configuración segura."
