# Arquitectura de Capstone VPN

El control está en AWS y los nodos de salida, en VPS ([PROPUESTA.md](PROPUESTA.md)). **La demo se limita a AWS y Oracle**; IONOS y otros VPS aparecen como ejemplo y no se despliegan (el alta se haría con `scripts/exit-node.sh`). En el código, el proyecto aparece como Z3nVPN.

```mermaid
flowchart LR
  subgraph Entry["🌐 Acceso & DNS Multicloud"]
    User(["👤 Usuario Final\nElige: Virginia, Oregon, Frankfurt"])
    CF["🟠 Cloudflare DNS\ndominio.com (delega NS)"]
    R53["🔷 AWS Route 53\nvpn.aws.dominio.com"]
    User --> CF --> R53
  end

  subgraph AWS["☁️ AWS · Simulación Landing Zone (IAM LL-1 / LL-2 / LP)"]
    subgraph LL1["🔐 IAM LL-1 · Shared & Identidad"]
      Cognito["AWS Cognito\nOIDC (solo alta por admin)"]
      ACM["AWS ACM\nTLS vpn.aws.*"]
    end

    subgraph LL2["🛡️ IAM LL-2 · Seguridad & Auditoría"]
      CW["CloudWatch + Budgets\nPanel multirregión"]
      S3["S3 ➔ Glacier (30d)\nFlow Logs + NLB Logs\ncreado con CloudFormation"]
    end

    subgraph LP["⚙️ IAM LP · Producción"]
      subgraph CP["🧭 Control Plane · Virginia (us-east-1)"]
        NLB["NLB (TLS:443)\nCross-zone · /ts2021"]
        Headscale["ECS Fargate: Headscale\n1 tarea ARM64"]
        RDS[("RDS PostgreSQL Multi-AZ\ncifrada, SSL")]
        EFS["EFS\nClave Noise"]
        SSM["SSM Parameter Store\npre-auth key, pass BBDD, secreto OIDC"]
        NAT["NAT Gateway, uno por zona"]
        NLB --> Headscale
        Headscale --> RDS
        Headscale --> EFS
        Headscale <-->|"lee secretos, publica clave"| SSM
        Headscale -->|"salida a internet"| NAT
      end

      subgraph VA["🇺🇸 Virginia (us-east-1) · demostración"]
        ASG_VA["Exit Node Virginia\nASG Multi-AZ (1 × ARM)"]
      end

      subgraph OR["🇺🇸 Oregon (us-west-2) · demostración"]
        ASG_OR["Exit Node Oregon\nASG Multi-AZ (1 × ARM)"]
      end
    end
  end

  subgraph OCI["☁️ Oracle Cloud · eu-frankfurt-1"]
    EN_FR["🇩🇪 Exit Nodes Frankfurt (0–2)\nE2.1.Micro 1 GB · Always Free"]
  end

  subgraph FUT["🧩 Ejemplo, fuera de la demo"]
    EN_EXT["Exit Nodes en VPS\n(IONOS, OVHcloud, Hetzner, ...)"]
    MON["Agente de monitorización\nen nodos fuera de AWS"]
  end

  R53 --> NLB
  User <--> Cognito
  Headscale <--> Cognito
  NLB -.-> S3
  Headscale -.-> CW
  ASG_VA -.-> S3
  ASG_OR -.-> S3
  SSM -. "pre-auth key" .-> ASG_VA
  SSM -. "pre-auth key" .-> ASG_OR
  SSM -. "con usuario IAM de solo lectura" .-> EN_FR
  MON -. "futuro" .-> CW

  User == "Túnel WireGuard" ==> ASG_VA
  User == "Túnel WireGuard" ==> ASG_OR
  User == "Túnel WireGuard" ==> EN_FR
  User -. "futuro" .-> EN_EXT
```

Las razones de cada decisión están en el [registro de ADR](adr/README.md).

## Qué despliega cada carpeta

| | `escenario-1` | `escenario-2-3` |
| :--- | :--- | :--- |
| Cuenta prevista | AWS Academy Learner Lab | Cuenta AWS propia |
| Roles IAM | `LabRole` / `LabInstanceProfile` (`usar_labrole`) | Propios, de mínimo privilegio |
| Exit nodes | Virginia y Oregon | Virginia, Oregon y Frankfurt (OCI) |
| Grupos IAM LL-1 / LL-2 / LP | No | Sí |
| AWS Budgets | No (restringido en el lab) | Si se define `budget_alert_email` |
| Dirección de la VPN | `vpn-1.<dominio>` | `vpn.aws.<dominio>` |

## Estructura del código

```
modules/
  plataforma/          Lo común a los dos escenarios
  dns-delegation/      Cloudflare -> Route 53
  aws-shared/          ACM, Cognito, bucket de logs
  aws-control-plane/   VPC, NLB, ECS Headscale, RDS, EFS, secretos
  aws-regional-exit/   VPC y ASG de un exit node AWS
  aws-observability/   Panel y presupuesto
  aws-iam-accounts/    Simulación LL-1 / LL-2 / LP
  oci-exit-node/       Nodos de OCI y su usuario IAM de solo lectura
  plantillas/          Envoltorio user-data que lanza scripts/exit-node.sh
escenario-1/           Configuración del escenario 1
escenario-2-3/         Configuración del escenario 2-3
scripts/               exit-node.sh (nodos y VPS), headscale/, despliegue y migración
```

## Decisiones de funcionamiento

- **Registro de nodos:** Headscale genera una pre-auth key (7 días, rotada cada 3) y la publica en SSM. Cada nodo la lee con el AWS CLI al arrancar y reintenta hasta registrarse.
- **Rutas de exit node:** la política de Headscale aprueba solas las del usuario `exit-nodes`.
- **Aislamiento:** los clientes solo pueden salir a Internet a través de un exit node (`autogroup:internet`). No llegan a otros clientes ni a los servicios de los nodos.
- **Usuarios:** Cognito no permite autorregistro. Las altas las hace el administrador; en el producto final las haría el backend tras el pago.
- **Sesión:** caduca a las 24 horas (`oidc.expiry`), así que una baja en Cognito se aplica como mucho en un día.
- **Base de datos:** el escenario 1 usa RDS PostgreSQL Multi-AZ; el 2-3, Aurora Serverless v2, que escala sola ([ADR 4](adr/ADR-004-base-de-datos.md)). El esquema de arriba muestra la del 1.
- **Alta disponibilidad:** NLB, ECS, la base de datos y EFS usan dos zonas y el NLB reparte entre ellas. En el escenario 2-3 hay un NAT Gateway por zona; en el 1, uno solo ([ADR 6](adr/ADR-006-salida-control-plane.md)).
- **Secretos:** la contraseña de la base de datos la genera Terraform. Ella y el secreto OIDC llegan al contenedor desde SSM, no en la definición de tarea. Siguen en el estado de Terraform.
