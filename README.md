# EventPass: compose

Levanta los 4 microservicios, el frontend de demo y PostgreSQL con Docker Compose.

## Requisitos
Docker Desktop (motor corriendo), Git y una terminal bash (Git Bash en Windows; en PowerShell `./setup.sh` no funciona).

## Cómo ejecutarlo
    git clone https://github.com/electivojava2026/compose
    cd compose
    ./setup.sh                 # clona ms-auth, ms-eventos, ms-ordenes, ms-tickets y demo-frontend
    docker compose up --build  # la primera vez tarda unos minutos

| Servicio | URL |
|---|---|
| ms-auth | http://localhost:8081 |
| ms-eventos | http://localhost:8082 |
| ms-ordenes | http://localhost:8083 |
| ms-tickets | http://localhost:8084 |
| frontend | http://localhost:5173 |

Una sola instancia de PostgreSQL con una base por servicio (db_auth, db_eventos, db_ordenes, db_tickets).
Detener: `docker compose down` (con `-v` borra los datos).

## Despliegue en AWS (CI/CD)

Cada microservicio tiene su pipeline en `.github/workflows/ci-cd.yml` y se despliega en **su propia EC2**; PostgreSQL corre en **Amazon RDS** (una base por microservicio, la crea el pipeline).
Detalle de etapas, secretos y preparación de la EC2 en `deploy/README.md` de cada repo.

### Secretos de la organización

Los pipelines leen secretos **de la organización** `electivojava2026`, así los 4 repos comparten los mismos valores. Se crean a mano en GitHub (requiere ser admin de la org):

1. Ir a la organización → **Settings** → **Secrets and variables** → **Actions** → **New organization secret**.
2. En **Repository access** elegir **All repositories** (o seleccionar ms-auth, ms-eventos, ms-ordenes y ms-tickets).
3. Crear un secreto por fila:

| Secreto | Valor |
|---|---|
| `EC2_AUTH` | IP o DNS público de la EC2 de ms-auth |
| `EC2_EVENTOS` | IP o DNS público de la EC2 de ms-eventos |
| `EC2_ORDENES` | IP o DNS público de la EC2 de ms-ordenes |
| `EC2_TICKETS` | IP o DNS público de la EC2 de ms-tickets |
| `EC2_USER` | Usuario SSH de las EC2: `ec2-user` (Amazon Linux) o `ubuntu` (Ubuntu) |
| `EC2_SSH_KEY` | Contenido completo de la llave `.pem` de las EC2, incluidas las líneas `-----BEGIN ...-----` y `-----END ...-----` |
| `DB_HOST` | Endpoint de RDS, ej. `eventpass.xxxxxxxx.us-east-1.rds.amazonaws.com` |
| `DB_USERNAME` | Usuario de RDS con permiso para crear bases (ej. el usuario maestro) |
| `DB_PASSWORD` | Clave de ese usuario |

El JWT usa el secreto por defecto de cada `application.properties` y el registro de imágenes usa el `GITHUB_TOKEN` del pipeline, así que no necesitan secretos.
Si cambia la IP pública de una EC2 (al detenerla e iniciarla), actualizar su secreto `EC2_*` o asignarle una Elastic IP.

## Docker Swarm

Los 4 microservicios como servicios distribuidos en un clúster Swarm (2 réplicas por servicio, red overlay, actualizaciones sin corte):

    ./swarm/init-manager.sh <ip-privada>   # en el primer manager; imprime los comandos para unir workers y managers
    ./swarm/deploy.sh                      # despliega el stack "eventpass" (o --local en un clúster de un nodo)

Cómo añadir nodos manager y worker, desplegar, escalar, actualizar y las decisiones de diseño: [swarm/README.md](swarm/README.md).

## Video

Guion de la presentación, sección por sección según la pauta: [VIDEO.md](VIDEO.md).
