# Simulacros: forzar los fallos del enunciado

El enunciado (R100) pide dos cosas:

- **Vídeo, hito 4:** un fallo provocado y su recuperación.
- **Prueba en directo:** el tribunal elige un fallo (**zona, servicio, cuenta o despliegue defectuoso**) y tú lo gestionas.

Este documento es el guion para cada uno. Las incidencias reales que han ido saliendo están en [FALLOS.md](FALLOS.md).

---

## Antes de empezar

Los comandos son para una terminal de **WSL**, en la raíz del proyecto, con las credenciales actuales del lab. Para que `terraform` funcione fuera de una carpeta configurada:

```bash
mise use -g terraform@1.17.2
```

Abre dos terminales. En la primera, deja este vigilante:

```bash
while true; do echo "$(date +%T) $(curl -s -m 4 -o /dev/null -w '%{http_code}' https://vpn-1.dominio.com/health)"; sleep 5; done
```

Conecta además el móvil con un nodo de salida, para enseñar qué nota un usuario.

Comprueba el punto de partida: `/health` da 200 y `terraform -chdir=escenario-1 plan` dice *No changes*.

### Diagnóstico (úsalo en todos)

Antes de arreglar, enseña cómo localizas el problema:

```bash
aws ecs describe-services --cluster ecs-headscale-lab --services svc-headscale-lab --query "services[0].[runningCount,desiredCount,events[0:5].message]"
```

```bash
aws elbv2 describe-target-health --target-group-arn $(aws elbv2 describe-target-groups --names tg-headscale-lab --query "TargetGroups[0].TargetGroupArn" --output text)
```

```bash
aws logs tail /ecs/headscale-lab --since 10m --format short
```

---

## 1. Fallo de zona (AZ)

Se simula con una **Network ACL que lo bloquea todo** en las dos subredes de una zona. Es reversible y no borra nada.

Prepara las variables:

```bash
ZONA=us-east-1b
VPC=$(aws ec2 describe-vpcs --filters Name=tag:Name,Values=vpc-control-plane-lab --query "Vpcs[0].VpcId" --output text)
SUBREDES=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=availability-zone,Values=$ZONA --query "Subnets[].SubnetId" --output text)
NORMAL=$(aws ec2 describe-network-acls --filters Name=vpc-id,Values=$VPC Name=default,Values=true --query "NetworkAcls[0].NetworkAclId" --output text)
CORTE=$(aws ec2 create-network-acl --vpc-id $VPC --query NetworkAcl.NetworkAclId --output text)
```

**Provocar:**

```bash
for s in $SUBREDES; do a=$(aws ec2 describe-network-acls --filters Name=association.subnet-id,Values=$s --query "NetworkAcls[0].Associations[?SubnetId=='$s'].NetworkAclAssociationId" --output text); aws ec2 replace-network-acl-association --association-id $a --network-acl-id $CORTE; done
```

**Gestionar** (llevar todo a la zona sana):

```bash
SANA=$(aws ec2 describe-subnets --filters Name=tag:Name,Values=subnet-cp-priv-1 --query "Subnets[0].SubnetId" --output text)
SG=$(aws ec2 describe-security-groups --filters Name=group-name,Values=z3nvpn-ecs-headscale-lab --query "SecurityGroups[0].GroupId" --output text)
aws ecs update-service --cluster ecs-headscale-lab --service svc-headscale-lab --network-configuration "awsvpcConfiguration={subnets=[$SANA],securityGroups=[$SG],assignPublicIp=DISABLED}" --force-new-deployment
```

Si la base de datos tenía la primaria en la zona caída:

```bash
aws rds reboot-db-instance --db-instance-identifier db-headscale-lab --force-failover
```

**Volver a la normalidad:**

```bash
for s in $SUBREDES; do a=$(aws ec2 describe-network-acls --filters Name=association.subnet-id,Values=$s --query "NetworkAcls[0].Associations[?SubnetId=='$s'].NetworkAclAssociationId" --output text); aws ec2 replace-network-acl-association --association-id $a --network-acl-id $NORMAL; done
aws ec2 delete-network-acl --network-acl-id $CORTE
terraform -chdir=escenario-1 apply
```

### Si cae la zona del NAT (`us-east-1a`)

> Esto es del **escenario 1**. El 2-3 tiene un NAT en cada zona (`nat_por_az = true`), así que no hay que crear ninguno: basta con los pasos anteriores. Sin ensayar.

Es el caso malo: el único NAT Gateway está ahí, y las tareas de la otra zona se quedan sin salida a internet. Hay que crear un NAT en la zona sana y apuntar la ruta privada a él. Usa `ZONA=us-east-1a`, `SANA` con `subnet-cp-priv-2` y, además:

```bash
PUB2=$(aws ec2 describe-subnets --filters Name=tag:Name,Values=subnet-cp-pub-2 --query "Subnets[0].SubnetId" --output text)
IP=$(aws ec2 allocate-address --domain vpc --query AllocationId --output text)
NAT2=$(aws ec2 create-nat-gateway --subnet-id $PUB2 --allocation-id $IP --query NatGateway.NatGatewayId --output text)
aws ec2 wait nat-gateway-available --nat-gateway-ids $NAT2
RT=$(aws ec2 describe-route-tables --filters Name=tag:Name,Values=rt-cp-priv-lab --query "RouteTables[0].RouteTableId" --output text)
aws ec2 replace-route --route-table-id $RT --destination-cidr-block 0.0.0.0/0 --nat-gateway-id $NAT2
```

Al terminar, `terraform apply` devuelve la ruta al NAT original. Borra el temporal, que se cobra:

```bash
aws ec2 delete-nat-gateway --nat-gateway-id $NAT2
```

