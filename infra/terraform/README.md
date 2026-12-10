# Infraestructura de demostración en AWS

Esta configuración provisiona una VM para ejecutar la aplicación con Docker Compose, junto con VPC, subredes, rutas, controles de red y almacenamiento cifrado. Es un entorno educativo de una sola zona y no ofrece alta disponibilidad.

## Antes de provisionar

- Confirmar que la cuenta AWS, región y cuota de EC2 están disponibles, y revisar el coste vigente de EC2, EBS e IP pública. La capa gratuita depende de la cuenta y no garantiza coste cero.
- Instalar Terraform 1.10 o superior y AWS CLI. Configurar credenciales localmente, por ejemplo con `aws configure` o AWS IAM Identity Center; no guardar claves en el repositorio.
- Obtener la IP pública desde la que se accederá a la aplicación. La regla de entrada del puerto 8080 se limita a ese CIDR.
- Copiar `terraform.tfvars.example` a `terraform.tfvars` y reemplazar `allowed_web_cidr` por `tu-ip-publica/32`. Este archivo queda excluido de Git.

No se ejecutan operaciones Terraform desde CI. Los recursos pueden generar cargos; no continuar hasta revisar la cuenta y el presupuesto.

## Backend remoto

El backend principal usa S3, cifrado, y el locking nativo `use_lockfile` de Terraform. El bucket debe existir antes de inicializar la configuración principal.

Primera vez: crear un nombre de bucket globalmente único y provisionar el bucket con su configuración aislada. El bootstrap conserva estado local en `bootstrap-state/terraform.tfstate`; no se debe borrar ni versionar ese archivo. Mantenerlo en el equipo que administra la infraestructura y proteger las copias de seguridad.

```powershell
Set-Location infra/terraform/bootstrap-state
terraform init
terraform plan -var="aws_region=us-east-1" -var="state_bucket_name=nombre-unico-para-tu-estado"
terraform apply -var="aws_region=us-east-1" -var="state_bucket_name=nombre-unico-para-tu-estado"
```

El bucket tiene versionado, cifrado AES-256, bloqueo de acceso público y una política que rechaza tráfico sin TLS. `prevent_destroy` protege frente a una eliminación accidental desde Terraform. Para el stack principal:

```powershell
Set-Location ..
Copy-Item backend.hcl.example backend.hcl
```

Edita `backend.hcl` y reemplaza el bucket y la región por los valores usados en el bootstrap. Después:

```powershell
terraform init -backend-config=backend.hcl
terraform fmt -check -recursive
terraform validate
terraform plan
```

Inspecciona el plan antes de ejecutar `terraform apply`. Al inicializar el backend remoto no uses `-reconfigure` sobre un estado remoto ya existente; para migrar un estado local existente, sigue el flujo interactivo `terraform init -migrate-state` y confirma que se copia al bucket correcto.

## Cómputo y red

El módulo `network` crea una VPC, una subred pública para la VM, una subred privada preparada sin workloads, gateway de Internet y tablas de rutas. No crea NAT Gateway para evitar ese coste. El grupo de seguridad permite únicamente HTTP en 8080 desde `allowed_web_cidr`; no abre SSH ni las APIs internas.

El módulo `compute` crea una EC2 Amazon Linux 2023 con disco raíz gp3 cifrado y rol IAM para AWS Systems Manager. Administrar la VM sin SSH:

```powershell
terraform output ssm_session_command
```

La VM instala Docker Engine al arrancar. Instala el plugin Docker Compose siguiendo la [guía oficial](https://docs.docker.com/compose/install/linux/) para Amazon Linux antes de desplegar. Clona el repositorio, crea el `.env` local en la VM y ejecuta `docker compose up -d --build`. No escribas secretos en `user_data`, Terraform variables, comandos guardados ni capturas.

La salida `application_url` muestra la URL. Si cambias la IP o necesitas otro acceso, actualiza el CIDR mediante `terraform.tfvars` y revisa el plan.

## Experimento Reconciler

Guarda evidencias en `docs/evidencias/hito3/`, revisando que no incluyan credenciales, estado Terraform, IP personal ni otros datos sensibles.

1. **Estado deseado:** guarda el plan revisado y confirma la aplicación en `application_url`.
2. **Inducción de drift:** en la consola EC2, añade temporalmente al security group una regla TCP de puerto 8081 desde tu IP. No alteres reglas de administración ni la única regla web funcional.
3. **Observación:** ejecuta `terraform plan`; conserva la salida donde Terraform muestra la regla no declarada que propone eliminar.
4. **Reconciliación:** ejecuta `terraform apply` tras revisar el plan. Comprueba en la consola que desapareció la regla manual y ejecuta otro `terraform plan`, que debe mostrar `No changes`.
5. **Apagado:** ejecuta `terraform destroy`, confirma en la consola que se eliminaron EC2, discos asociados, IP, VPC, subredes, gateway y grupos de seguridad. Guarda la salida de éxito.

No destruyas el bucket S3 del backend junto con el stack principal: contiene el estado remoto y tiene protección `prevent_destroy`. Tras entregar las evidencias, elimina el bucket de forma separada solo si ya no necesitas el estado. Al estar versionado, habrá que eliminar también sus versiones para que deje de existir y deje de generar costes.

## Límites

Es una demo de una sola instancia. El estado de la cola se conserva en el disco mientras exista la VM, pero el historial SSE de llamadas sigue en memoria. No hay base de datos gestionada, alta disponibilidad, TLS público, balanceador, NAT ni despliegue CI/CD. No alojar datos reales ni considerar esta configuración lista para producción.