# Despliegue de Z3nVPN

Todos los comandos se ejecutan en **WSL**, desde la raíz del proyecto (`/mnt/c/Users/<usuario>/Desktop/Z3nVPN`).

## Preparación (una vez)

```bash
mise use -g terraform@1.17.2
```

- Credenciales de AWS en `~/.aws/credentials` (en el lab: botón *AWS Details*; caducan con la sesión).
- `terraform.tfvars` relleno en la carpeta del escenario (hay un `terraform.tfvars.example`).

## Escenario 1 (Learner Lab)

```bash
bash scripts/desplegar.sh escenario-1
```

Comprobado en el lab: permite Cognito y RDS Multi-AZ, y `LabRole` lee y escribe en SSM. En cambio, prohíbe algunas acciones sueltas ([FALLOS.md](FALLOS.md), D3 y D6).

Al terminar **cada sesión**: NAT y RDS siguen gastando créditos aunque el lab se cierre.

```bash
terraform -chdir=escenario-1 destroy
```

## Escenario 2-3 desde cero (cuenta propia)

Destruye antes el escenario 1 del lab. Del Learner Lab a otra cuenta **no se puede trasladar la infraestructura**.

```bash
bash scripts/desplegar.sh escenario-2-3
```

Para tener **presupuesto y alarmas**, pon tu correo en `budget_alert_email` (`terraform.tfvars`). Sin él no se crea ninguno de los dos.

Tras desplegar:

1. Confirma los **dos** correos «AWS Notification - Subscription Confirmation» (Virginia y Oregon), o las alarmas no avisan.
2. Para el gráfico de coste del panel, activa en la consola *Billing → Billing preferences → CloudWatch billing alerts*.
3. Es normal que la alarma de Headscale salte durante el primer arranque y vuelva a `OK`.

Alarmas: Headscale sin destino sano, sin nodo en Virginia, sin nodo en Oregon y base de datos cerca de su potencia máxima. Los nodos de OCI no tienen alarma.

### Base de datos: Aurora Serverless v2

El escenario 2-3 usa Aurora (`db_aurora = true`): dos instancias en zonas distintas que suben y bajan solas entre `db_acu_min` (0,5) y `db_acu_max` (4). 1 ACU son 2 GB de RAM. Para cambiar los límites, ponlos en `terraform.tfvars`.

Para pasar a Aurora un despliegue que ya tiene RDS **sin perder datos**: haz una copia, crea Aurora a partir de ella y luego aplica el resto.

```bash
aws rds create-db-snapshot --db-instance-identifier db-headscale-prod --db-snapshot-identifier db-headscale-prod-antes-de-aurora
```

```bash
terraform -chdir=escenario-2-3 apply -var "db_snapshot_identifier=ARN_DE_LA_COPIA" -target=module.plataforma.module.control_plane.aws_rds_cluster_instance.headscale
```

```bash
terraform -chdir=escenario-2-3 apply
```

La variable solo se usa al crear el clúster. La copia manual se queda en la cuenta (y se cobra) hasta que la borres.

## Escenario 2-3 partiendo del 1 (misma cuenta)

Solo si el escenario 1 se desplegó en tu cuenta propia con `usar_labrole = false`.

```bash
bash scripts/migrar-desde-escenario-1.sh
```

```bash
terraform -chdir=escenario-2-3 init
```

```bash
terraform -chdir=escenario-2-3 plan
```

Revisa que el plan **no recree** el NLB ni la zona DNS.

