# Hito 3: Azure + Terraform

## Arquitectura

El stack reutiliza la aplicación del Hito 2 en una VM Linux de Azure ubicada por defecto en `spaincentral` (UE). La política de esta suscripción limita las ubicaciones a regiones concretas de la UE, por lo que `westeurope` no está permitido. Terraform crea un Resource Group dedicado, una VNet con subred pública y privada, una tabla de rutas, un NSG, una IP pública, una NIC y una VM Ubuntu con disco administrado. Docker y el plugin de Docker Compose se instalan al iniciar la VM.

El NSG solo permite el frontend TCP/8080 y SSH TCP/22 desde el CIDR que configures. No se publican los puertos de las APIs. La subnet privada queda preparada para evolución, pero no aloja recursos en este despliegue sencillo. El volumen `queue-data` de Docker permanece en el disco administrado del sistema operativo entre reinicios y recreaciones de contenedor; al destruir la VM también se destruyen esos datos.

Las imágenes de aplicación se consumen de GHCR mediante [compose.azure.yaml](../../compose.azure.yaml). Asegúrate de que los cuatro paquetes de GHCR sean públicos para la práctica. Si son privados, inicia sesión en GHCR en la VM con un token que tenga únicamente `read:packages`; no lo pongas en Terraform, cloud-init, Git ni en comandos que queden en el historial.

## Requisitos

- Terraform CLI 1.8 o posterior, Azure CLI y una suscripción Azure con cuota para una VM Linux.
- Docker y Docker Compose solo son necesarios en la VM; se instalan mediante cloud-init.
- Una clave SSH (solo la clave pública entra en Terraform) y la IP pública desde la que te conectarás.
- Comprueba en Azure Cost Management los costes vigentes de la VM, disco e IP pública. `Standard_B2s_v2` es el SKU candidato; confirma su cuota/disponibilidad al revisar el plan.

## 1. Crear el backend remoto

El backend debe existir antes de ejecutar `terraform init`. Créalo una sola vez en un grupo dedicado, separado del grupo de la aplicación para que `terraform destroy` de la aplicación no elimine el estado. Estos comandos de PowerShell usan Azure CLI con tu sesión interactiva:

```powershell
az login
az account set --subscription "<SUBSCRIPTION_ID>"
az group create --name "rg-ccturnos-tfstate" --location "spaincentral"
az storage account create `
  --resource-group "rg-ccturnos-tfstate" `
  --name "<STORAGE_ACCOUNT_UNICO>" `
  --location "spaincentral" `
  --sku "Standard_LRS" `
  --kind "StorageV2" `
  --min-tls-version "TLS1_2" `
  --allow-blob-public-access false `
  --allow-shared-key-access false
az storage container create `
  --account-name "<STORAGE_ACCOUNT_UNICO>" `
  --name "tfstate" `
  --auth-mode login
