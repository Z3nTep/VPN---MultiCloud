# Estimación de Costes de Producción · Capstone VPN (3 Escenarios)

Precios orientativos **On-Demand en AWS (`us-east-1` / `us-west-2`)** y **Oracle Cloud (`eu-frankfurt-1`)**, sobre **730 horas/mes**.

- Importes en **euros**, al tipo de referencia del BCE del 10/12/2026 (1 € = 1,0855 $). AWS publica sus precios en USD.
- **Sin IVA.** Con el 21 % el escenario 1 queda en unos 128 €/mes.

> **Oracle Always Free:** según varias fuentes no oficiales, en 2026 el cupo Ampere A1 pasó de 4 OCPU / 24 GB a **2 OCPU / 12 GB** (confírmalo en la consola, en *Limits*). Incluye 10 TB/mes de salida. Los escenarios proyectados usan esas Ampere. **El Terraform despliega ahora `VM.Standard.E2.1.Micro`** (AMD, 1 GB), también Always Free y con máximo de 2, porque Frankfurt no tenía capacidad Ampere. Su salida a internet es de unos 50 Mbps según usuarios (anuncia 480): vale para la demo, no para producción.

---

## La propuesta: nodos de salida en VPS

Control en AWS y dos VPS **IONOS S+** por ubicación (5 € al mes cada uno, tráfico ilimitado hasta 1 Gbit/s, 10 € de alta). Contexto en [PROPUESTA.md](PROPUESTA.md).

| Coste mensual | 1 · MVP | 2 · Piloto y producción media | 3 · Escala alta |
| :--- | ---: | ---: | ---: |
| Ubicaciones / usuarios / tráfico | 2 / 10–30 / 200 GB | 10 / 150–300 / 2 TB | 100 / 3.000+ / 20 TB |
| Control en AWS (tablas de abajo, sin nodos ni tráfico) | 92 € | 181 € | 248 € |
| Nodos de salida en VPS | 20 € | 100 € | 1.000 € |
| **Total** | **112 €** | **281 €** | **1.248 €** |

El escenario 3 da 100 ubicaciones por menos de lo que cuestan 2 en AWS (1.348 €). Con Aurora a 2 ACU de media serían unos 1.460 €. Donde IONOS no está se usan otros proveedores, con precios algo distintos.

### Una ubicación: VPS frente a hardware propio

| Alternativa (20 TB al mes) | Coste mensual |
| :--- | ---: |
| AWS EC2 (solo el tráfico) | ~1.600 € |
| Servidor propio en colocation: alojamiento 150–280 € + 77 € de amortización | 220–350 € |
| Servidor dedicado alquilado, 10 Gbps | ~650 € |
| Dos VPS IONOS S+ | 10 € |

