# ADR-005: Nodos de salida en VPS con tráfico incluido

Estado: aceptada
Fecha: 2026-12-11

## Context

Cada nodo de salida enruta el tráfico de Internet de los usuarios: necesita `ip_forward`, `/dev/net/tun` y reglas de red. No guarda estado. El coste dominante es el tráfico: en AWS, ~73 % del escenario 3. El producto necesita muchas ubicaciones, la mayoría con poca demanda ([PROPUESTA.md](../PROPUESTA.md)).

## Alternativas consideradas

Por ubicación, con 20 TB al mes:

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **Dos VPS con tráfico incluido** (IONOS S+) | 10 € | COST | REL (no se reponen solos), OPS | Media |
| EC2 `t4g.nano` en ASG | ~6,78 € por nodo + ~1.600 € de tráfico | REL (se repone sola), OPS | COST (tráfico) | Baja |
| Servidor propio en colocation | 220–350 € | PERF | COST, OPS (logística y hardware) | Alta |
| Dedicado alquilado 10 Gbps | ~650 € | PERF | COST con poca demanda | Media |
| Fargate | ~10 € por nodo + tráfico | OPS | No permite `NET_ADMIN` ni `/dev/net/tun` | No viable |

## Decisión

En producción, **dos VPS por ubicación**, con IONOS como referencia de precio y otros proveedores donde no esté. **La demo se limita a AWS y Oracle:** los nodos en EC2 (Virginia y Oregon) y en OCI (Frankfurt) enseñan el funcionamiento, y en IONOS no se despliega nada.

## Consecuencias

- La redundancia de una ubicación la da el segundo nodo, no Auto Scaling. **Sin ensayar.**
- El alta es manual: contratar el VPS y ejecutar `scripts/exit-node.sh`. **Sin probar en un VPS de terceros.**
- Un nodo fuera de AWS que lea la clave de SSM necesita un usuario IAM de solo lectura.
- Pendiente: monitorización de los nodos fuera de AWS.
- Antes de ampliar hay que medir velocidad real, límites de uso e IPs bloqueadas.
