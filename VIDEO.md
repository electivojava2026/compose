# Guion del video: Evaluación Parcial N°3

Guía para grabar la presentación (50 % de la nota). Sigue el orden de la pauta (IE2 → IE15), con los comandos a ejecutar, qué decir y qué mira el evaluador para el 100 %.

> **Pendiente:** IE11–IE14 (cola SQS, API Gateway, función Lambda, productor/consumidor) y la parte serverless de IE15 todavía **no están implementados**. Esas secciones dicen qué mostrar cuando existan; no grabarlas antes.

## Requisitos formales

| Requisito | Detalle |
|---|---|
| Duración | **Entre 3 y 8 minutos.** Apuntar a ~7:30 (ver tiempos abajo) |
| Formato | `.mp4` |
| Voz | Narran **los dos** integrantes, con su propia voz. No es obligatorio salir en cámara |
| Audio (IE17, 2 %) | Claro, volumen estable, sin ruido de fondo. Usar audífonos con micrófono; grabar en una pieza silenciosa |
| Estructura (IE16, 3 %) | Introducción → desarrollo → cierre, con hilo conductor y lenguaje técnico |
| Entrega | Subir a AVA y enviar copia al correo del docente |

**Herramientas:** OBS Studio (gratis) para grabar pantalla y voz; Kaltura, Canva o Teams (sugeridos por la pauta) o cualquier editor para cortar. Grabar **por secciones** y unir al final: así se repite solo lo que salió mal y se cortan las esperas (builds, pipelines).

**Pantalla:** 1080p, terminal con letra grande (18 pt o más), cerrar notificaciones y pestañas con datos personales, no mostrar claves ni el contenido de secretos.

## Antes de grabar

