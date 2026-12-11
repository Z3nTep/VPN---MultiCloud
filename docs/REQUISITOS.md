# Documento de requisitos de Capstone VPN

**Qué es este documento:** lo que el servicio **tiene que cumplir**. No es el de costes: [COSTES.md](COSTES.md) calcula **lo que cuesta** la solución; aquí se fija, entre otras cosas, **cuánto se está dispuesto a gastar**.

## Glosario

| Sigla | Significa | En una frase | Ejemplo |
| :--- | :--- | :--- | :--- |
| **SLA** | *Service Level Agreement*, acuerdo de nivel de servicio | La disponibilidad que se **promete al cliente** | 99,5 % al mes = como mucho 3 h 39 min caído |
| **SLO** | *Service Level Objective* | El objetivo interno, normalmente más exigente que el SLA | Apuntar al 99,9 % para cumplir un 99,5 % |
| **RTO** | *Recovery Time Objective*, tiempo de recuperación | **Cuánto se tarda como máximo en volver a funcionar** tras un fallo | RTO 15 min: en 15 min vuelve a estar en pie |
| **RPO** | *Recovery Point Objective*, punto de recuperación | **Cuántos datos se pueden perder como máximo**, medido en tiempo | RPO 1 h: se pierde, como mucho, lo de la última hora |
| **DR** | *Disaster Recovery*, recuperación ante desastres | Cómo se recupera el servicio si cae algo muy grande | Ver [DR.md](DR.md) |

RTO mira hacia delante (cuánto estaré parado); RPO mira hacia atrás (hasta dónde retrocedo).

## Cliente y producto

El **cliente** es un proveedor de VPN con presencia mundial (empresa de ejemplo) que mantiene hardware en centros de datos de muchos países y quiere reducir el coste, la logística y el mantenimiento de cada ubicación. El **producto** es una plataforma con el control en AWS y nodos de salida en VPS baratos ([PROPUESTA.md](PROPUESTA.md)).

| Escala | Ubicaciones en VPS | Usuarios activos | Tráfico al mes |
| :--- | :--- | :--- | :--- |
| 1 · MVP | 2 | 10–30 | 200 GB |
| 2 · Piloto y producción media | 10 | 150–300 | 2 TB |
| 3 · Escala alta | 100 | 3.000 o más | 20 TB |

## Requisitos funcionales

| # | El servicio debe… | Cómo se cumple |
| :--- | :--- | :--- |
| F1 | Permitir entrar con correo y contraseña | Cognito |
| F2 | Crear cuentas solo el administrador (más adelante, tras el pago) | Autorregistro desactivado |
| F3 | Dejar elegir ubicación de salida (en la demo: Virginia, Oregon o Frankfurt) | Nodos de salida por ubicación |
| F4 | Funcionar en móvil y ordenador | Cliente oficial de Tailscale |
| F5 | Impedir que un cliente vea a otro | Política de Headscale |
| F6 | Pedir de nuevo la contraseña cada 24 h | `oidc.expiry` |
| F7 | Seguir dando salida si muere un nodo | Dos VPS por ubicación (en la demo, Auto Scaling) |
| F8 | Abrir una ubicación sin comprar ni enviar hardware | VPS y `scripts/exit-node.sh` (fuera de la demo, que usa AWS y Oracle) |

## Disponibilidad (SLA)

| Servicio | SLA prometido | Caída máxima al mes | Por qué |
| :--- | :--- | :--- | :--- |
| Navegar por **alguno** de los países | 99,9 % | 43 min | Hay tres ubicaciones independientes |
| Iniciar sesión o dar de alta un equipo | 99,5 % | 3 h 39 min | Headscale es una sola tarea y no admite réplicas |

Las conexiones ya establecidas **siguen funcionando** aunque Headscale se pare (comprobado en el lab).

## Recuperación (RTO y RPO)

| Fallo | RTO objetivo | RPO objetivo | Medido |
| :--- | :--- | :--- | :--- |
| Se para Headscale | 5 min | 0 | 3 min 29 s |
| Falla la base de datos principal | 2 min | 0 | 14 s con RDS (lab). Con Aurora, sin medir |
| Muere un nodo de salida | 5 min | no aplica | 4 min 32 s |
| Despliegue defectuoso | 5 min | 0 | 1 min 51 s |
| Cae una zona de disponibilidad | 10 min | 0 | Sin ensayar |
| Borrado o corrupción de datos | 1 h | 5 min | Sin ensayar |
| Cae la región `us-east-1` entera | 60 min | 1 h | 19 min en el ensayo, sin cambiar el DNS ([DR.md](DR.md#resultado-del-ensayo)) |

Cómo se provoca cada uno: [SIMULACROS.md](SIMULACROS.md).

## Presupuesto

| Entorno | Máximo | Control |
| :--- | :--- | :--- |
| Learner Lab | Los créditos del laboratorio | Destruir al terminar cada sesión |
| Cuenta propia (demo) | 100 $ al mes | Aviso por correo al 80 % |
| Producción media o piloto (10 ubicaciones) | 300 € al mes | Estimado: ~281 € con nodos en VPS ([COSTES.md](COSTES.md)) |

La demo encendida todo el mes cuesta ~193 €, **más que su presupuesto**: está pensada para destruirse entre pruebas.

## Datos

| Dato | Dónde se guarda | Protección | Cuánto se conserva |
| :--- | :--- | :--- | :--- |
| Correo y contraseña | Cognito | La contraseña la gestiona AWS; nadie la ve | Hasta dar de baja al usuario |
| Equipos, rutas y claves públicas | Base de datos (RDS o Aurora) | Cifrada, SSL, sin acceso desde internet | Copias automáticas de 1 día (en producción, 7 o más) |
| Clave de identidad del servidor | EFS | Cifrado | Mientras exista el servicio |
| Contraseñas internas | SSM Parameter Store | `SecureString` | Mientras exista el servicio |
| Registros de red (direcciones IP) | S3 y Glacier | Bucket privado | 30 días en S3, borrado al año |
| Logs de las aplicaciones | CloudWatch | Acceso por IAM | 14 días |

**Privacidad (RGPD):** las direcciones IP son datos personales. No se guarda el contenido de la navegación, pero los *Flow Logs* de los nodos de salida registran a qué direcciones se conecta cada nodo. Un producto real debería revisar si los necesita y situar los datos en una región europea.

## Restricciones

- El Learner Lab solo permite `us-east-1` y `us-west-2` y no deja crear roles IAM ([LAB-VS-CUENTA.md](LAB-VS-CUENTA.md)).
- Todo se despliega con Terraform.
- Presupuesto ajustado: se prefieren servicios gestionados pequeños.
