# Chuleta para la exposición

## Por qué NLB y no ALB

**En una frase:** el cliente de Tailscale habla con Headscale con un protocolo propio sobre HTTPS, y el NLB lo deja pasar sin tocarlo; un ALB no garantiza que lo reenvíe.

| | NLB (elegido) | ALB |
| :--- | :--- | :--- |
| Capa | 4 (TCP/TLS) | 7 (HTTP) |
| Qué hace con la conexión | Abre el TLS y reenvía los bytes tal cual | Interpreta el HTTP y lo reenvía |
| El `Upgrade: tailscale-control-protocol` de `/ts2021` | Pasa intacto | No es WebSocket: no está garantizado (**no lo he probado**) |
| Certificado | ACM, gratis | ACM, gratis |
| Precio | ~22 € al mes | Parecido |
| Lo que pierdo | No hay WAF | |

**Si preguntan qué se pierde:** no hay cortafuegos web (WAF) y el tramo del NLB a la tarea va sin cifrar dentro de la VPC.

Detalle: [ADR-003](adr/ADR-003-entrada.md).

## Por qué tres usuarios IAM

El enunciado pide tres cuentas (LL-1, LL-2 y LP) y tengo una. Las separo con tres usuarios, cada uno en su grupo y con su política:

| Usuario | Puede | No puede |
| :--- | :--- | :--- |
| `z3nvpn-admin-ll1` | ACM, Cognito y Route 53 | Tocar base de datos, ECS ni Auto Scaling |
| `z3nvpn-auditor-ll2` | Leer registros, métricas y costes | Borrar los registros |
| `z3nvpn-ops-lp` | EC2, ECS, balanceador, RDS y EFS | Borrar registros ni crear usuarios |

Es una **simulación**: separa permisos, no aísla como lo harían tres cuentas reales. Solo existe en el escenario 2-3 y se crean sin claves de acceso.

## Simulacros: solución rápida

Los cuatro del enunciado son **zona, servicio, cuenta y despliegue defectuoso**.

Antes de empezar, en WSL, desde la raíz del proyecto y con las credenciales del lab. Los nombres son los del escenario 1; en el 2-3 terminan en `-prod`. Los comandos completos están en [SIMULACROS.md](SIMULACROS.md).

Para ver la caída en directo:

```bash
while true; do echo "$(date +%T) $(curl -s -m 4 -o /dev/null -w '%{http_code}' https://vpn-1.dominio.com/health)"; sleep 5; done
```

### 1. Zona de disponibilidad — *sin ensayar*

**Qué pasa:** hay que llevar la tarea a la zona sana.

1. Fuerza la tarea en la otra subred ([comandos](SIMULACROS.md#1-fallo-de-zona-az)).
2. Si la base tenía la primaria en la zona caída: `aws rds reboot-db-instance --db-instance-identifier db-headscale-lab --force-failover`

**Ojo en el escenario 1:** si cae la zona del único NAT (`us-east-1a`), hay que crear otro NAT en la zona sana.

### 2. Servicio

| Fallo | Qué haces | Medido |
| :--- | :--- | :--- |
| Cae Headscale | Nada: ECS arranca otra tarea | 3 min 29 s |
| Headscale apagado del todo | `terraform -chdir=escenario-1 apply` | 92 s |
| Cae la base de datos | Nada: conmuta sola | 14 s |
| Muere un nodo de salida | En el móvil, cambia al otro país | 4 min 32 s |

Provocar la caída de Headscale:

```bash
aws ecs stop-task --cluster ecs-headscale-lab --reason simulacro --task $(aws ecs list-tasks --cluster ecs-headscale-lab --query "taskArns[0]" --output text)
```

### 3. Cuenta — *sin ensayar en una segunda cuenta*

1. Renombra `escenario-1/terraform.tfstate` (y `.backup`).
2. En Cloudflare, borra los 4 registros **NS** de `vpn-1`.
3. Pon las credenciales nuevas y ejecuta `bash scripts/desplegar.sh escenario-1`.
4. Vuelve a crear los usuarios en Cognito.

Tarda unos 19 min. **Se pierden usuarios y datos**: no hay copia fuera de la cuenta. En directo, explícalo; no da tiempo a esperar.

### 4. Despliegue defectuoso

Provocar:

```bash
terraform -chdir=escenario-1 apply -var headscale_image=headscale/headscale:no-existe
```

Solución (volver a la versión buena), **1 min 51 s**:

```bash
terraform -chdir=escenario-1 apply
```

### Extra: cae la región entera (solo 2-3)

```bash
bash scripts/dr/recuperar.sh
```

Ensayado en **19 min** sin cambiar el DNS. En un desastre real se añade `--cambiar-dns`. Al terminar: `bash scripts/dr/volver.sh`.

## Cognito en dos regiones

El user pool se replica en Oregon (réplica de Cognito, junio de 2026). Si la comprobación de salud de Route 53 deja de ver Cognito en Virginia, el inicio de sesión pasa solo a Oregon con los mismos usuarios y contraseñas. Allí no se pueden crear usuarios ni cambiar contraseñas. **No está ensayado.**

## Punto único de fallo

La tarea de **Headscale**: no admite réplicas. En el escenario 1, además, el único **NAT Gateway**.
