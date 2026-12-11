# ADR-004: Base de datos: RDS Multi-AZ en el lab, Aurora Serverless v2 en cuenta propia

Estado: aceptada
Fecha: 2026-12-11

## Context

Headscale guarda usuarios, nodos, rutas y claves. Perder la base de datos obliga a registrar de nuevo todos los clientes. El escenario 1 (desarrollo y pruebas, 10–30 usuarios) se diseñó con una instancia primaria y otra en espera.

La consola de RDS del lab permite elegir la plantilla *Dev/Test* con *Multi-AZ DB instance deployment* (primaria y espera); el clúster Multi-AZ de 3 instancias aparece deshabilitado. Una guía antigua (2021, variante *Foundation Services*) decía que Multi-AZ no se admitía, así que queda por confirmar en el primer `apply`.

Límites aplicados en el lab: `db.t3.micro`, disco `gp2` de 20 GB ampliable hasta 50 GB y sin Enhanced Monitoring.

## Alternativas consideradas

| Alternativa | Coste mensual estimado | Pilar favorecido | Pilar perjudicado | Complejidad |
| :--- | :--- | :--- | :--- | :--- |
| **RDS PostgreSQL Multi-AZ** `db.t3.micro` | ~28,45 € | REL (conmutación en 1–2 min) | COST | Baja |
| RDS PostgreSQL en una sola zona | ~14,22 € | COST | REL (recuperación manual o por sustitución) | Baja |
| SQLite sobre EFS | < 1 € | COST, SUS | REL (sin copias automáticas ni recuperación a un instante) | Media |

## Decisión

- **Escenario 1 (lab):** RDS PostgreSQL 16 Multi-AZ `db.t3.micro`, cifrada, con SSL obligatorio y copias automáticas de un día. Protege frente a la caída de una zona sin intervención manual.
- **Escenario 2-3 (cuenta propia):** Aurora PostgreSQL 16 Serverless v2 (`db_aurora = true`), con una escritora y una réplica en zonas distintas, entre 0,5 y 4 ACU. Se quiere que la base de datos gane potencia sola cuando haga falta, y RDS no cambia de tamaño por sí misma.

**Por qué 4 ACU de máximo:** el escenario de 3000 usuarios se había calculado con una `db.t4g.medium` (4 GB de RAM, como 2 ACU). 4 ACU (8 GB) dejan el doble de margen, y Headscale pide poco a la base. Es una estimación sin prueba de carga: si salta la alarma `z3nvpn-db-cerca-del-maximo`, hay que subir `db_acu_max`. El límite a esa escala llegaría antes en Headscale (0,25 vCPU y 512 MB).

Descartado para el 2-3: una alarma con una función Lambda que cambiara el tamaño de la RDS. Era mucho más barata en reposo, pero cada subida de tamaño implicaba un corte y había que mantener la función.

Aurora cuesta en reposo unos 81 € al mes (2 × 0,5 ACU a ~0,12 $ por ACU y hora, precio sin confirmar en la página oficial) frente a ~26 € de la RDS. Al máximo continuo (4 ACU cada una) llegaría a ~646 € al mes.

## Anotación: cómo se ve una Multi-AZ en la consola

**Con Aurora (escenario 2-3)** sí se ven las dos: un clúster `aurora-headscale-prod` con dos instancias debajo, una con el rol *Writer* y otra *Reader*, cada una con su zona.

**Con RDS (escenario 1),** en la modalidad usada, *Multi-AZ DB instance*, **en la lista de bases de datos solo aparece una**. La instancia en espera (*standby*) está en otra zona, con réplica síncrona, pero AWS no la muestra como una base aparte ni se puede leer de ella.

- **Dónde comprobarlo:** RDS → la base de datos → *Configuration* → *Multi-AZ: Yes*.
- **Por línea de comandos** (muestra la zona primaria y la de espera):

  ```bash
  aws rds describe-db-instances --db-instance-identifier db-headscale-prod --query "DBInstances[0].[MultiAZ,AvailabilityZone,SecondaryAvailabilityZone]" --output text
  ```

- **Conmutación:** es automática y la aplicación sigue usando la misma dirección. En el simulacro del lab el corte fue de 14 s.
- **No confundir con** el *Multi-AZ DB cluster* (tres instancias, dos legibles), que aparece como un grupo y no está disponible en estos tamaños pequeños.

## Consecuencias

- Duplica el coste de la base de datos.
- Headscale recomienda SQLite; PostgreSQL funciona pero no es su opción principal.
- La instancia en espera no sirve lecturas: es solo para conmutación.
- Con 100 USD de créditos, hay que destruir al terminar cada sesión.
- En cuenta real: retención de copias más larga y `skip_final_snapshot = false` (hoy es `true` para poder destruir limpio).
