# Registro de fallos y soluciones

Fallos encontrados en el proyecto, cómo se detectaron y qué se hizo.

- **Probado:** la solución se ha comprobado en el despliegue del Learner Lab (escenario 1).
- **En código:** está corregido, pero no se ha ejecutado (solo afecta al escenario 2-3 o a un caso no ensayado).

---

## 1. Detectados al revisar el código

### Impedían que funcionara

| # | Fallo | Efecto | Solución | Estado |
| :--- | :--- | :--- | :--- | :--- |
| R1 | El paquete `awscli` no existe en Ubuntu 24.04 | El arranque de los nodos de salida se cortaba y no instalaban Tailscale | Instalar el AWS CLI v2 oficial (ARM) | Probado |
| R2 | Las rutas de *exit node* no se aprobaban | Los usuarios no podían salir por los nodos | Política de Headscale con `tagOwners`, `autoApprovers` y reglas ACL | Probado |
| R3 | La imagen de OCI era un texto de relleno | El nodo de Frankfurt no se podía crear | OCID de la imagen Ubuntu 22.04 ARM | En código |

### Seguridad

| # | Fallo | Efecto | Solución | Estado |
| :--- | :--- | :--- | :--- | :--- |
| R4 | Cognito permitía el autorregistro | Cualquiera podía entrar en la VPN | `allow_admin_create_user_only = true` | Probado |
| R5 | Contraseña de la BBDD y secreto OIDC en la definición de la tarea ECS | Los veía quien pudiera leer ECS | `random_password` + SSM `SecureString`, inyectados como secretos | Probado |
| R6 | La política dejaba que unos usuarios llegaran a los equipos de otros | Sin aislamiento entre clientes | ACL: solo se llega a los nodos de salida | Probado |
| R7 | La sesión de un usuario duraba meses | Una baja en Cognito tardaba en aplicarse | Caducidad OIDC de 24 h | En código |
| R8 | Base de datos sin cifrado en reposo | Datos sin proteger | `storage_encrypted = true`; la conexión usa SSL | Probado |

### Operación

| # | Fallo | Efecto | Solución | Estado |
| :--- | :--- | :--- | :--- | :--- |
| R9 | Cambiar el `user_data` no reemplazaba las instancias | Los cambios no llegaban a los nodos | `latest_version` en el Auto Scaling | En código |
| R10 | Una clave antigua en SSM dejaba el nodo sin registrar | Nodo desconectado tras redesplegar | El nodo reintenta releyendo la clave; Terraform gestiona el parámetro | En código |
| R11 | El grupo LP no podía asignar el rol de los nodos | LP no podía desplegar | `PassRole` incluye `role-exit-ssm-*` | En código |
| R12 | El presupuesto no se creaba nunca | Sin alertas de gasto | Se pasa el correo al módulo (solo escenario 2-3) | En código |
| R13 | El panel no mostraba los destinos sanos | Métrica vacía | Añadida la dimensión `TargetGroup` | En código |
| R14 | Los dos escenarios usaban el mismo subdominio | Chocaban en DNS | El escenario 1 usa su propio subdominio (ahora `vpn-1.`) | Probado |
| R15 | `destroy` fallaba con objetos en el bucket de logs | No se podía limpiar | Se vacía antes de borrar | En código |
| R16 | La clave se rotaba cada 4 días y la documentación decía 3 | Incoherencia | `-mtime +2` | En código |
| R17 | La documentación decía OCI Madrid | No coincidía con el código | Corregido a Frankfurt | Corregido |

---

## 2. Detectados al desplegar en el Learner Lab

Ninguno lo detectó `terraform validate`: solo aparecieron con `plan` o `apply` reales.

