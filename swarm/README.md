# EventPass en Docker Swarm

Despliegue de los 4 microservicios como servicios distribuidos en un clúster Docker Swarm.

| Archivo | Para qué |
|---|---|
| [`docker-compose.yml`](docker-compose.yml) | El `docker-compose.yml` adaptado a Swarm: imágenes del registro, 2 réplicas por servicio, actualizaciones sin corte, reinicio automático, límites de memoria, red overlay y secreto de la base |
| [`docker-compose.db.yml`](docker-compose.db.yml) | PostgreSQL dentro del clúster, para cuando no se usa RDS (por ejemplo, la demo local) |
| [`init-manager.sh`](init-manager.sh) | Inicializa el clúster en el primer manager y muestra los comandos para unir managers y workers |
| [`deploy.sh`](deploy.sh) | Crea el secreto de la base, prepara la base (RDS o PostgreSQL del clúster) y despliega o actualiza el stack `eventpass` |

```
                       cliente (navegador / Postman)
                                    │
             :8081 :8082 :8083 :8084 en cualquier nodo (routing mesh)
                                    │
┌─────────── nodo manager ───────────┐   ┌─────────── nodo worker ────────────┐
│ ms-auth.1      ms-eventos.1        │   │ ms-auth.2      ms-eventos.2        │
│ ms-ordenes.1   ms-tickets.1        │   │ ms-ordenes.2   ms-tickets.2        │
│ (postgres, solo si no hay RDS)     │   │                                    │
└─────────────────┬──────────────────┘   └─────────────────┬──────────────────┘
                  └──────── red overlay "eventpass" ───────┘
                                    │
                         Amazon RDS (PostgreSQL)
```

## Requisitos

- Docker 24 o superior en cada nodo. En una EC2: `sudo dnf install -y docker && sudo systemctl enable --now docker` (Amazon Linux) y agregar el usuario al grupo `docker` para no usar `sudo`: `sudo usermod -aG docker $USER` (cerrar y abrir la sesión).
- Este repo en el **manager** (`git clone https://github.com/electivojava2026/compose`). Los workers no necesitan nada más que Docker.
- Puertos entre los nodos (en AWS: security group que se permite a sí mismo):

  | Puerto | Para qué |
  |---|---|
  | `2377/tcp` | Gestión del clúster (hacia los managers) |
  | `7946/tcp` y `7946/udp` | Comunicación entre nodos |
  | `4789/udp` | Tráfico de la red overlay |
  | `8081`–`8084/tcp` | APIs publicadas (desde internet o tu IP) |

## 1. Crear el clúster

En el nodo que será el primer **manager** (en AWS, con su IP privada):

```bash
./swarm/init-manager.sh 172.31.10.15
```

El script ejecuta `docker swarm init` e imprime dos comandos `docker swarm join --token ...`: uno para **workers** y otro para **managers**.

**Añadir un worker:** en el otro nodo, pegar el comando de worker:

```bash
docker swarm join --token SWMTKN-1-...-worker 172.31.10.15:2377
```

**Añadir un manager:** igual, con el comando de manager. Usar **1 o 3 managers** (nunca 2): con 3, el clúster sigue administrable si cae 1 (quórum de Raft). Con las 4 EC2 del proyecto, por ejemplo, 3 managers + 1 worker, o 1 manager + 3 workers si se prioriza la simplicidad.

**Verificar** desde un manager:

```bash
docker node ls                       # todos los nodos en Ready; los managers con Leader / Reachable
docker swarm join-token worker       # volver a mostrar el comando para unir workers
docker node promote <nodo>           # convertir un worker en manager (demote para lo contrario)
```

## 2. Imágenes

Los nodos descargan las imágenes que publican los pipelines CI/CD en GHCR: `ghcr.io/electivojava2026/<servicio>:latest` y `:<sha del commit>`. Se publican cuando un cambio llega a `main`.

Los paquetes de GHCR son privados por defecto. Hay dos opciones:
- Hacerlos públicos: en GitHub, *organización → Packages → el paquete → Package settings → Change visibility*.
- O iniciar sesión en el manager con un token personal con el permiso `read:packages`: `docker login ghcr.io -u <usuario>`. `deploy.sh` reenvía ese login a los demás nodos.

Para un clúster de **un solo nodo** (demo en tu PC) no hace falta el registro: `deploy.sh --local` construye las imágenes ahí mismo.

## 3. Desplegar

**Clúster en AWS con RDS** (desde un manager):

```bash
DB_HOST=eventpass.xxxxxxxx.us-east-1.rds.amazonaws.com DB_USERNAME=postgres DB_PASSWORD='...' ./swarm/deploy.sh
```

Crea en RDS las bases `db_auth`, `db_eventos`, `db_ordenes` y `db_tickets` si no existen y despliega el stack.

**Clúster sin RDS** (PostgreSQL como servicio del clúster, fijado al manager):

```bash
./swarm/deploy.sh        # pide la clave de la base la primera vez
```

**Demo en tu PC, un solo nodo:**

```bash
./setup.sh                 # clona los microservicios (si aún no están)
docker compose down        # libera los puertos 8081-8084 si el stack de compose está corriendo
docker swarm init
./swarm/deploy.sh --local  # construye las imágenes y despliega
```

