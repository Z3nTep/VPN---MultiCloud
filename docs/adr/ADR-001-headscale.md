# ADR-001: Plano de control de la VPN con Headscale autogestionado

Estado: aceptada
Fecha: 2026-12-11

## Context

Z3nVPN es un servicio VPN de pago: los clientes eligen país de salida y el negocio controla las altas. Previsión de 10–30 usuarios al principio y 150–300 en producción media. Los nodos de salida están en AWS (Virginia, Oregon) y OCI (Frankfurt). Restricciones: Learner Lab (solo `LabRole`, unos 100 USD de créditos).

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **Headscale en ECS** (con NLB, RDS y NAT) | ~88 € fijos, usuarios ilimitados | COST (a escala), SEC (control de los datos) | OPS | Alta |
| Tailscale SaaS, plan Standard (8 USD/usuario) | ~74 € con 10 usuarios · ~221 € con 30 | OPS, REL | COST (crece por usuario) | Baja |
| AWS Client VPN | ~67 € por asociación + 0,05 USD por hora conectada | REL, OPS | COST; no cubre OCI | Media |
| WireGuard manual en una EC2 `t4g.small` | ~14 € | COST | OPS, SEC (claves a mano) | Media |

Precios de Tailscale y Client VPN: orientativos, revisar en sus páginas antes de la defensa.

## Decisión

Usamos Headscale. Mantiene el cliente oficial de Tailscale y la red WireGuard, permite nodos de salida en cualquier nube y se integra con Cognito por OIDC. El coste no depende del número de usuarios: frente a Tailscale Standard compensa a partir de unos 12 usuarios.

## Consecuencias

- Operamos nosotros las actualizaciones, la base de datos y la disponibilidad.
- Headscale no admite varias réplicas: hay una sola tarea y se escala en vertical. Si cae, las conexiones ya establecidas siguen un tiempo, pero no hay altas ni cambios hasta que ECS la relanza.
- Dependemos de un proyecto comunitario: fijamos la versión (0.23.0) y probamos antes de actualizar.
- En cuenta real: alarmas sobre `/health` y un procedimiento de actualización con copia previa de la base de datos.
