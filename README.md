# cc-turnos-cprl

Aplicacion de gestion de turnos para un centro sanitario. Permite crear e imprimir tickets desde recepcion, gestionar llamadas desde un puesto de operador y mostrar las llamadas publicas sin datos personales.

## Resumen actual

La aplicacion utiliza React/Vite para la interfaz y tres servicios Node.js/Express con responsabilidades separadas:

- **Autenticacion y usuarios:** inicio de sesion, identidad y roles.
- **Gestion de turnos:** colas, codigos, persistencia y estados.
- **Atencion y llamadas:** asignacion de turnos, llamadas, ausencias y avisos publicos.

Se sigue un patron **Shell + modulos funcionales**: el Shell aporta navegacion y experiencia comun, mientras recepcion, operador y pantalla publica mantienen responsabilidades separadas. La comunicacion se realiza mediante APIs REST y SSE. No se utiliza Module Federation ni una infraestructura distribuida mientras no resulte necesaria.

```mermaid
flowchart LR
  W[Shell React / Vite] --> A[auth-service :4001]
  W --> Q[queue-service :4002]
  W --> C[calls-service :4003]
  C -->|REST| Q
  C -->|SSE| P[Pantalla publica /pantalla]
  Q --> D[(JSON local de colas)]
```

## Requisitos y ejecucion

- Node.js 20 o superior y npm para ejecutar los procesos directamente.
- Docker con Compose para levantar el entorno completo en contenedores.

### Ejecucion directa

```bash
npm ci
npm run dev
```

URLs:

| Componente | URL |
|---|---|
| Shell | http://localhost:5173 |
| Pantalla publica | http://localhost:5173/pantalla |
| Auth service | http://localhost:4001 |
| Queue service | http://localhost:4002 |
| Calls service | http://localhost:4003 |

Tambien se puede arrancar cada servicio con `npm run dev:auth`, `npm run dev:queue`, `npm run dev:calls` y `npm run dev:web`. Los puertos se pueden cambiar con `AUTH_PORT`, `QUEUE_PORT`, `CALLS_PORT` y `QUEUE_URL`. `JWT_SECRET` permite sustituir el valor local de desarrollo.

### Ejecucion con Docker Compose

```powershell
Copy-Item .env.example .env
docker compose up --build
```

La aplicacion completa queda disponible en `http://localhost:8080`; la pantalla publica esta en `http://localhost:8080/pantalla`. Compose levanta cuatro contenedores, usa redes separadas y conserva los turnos en el volumen `queue-data`.

Comandos utiles:

```bash
docker compose ps
docker compose logs -f
docker compose down
docker compose down -v
```

El ultimo comando elimina tambien los datos persistentes de cola.

## Hito 3: Azure y Terraform

### Infraestructura desplegada

Se aprovisionó la aplicación del Hito 2 en una VM Ubuntu de Azure en `spaincentral` (UE), reutilizando Docker Compose y las imágenes públicas de GHCR. La política de Azure for Students no permitía desplegar en `westeurope`, por lo que se eligió una región autorizada. Terraform creó 14 recursos, incluyendo Resource Group, VNet con subred pública y privada, rutas, NSG, IP pública, NIC, VM y disco administrado. El NSG expuso el frontend en TCP/8080 y limitó SSH a la IP autorizada; las APIs permanecieron en la red privada de Compose.

El estado de Terraform se almacenó en Azure Blob, separado del grupo de la aplicación, con autenticación Azure AD y bloqueo mediante lease. La [guía de Azure/Terraform](infra/terraform/README.md) contiene los módulos, el procedimiento reproducible y los resultados detallados.

### Verificación del Reconciler Pattern

Se cambió manualmente la prioridad de la regla `allow-web-8080` de `100` a `105`. Terraform detectó la deriva:

```text
priority = 105 -> 100
Plan: 0 to add, 1 to change, 0 to destroy.
```

Al ejecutar `terraform apply`, se restauró el valor deseado:

```text
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
```

La aplicación respondió HTTP 200 en `GET /api/services`, la prioridad volvió a `100` y `terraform plan -detailed-exitcode` finalizó sin diferencias (código `0`).

### Destrucción y estado actual

Al completar la práctica se ejecutó `terraform destroy`:

```text
Apply complete! Resources: 0 added, 0 changed, 14 destroyed.
az group exists --name "ccturnos-h3-rg" -> false
```

La VM, sus discos, IP y red quedaron eliminados y la aplicación dejó de estar publicada. El backend remoto se conservó en `rg-ccturnos-tfstate` para retener el estado de Terraform; puede seguir incurriendo en costes de almacenamiento y se puede eliminar desde Azure cuando ya no se necesite.

## Hito 4: despliegue continuo en Azure

El workflow de CD se activa tras un CI exitoso en `main`. Audita el estado remoto ejecutando `terraform plan -detailed-exitcode` y bloquea el despliegue si hay cambios o drift. Si no hay diferencias, actualiza la VM con las imágenes GHCR asociadas al SHA de ese commit y verifica la API. La [guía Terraform](infra/terraform/README.md) documenta la configuración OIDC, los secretos requeridos y el primer aprovisionamiento.