| # | Mensaje o síntoma | Causa | Solución |
| :--- | :--- | :--- | :--- |
| D1 | El `plan` rechaza el nombre de los Security Groups | AWS reserva los nombres que empiezan por `sg-` | Renombrados a `z3nvpn-...` |
| D2 | EC2 rechaza la descripción de un Security Group | Contenía acentos | Descripciones sin acentos |
| D3 | `AccessDenied: s3:GetBucketObjectLockConfiguration` | El lab prohíbe esa lectura y Terraform la hace siempre con `aws_s3_bucket` | El bucket se crea con una plantilla de CloudFormation desde Terraform |
| D4 | La tarea de Headscale no arranca | La imagen `-debug` no tiene `/bin/sh` | `entryPoint = ["/busybox/sh", "-c"]` |
| D5 | La clave de los nodos no se habría rotado nunca | Error introducido al corregir R16: `+22>/dev/null` | `-mtime +2 2>/dev/null` |
| D6 | `AccessDenied: autoscaling:StartInstanceRefresh` al cambiar el arranque de los nodos | El lab prohíbe esa acción, así que R9 no servía allí | El Auto Scaling se sustituye entero (`replace_triggered_by`) en vez de usar `instance_refresh` |

---

## 3. Detectados en funcionamiento y en los simulacros

| # | Síntoma | Causa | Solución | Estado |
| :--- | :--- | :--- | :--- | :--- |
| S1 | Al parar Headscale, el servicio tarda unos 8 min 30 s en volver | Solo hay una tarea y ECS no arranca otra hasta que el NLB suelta la vieja (300 s) | `deregistration_delay = 30` | Probado: el corte baja a 3 min 29 s |
| S2 | El nodo de Virginia queda desconectado 16 min tras reiniciar Headscale | La tarea nueva arrancó en una sola zona y el NLB no repartía entre zonas: una de sus IP no tenía servidor | `enable_cross_zone_load_balancing = true` | Probado (las dos IP responden) |
| S3 | Al reponer un nodo de salida aparece otro con sufijo y el antiguo sigue en la lista, sin funcionar | Los nodos quedan registrados para siempre | Se registran como efímeros y un vigilante los repone si Headscale los borra | **Sin resolver:** un nodo efímero seguía en la lista 7 min después de apagarse, y los registros de Headscale 0.23.0 no muestran ningún borrado |
| S4 | Un nodo nuevo se queda colgado instalando y no se registra | 512 MB de memoria (`t4g.nano`) sin intercambio: causa probable | El script crea 1 GB de intercambio | Probado: se registra en menos de 4 min |

### Primer despliegue del escenario 2-3

| # | Síntoma | Causa | Solución |
| :--- | :--- | :--- | :--- |
| C1 | `Authentication Failure. Launching EC2 instance failed` en un Auto Scaling | Fallo pasajero de AWS en una cuenta sin uso previo; reintentó solo al minuto | Repetir el `apply` |
| C2 | `Out of host capacity` en OCI | No hay instancias Ampere libres en Frankfurt | Se ha cambiado a `VM.Standard.E2.1.Micro` (AMD), pendiente de desplegar. `desplegar.sh` ignora el error |
| C3 | El presupuesto no se habría creado | `budget_alert_email` estaba vacío | Rellenado en `terraform.tfvars` |
| C4 | Al pasar a Aurora, `apply -target` falló con *Moved resource instances excluded by targeting* | La RDS antigua cambiaba de nombre en el estado (`count`) | `terraform state mv` antes del `apply` parcial |
| C5 | Headscale estuvo unos 6 min parado en ese cambio | Se borró la RDS antes de que arrancara la tarea nueva | Asumido (una sola vez); las conexiones abiertas no pasan por Headscale |
| C6 | Cada `apply` puede recrear los nodos de salida | Usan la última imagen de Amazon | Sin resolver: ocurrió al añadir el segundo NAT |

---

## 4. Limitaciones conocidas, sin resolver

| Limitación | Por qué se deja |
| :--- | :--- |
| Una sola tarea de Headscale: cada reinicio es un corte | Headscale no admite varias réplicas |
| Un solo NAT Gateway en el escenario 1 (el 2-3 tiene uno por zona) | Coste ([ADR 6](adr/ADR-006-salida-control-plane.md)) |
| Token de Cloudflare y referencia a la clave de OCI en `terraform.tfvars` | Decisión del proyecto: es una demo |
| Los secretos quedan en el estado de Terraform, que es local | Es una demo; en real, estado remoto cifrado |
| Base de datos sin copia final al destruir | Permite un `destroy` limpio |
| SSH abierto a internet **si** se define `ssh_key_name` | Desactivado por defecto |
| La recuperación ante desastres y la réplica entre regiones no están en Terraform | Pendiente |
| No hay CI/CD | Pendiente |