Estas cuatro cifras usan precios orientativos y un servidor propio supuesto de 4.000 $ a 48 meses (ver [PROPUESTA.md](PROPUESTA.md#de-dónde-salen-los-números)).

---

## Resumen comparativo con los nodos en AWS (demostración)

Lo que costaría el despliegue del proyecto, con los nodos de salida en AWS y OCI. Los tres escenarios son niveles de **carga**; no confundir con las carpetas `escenario-1` y `escenario-2-3` del Terraform.

| Escenario | Usuarios activos | Tráfico mensual total | Coste AWS/mes | Coste OCI/mes | **Total mensual** |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **1. MVP / Uso bajo** | 10–30 | 200 GB (100 GB AWS + 100 GB OCI) | ~106 € | 0 € | **~106 €** |
| **2. Producción media** | 150–300 | 2 TB (1 TB AWS + 1 TB OCI) | ~286 € | 0 € | **~286 €** |
| **3. Escala alta (100×)** | 3.000+ | 20 TB (12 TB AWS + 8 TB OCI) | ~1.348 € | 0 € | **~1.348 €** |

---

## Escenario 1 · MVP / Uso bajo (10–30 usuarios · 200 GB/mes)

Infraestructura actual del Terraform (control plane Multi-AZ + 2 ASG de 1 `t4g.nano` en AWS + Ampere en OCI).

| Componente | Especificación | Coste/mes |
| :--- | :--- | ---: |
| **ECS Fargate (Headscale)** | 0,25 vCPU, 0,5 GB ARM64, 1 tarea 24/7 | 6,64 € |
| **NLB Control Plane** | 1 NLB + 2 IPv4 públicas + NLCU mínimas | 21,86 € |
| **RDS PostgreSQL Multi-AZ** | `db.t3.micro` (primaria + standby) + 20 GB gp2 | 28,45 € |
| **NAT Gateway** | 1 NAT GW + su IPv4 pública + ~5 GB de control | 33,84 € |
| **Exit Nodes AWS (VA + OR)** | 2 × `t4g.nano` + 2 IPv4 públicas + 2 discos EBS de 8 GB | 13,56 € |
| **Salida a Internet AWS** | 100 GB incluidos en la capa gratuita | 0,00 € |
| **EFS + S3/Glacier + Cognito + ACM + SSM** | Menos de 10k MAU en Cognito; ACM y SSM estándar gratis | 0,92 € |
| **Route 53** | 1 hosted zone | 0,46 € |
| **OCI Exit Nodes Frankfurt** | Hasta 2 × `VM.Standard.E2.1.Micro` (AMD, 1 GB) | 0,00 € |
| **TOTAL ESCENARIO 1** | | **~106 €/mes** |

*(Nota 1: sustituyendo el NAT Gateway por IP pública en Fargate, y RDS Multi-AZ por SQLite en EFS, este escenario baja a **~47 €/mes** — clave para la pregunta de defensa "mitad de presupuesto".)*

*(Nota 2 · Por qué `EC2 t4g.nano` y no Fargate en los Exit Nodes: una `t4g.nano` con IPv4 y EBS cuesta **~6,78 €/mes** frente a **~10,00 €/mes** de una tarea Fargate ARM mínima con IP pública; además, Fargate no permite `NET_ADMIN`, `/dev/net/tun` ni `ip_forward`/`iptables` en el kernel para actuar como Exit Node L3.)*

*(Nota 3 · Por qué SSM Parameter Store `SecureString` y no Secrets Manager: Parameter Store estándar es **gratuito** y cifra con KMS, frente a **~0,37 €/mes por secreto** en Secrets Manager. Ahí viven la pre-auth key, la contraseña de la base de datos y el secreto OIDC. La pre-auth key se rota sola en el contenedor de Headscale cada 3 días, con validez de 7.)*

---

## Escenario 2 · Producción media (150–300 usuarios · 2 TB/mes)

Exit Nodes de AWS a `t4g.small` (2 vCPU, 2 GB) y 2 nodos Ampere en OCI Frankfurt.

| Componente | Especificación | Coste/mes |
| :--- | :--- | ---: |
| **Control Plane (ECS + NLB + Aurora Serverless v2 + 2 NAT)** | Base del escenario 1 con un NAT por zona y Aurora al mínimo (2 × 0,5 ACU) en lugar de RDS | 177,18 € |
| **Exit Nodes AWS (VA + OR)** | 2 × `t4g.small` + 2 IPv4 + 2 EBS | 30,49 € |
| **Salida a Internet AWS** | 1 TB (900 GB facturables a ~0,083 €/GB) | 74,62 € |
| **Logs VPC Flow + NLB en S3/Glacier** | ~15 GB/mes | 2,30 € |
| **EFS, Cognito, Route 53** | Consumo mínimo | 1,38 € |
| **OCI Exit Nodes Frankfurt** | 2 × A1.Flex (2 OCPU, 12 GB en total) + 1 TB de salida | 0,00 € |
| **TOTAL ESCENARIO 2** | | **~286 €/mes** *(~269 € con Savings Plan)* |

La carpeta `escenario-2-3` recién desplegada (nodos `t4g.nano` y casi sin tráfico) ronda los **193 €/mes**, incluidos los dos NAT y Aurora al mínimo.

*(Aurora se cobra por potencia usada: cada ACU de más, mantenida todo el mes, son ~81 €. Con las dos instancias al máximo de 4 ACU llegaría a ~646 €/mes solo de base de datos. El precio de ~0,12 $ por ACU y hora viene de fuentes secundarias: confírmalo en la página de AWS.)*

---

## Escenario 3 · Escala alta / 100× usuarios (3.000+ usuarios · 20 TB/mes)

Proyección calculada con RDS; el Terraform del 2-3 usa ahora Aurora, que con una media de 2 ACU por instancia serían ~323 € en lugar de los 108,71 € de la tabla. **No parametrizada en el Terraform** (salvo `aws_exit_instance_type` y los límites de Aurora): 2 `c7g.medium` por región, RDS `db.t4g.medium`, Headscale en una tarea más grande y 2 nodos Ampere en OCI.

**Headscale no admite varias réplicas**: el control plane se escala en vertical. La alta disponibilidad la da ECS relanzando la tarea en otra AZ.

| Componente | Especificación | Coste/mes |
| :--- | :--- | ---: |
| **ECS Fargate + NLB + 2 NAT GW** | 1 tarea de 1 vCPU / 2 GB ARM64 + 2 NAT (uno por AZ) + NLB | 115,68 € |
| **RDS PostgreSQL Multi-AZ** | `db.t4g.medium` + 100 GB | 108,71 € |
| **Exit Nodes AWS (VA + OR)** | 4 × `c7g.medium` + 4 IPv4 + 4 EBS | 113,46 € |
| **Salida a Internet AWS** | 12 TB (primer tramo, como cota superior) | 986,64 € |
| **Observabilidad + S3/Glacier + Cognito + Route 53** | CloudWatch, Flow Logs, S3 | 23,49 € |
| **OCI Exit Nodes Frankfurt** | 2 × A1.Flex + 8 TB de salida | 0,00 € |
| **TOTAL ESCENARIO 3** | | **~1.348 €/mes** *(~1.212 € con compromisos)* |

---

## Escenario DR · Backup & Restore Multi-Región (`us-east-1` ➔ `us-west-2`)

Cobertura ante la caída total de `us-east-1` en el escenario 2-3: copias en `us-west-2` y Control Plane creado con Terraform solo al recuperar ([DR.md](DR.md)).

| Componente adicional | Especificación | Coste adicional/mes |
| :--- | :--- | ---: |
| **AWS Backup de Aurora** | Copia cada hora en dos regiones, 2 días de retención (pocos GB) | < 1 € |
| **Clave de identidad en SSM** | Parámetro estándar en `us-west-2` | 0,00 € |
| **Réplica de Cognito** | 0,0045 $ por usuario activo al mes | 1,24 € (300) · 12,44 € (3.000) |
| **Claves KMS de la réplica** | Una en cada región, 1 $ al mes cada una | 1,84 € |
| **Comprobación de salud de Route 53** | HTTPS, tomada como destino externo (caso más caro: 2,75 $) | 2,53 € |
| **TOTAL ADICIONAL DR** | Escenario 2 · escenario 3 | **6,61 € · 17,81 €/mes** |

Con la recuperación incluida, el escenario 2 queda en **~293 €** y el 3 en **~1.366 €** (~1.580 € con Aurora).

Con la recuperación encendida (ensayo o desastre) se añaden unos 0,20 € por hora.

*(Un **Warm Standby** completo, siempre encendido en `us-west-2`, rondaría el doble del control plane actual.)*

---

## Palancas de ahorro para la defensa

1. **Mitad de presupuesto (~47 €/mes en el escenario 1):**
   - Eliminar el **NAT Gateway** (~30 €/mes netos): tarea Headscale en subred pública con Security Group estricto (los VPC Endpoints no bastan: DERP e imágenes públicas necesitan Internet).
   - Pasar de **RDS Multi-AZ** a **SQLite sobre EFS** (~28 €/mes): Headscale recomienda SQLite.
2. **Escala 100×:**
   - **~73 %** del coste es la salida a Internet de AWS, no el cómputo.
   - Llevar el tráfico europeo a las Ampere de OCI (10 TB/mes gratis) ahorra cientos de euros.
