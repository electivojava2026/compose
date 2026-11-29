#!/usr/bin/env bash
# Despliega o actualiza el stack "eventpass" en el clúster. Se ejecuta en un nodo MANAGER.
#
#   ./swarm/deploy.sh           usa las imágenes que los pipelines publican en GHCR (clúster de varios nodos)
#   ./swarm/deploy.sh --local   construye las imágenes en esta máquina (clúster de un solo nodo)
#
# Base de datos:
#   sin DB_HOST                         levanta PostgreSQL dentro del clúster (docker-compose.db.yml)
#   DB_HOST=<endpoint RDS> DB_USERNAME=<usuario> DB_PASSWORD=<clave> ./swarm/deploy.sh
#                                       usa RDS y crea las 4 bases si aún no existen
#
# La clave de la base se pide la primera vez y queda guardada como secreto de Swarm "db_password".
set -euo pipefail
cd "$(dirname "$0")"

STACK=eventpass
LOCAL=false
[ "${1:-}" = --local ] && LOCAL=true

[ "$(docker info --format '{{.Swarm.ControlAvailable}}')" = true ] || {
  echo "Este nodo no es manager de un clúster Swarm. Ejecutar primero ./swarm/init-manager.sh" >&2; exit 1; }

# 1) Clave de la base como secreto de Swarm: viaja cifrada y solo se monta en /run/secrets de las réplicas
if ! docker secret inspect db_password >/dev/null 2>&1; then
  if [ -z "${DB_PASSWORD:-}" ]; then
    read -rsp "Clave de la base de datos: " DB_PASSWORD; echo
  fi
  printf '%s' "$DB_PASSWORD" | docker secret create db_password - >/dev/null
  echo "Secreto db_password creado"
fi

# 2) Base de datos: PostgreSQL en el clúster, o RDS (creando las bases si faltan)
files=(-c docker-compose.yml)
if [ -z "${DB_HOST:-}" ]; then
  files+=(-c docker-compose.db.yml)
else
  : "${DB_PASSWORD:?Con RDS hay que definir DB_PASSWORD para poder crear las bases}"
  for db in db_auth db_eventos db_ordenes db_tickets; do
    docker run --rm -i -e PGHOST="$DB_HOST" -e PGUSER="${DB_USERNAME:-eventpass}" -e PGPASSWORD="$DB_PASSWORD" \
      -e PGDATABASE=postgres -e PGCONNECT_TIMEOUT=10 postgres:17.12-alpine \
      psql -q -v ON_ERROR_STOP=1 -v db="$db" <<'SQL'
SELECT format('CREATE DATABASE %I', :'db')
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = :'db')\gexec
SQL
  done
  echo "Bases verificadas en RDS ($DB_HOST)"
fi

# 3) Imágenes: en local se construyen aquí; en el clúster cada nodo las descarga del registro
if $LOCAL; then
  docker compose -f docker-compose.yml build
  resolve=never    # usar las imágenes recién construidas, sin consultar el registro
else
  resolve=always   # fijar el digest de la imagen para que todos los nodos corran exactamente la misma versión
fi

# 4) Despliegue. --with-registry-auth reenvía el login de GHCR de este manager a los nodos
docker stack deploy "${files[@]}" --with-registry-auth --resolve-image "$resolve" --detach=true "$STACK"

echo
echo "Seguir el estado con:  docker stack services $STACK"
echo "Réplicas por nodo:     docker stack ps $STACK"
