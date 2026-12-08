#!/usr/bin/env bash
# =====================================================================
#  verificar_seguridad_host.sh - Controles que se comprueban desde fuera
#  de la base: puertos publicados, segmentación de redes, API, endurecimiento
#  de contenedores y protección de secretos.
#
#  Uso (en el host, con la solución en ejecución):
#     bash scripts/verificar_seguridad_host.sh
#
#  Nunca imprime el valor de un secreto: solo nombres de archivo y veredictos.
#  Termina con código distinto de cero si algún control no es conforme.
# =====================================================================
set -uo pipefail
cd "$(dirname "$0")/.."
export MSYS_NO_PATHCONV=1

if [[ -f .env ]]; then
    # shellcheck disable=SC1091
    WEB_PUERTO_LOCAL="$(sed -n 's/^WEB_PUERTO_LOCAL=//p' .env | tr -d '\r')"
    GRAFANA_PUERTO_LOCAL="$(sed -n 's/^GRAFANA_PUERTO_LOCAL=//p' .env | tr -d '\r')"
fi
WEB="http://127.0.0.1:${WEB_PUERTO_LOCAL:-8088}"
GRAFANA="http://127.0.0.1:${GRAFANA_PUERTO_LOCAL:-3300}"

TOTAL=0; FALLOS=0
resultado() {   # $1 = código, $2 = descripción, $3 = obtenido, $4 = 0 conforme
    TOTAL=$((TOTAL + 1))
    local estado="CONFORME"
    if [[ "$4" != "0" ]]; then estado="NO CONFORME"; FALLOS=$((FALLOS + 1)); fi
    printf '%-4s %-11s %s\n                 obtenido: %s\n' "$1" "$estado" "$2" "$3"
}
codigo_http() { curl -s -o /dev/null -w '%{http_code}' --max-time 15 "$@"; }
activo() { [[ "$(docker inspect -f '{{.State.Running}}' "$1" 2>/dev/null)" == "true" ]]; }

echo "Verificación de seguridad del despliegue - $(date '+%Y-%m-%d %H:%M:%S')"
echo
echo "== Exposición de puertos y segmentación"

PUERTOS="$(for c in $(docker ps --filter label=com.docker.compose.project=tbd-combustible --format '{{.Names}}'); do
    docker inspect -f '{{$n := .Name}}{{range $p, $l := .NetworkSettings.Ports}}{{range $l}}{{$n}} {{$p}} {{.HostIp}}:{{.HostPort}}{{println}}{{end}}{{end}}' "$c"
done | sed '/^$/d; s#^/##' | sort)"
ABIERTOS="$(echo "$PUERTOS" | grep -v ' 127\.0\.0\.1:' | sed '/^$/d')"
[[ -n "$PUERTOS" && -z "$ABIERTOS" ]]; resultado H01 "Todos los puertos se publican solo en 127.0.0.1" "$(echo "$PUERTOS" | tr '\n' ';')" $?

docker exec tbd-api python -c "import socket; socket.create_connection(('oracle-bd',1521),5)" >/dev/null 2>&1
resultado H02 "Control positivo: el backend sí alcanza el listener" "conexión TCP backend -> oracle-bd:1521" $?

docker exec tbd-web sh -c 'nc -z -w 3 backend 8000' >/dev/null 2>&1; positivo=$?
docker exec tbd-web sh -c 'nc -z -w 3 10.89.10.10 1521' >/dev/null 2>&1; negativo=$?
[[ $positivo == 0 && $negativo != 0 ]]; resultado H03 "El proxy web no alcanza la base de datos (red_web separada de red_bd)" "web->backend=$positivo web->oracle=$negativo (0 = conecta)" $?

if activo tbd-grafana; then
    docker exec tbd-grafana sh -c 'nc -z -w 3 prometheus 9090' >/dev/null 2>&1; positivo=$?
    docker exec tbd-grafana sh -c 'nc -z -w 3 10.89.10.10 1521' >/dev/null 2>&1; negativo=$?
    [[ $positivo == 0 && $negativo != 0 ]]; resultado H04 "El monitoreo visual (Grafana) no alcanza la base de datos" "grafana->prometheus=$positivo grafana->oracle=$negativo" $?
fi


echo
echo "== Interfaz web y API"
c="$(codigo_http "$WEB/api/vehiculos")";                [[ $c == 401 ]]; resultado H05 "Consulta sin sesión rechazada" "HTTP $c" $?
c="$(codigo_http -X POST -H 'Content-Type: application/json' -d '{"username":"nadie","clave":"x"}' "$WEB/api/auth/login")"
[[ $c == 403 ]]; resultado H06 "Inicio de sesión sin cabecera anti-CSRF rechazado" "HTTP $c" $?
c="$(codigo_http -X POST -H 'Content-Type: application/json' -H 'X-Requested-With: combustible-web' -d '{"username":"usuario.inexistente","clave":"Clave-invalida-123"}' "$WEB/api/auth/login")"
[[ $c == 401 ]]; resultado H07 "Credenciales inválidas rechazadas" "HTTP $c" $?
c="$(codigo_http "$WEB/api/docs")"; d="$(codigo_http "$WEB/api/openapi.json")"
[[ $c == 404 && $d == 404 ]]; resultado H08 "Documentación interactiva de la API deshabilitada" "docs=$c openapi=$d" $?
c="$(head -c 70000 /dev/zero | tr '\0' 'a' | codigo_http -X POST -H 'Content-Type: application/json' --data-binary @- "$WEB/api/auth/login")"
[[ $c == 413 ]]; resultado H09 "Cuerpos de petición mayores de 64 KB rechazados" "HTTP $c" $?