- [ ] `./setup.sh` y `docker compose up --build -d` funcionando en local; `docker compose ps` todo *healthy*.
- [ ] Postman con las colecciones de `ms-eventos/postman` y `ms-ordenes/postman` importadas (incluyen el login), o `curl` + `jq` instalados.
- [ ] AWS creado: RDS, las 4 EC2 con Docker, los 9 secretos de la organización (ver [README](README.md#secretos-de-la-organización)).
- [ ] Un despliegue previo exitoso de cada microservicio (merge de `dev` a `main`), para saber que el pipeline funciona antes de grabarlo.
- [ ] Clúster Swarm armado (al menos 1 manager + 1 worker) con el stack desplegado (ver [swarm/README.md](swarm/README.md)).
- [ ] Terminales abiertas y con nombre: *local*, *manager*, *worker*. Pestañas del navegador: GitHub Actions, GHCR (Packages), consola de AWS.
- [ ] Repartir las secciones entre los dos narradores (sugerencia en la tabla).

## Escaleta

| # | Sección | IE | Tiempo | Narra |
|---|---|---|---|---|
| 0 | Introducción y arquitectura | IE16 | 0:25 | A |
| 1 | Contenedores en local | IE2 | 0:45 | A |
| 2 | docker-compose.yml y despliegue en Swarm | IE3 | 0:50 | B |
| 3 | Pipeline CI/CD en acción | IE6 | 1:00 | A |
| 4 | Escalado de réplicas | IE8 | 0:40 | B |
| 5 | Decisiones del clúster | IE9 | 0:45 | B |
| 6 | Cola en la nube | IE11 | 0:30 | A |
| 7 | API Gateway | IE12 | 0:30 | A |
| 8 | Función serverless | IE13 | 0:35 | B |
| 9 | Productor y consumidor | IE14 | 0:25 | B |
| 10 | Prueba de extremo a extremo | IE15 | 0:45 | A |
| 11 | Cierre | IE16 | 0:15 | A y B |
| | **Total** | | **~7:25** | |

---

### 0. Introducción y arquitectura (IE16)

**Mostrar:** una imagen o diagrama de la arquitectura (los 4 microservicios, RDS, Swarm, cola, Lambda, API Gateway).

**Decir:** "Somos [A] y [B]. Presentamos EventPass, un sistema de venta de entradas con cuatro microservicios Spring Boot: autenticación, eventos, órdenes y tickets. Vamos a mostrar cómo se construye en contenedores, cómo se despliega en Docker Swarm y en AWS con CI/CD, y cómo se integran una cola, una función serverless y un API Gateway."

### 1. Contenedores en local (IE2, 5 %)

**Para el 100 %:** contenedores de **todos** los microservicios y acceso validado a sus endpoints.

```bash
docker compose up --build -d     # (cortar la espera en edición)
docker compose ps                # los 4 microservicios + postgres en "healthy"
```

Luego un endpoint de **cada** servicio (Postman o curl):

```bash
TOKEN=$(curl -s -X POST localhost:8081/api/v1/auth/login -H 'Content-Type: application/json' \
  -d '{"email":"user@eventpass.com","password":"user123"}' | jq -r .token)     # ms-auth
curl -s localhost:8082/api/v1/eventos -H "Authorization: Bearer $TOKEN" | jq    # ms-eventos
curl -s -X POST localhost:8083/api/v1/ordenes/comprar -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"eventoId":1,"tipoEntradaId":1,"cantidad":2}' | jq   # ms-ordenes (+ eventos y tickets)
curl -s localhost:8083/api/v1/ordenes/mis-ordenes -H "Authorization: Bearer $TOKEN" | jq        # tickets de la orden (ms-tickets)
```

**Decir:** "Cada microservicio tiene un Dockerfile multi-etapa: compila con el JDK y la imagen final solo lleva el JRE en Alpine, corre con un usuario sin privilegios y tiene un healthcheck. La compra cruza los cuatro servicios: login en auth, aforo en eventos, la orden en órdenes y la emisión en tickets."

Opcional (refuerza IE1): `docker images | grep ms-` para mostrar el tamaño, y abrir un `Dockerfile` unos segundos.

### 2. docker-compose.yml y despliegue en Swarm (IE3, 5 %)

**Para el 100 %:** archivo bien estructurado que despliega **todos** los microservicios en contenedores distintos bajo Swarm.

**Mostrar** [`swarm/docker-compose.yml`](swarm/docker-compose.yml) y recorrer: `services` (los 4, cada uno con su `image` del registro), `ports`, `networks` (overlay), `secrets` y el bloque `deploy` (réplicas, `update_config`, `restart_policy`, `resources`).

En la terminal del **manager**:

```bash
docker node ls                     # manager + worker(s) en Ready
./swarm/deploy.sh                  # (o con DB_HOST=... para RDS)
docker stack services eventpass    # cada servicio 2/2
docker stack ps eventpass          # réplicas repartidas entre los nodos
curl http://<ip-del-worker>:8082/actuator/health   # responde desde cualquier nodo
```

**Decir:** "Un solo archivo describe las cuatro imágenes y cuántos contenedores de cada una queremos. Swarm crea dos réplicas por servicio y las reparte entre los nodos; la red overlay los conecta aunque estén en máquinas distintas, y el routing mesh hace que cualquier nodo responda en los puertos publicados."

### 3. Pipeline CI/CD en acción (IE6, 5 %)

**Para el 100 %:** el pipeline despliega los microservicios y quedan **funcionando en la nube**.

1. Hacer un cambio visible y pequeño en un microservicio (por ejemplo, el mensaje de un endpoint o el README) en una rama, commit y push.
2. Abrir el PR hacia `dev` y luego de `dev` a `main` (o directo a `main`), y hacer **merge**: el push a `main` dispara el pipeline.
3. En **GitHub → Actions**, mostrar las etapas: **Build y tests** → **Imagen Docker** → **Despliegue en EC2**. Abrir el job de despliegue y mostrar el log `ms-xxx desplegado` y el paso "Verificar que responde desde internet". Cortar las esperas en edición.
4. Mostrar en **Packages** (GHCR) la imagen con la etiqueta del **sha del commit**: trazabilidad commit → imagen → despliegue.
5. Probar el servicio en la EC2:

```bash
curl http://<EC2_EVENTOS>:8080/actuator/health
curl http://<EC2_EVENTOS>:8080/api/v1/eventos -H "Authorization: Bearer $TOKEN" | jq
```

**Decir:** "Cada repositorio tiene su pipeline en GitHub Actions. En cada pull request corre los tests; al llegar a main construye la imagen, la publica en GitHub Container Registry con el sha del commit y la despliega por SSH en la EC2 de ese microservicio. Antes de desplegar crea su base en RDS si no existe, y el job falla si el contenedor no queda sano."

### 4. Escalado de réplicas (IE8, 5 %)

**Para el 100 %:** escalar hacia arriba y hacia abajo y verificar que el servicio sigue funcionando.

En el **manager**, con una segunda terminal haciendo peticiones:

```bash
# terminal 2: peticiones continuas (con el $TOKEN de la sección 1)
while true; do curl -s -o /dev/null -w '%{http_code}\n' http://<ip-nodo>:8082/api/v1/eventos -H "Authorization: Bearer $TOKEN"; sleep 0.5; done

# terminal 1
docker service scale eventpass_ms-eventos=4
docker service ps eventpass_ms-eventos        # 4 réplicas repartidas
docker service logs --tail 8 eventpass_ms-eventos   # cada consulta deja su SQL en el log, precedido por el nombre de la réplica que la atendió
docker service scale eventpass_ms-eventos=1
docker service ls                             # 1/1, y la terminal 2 sigue en 200
```

**Decir:** "Ante más carga subimos ms-eventos a cuatro réplicas con un comando; Swarm las coloca donde hay memoria reservada disponible y empieza a repartir las peticiones. Al bajar a una, las peticiones nunca dejan de responder 200."

### 5. Decisiones técnicas del clúster (IE9, 5 %)

**Para el 100 %:** justificar **todas** las decisiones en escalabilidad, disponibilidad y mantenibilidad, con ejemplos del despliegue.

Usar la tabla de [swarm/README.md → Decisiones de diseño](swarm/README.md#decisiones-de-diseño). Elegir 4 o 5 y mostrar una en vivo:

```bash
docker node update --availability drain <worker>    # sus réplicas se mueven al resto
docker stack ps eventpass --filter desired-state=running
curl http://<ip-del-worker>:8081/actuator/health     # el routing mesh sigue respondiendo
docker node update --availability active <worker>
```

**Decir, por atributo:**
- **Escalabilidad:** servicios sin estado y base en RDS, así cualquier réplica corre en cualquier nodo; la red overlay balancea por nombre de servicio, así que escalar no requiere reconfigurar nada.
- **Disponibilidad:** dos réplicas por servicio en nodos distintos, reinicio automático, routing mesh, y 1 o 3 managers por el quórum de Raft (2 managers no toleran fallas).
- **Mantenibilidad:** actualizaciones de a una réplica, levantando la nueva antes de bajar la vieja y con rollback automático si no pasa el healthcheck; `drain` para mantener un nodo sin cortar el servicio; la clave de la base como secreto de Swarm.

### 6. Cola en la nube (IE11, 6 %): pendiente

**Cuando exista:** crear en la consola de AWS la cola SQS (por ejemplo `ordenes-pendientes-emision`, con su cola de mensajes fallidos) o mostrar el código que la crea. **Decir** su propósito: al crear una orden, ms-ordenes no espera a que se emitan los tickets; deja un mensaje en la cola y responde de inmediato, y la emisión ocurre de forma asíncrona.

### 7. API Gateway (IE12, 4 %): pendiente

**Cuando exista:** mostrar en la consola las rutas (`/auth`, `/eventos`, `/ordenes`, `/tickets`) apuntando a los microservicios, el autorizador JWT y el throttling. Demostrar: una petición **sin token** al gateway recibe 401, **con token** recibe 200, y el puerto directo de las EC2 ya no es accesible desde internet.

### 8. Función serverless (IE13, 5 %): pendiente

**Cuando exista:** mostrar el código de la Lambda y su disparador (la cola SQS). Explicar a qué se conecta: lee el mensaje, llama a ms-tickets para emitir y actualiza el estado de la orden en ms-ordenes. Ilustrar una ejecución con **CloudWatch Logs**.

### 9. Productor y consumidor (IE14, 2 %): pendiente

**Cuando exista:** crear una orden (`POST /api/v1/ordenes`), mostrar el mensaje pasando por la cola (métricas o *Send and receive messages* en SQS) y el log de la Lambda consumiéndolo; luego `GET /api/v1/ordenes/{id}` con el estado actualizado.

### 10. Prueba de extremo a extremo (IE15, 3 %)

**Para el 100 %:** recorrer todo el flujo, desde una petición externa hasta la respuesta final, validando escalabilidad y respuesta.

**Flujo final** (cuando estén gateway, cola y Lambda): login por el API Gateway → crear orden → mensaje en SQS → Lambda emite los tickets → consultar la orden y sus tickets, todo por el gateway. Repetirlo con ms-ordenes escalado a 3 réplicas y una pequeña carga (`hey` o `k6`), mostrando que todas las respuestas son correctas.

**Mientras tanto** (ya funciona en Swarm): login → `POST /ordenes/comprar` → `GET /ordenes/mis-ordenes` con los tickets, con los servicios escalados y el bucle de peticiones de la sección 4 corriendo.

### 11. Cierre (IE16)

**Decir:** "Resumiendo: imágenes Docker optimizadas, CI/CD con GitHub Actions que despliega cada microservicio en su EC2 con su base en RDS, un clúster Swarm con réplicas, escalado y actualizaciones sin corte, y la emisión asíncrona de tickets con SQS, Lambda y API Gateway. Gracias."

---

## Revisión final

- [ ] Dura entre 3 y 8 minutos.
- [ ] Se escuchan ambos integrantes, sin ruido ni cambios bruscos de volumen.
- [ ] Aparecen en orden IE2, IE3, IE6, IE8, IE9, IE11, IE12, IE13, IE14 e IE15.
- [ ] No se ven claves, tokens completos ni el contenido de secretos.
- [ ] Exportado en `.mp4`.
