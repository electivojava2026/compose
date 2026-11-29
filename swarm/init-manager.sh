#!/usr/bin/env bash
# Inicializa el clúster Docker Swarm en ESTA máquina (queda como primer manager)
# y muestra los comandos para unir más nodos manager y worker.
#
# Uso: ./swarm/init-manager.sh [ip-a-anunciar]
#   En AWS usar la IP PRIVADA de la EC2: los nodos se comunican dentro de la VPC.
#   Si la máquina tiene una sola IP, se puede omitir.
set -euo pipefail

ADDR="${1:-}"

if [ "$(docker info --format '{{.Swarm.LocalNodeState}}')" = active ]; then
  echo "Este nodo ya pertenece a un clúster Swarm."
else
  docker swarm init ${ADDR:+--advertise-addr "$ADDR"}
fi

MANAGER="$(docker info --format '{{.Swarm.NodeAddr}}'):2377"
echo
echo "Para unir un nodo WORKER, ejecutar en ese nodo:"
echo "  docker swarm join --token $(docker swarm join-token -q worker) $MANAGER"
echo
echo "Para unir otro nodo MANAGER, ejecutar en ese nodo:"
echo "  docker swarm join --token $(docker swarm join-token -q manager) $MANAGER"
echo
docker node ls
