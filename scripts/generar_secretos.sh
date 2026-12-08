#!/usr/bin/env bash
# =====================================================================
#  generar_secretos.sh - Genera las credenciales del despliegue en
#  ./secrets (directorio excluido de Git por .gitignore).
#
#  Cada contraseña cumple ORA12C_STRONG_VERIFY_FUNCTION (perfil de las
#  cuentas): 24 caracteres con al menos 2 mayúsculas, 2 minúsculas,
#  2 dígitos y 2 caracteres especiales seguros para SQL*Plus y shell.
#
#  Uso:  bash scripts/generar_secretos.sh            (no sobrescribe)
#        bash scripts/generar_secretos.sh --forzar   (regenera todo)
#  ATENCIÓN: regenerar después de instalar deja la base con claves
#  distintas: use --forzar solo antes de una instalación desde cero.
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
DIR=secrets
FORZAR="${1:-}"

if [[ -f "$DIR/cuentas_bd.env" && "$FORZAR" != "--forzar" ]]; then
    echo "Los secretos ya existen en ./$DIR (use --forzar para regenerarlos)."
    exit 0
fi

umask 077
mkdir -p "$DIR"
# La protección en el host la da el directorio (700): ningún otro usuario puede
# entrar. Los archivos quedan legibles (644) porque Docker los monta tal cual y
# cada contenedor los lee con su propio usuario sin privilegios.
chmod 700 "$DIR"

aleatorio() {   # $1 = alfabeto, $2 = longitud
    LC_ALL=C tr -dc "$1" < /dev/urandom | head -c "$2" || true
}

clave() {
    local base
    base="$(aleatorio 'A-HJ-NP-Z' 4)$(aleatorio 'a-km-z' 4)$(aleatorio '2-9' 4)$(aleatorio '_.+=-' 3)$(aleatorio 'A-HJ-NP-Za-km-z2-9' 9)"
    # Mezcla y garantiza que empiece por letra (requisito de identificadores en algunos clientes)
    local mezcla
    mezcla="$(echo "$base" | fold -w1 | shuf | tr -d '\n')"
    echo "$(aleatorio 'A-HJ-NP-Z' 1)${mezcla}"
}

escribir() {    # $1 = archivo, $2 = contenido
    printf '%s' "$2" > "$DIR/$1"
    chmod 644 "$DIR/$1"
}

ORACLE_PWD="$(clave)"
PWD_APP="$(clave)";    PWD_DASH="$(clave)";  PWD_MON="$(clave)"
PWD_AUD="$(clave)";    PWD_OPE="$(clave)";   PWD_SECADM="$(clave)"
PWD_DBA="$(clave)"
JWT_SECRETO="$(aleatorio 'A-Za-z0-9' 64)"
GRAFANA_PWD="$(clave)"

escribir oracle_pwd      "$ORACLE_PWD"
escribir pwd_app         "$PWD_APP"
escribir pwd_dash        "$PWD_DASH"
escribir pwd_mon         "$PWD_MON"
escribir pwd_aud         "$PWD_AUD"
escribir jwt_secreto     "$JWT_SECRETO"
escribir grafana_admin   "$GRAFANA_PWD"
# Archivo consumido solo por el instalador dentro del contenedor Oracle
escribir cuentas_bd.env "PWD_APP='${PWD_APP}'
PWD_DASH='${PWD_DASH}'
PWD_MON='${PWD_MON}'
PWD_AUD='${PWD_AUD}'
PWD_OPE='${PWD_OPE}'
PWD_SECADM='${PWD_SECADM}'
PWD_DBA='${PWD_DBA}'
"
# Configuración del exportador de métricas (contiene la clave de MON_MONITOR)
escribir exportador_oracle.yaml "databases:
  default:
    username: mon_monitor
    password: '${PWD_MON}'
    url: oracle-bd:1521/FREEPDB1
    queryTimeout: 10
    maxOpenConns: 4
    maxIdleConns: 4
metrics:
  default: /etc/exportador/oracle-metricas.toml
"

echo "Secretos generados en ./$DIR (directorio 700). No los copie al repositorio."
ls -1 "$DIR"