```bash
aws ec2 release-address --allocation-id $IP
```

La dirección solo se libera cuando el NAT ya está borrado (1–2 min).

- **Estado:** sin ensayar todavía.
- **Qué contar:** cómputo, balanceador y base de datos están en dos zonas; el NAT no ([ADR 6](adr/ADR-006-salida-control-plane.md)). Es un compromiso de coste.

---

## 2. Fallo de servicio

### 2.1 Cae Headscale

**Provocar:**

```bash
aws ecs stop-task --cluster ecs-headscale-lab --reason simulacro --task $(aws ecs list-tasks --cluster ecs-headscale-lab --query "taskArns[0]" --output text)
```

- **Gestionar:** nada; ECS arranca otra tarea. Enséñalo en los eventos del servicio.
- **Medido:** corte de **3 min 29 s** (empieza a los 30 s). Antes de ajustar el NLB eran unos 8 min 30 s.
- **Usuarios conectados:** siguen saliendo por su nodo.

### 2.2 Headscale apagado del todo

**Provocar:**

```bash
aws ecs update-service --cluster ecs-headscale-lab --service svc-headscale-lab --desired-count 0
```

**Gestionar:**

```bash
terraform -chdir=escenario-1 apply
```

- **Medido:** a los 4 min apagado, un cliente ya conectado **seguía saliendo** por Oregon. `/health` vuelve **92 s** después de lanzar el `apply`.
- **Qué contar:** si cae el plano de control, no hay altas ni inicios de sesión, pero los túneles abiertos aguantan.

### 2.3 Cae la base de datos

**Provocar** (la standby pasa a primaria):

```bash
aws rds reboot-db-instance --db-instance-identifier db-headscale-lab --force-failover
```

**Comprobar** el cambio de zona:

```bash
aws rds describe-db-instances --db-instance-identifier db-headscale-lab --query "DBInstances[0].[AvailabilityZone,SecondaryAvailabilityZone]" --output text
```

- **Gestionar:** nada, es automático.
- **Medido:** corte de **14 s**; el failover de RDS se completa en unos 40 s. No hace falta reiniciar Headscale.

### 2.4 Muere un nodo de salida

**Provocar:**

```bash
aws ec2 terminate-instances --region us-east-1 --instance-ids $(aws ec2 describe-instances --region us-east-1 --filters Name=tag:Name,Values=gateway-us-virginia Name=instance-state-name,Values=running --query "Reservations[0].Instances[0].InstanceId" --output text)
```

- **Gestionar:** en el móvil, cambiar a `us-oregon-01`. El Auto Scaling repone el nodo.
- **Medido:** quien usaba Virginia se queda **sin internet** hasta cambiar de nodo (con Oregon vuelve al momento). Instancia nueva a los 2 min 14 s y registrada a los **4 min 32 s**.
- **Ojo:** el nodo nuevo aparece con otro nombre (`us-virginia-01-xxxxxxxx`) y el antiguo queda como *offline*. El usuario tiene que elegir el nuevo.

---

## 3. Pérdida de la cuenta

La cuenta del lab se bloquea o se agota. Se redespliega todo en otra.

1. Guarda aparte el estado de la cuenta perdida: renombra `escenario-1/terraform.tfstate` (y `.backup`).
2. En Cloudflare, borra los 4 registros **NS** de `vpn-1`: apuntan a la zona de la cuenta perdida y Terraform creará otros.
3. Pon las credenciales de la cuenta nueva y despliega:

```bash
bash scripts/desplegar.sh escenario-1
```

4. Vuelve a crear los usuarios en Cognito.

- **Medido:** el despliegue desde cero tarda unos **19 min** (en esta cuenta; no se ha probado en una segunda).
- **RPO:** se pierden usuarios, base de datos y registros; no hay copia fuera de la cuenta.
- **En directo** son demasiados minutos de espera: explica el procedimiento y enseña el despliegue grabado.
- **Mejora:** copiar los snapshots de RDS y exportar los usuarios a otra cuenta o región.

---

## 4. Despliegue defectuoso

**Provocar** (una versión que no existe):

```bash
terraform -chdir=escenario-1 apply -var headscale_image=headscale/headscale:no-existe
```

Terraform termina bien, pero la tarea nueva no arranca y la vieja ya está parada: el servicio cae.

**Diagnosticar:** los eventos del servicio y el motivo de la tarea parada (`CannotPullContainerError`).

**Gestionar** (volver a la versión buena):

```bash
terraform -chdir=escenario-1 apply
```

- **Medido:** Terraform responde «completado» a los 17 s, pero a los 2 min el servicio está caído (0 tareas). Quien ya estaba conectado **sigue saliendo**. Vuelve **1 min 51 s** después de lanzar la vuelta atrás.
- **Mejora:** *deployment circuit breaker* de ECS, para que vuelva atrás solo.

---

## Extra: el punto único de fallo que queda

Pregunta de defensa del enunciado. Se puede enseñar quitando la salida a internet:

```bash
aws ec2 delete-route --route-table-id $(aws ec2 describe-route-tables --filters Name=tag:Name,Values=rt-cp-priv-lab --query "RouteTables[0].RouteTableId" --output text) --destination-cidr-block 0.0.0.0/0
```

Después para la tarea (2.1): la nueva no puede arrancar. Se recupera con `terraform -chdir=escenario-1 apply`.

- **Medido:** a los 4 min la tarea seguía sin poder arrancar; los usuarios conectados seguían saliendo. Vuelve **55 s** después de lanzar el `apply`.
- **Respuesta:** en el escenario 1 quedan dos: el **NAT Gateway** y la **tarea única de Headscale** (no admite réplicas). En el 2-3, con un NAT por zona, queda la tarea de Headscale.