CAB="$(curl -s -D - -o /dev/null --max-time 15 "$WEB/" | tr -d '\r')"
faltan=""
for h in content-security-policy x-frame-options x-content-type-options referrer-policy permissions-policy; do
    grep -qi "^$h:" <<<"$CAB" || faltan="$faltan $h"
done
[[ -z "$faltan" ]]; resultado H10 "Cabeceras de seguridad presentes en la interfaz" "faltantes:${faltan:- ninguna}" $?
SRV="$( { echo "$CAB"; curl -s -D - -o /dev/null --max-time 15 "$WEB/api/salud" | tr -d '\r'; } | grep -ci '^server:')"
[[ "$SRV" == 0 ]]; resultado H11 "No se divulga el software del servidor (cabecera Server)" "apariciones: $SRV" $?

if activo tbd-grafana; then
    c="$(codigo_http "$GRAFANA/api/search")"; [[ $c == 401 ]]; resultado H12 "Grafana exige autenticación (sin acceso anónimo)" "HTTP $c" $?
fi

echo
echo "== Endurecimiento de contenedores"
for par in "H13 tbd-api" "H14 tbd-web"; do
    read -r cod cont <<<"$par"
    d="$(docker inspect -f 'ro={{.HostConfig.ReadonlyRootfs}} capdrop={{.HostConfig.CapDrop}} secopt={{.HostConfig.SecurityOpt}} priv={{.HostConfig.Privileged}}' "$cont")"
    [[ $d == *"ro=true"* && $d == *ALL* && $d == *no-new-privileges* && $d == *"priv=false"* ]]
    resultado "$cod" "$cont: raíz de solo lectura, sin capacidades extra ni escalada" "$d" $?
done
u="$(docker exec tbd-api id -u)"; [[ "$u" != 0 ]]; resultado H15 "El backend no se ejecuta como root" "uid=$u" $?

echo
echo "== Protección de secretos"
PATRONES="$(mktemp)"; trap 'rm -f "$PATRONES"' EXIT
{
    sed -n "s/^PWD_[A-Z]*='\(.*\)'\r\{0,1\}$/\1/p" secrets/cuentas_bd.env
    for f in oracle_pwd jwt_secreto grafana_admin; do cat "secrets/$f"; echo; done
    [[ -f secrets/claves_iniciales.csv ]] && awk -F, 'NR>1 {print $NF}' secrets/claves_iniciales.csv | tr -d '\r"'
} | awk 'length($0) >= 10' > "$PATRONES"
n="$(wc -l < "$PATRONES" | tr -d ' ')"
FILTRADOS="$(grep -rlF -f "$PATRONES" . --exclude-dir=secrets --exclude-dir=.git 2>/dev/null)"
[[ "$n" -ge 10 && -z "$FILTRADOS" ]]; resultado H16 "Ningún secreto vigente aparece en archivos del repositorio (incluidas evidencias)" "secretos buscados=$n; archivos con coincidencias: ${FILTRADOS:-ninguno}" $?

faltan=""
for patron in '^secrets/' '^\.env$' '^\*\.dmp' '^\*\.log'; do grep -q "$patron" .gitignore || faltan="$faltan $patron"; done
[[ -z "$faltan" ]]; resultado H17 ".gitignore excluye secretos, .env, volcados y registros" "faltantes:${faltan:- ninguno}" $?

expuestos=0
for cont in $(docker ps --filter label=com.docker.compose.project=tbd-combustible --format '{{.Names}}'); do
    if docker inspect -f '{{range .Config.Env}}{{println .}}{{end}}{{.Config.Cmd}}' "$cont" | grep -qF -f "$PATRONES"; then
        expuestos=$((expuestos + 1))
    fi
done
[[ $expuestos == 0 ]]; resultado H18 "Los secretos no figuran en variables de entorno ni en la orden de los contenedores" "contenedores con secretos visibles: $expuestos" $?

echo
echo "== Acceso administrativo a la base"
pub="$(docker inspect -f '{{range $p, $l := .NetworkSettings.Ports}}{{range $l}}{{$p}} {{end}}{{end}}' tbd-oracle)"
interna="$(docker network inspect -f '{{.Internal}}' tbd-combustible-red-bd 2>/dev/null)"
puerta="cerrada"; activo tbd-acceso-bd && puerta="abierta (ciérrela: docker compose --profile admin rm -sf acceso-bd)"
[[ -z "${pub// /}" && "$interna" == "true" && "$puerta" == "cerrada" ]]
resultado H19 "Oracle sin puertos publicados, en red interna y puerta de administración cerrada" "puertos='${pub% }' red_interna=$interna puerta=$puerta" $?

echo
echo "Controles ejecutados: $TOTAL   Conformes: $((TOTAL - FALLOS))   No conformes: $FALLOS"
[[ $FALLOS == 0 ]]
