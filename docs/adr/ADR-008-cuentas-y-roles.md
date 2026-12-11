# ADR-008: Dos vías de despliegue y cuentas simuladas con IAM

Estado: aceptada
Fecha: 2026-12-11

## Context

El enunciado pide arquitectura multicuenta (LL-1, LL-2, LP). El Learner Lab no permite crear usuarios, roles ni organizaciones: todo servicio usa `LabRole`. La demostración completa se hará en una cuenta personal.

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **Un código con dos configuraciones** (lab y cuenta propia) | 0 € extra | OPS, COST | SEC en el lab (rol único) | Media |
| Solo Learner Lab | 0 € | COST | SEC; sin OCI ni IAM propio | Baja |
| AWS Organizations con tres cuentas reales | Recursos repetidos por cuenta | SEC | COST, OPS; imposible en el lab | Alta |

## Decisión

Un módulo común (`modules/plataforma`) con dos configuraciones. En el lab se usa `LabRole`; en la cuenta propia se crean roles de mínimo privilegio y grupos IAM que simulan LL-1, LL-2 y LP.

## Consecuencias

- **La separación es simulada:** todo vive en una cuenta, así que no hay aislamiento real de límites, facturación ni radio de impacto.
- En el lab, un componente comprometido tiene todos los permisos de `LabRole`.
- Solo en cuenta real: roles propios, AWS Budgets, grupos IAM y los nodos de OCI.
- Con presupuesto y tiempo: cuentas separadas con Organizations y SCP.
