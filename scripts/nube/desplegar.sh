#!/usr/bin/env bash
# =====================================================================
#  desplegar.sh - Primer despliegue (o actualización) en el servidor.
#
#  Uso (en el servidor, dentro del repositorio clonado):
#     bash scripts/nube/desplegar.sh combustibles.midominio.com
#
#  Requiere haber iniciado sesión en el registro de Oracle si el
#  proveedor lo exige:  docker login container-registry.oracle.com
#
#  En el primer despliegue genera secretos nuevos EN EL SERVIDOR, instala
#  la base completa y deja las claves temporales de la aplicación en
#  secrets/claves_iniciales.csv (solo legible por el dueño).
#  En despliegues posteriores actualiza contenedores SIN tocar los datos.
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")/../.."
DOMINIO="${1:?indique el dominio público, p. ej. 203-0-113-10.sslip.io}"
[[ "$DOMINIO" =~ ^[A-Za-z0-9.-]+$ ]] || { echo "Dominio no válido." >&2; exit 1; }

[[ -f .env ]] || cp .env.example .env
fijar() {   # $1 = variable, $2 = valor
    if grep -q "^$1=" .env; then sed -i "s|^$1=.*|$1=$2|" .env; else echo "$1=$2" >> .env; fi
}
fijar WEB_DOMINIO "$DOMINIO"
fijar COMPOSE_FILE "docker-compose.yml:docker-compose.nube.yml"
fijar COMPOSE_PROFILES "monitoreo"

PRIMERA_VEZ=0
[[ -f secrets/cuentas_bd.env ]] || PRIMERA_VEZ=1
bash scripts/generar_secretos.sh

echo ">> Construyendo y levantando Oracle"
docker compose up -d --build oracle
echo ">> Esperando a que la base esté sana (el primer arranque tarda varios minutos)"
for _ in $(seq 1 180); do
    [[ "$(docker inspect --format '{{.State.Health.Status}}' tbd-oracle)" == "healthy" ]] && break
    sleep 10
done
[[ "$(docker inspect --format '{{.State.Health.Status}}' tbd-oracle)" == "healthy" ]] \
    || { echo "Oracle no llegó a estar sano; revise: docker compose logs oracle" >&2; exit 1; }

if [[ "$PRIMERA_VEZ" -eq 1 ]]; then
    echo ">> Instalando la base de datos"
    docker compose exec -T oracle bash /opt/proyecto/db/instalar.sh --reconstruir
fi

echo ">> Levantando la aplicación y el monitoreo"
docker compose up -d --build

if [[ "$PRIMERA_VEZ" -eq 1 ]]; then
    echo ">> Generando las claves temporales de las cuentas de la aplicación"
    ( umask 077; docker compose exec -T backend python -m app.herramientas.inicializar_claves > secrets/claves_iniciales.csv )
fi

echo ">> Programando los respaldos"
bash scripts/nube/programar_respaldos.sh

echo
echo "Despliegue terminado: https://${DOMINIO}"