Azure CLI está autenticado en Azure for Students. Para GitHub Actions se configuró una identidad administrada de usuario con federación OIDC limitada a la rama `main`; no se necesita registrar una App Registration ni crear un secreto de cliente. Los permisos se limitaron al grupo de recursos de la aplicación y a la cuenta de almacenamiento de estado. El `client ID` corresponde a esa identidad, no al grupo de recursos.

El CD no puede desplegar hasta volver a aprovisionar la VM de Hito 3: fue destruida para evitar costes. La identidad y el grupo de recursos vacíos no arrancan ni facturan una VM; `terraform apply` sí creará recursos facturables, que pueden eliminarse con `terraform destroy` al terminar la práctica.

## Usuarios de demostracion

Son credenciales ficticias solo para desarrollo local:

| Usuario | Contrasena | Rol | Permiso principal |
|---|---|---|---|
| `recepcion` | `Recepcion123!` | Recepcion | Crear turnos e imprimir tickets |
| `operador` | `Operador123!` | Operador | Llamar, repetir y cerrar atenciones |
| `admin` | `Admin123!` | Administrador | Consultar usuarios y reiniciar datos |

El administrador puede reiniciar la cola con `POST /api/queues/reset`. Los datos se guardan en `services/queue/data/queue.json`, se crean al arrancar y estan ignorados por Git.

## Flujo principal

1. Abre la aplicacion y entra como `recepcion`.
2. Selecciona un servicio, genera un turno y pulsa **Imprimir ticket**.
3. Abre `/pantalla` en otra pestana y pulsa **Activar audio** una vez para cumplir la politica del navegador.
4. Cierra sesion, entra como `operador`, selecciona el mismo servicio y llama al siguiente turno.
5. Comprueba el aviso visual y sonoro en la pantalla publica; despues repite, finaliza o marca ausente.

## Contratos REST principales

Todos los endpoints protegidos usan `Authorization: Bearer <token>`. Los errores siguen `{ "error": "CODIGO", "message": "Descripcion" }`.

| Metodo y ruta | Autorizacion | Peticion | Respuesta |
|---|---|---|---|
| `POST /api/auth/login` | Publica | `{ "username": "recepcion", "password": "..." }` | `{ "token": "...", "user": { "role": "recepcion" } }` |
| `GET /api/services` | Publica | Ninguna | `{ "items": [{ "id": "general", "name": "Medicina general" }] }` |
| `POST /api/queues/tickets` | Recepcion | `{ "service": "general" }` | `201 { "ticket": { "code": "G-001", "status": "waiting" } }` |
| `GET /api/queues/tickets?status=waiting` | Recepcion, operador, admin | Ninguna | `{ "items": [...] }` |
| `POST /api/calls/next` | Operador | `{ "service": "general" }` | `201 { "call": { "code": "G-001" }, "ticket": {...} }` |
| `POST /api/calls/:id/repeat` | Operador | Ninguna | `201 { "call": {...} }` |
| `POST /api/calls/:id/finish` | Operador | `{ "status": "completed" }` o `absent` | `{ "ticket": { "status": "completed" } }` |
| `GET /api/calls/current` | Publica | Ninguna | `{ "current": {...}, "items": [...] }` |
| `GET /api/calls/events` | Publica | SSE | Eventos `snapshot` y `call` con codigo y destino |

Los estados y transiciones son: `waiting -> called -> completed` o `absent`. El backend rechaza transiciones fuera de ese grafo con HTTP 409. El contador se reinicia por servicio y dia, por lo que `general`, `enfermeria` y `prevencion` tienen ambitos independientes.



## Pruebas

```bash
npm ci
npm test
npm run build
npm run test:integration
```

La prueba unitaria cubre transiciones de estado y permisos. La prueba integrada usa el entorno levantado en Compose y verifica login de recepcion, creación de turno, login de operador, llamada coincidente y disponibilidad de la pantalla pública.

## Integracion Continua

El workflow [.github/workflows/ci.yml](.github/workflows/ci.yml) se ejecuta en `push` y `pull_request` sobre `main`. Valida los Dockerfiles, ejecuta pruebas unitarias y compilación, construye el entorno con Compose y ejecuta el chequeo integrado. En cambios publicados a `main`, publica las cuatro imágenes en GHCR con el SHA del commit y `latest`.



## Referencias oficiales

Se han consultado la [Arquitectura de referencia Microfrontend](https://desarrollo.juntadeandalucia.es/recursos/reglas-pautas/arquitectura-referencia-microfrontend), la [Guia de desarrollo de soluciones web-microfrontend](https://desarrollo.juntadeandalucia.es/recursos/reglas-pautas/guia-desarrollo-soluciones-web-microfrontend) y la [Norma para el desarrollo de microfrontends](https://desarrollo.juntadeandalucia.es/recursos/reglas-pautas/norma-para-el-desarrollo-microfrontends). La guia tambien enlaza el [tema Bootstrap de la Junta](https://gitlab.juntadeandalucia.es/portal-jjaa/sass-junta-andalucia) y su [CDN de componentes](https://cdn.juntadeandalucia.es/components/docs/).
Copilot se ha usado para documentación y refactorización de codigo, pero no para la logica de negocio ni la seguridad.

No se ha incorporado ningun logotipo oficial ni identidad grafica autorizada.