```

Asigna a tu usuario el rol `Storage Blob Data Contributor` en el Storage Account (Azure Portal o `az role assignment create`) para leer/escribir el blob y adquirir su lease. El backend `azurerm` usa Azure AD y el lease del blob para bloquear operaciones concurrentes; no se usan claves de almacenamiento en el archivo de backend. El grupo y la cuenta de estado están fuera del estado principal y su coste no desaparece al destruir la aplicación.

## 2. Configurar y revisar Terraform

Desde la raíz del repositorio:

```powershell
Copy-Item infra/terraform/terraform.tfvars.example infra/terraform/terraform.tfvars
Copy-Item infra/terraform/backend.hcl.example infra/terraform/backend.hcl
```

Edita los ficheros locales ignorados por Git:

- `infra/terraform/terraform.tfvars`: ID de suscripción, contenido de la clave pública SSH y tu IP pública con máscara `/32`. Ajusta `vm_size` si la cuota no permite `Standard_B2s_v2`.
- `infra/terraform/backend.hcl`: nombre único de la cuenta de almacenamiento y el mismo ID de suscripción.

Autentícate con `az login`; no añadas secretos ni claves privadas a `.tfvars`. Inicializa, revisa y aplica:

```powershell
terraform -chdir=infra/terraform init -backend-config=backend.hcl
terraform -chdir=infra/terraform fmt -check -recursive
terraform -chdir=infra/terraform validate
terraform -chdir=infra/terraform plan -out=hito3.tfplan
terraform -chdir=infra/terraform apply hito3.tfplan
terraform -chdir=infra/terraform output
```

Revisa el plan antes de aplicar. El estado contiene metadatos de infraestructura y debe permanecer en el backend remoto; no publiques `terraform.tfstate`, planes guardados ni ficheros `.tfvars`.

## 3. Arrancar la aplicación

Terraform instala Docker, pero no copia credenciales ni despliega la aplicación. Conéctate usando la salida `ssh_command` de Terraform, clona el repositorio en la VM y crea allí un `.env` con un secreto aleatorio:

```powershell
ssh -i "$env:USERPROFILE\.ssh\cc-turnos-hito3" azureuser@<IP_PUBLICA>
```

Si usaste otro nombre para el fichero de clave privada, sustituye la ruta. El Compose de Azure está en la rama `dev`, así que clona esa rama:

```bash
git clone --branch dev --single-branch https://github.com/aaronblanco/cc-turnos-cprl.git
cd cc-turnos-cprl
cp .env.example .env
nano .env
```

En `.env`, sustituye `JWT_SECRET` por un valor aleatorio y selecciona `IMAGE_TAG=latest` o el SHA completo de una ejecución publicada por CI. No compartas ese `.env`. Levanta y verifica:

```bash
sudo docker compose -f compose.azure.yaml pull
sudo docker compose -f compose.azure.yaml up -d
sudo docker compose -f compose.azure.yaml ps
```

La URL pública es la salida `application_url`. Los datos JSON de la cola se guardan en el volumen Docker `queue-data`, dentro del disco administrado de la VM.

## 4. Evidencia del Reconciler Pattern

Guarda capturas y salidas de terminal, ocultando IDs de suscripción, IPs personales y cualquier secreto:

1. Guarda la salida de `terraform apply` y verifica la aplicación en `application_url`.
2. En Azure Portal o con Azure CLI cambia solo la prioridad de `allow-web-8080` de `100` a `105`. Esta alteración no interrumpe el acceso al puerto 8080. No modifiques la regla SSH.
   ```powershell
   az network nsg rule update --resource-group "ccturnos-h3-rg" --nsg-name "ccturnos-h3-public-nsg" --name "allow-web-8080" --priority 105
   ```
3. Ejecuta `terraform plan`. Conserva la salida donde Terraform propone devolver `priority` a `100`.
4. Ejecuta `terraform apply` y comprueba en Azure que `allow-web-8080` vuelve a prioridad `100`; verifica también que la aplicación responde.
5. Añade capturas y trazas reales a la documentación de entrega. No inventes resultados ni reutilices salidas de ejemplo.

### Ejecución realizada

El 11-12-2026 se aplicaron los 14 recursos y se desplegaron los cuatro contenedores. Durante la práctica, la aplicación estuvo disponible en `http://68.221.131.235:8080`; la URL dejó de estar activa al ejecutar el teardown.

La deriva se indujo por CLI, manteniendo el puerto web accesible:

```powershell
az network nsg rule update --resource-group "ccturnos-h3-rg" --nsg-name "ccturnos-h3-public-nsg" --name "allow-web-8080" --priority 105
# Resultado: 105
```

`terraform plan` detectó la diferencia exacta:

```text
priority = 105 -> 100
Plan: 0 to add, 1 to change, 0 to destroy.
```

Tras `terraform apply`:

```text
Apply complete! Resources: 0 added, 1 changed, 0 destroyed.
```

La verificación posterior devolvió prioridad `100`, `GET /api/services` respondió HTTP 200 y `terraform plan -detailed-exitcode` informó que la infraestructura coincide con la configuración (código de salida `0`).

## 5. Teardown y control de costes

Después de guardar la evidencia se ejecutó:

```powershell
terraform -chdir=infra/terraform destroy
az group exists --name "ccturnos-h3-rg"
```

Resultado real en el teardown del 11-12-2026:

```text
Apply complete! Resources: 0 added, 0 changed, 14 destroyed.
az group exists --name "ccturnos-h3-rg" -> false
```

