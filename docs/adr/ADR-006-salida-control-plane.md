# ADR-006: Salida a Internet del control plane: un NAT en el lab, uno por zona en cuenta propia

Estado: aceptada
Fecha: 2026-12-11

## Context

La tarea de Headscale está en subredes privadas y necesita salir a Internet: imágenes públicas, Cognito, SSM, el mapa de relés DERP y los logs. El presupuesto es ajustado.

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **1 NAT Gateway** | ~33,84 € | COST frente a dos, SEC | REL (punto único de fallo) | Baja |
| 2 NAT Gateways (uno por zona) | ~68 € | REL | COST | Baja |
| Tarea en subred pública con IP pública | ~4 € | COST | SEC (tarea expuesta si el Security Group falla) | Media |
| Solo VPC Endpoints | Varios euros por endpoint y zona | SEC | No viable: DERP e imágenes públicas necesitan Internet | Alta |

## Decisión

- **Escenario 1 (lab):** un NAT Gateway en la primera zona. Tarea sin IP pública por la mitad de coste, suficiente para desarrollo y demostración.
- **Escenario 2-3 (cuenta propia):** un NAT por zona (`nat_por_az = true`), porque es de mayor escala y no puede depender de una sola zona.

## Consecuencias

- **En el escenario 1, si cae la zona del NAT el control plane no se recupera solo:** la tarea que ECS levante en la otra zona no tendrá salida a Internet.
- Es el mayor coste fijo del escenario 1.
- En el 2-3, cada zona sale por su NAT: unos 34 € más al mes. Headscale sigue siendo una sola tarea, así que perder su zona supone unos minutos de corte.
- Si hubiera que reducir el presupuesto a la mitad: IP pública en la tarea, restringiendo antes el Security Group.
