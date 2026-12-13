# CI/CD

## Qué significa

- **CI**, *Continuous Integration* (integración continua): cada vez que subes un cambio al repositorio, una máquina **comprueba sola** que el código está bien.
- **CD**, *Continuous Delivery* o *Deployment* (entrega o despliegue continuo): esa misma automatización **despliega** el cambio, sin que ejecutes comandos en tu ordenador.

Sin CI/CD: editas, ejecutas `terraform apply` a mano y confías en no haberte equivocado. Con CI/CD: subes el cambio, se comprueba, ves qué va a modificar, alguien lo aprueba y se aplica. Queda registrado quién desplegó qué y cuándo.

La herramienta usada es **GitHub Actions**: ficheros en `.github/workflows/` que GitHub ejecuta.

```mermaid
flowchart LR
  A["Subes un cambio"] --> B["CI: formato, validación<br/>y revisión de scripts"]
  B -->|falla| X["Se avisa y se para"]
  B -->|pasa| C["Lanzas «Desplegar»"]
  C --> D["terraform plan<br/>qué va a cambiar"]
  D --> E{"¿Se aprueba?"}
  E -->|sí| F["terraform apply"]
```

## Qué hay hecho y en qué estado

| Fichero | Hace | Estado |
| :--- | :--- | :--- |
| [`ci.yml`](../.github/workflows/ci.yml) | `terraform fmt` y `validate` en los dos escenarios y ShellCheck en los scripts. No toca AWS | Escrito. Formato y validación pasan en local; ShellCheck no está instalado aquí. **Desactivada en cada cambio**: solo se lanza a mano (Actions → CI → *Run workflow*) |
| [`desplegar.yml`](../.github/workflows/desplegar.yml) | `plan`, aprobación y `apply` del escenario 2-3 | Escrito. **Sin probar**: necesita la preparación de abajo |

## Activar el CI (5 minutos)

1. Crea un repositorio **privado** en GitHub y sube la carpeta. El `.gitignore` ya deja fuera `terraform.tfvars`, el estado y las claves.
2. Abre la pestaña **Actions**: el CI se ejecuta solo.

Antes de subir nada, revisa con `git status` que no aparezca ningún fichero con secretos.

## Activar el despliegue

Hoy el **estado** de Terraform (su inventario de lo que ha creado) está en tu ordenador. GitHub no lo ve, así que hay que moverlo a un sitio compartido.

1. **Bucket para el estado** (privado, con versiones):

   ```bash
   aws s3api create-bucket --bucket z3nvpn-estado-<tu-cuenta> --region us-east-1
   aws s3api put-bucket-versioning --bucket z3nvpn-estado-<tu-cuenta> --versioning-configuration Status=Enabled
   ```

2. **Mover el estado**, una sola vez, desde tu ordenador:

   ```bash
   printf 'terraform {\n  backend "s3" {}\n}\n' > escenario-2-3/backend_override.tf
   terraform -chdir=escenario-2-3 init -migrate-state -backend-config="bucket=z3nvpn-estado-<tu-cuenta>" -backend-config="key=escenario-2-3.tfstate" -backend-config="region=us-east-1" -backend-config="use_lockfile=true"
   ```

3. **Permiso para GitHub sin claves fijas:** en IAM, añade el proveedor de identidad `token.actions.githubusercontent.com` y un rol que solo pueda asumir tu repositorio ([guía de GitHub](https://docs.github.com/actions/security-for-github-actions/security-hardening-your-deployments/configuring-openid-connect-in-amazon-web-services)).
4. En GitHub, *Settings → Secrets and variables → Actions*:

   | Tipo | Nombre | Contenido |
   | :--- | :--- | :--- |
   | Secret | `AWS_ROLE_ARN` | ARN del rol del paso 3 |
   | Secret | `TFVARS` | Contenido de `escenario-2-3/terraform.tfvars` |
   | Secret | `OCI_PRIVATE_KEY` | Contenido de la clave de OCI |
   | Variable | `TF_STATE_BUCKET` | Nombre del bucket |

5. *Settings → Environments → produccion → Required reviewers*: añádete, para que el `apply` espere tu aprobación. En repositorios privados esta opción puede requerir un plan de pago de GitHub; si no la tienes, el `apply` irá sin pausa.

## Por qué no se despliega solo con cada cambio

Un cambio en `scripts/exit-node.sh` sustituye los nodos y deja a los usuarios sin salida unos minutos. Por eso el despliegue se lanza a mano.

El Learner Lab no sirve para el despliegue automático: sus credenciales caducan a las pocas horas.