Esto eliminó VM, discos, IP, red, NSG y el grupo de aplicación en ese momento. Para el CD del Hito 4, el grupo `ccturnos-h3-rg` se crea antes y Terraform lo consulta como grupo existente para limitar los permisos de la identidad a ese ámbito; `terraform destroy` elimina los recursos de aplicación, pero deja el grupo vacío. Un grupo vacío no genera coste. El backend remoto permanece en su grupo aparte para conservar el estado y puede seguir incurriendo en costes de almacenamiento; cuando ya no necesites ese estado, elimina conscientemente también `rg-ccturnos-tfstate` desde Azure Portal o con `az group delete`. Comprueba en Cost Management que no queden recursos del laboratorio activos.

No ejecutes `terraform destroy` sobre recursos que no pertenezcan a este despliegue. El grupo de la aplicación usa el prefijo `ccturnos-h3` y el backend un grupo dedicado `rg-ccturnos-tfstate`.

## Hito 4: despliegue continuo desde GitHub Actions

El workflow [cd.yml](../../.github/workflows/cd.yml) se activa al completarse con éxito el workflow CI en un `push` a `main`. Primero ejecuta `terraform plan -detailed-exitcode`; si detecta cambios o deriva, detiene el despliegue para que se revise y aplique Terraform de forma controlada. Si el estado coincide, actualiza los contenedores en la VM usando el SHA exacto publicado por CI y verifica `GET /api/services`. La actualización recrea solo los contenedores cuya imagen cambió y espera a que estén disponibles; en una VM única puede haber una breve interrupción, no es alta disponibilidad.

La autenticación usa OIDC y una identidad administrada asignada por el usuario (`id-ccturnos-github-actions`), no un secreto de cliente. La identidad confía únicamente en el sujeto GitHub `repo:aaronblanco/cc-turnos-cprl:ref:refs/heads/main`, tiene `Contributor` solo en `ccturnos-h3-rg` y `Storage Blob Data Contributor` solo en la cuenta que guarda el estado. Un grupo de recursos no tiene un `client ID`; ese identificador pertenece a la identidad administrada. El runtime genera un `JWT_SECRET` aleatorio en la VM durante su inicialización; no se transmite desde GitHub Actions.

En **Settings > Secrets and variables > Actions > Secrets**, crea los siguientes secretos:

| Secret | Valor |
|---|---|
| `AZURE_CLIENT_ID` | Client ID devuelto al crear `id-ccturnos-github-actions` |
| `AZURE_TENANT_ID` | Tenant ID de `az account show` |
| `AZURE_SUBSCRIPTION_ID` | ID de Azure for Students |
| `AZURE_SSH_PUBLIC_KEY` | Contenido de la clave pública configurada en `terraform.tfvars` |
| `AZURE_SSH_SOURCE_CIDR` | IP pública autorizada para SSH, con máscara `/32`, igual a `terraform.tfvars` |

No guardes la clave SSH privada ni un `AZURE_CLIENT_SECRET`; el despliegue usa Azure Run Command a través del plano de control, por lo que GitHub no necesita conectividad SSH entrante a la VM. Los secretos de Azure anteriores no incluyen una contraseña de aplicación: el token OIDC se emite para cada ejecución.

Antes del primer CD, hay que desplegar la infraestructura una vez desde el equipo autorizado:

1. Añade los cinco secretos anteriores al repositorio.
2. Ejecuta `terraform apply` desde local con el `backend.hcl` y `terraform.tfvars` configurados. La VM de Hito 3 está destruida; este paso la vuelve a crear y puede generar costes mientras siga activa.
3. Espera a que termine cloud-init e instala Docker/Compose. El primer commit con CI exitoso activa CD; el plan debe devolver código `0` (sin cambios) para permitir el despliegue.

El job de auditoría requiere un estado Terraform existente y sincronizado. No ejecuta `terraform apply` automáticamente: así un drift o un cambio pendiente bloquea el despliegue, en lugar de modificar la infraestructura sin revisión. Tras crear recursos o cambiar variables Terraform, aplica los cambios de forma controlada antes del siguiente despliegue.
