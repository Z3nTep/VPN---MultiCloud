# Capstone VPN: propuesta de infraestructura

**Para quién:** un proveedor de VPN con presencia mundial (empresa de ejemplo) que mantiene hardware en centros de datos de muchos países.

**Qué se propone:** en las ubicaciones de poca demanda y en las aperturas nuevas, sustituir el hardware propio por **VPS con tráfico incluido**. El control y la automatización están en **AWS**, definidos con Terraform. Los grandes hubs se mantienen como están.

> **La demo usa solo AWS y Oracle Cloud.** Sus nodos de salida enseñan el funcionamiento; en la propuesta, los nodos van en VPS baratos. IONOS es el ejemplo de precio: no se despliega en la demo.

## El problema

| Abrir y mantener una ubicación | Servidor propio en un CPD | VPS |
| :--- | :--- | :--- |
| Inversión inicial | Compra del servidor, unos 3.700 € | 10 € de alta por nodo |
| Puesta en marcha | Envío, aduanas y montaje: semanas | Panel o API: minutos |
| Cuota mensual | Alojamiento 150–280 € más amortización | 5 € por nodo |
| Avería | Manos remotas, hasta 230 € la hora | Se destruye y se crea otro |
| Cierre | Retirar o dar por perdido el equipo | Cancelar a fin de mes |

## Alternativas (por ubicación, 20 TB al mes)

| Alternativa | Coste mensual | Uso propuesto |
| :--- | :--- | :--- |
| AWS EC2 | ~1.600 € solo en tráfico | Descartada |
| Servidor propio en colocation (1 Gbps) | 220–350 € | Hubs |
| Servidor dedicado alquilado (10 Gbps) | ~650 € | Demanda media |
| **Dos VPS IONOS S+** (1 Gbit/s) | **10 €** | Baja demanda, aperturas y picos |

Regla de partida, a validar en el piloto: una ubicación con picos sostenidos de más de 500 Mbps no va a VPS.

## Proveedor de referencia

**IONOS VPS S+:** 5 € al mes sin IVA, 10 € de alta, baja mensual, 1 vCore, 2 GB de RAM, 60 GB NVMe, **tráfico ilimitado hasta 1 Gbit/s** y 30 días de prueba ([ionos.es/servidores/vps](https://www.ionos.es/servidores/vps)).

Donde IONOS no tiene centro de datos (su página de EE. UU. cita EE. UU., Reino Unido, Alemania y España) se usan otros, como OVHcloud, Hetzner u Oracle Cloud.

## Ahorro

| Ubicaciones de baja demanda | 10 | 50 | 100 |
| :--- | ---: | ---: | ---: |
| Un servidor propio por ubicación, al mes | 2.200–3.500 € | 11.000–17.500 € | 22.000–35.000 € |
| Dos VPS por ubicación, al mes | 100 € | 500 € | 1.000 € |
| Ahorro al año | 25.000–41.000 € | 126.000–204.000 € | 252.000–408.000 € |

Solo coste de los nodos. El detalle y el plano de control están en [COSTES.md](COSTES.md).

## Cómo se da de alta una ubicación

1. Contratar el VPS (Debian o Ubuntu).
2. Ejecutar [`scripts/exit-node.sh`](../scripts/exit-node.sh): instala Tailscale y registra el nodo como salida ([DESPLIEGUE.md](DESPLIEGUE.md#añadir-un-nodo-de-salida-en-otro-vps)).

## Piloto que se propone

Tres meses en 10 ubicaciones, con dos VPS cada una. Se sigue adelante si:

| Medida | Umbral |
| :--- | :--- |
| Velocidad sostenida por nodo | 300 Mbps o más |
| Disponibilidad por ubicación | 99,9 % o más |
| Proveedor | Ninguna suspensión y condiciones de VPN aceptadas por escrito |
| Coste | Menos de 300 € al mes, control incluido |

## Riesgos que mide el piloto

| Riesgo | Mitigación |
| :--- | :--- |
| Límites de uso aceptable | Acuerdo por volumen y reparto entre nodos |
| IPs de hosting bloqueadas por algunos servicios | Medirlo antes de ampliar |
| Condiciones sobre VPN y quejas de abuso | Revisión legal y proveedor de reserva |
| Rendimiento compartido | Prueba de carga |
| Pocos países por proveedor | Combinar proveedores y ubicaciones virtuales |
| Headscale no admite réplicas | Repartir usuarios entre varios controles |

## Qué está probado y qué no

| Probado en la demo | Pendiente en la demo | Fuera de la demo (lo mediría el piloto) |
| :--- | :--- | :--- |
| Control en AWS y nodos de salida en AWS | Nodos de Oracle (Frankfurt): sin crear, no hay capacidad | `exit-node.sh` en IONOS u otro VPS |
| Conexión desde un móvil (Learner Lab) | | Velocidad real de un VPS |
| Fallos provocados y recuperación en otra región | | Reposición de un nodo VPS caído |

## De dónde salen los números

- Cambio: 1 € = 1,0855 $. Sin IVA. Consultados en diciembre de 2026.
- IONOS: página española de VPS. AWS: salida a internet a 0,09 $/GB (0,085 $ a partir de 10 TB), según fuentes secundarias.
- Colocation (160–300 $ por 1U con 1 Gbps), manos remotas (hasta 250 $/h) y dedicado de 10 Gbps (~700 $): listados orientativos de proveedores, no presupuestos.
- **Supuesto propio:** servidor de 4.000 $ amortizado en 48 meses.
