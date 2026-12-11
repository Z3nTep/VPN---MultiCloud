# ADR-003: Entrada con Network Load Balancer y TLS de ACM

Estado: aceptada
Fecha: 2026-12-11

## Context

El cliente de Tailscale se conecta por HTTPS y usa un `Upgrade: tailscale-control-protocol` propio en `/ts2021`. El intermediario debe dejarlo pasar intacto. La tarea de Headscale está en subredes privadas y cambia de IP cuando ECS la relanza.

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **NLB con TLS** (certificado ACM) | ~21,86 € (incluye 2 IPv4 públicas) | REL, PERF | SEC (sin WAF) | Baja |
| ALB (proxy de capa 7) | Similar, ~22 € | SEC (admite WAF) | REL: no está garantizado que reenvíe un `Upgrade` que no sea WebSocket (sin probar) | Media |
| CloudFront o API Gateway | Según tráfico | PERF | REL: pensados para HTTP y WebSocket estándar | Alta |
| IP pública en una EC2 con Let's Encrypt | ~4 € | COST | REL (sin alta disponibilidad), OPS | Media |

## Decisión

NLB en el puerto 443 con certificado de ACM, reenviando TCP al puerto 8080. Termina el TLS sin interpretar HTTP, así que el protocolo de Tailscale llega tal cual. El certificado es gratuito y se renueva solo.

## Consecuencias

- No hay WAF ni reglas de capa 7.
- Con una sola tarea y dos zonas hay que activar el reparto entre zonas: sin él, una de las dos IP del NLB no tiene servidor detrás (comprobado en un simulacro). El tráfico entre zonas se cobra, pero el del control plane es mínimo.
- La espera de baja del NLB se redujo a 30 s para que ECS pueda arrancar la tarea nueva antes.
- El tramo del NLB a la tarea va sin cifrar dentro de la VPC.
- El NLB es uno de los tres costes fijos grandes del control plane, junto al NAT y la RDS.
- En cuenta real: restringir el puerto 8080 de la tarea al Security Group del NLB (hoy admite `0.0.0.0/0`, aunque la tarea no tiene IP pública).
