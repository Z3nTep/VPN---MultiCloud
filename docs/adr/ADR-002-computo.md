# ADR-002: Cómputo del control plane en ECS Fargate (ARM64)

Estado: aceptada
Fecha: 2026-12-11

## Context

Headscale es un único proceso que mantiene conexiones largas con todos los clientes y necesita poco recurso. El equipo es una persona. En el Learner Lab todo rol de servicio es `LabRole` y la infraestructura se crea y destruye a menudo.

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **ECS Fargate** 0,25 vCPU / 0,5 GB ARM64 | ~6,64 € | OPS, SUS | PERF (techo bajo) | Media |
| EC2 `t4g.micro` | ~6 € + disco | COST | OPS (parches del SO), REL | Media |
| EKS | ~67 € solo el plano de control, más nodos | OPS a gran escala | COST | Alta |
| Lambda | Casi 0 € | COST | No admite las conexiones persistentes de Headscale | No viable |

## Decisión

ECS Fargate con una tarea ARM64. Cuesta casi lo mismo que una EC2 pequeña, no hay sistema operativo que mantener y ECS relanza la tarea sola si falla. EKS no se justifica para un único contenedor.

## Consecuencias

- La tarea no tiene disco propio: la clave Noise y la pre-auth key van en EFS.
- En cada despliegue hay un corte breve, porque se para la tarea vieja antes de arrancar la nueva.
- En cuenta real: roles de ejecución y de tarea separados y de mínimo privilegio (ya lo hace `escenario-2-3`); en el lab ambos son `LabRole`.