**Ojo con la base de datos:** como el 2-3 usa Aurora, el plan **borrará la RDS** del escenario 1. Para conservar los datos, sigue antes los pasos de copia de [Base de datos: Aurora Serverless v2](#base-de-datos-aurora-serverless-v2) (con el nombre `db-headscale-lab`), o pon `db_aurora = false` para seguir con RDS. Después:

```bash
bash scripts/desplegar.sh escenario-2-3
```

La infraestructura migrada conserva el entorno `lab` y el subdominio `vpn-1` (la dirección pasa a ser `vpn.vpn-1.<dominio>`) (fichero `migracion.auto.tfvars`). Bórralo después de un `destroy` si quieres volver a `prod` / `aws.<dominio>`.

## Si no hay capacidad en OCI

Por defecto se usa `VM.Standard.E2.1.Micro` (AMD, Always Free); la zona que la ofrece y la imagen de Ubuntu 24.04 se buscan solas. Para volver a Ampere: `oci_shape = "VM.Standard.A1.Flex"`.

`desplegar.sh` ignora el error *Out of host capacity* cuando es el único: lo demás queda desplegado. Repite el comando más tarde. Con `oci_node_count = 0` no se intenta.

## Ver contraseñas y claves

`terraform output` las oculta; se piden por nombre:

```bash
terraform -chdir=escenario-2-3 output -raw db_password
```

Disponibles: `db_password`, `cognito_client_secret`, `cloudflare_api_token` y, en 2-3, `oci_ssm_reader_access_key_id` y `oci_ssm_reader_secret_access_key`.

## Gestionar usuarios de la VPN

Todo se hace en Cognito; Headscale crea el usuario solo en su primer inicio de sesión.

- **Alta:** consola de AWS → Cognito → *User pools* → `capstone-vpn-users-<entorno>` → *Create user*, con invitación por correo.
- **Baja:** deshabilitar o borrar el usuario. Sus equipos dejan de funcionar cuando caduca la sesión (como mucho 24 horas).

Alternativa por línea de comandos:

```bash
POOL=$(terraform -chdir=escenario-2-3 output -raw cognito_user_pool_id)
aws cognito-idp admin-create-user --region us-east-1 --user-pool-id "$POOL" --username demo \
  --user-attributes Name=email,Value=demo@ejemplo.com Name=email_verified,Value=true --message-action SUPPRESS
read -rsp "Contraseña (8+, mayúscula, minúscula, número y símbolo): " CLAVE; echo
aws cognito-idp admin-set-user-password --region us-east-1 --user-pool-id "$POOL" --username demo \
  --password "$CLAVE" --permanent
```

En el cliente:

```bash
tailscale up --login-server=https://vpn.aws.<dominio>
tailscale exit-node list
tailscale set --exit-node=<nombre>
```

En el escenario 1 el subdominio es `lab` en lugar de `aws`. La sesión caduca a las 24 horas: hay que repetir `tailscale up` e iniciar sesión.

## Añadir un nodo de salida en otro VPS

Es la forma de abrir una ubicación en la [propuesta](PROPUESTA.md). Vale cualquier Debian o Ubuntu (x86 o ARM). Se usa el mismo script que Terraform: [`scripts/exit-node.sh`](../scripts/exit-node.sh).

La demo no usa este paso (solo AWS y Oracle). Ejemplo de cómo sería con IONOS:

1. Contratar un **VPS S+** con Ubuntu, eligiendo el centro de datos del país que se quiere ofrecer.
2. En el cortafuegos del panel, permitir la entrada **UDP 41641** (WireGuard).
3. Copiar el script al VPS (con finales de línea de Linux): `scp scripts/exit-node.sh root@<ip>:`
4. Ejecutarlo como root, como se indica abajo.

Con la clave escrita a mano. Se lee en CloudShell o WSL y caduca a los pocos días:

```bash
aws ssm get-parameter --region us-east-1 --name /z3nvpn/lab/headscale_authkey --with-decryption --query Parameter.Value --output text
```

En el VPS:

```bash
sudo Z3N_DOMINIO=aws.<dominio> Z3N_NOMBRE=ionos-es-01 Z3N_AUTHKEY=<clave> bash exit-node.sh
```

Para un VPS permanente es mejor que lea la clave de SSM, así se vuelve a registrar solo. Necesita un usuario IAM que solo pueda leer ese parámetro (como el que se crea para OCI; no se puede en el Learner Lab):

```bash
sudo AWS_ACCESS_KEY_ID=<id> AWS_SECRET_ACCESS_KEY=<secreto> Z3N_DOMINIO=aws.<dominio> Z3N_NOMBRE=ionos-es-01 Z3N_SSM_PARAM=/z3nvpn/prod/headscale_authkey Z3N_SSM_REGION=us-east-1 bash exit-node.sh
```

Los nodos se registran como **efímeros** para que los apagados desaparezcan de la lista, pero **en las pruebas no se han borrado** ([FALLOS.md](FALLOS.md), S3). Este uso en un VPS ajeno tampoco está probado.

## Scripts

| Fichero | Qué hace | Dónde se ejecuta |
| :--- | :--- | :--- |
| `scripts/exit-node.sh` | Instala y registra un nodo de salida | Nodos de AWS, OCI y VPS ajenos |
| `scripts/headscale/preparar-config.sh` | Escribe la configuración y la política | Contenedor `config-init` |
| `scripts/headscale/arrancar.sh` | Arranca Headscale y genera la clave | Contenedor `headscale` |
| `scripts/headscale/publicar-clave.sh` | Copia la clave en SSM | Contenedor `authkey-publisher` |

Tras cambiar uno, `terraform apply`: Headscale se reinicia (unos 4 min de corte) y, si es `exit-node.sh`, se sustituyen los nodos (unos 5 min sin salida).

## Tiempos

Medidos en el Learner Lab (escenario 1) salvo donde dice «estimado».

| Operación | Tiempo |
| :--- | :--- |
| Escenario 1 desde cero | unos 19 min, de ellos 16 de RDS Multi-AZ |
| Cambiar los scripts de Headscale | unos 5 min |
| Escenario 2-3 desde cero (cuenta propia) | unos 18 min, más 2–3 min hasta que Headscale responde |
| De escenario 1 a 2-3 (misma cuenta) | 5–10 min (estimado) |
| `destroy` | 15–20 min (estimado) |

`destroy` necesita el AWS CLI en WSL: vacía el bucket de logs antes de borrarlo.

## Comprobaciones tras el primer despliegue

1. `https://vpn.<subdominio>.<dominio>/health` responde.
2. En CloudWatch Logs (`/ecs/headscale-<entorno>`) no hay errores de política ni de base de datos.
3. `tailscale exit-node list` muestra Virginia, Oregon (y Frankfurt).
4. Navegando a través de cada nodo, la IP pública cambia y los nombres de dominio resuelven.
5. Aislamiento, con dos clientes conectados: `tailscale status` en uno **no** muestra al otro, y `tailscale ping <IP del otro>` falla.
6. Desde un cliente, un servicio del exit node (por ejemplo `ssh <IP del nodo>`) no responde.
7. Pasadas 24 horas, el cliente pide iniciar sesión de nuevo y los nodos de salida siguen conectados.
