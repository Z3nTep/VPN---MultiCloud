# ADR-007: Identidad con Cognito, sesión de 24 horas y clientes aislados

Estado: aceptada
Fecha: 2026-12-11

## Context

Los clientes pagan por el servicio: las altas y bajas las controla el administrador (en el producto final, el backend de pagos). Un cliente no debe llegar a los equipos de otro. No hay frontend que renueve la sesión por el usuario.

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **Cognito (OIDC) + caducidad de 24 h** | 0 € en la capa gratuita | SEC, OPS | Experiencia de usuario (login diario) | Baja |
| Cognito + caducidad por defecto (180 días) | 0 € | Experiencia de usuario | SEC: una baja tarda meses en aplicarse | Baja |
| Pre-auth keys repartidas a mano | 0 € | Simplicidad | SEC, OPS (sin identidad por persona) | Baja |
| Proveedor externo (Google, Okta) | 0 € o por usuario | SEC | El negocio no controla las altas | Media |

## Decisión

Cognito sin autorregistro como único proveedor de identidad, con caducidad de sesión de 24 horas. La política de Headscale solo permite a los clientes ir a direcciones públicas de Internet (`autogroup:internet`); `tag:exit-node:0` hace visibles los nodos de salida sin abrir ningún servicio en ellos. La alternativa de permitir todo (`*:*`) se descarta porque dejaría a unos clientes llegar a otros.

## Consecuencias

- Una baja en Cognito se aplica como mucho en 24 horas, no al instante.
- El cliente debe volver a iniciar sesión cada día; la conexión se corta al caducar. Un frontend lo evitaría, pero queda fuera del alcance.
- Los nodos de salida no caducan: se registran con pre-auth key.
- Los clientes no pueden usar la VPN para compartir recursos entre sus propios dispositivos.
- Comportamiento comprobado en el código de Headscale 0.23.0, **no probado en vivo**.
- En cuenta real: expulsión inmediata con `headscale nodes expire` (requiere activar ECS Exec) y MFA en Cognito.
