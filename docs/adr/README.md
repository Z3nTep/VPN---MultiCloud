# Registro de decisiones de arquitectura (ADR)

| ADR | Decisión | Estado |
| :--- | :--- | :--- |
| [001](ADR-001-headscale.md) | Headscale autogestionado | aceptada |
| [002](ADR-002-computo.md) | ECS Fargate ARM64 para el control plane | aceptada |
| [003](ADR-003-entrada.md) | NLB con TLS de ACM | aceptada |
| [004](ADR-004-base-de-datos.md) | RDS Multi-AZ en el lab, Aurora Serverless v2 en cuenta propia | aceptada |
| [005](ADR-005-nodos-de-salida.md) | Nodos de salida en VPS (AWS y OCI, solo demostración) | aceptada |
| [006](ADR-006-salida-control-plane.md) | NAT Gateway: uno en el lab, uno por zona en cuenta propia | aceptada |
| [007](ADR-007-identidad-y-aislamiento.md) | Cognito, sesión de 24 h y aislamiento | aceptada |
| [008](ADR-008-cuentas-y-roles.md) | Dos vías de despliegue y cuentas simuladas | aceptada |

El SLA, el RTO/RPO, el presupuesto y los datos están en [REQUISITOS.md](../REQUISITOS.md).

Los importes salen de [COSTES.md](../COSTES.md) (euros, sin IVA) o son estimaciones orientativas.
