# DR: recuperación ante desastres

## Qué significa

**DR** (*Disaster Recovery*) es el plan para volver a dar servicio cuando falla algo que la alta disponibilidad no cubre: **una región entera** de AWS, o la pérdida de los datos.

- **Alta disponibilidad:** aguantar que falle una pieza o una zona, sin hacer nada.
- **DR:** reconstruir en otro sitio cuando ha caído todo lo anterior.

Se mide con **RTO** (cuánto tardo en volver) y **RPO** (cuántos datos pierdo). Explicados en [REQUISITOS.md](REQUISITOS.md#glosario).

## Estrategias posibles

| Estrategia | Qué hay en la otra región a diario | RTO | Coste |
| :--- | :--- | :--- | :--- |
| **Copia y restauración** (elegida) | Solo las copias | Decenas de minutos | Céntimos |
| *Pilot light* | La base de datos replicando | Unos 10 min | Bajo |
| *Warm standby* | Todo, en pequeño y encendido | Minutos | Medio |
| *Multi-site* activo-activo | Todo, a tamaño completo | Casi cero | El doble |

Se eligió **copia y restauración** por presupuesto. Si Headscale cae, las conexiones ya establecidas siguen funcionando, así que tardar unos minutos es asumible.

## Cómo está montado

```mermaid
flowchart LR
  subgraph E1["us-east-1 · principal"]
    H["Headscale"] --> A[("Aurora")]
    A --> V1["Copia cada hora<br/>(AWS Backup)"]
    H -->|"clave de identidad"| K1["SSM"]
  end
  subgraph W2["us-west-2 · recuperación"]
    V2["Copia duplicada"]
    K2["Clave de identidad (SSM)"]
    N["Headscale + Aurora<br/>se crean solo al recuperar"]
  end
  V1 --> V2
  H --> K2
  V2 -.-> N
  K2 -.-> N
```

| Qué se protege | Cómo | Cada cuánto |
| :--- | :--- | :--- |
| Usuarios, equipos y rutas | AWS Backup copia Aurora y duplica en `us-west-2`; se guardan 2 días | Cada hora |
| Clave de identidad del servidor | Headscale la copia a SSM en `us-west-2` | Al arrancar |
| Usuarios y contraseñas de Cognito | Réplica del user pool en `us-west-2`; si la comprobación de salud de Route 53 falla, el inicio de sesión pasa allí solo | Casi en tiempo real |
| Infraestructura | Es código: [`escenario-dr/`](../escenario-dr/main.tf) | No aplica |

La **clave de identidad** es lo que permite que los equipos reconozcan al servidor recuperado como el mismo, sin repetir el alta.

Solo está en el escenario 2-3 (`dr_activo = true`).

## Cómo se usa

Desde WSL, con credenciales de AWS, en la raíz del proyecto.

**Ensayo** (no toca el DNS ni el servicio principal):

```bash
bash scripts/dr/recuperar.sh
```

```bash
bash scripts/dr/volver.sh --solo-borrar
```

**Desastre real** (además dirige `vpn.aws.<dominio>` a `us-west-2`):

```bash
bash scripts/dr/recuperar.sh --cambiar-dns
```

Cuando `us-east-1` vuelva:

```bash
bash scripts/dr/volver.sh
```

## Resultado del ensayo

Hecho el 11 de diciembre de 2026, sin cambiar el DNS.

| Qué se midió | Resultado |
| :--- | :--- |
| Tiempo desde que se lanza la recuperación hasta que Headscale responde en `us-west-2` | **19 min** (objetivo: 60 min) |
| Antigüedad de la copia usada | Unos 13 min: se habría perdido lo cambiado en ese tiempo (objetivo: 1 h) |
| Clave de identidad del servidor | **Igual** que en `us-east-1` |
| Datos recuperados | 1 usuario y 2 equipos, los mismos que en `us-east-1` |

No se probó el cambio de DNS ni la reconexión de un equipo contra el servidor recuperado. Con el cambio de DNS, el tiempo real sería mayor.

## Lo que este plan NO cubre

| Limitación | Consecuencia |
| :--- | :--- |
| Cognito en `us-west-2` es una réplica | Se puede iniciar sesión, pero no crear usuarios ni cambiar contraseñas hasta que vuelva `us-east-1`. **El cambio de región de Cognito no está ensayado** |
| El nodo de Virginia está en la región caída | Hay que salir por Oregon |
| Los nodos leen su clave de alta en `us-east-1` | El de Oregon sigue conectado, pero si hubiera que reponerlo no podría registrarse |
| El estado de Terraform está en tu ordenador | Si se pierde el ordenador, no se puede ejecutar el plan tal cual |
| Lo escrito en `us-west-2` durante el desastre | No vuelve a `us-east-1` |
| El cambio de DNS en un desastre real | **No ensayado:** el ensayo pregunta directamente al balanceador |
| Escenario 1 (lab) | No tiene DR |

## Coste

Las copias, menos de 1 € al mes. La réplica de Cognito, sus claves KMS y la comprobación de salud, entre 6 y 17 € según los usuarios ([COSTES.md](COSTES.md)). Con la recuperación encendida, unos 0,20 € por hora: borrarla al terminar.