La clave de la base queda como secreto de Swarm `db_password`. Para cambiarla hay que quitar el stack, `docker secret rm db_password` y volver a desplegar.

## 4. Verificar

```bash
docker stack services eventpass      # réplicas listas por servicio, ej. 2/2
docker stack ps eventpass            # cada réplica y en qué nodo corre
curl http://<ip de cualquier nodo>:8082/actuator/health
docker service logs -f eventpass_ms-eventos   # logs de todas las réplicas, con el nombre de cada una
```

Al arrancar, algunas réplicas pueden reiniciarse una vez mientras la base termina de iniciar; la política de reinicio las vuelve a levantar.

## 5. Escalar

```bash
docker service scale eventpass_ms-eventos=4    # sube a 4 réplicas, repartidas entre los nodos
docker service ps eventpass_ms-eventos         # dónde quedó cada réplica
docker service scale eventpass_ms-eventos=1    # baja a 1
```

El routing mesh y la red overlay reparten las peticiones entre las réplicas que haya, sin tocar la configuración de los clientes: ms-ordenes sigue llamando a `http://ms-eventos:8080`. Un `./swarm/deploy.sh` posterior vuelve a dejar las réplicas definidas en `docker-compose.yml`.

## 6. Actualizar y volver atrás

```bash
TAG=<sha del commit> ./swarm/deploy.sh                                 # desplegar una versión específica
docker service update --image ghcr.io/electivojava2026/ms-auth:<sha> eventpass_ms-auth
docker service rollback eventpass_ms-auth                              # volver a la versión anterior
```

Las actualizaciones van de a una réplica, levantando la nueva antes de bajar la vieja (`order: start-first`) y esperando su `HEALTHCHECK`. Si la versión nueva no queda sana, Swarm vuelve sola a la anterior (`failure_action: rollback`).

## 7. Mantenimiento de un nodo

```bash
docker node update --availability drain <nodo>    # mueve sus réplicas a otros nodos (ej. para actualizarlo)
docker node update --availability active <nodo>   # vuelve a recibir réplicas nuevas
docker service update --force eventpass_ms-auth   # redistribuye un servicio (Swarm no rebalancea solo)
```

## 8. Quitar todo

```bash
docker stack rm eventpass
docker secret rm db_password
docker swarm leave --force    # en cada nodo, para deshacer el clúster
```

## Decisiones de diseño

| Decisión | Por qué | Atributo |
|---|---|---|
| 2 réplicas por microservicio, repartidas entre nodos | Si una réplica o un nodo cae, la otra sigue atendiendo. Con `docker service scale` se sube o baja según la carga | Disponibilidad, escalabilidad |
| Routing mesh en 8081–8084 | Cualquier nodo responde en esos puertos y reenvía a una réplica sana, esté donde esté | Disponibilidad |
| Red overlay y nombres de servicio (`http://ms-eventos:8080`) | Los servicios se encuentran por nombre y Swarm balancea entre réplicas; escalar no obliga a reconfigurar nada | Escalabilidad, mantenibilidad |
| Base en RDS, servicios sin estado | Las réplicas pueden correr en cualquier nodo y moverse sin perder datos. Backups y parches de la base quedan a cargo de AWS | Escalabilidad, mantenibilidad |
| PostgreSQL del clúster fijado al manager (`node.role == manager`), cuando no hay RDS | El volumen con los datos vive en un nodo; fijarlo evita que la base arranque vacía en otro | Disponibilidad de los datos |
| Rolling update `start-first` + `HEALTHCHECK` + rollback automático | Nuevas versiones sin corte de servicio; una versión rota no reemplaza a la sana | Disponibilidad, mantenibilidad |
| `restart_policy: on-failure` | Una réplica que se cae (o arranca antes que la base) se reinicia sola | Disponibilidad |
| Límites y reservas de memoria (512 MB / 256 MB) | Una réplica no puede dejar sin memoria al nodo, y el scheduler solo la coloca donde cabe | Disponibilidad, escalabilidad |
| Clave de la base como secreto de Swarm | Va cifrada en el clúster y solo se monta en las réplicas que la usan; no queda en el YAML ni en variables de entorno | Seguridad, mantenibilidad |
| 1 o 3 managers | Raft necesita mayoría: 3 managers toleran la caída de 1; 2 managers no toleran ninguna | Disponibilidad del control del clúster |
| Imágenes de GHCR fijadas por digest (`--resolve-image always`) | Todos los nodos corren exactamente la misma versión; cada imagen se rastrea a su commit | Mantenibilidad, trazabilidad |
| `drain` para mantenimiento | Se puede actualizar o reiniciar un nodo moviendo antes sus réplicas, sin cortar el servicio | Mantenibilidad |

## Relación con el pipeline CI/CD

Los pipelines de cada microservicio despliegan un contenedor por EC2 en el puerto `8080`. El stack de Swarm publica `8081`–`8084`, así que ambos pueden convivir en las mismas EC2. Con las dos cosas corriendo, una `t3.micro` (1 GB) queda justa; para la demo de Swarm conviene `t3.small`, o detener el contenedor del pipeline en cada EC2 (`sudo docker rm -f ms-auth`, etc.).
