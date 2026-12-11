# Qué funciona en el Learner Lab y qué necesita una cuenta propia

| Parte | Learner Lab (`escenario-1`) | Cuenta propia (`escenario-2-3`) |
| :--- | :--- | :--- |
| Delegación DNS Cloudflare → Route 53 | ✅ Probado | ✅ Probado |
| Certificado TLS (ACM) y NLB | ✅ Probado | ✅ Probado |
| Cognito | ✅ Probado | ✅ Probado |
| Headscale en ECS Fargate y EFS | ✅ Probado | ✅ Probado |
| Base de datos | ✅ RDS PostgreSQL Multi-AZ | ✅ Aurora Serverless v2 (no se ha probado en el lab) |
| Nodos de salida en Virginia y Oregon | ✅ Probado | ✅ Probado |
| Conexión real desde un móvil | ✅ Probado | ⚠️ Pendiente |
| Nodos de Frankfurt (OCI) | ➖ No incluido | ⚠️ Sin crear: Oracle no tiene capacidad |
| NAT | 1 | 2, uno por zona |
| Panel de CloudWatch | ✅ Se crea | ✅ Probado |
| Alarmas por correo | ➖ No configuradas | ✅ Probado (hay que confirmar los correos) |
| AWS Budgets | ❌ Restringido | ✅ Probado |
| Roles IAM propios de mínimo privilegio | ❌ Se usa `LabRole` | ✅ |
| Usuarios y grupos IAM LL-1, LL-2 y LP | ❌ | ✅ (simulan las cuentas) |
| Usuario IAM para nodos fuera de AWS | ❌ | ✅ |
| Recuperación ante desastres ([DR.md](DR.md)) | ❌ No incluida | ✅ Ensayada (19 min, sin cambiar el DNS) |
| CI/CD ([CICD.md](CICD.md)) | Las comprobaciones valen para los dos | Despliegue pensado para cuenta propia |

## Solo funcionaría en una cuenta real (y aquí está simulado o no está)

- **Multicuenta de verdad:** LL-1, LL-2 y LP serían tres cuentas de AWS Organizations. Aquí son grupos IAM dentro de una sola cuenta.
- **CloudTrail de organización** y políticas SCP propias.
- **Alta de usuarios tras el pago:** necesita un backend que no existe.

## Diferencias que obligaron a cambiar el código

| Lo que prohíbe el lab | Cómo se resolvió |
| :--- | :--- |
| Crear roles IAM | Variable `usar_labrole` |
| Leer el *Object Lock* de S3 | El bucket de logs se crea con CloudFormation |
| *Instance refresh* del Auto Scaling | El grupo se sustituye al cambiar la plantilla |
| Enhanced Monitoring en RDS | Desactivado |

Detalle de cada incidencia en [FALLOS.md](FALLOS.md).

## Para recordar en el lab

- Las credenciales caducan con la sesión.
- El NAT, el balanceador y la base de datos **siguen gastando créditos** aunque cierres el lab: haz `destroy`.
