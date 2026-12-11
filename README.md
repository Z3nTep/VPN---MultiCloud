# Capstone VPN

Propuesta de infraestructura para un proveedor de VPN con presencia mundial: control en AWS y nodos de salida en VPS baratos, para no comprar ni mantener hardware donde no se amortiza. Basada en Headscale y desplegada con Terraform. Proyecto capstone R100. En el código aparece como Z3nVPN.

## Índice

### Empieza aquí
| Documento | Qué contiene |
| :--- | :--- |
| [Propuesta](docs/PROPUESTA.md) | Problema, alternativas, ahorro y piloto |
| [Requisitos](docs/REQUISITOS.md) | Cliente, funciones, SLA, RTO, RPO, presupuesto y datos. Explica las siglas |
| [Arquitectura](docs/ARQUITECTURA.md) | Esquema, carpetas del código y decisiones de funcionamiento |
| [Presentación](https://claude.ai/artifact/PgYo6n61pKtNoDhnGMKzcc) | Diapositivas para la exposición en clase (enlace privado: para entregarla, descárgala desde Compartir › Exportar) |

### Decidir y justificar
| Documento | Qué contiene |
| :--- | :--- |
| [Decisiones (ADR)](docs/adr/README.md) | Cada decisión con sus alternativas |
| [Costes](docs/COSTES.md) | Estimación de los tres escenarios |

### Desplegar y operar
| Documento | Qué contiene |
| :--- | :--- |
| [Despliegue](docs/DESPLIEGUE.md) | Cómo desplegar, gestionar usuarios y añadir nodos |
| [Learner Lab o cuenta propia](docs/LAB-VS-CUENTA.md) | Qué funciona en cada uno |
| [CI/CD](docs/CICD.md) | Qué significa, qué hay hecho y cómo activarlo |
| [DR](docs/DR.md) | Recuperación ante desastres |

### Demostrar
| Documento | Qué contiene |
| :--- | :--- |
| [Demos](docs/DEMOS.md) | Conectarse desde un cliente y enseñar que funciona |
| [Simulacros](docs/SIMULACROS.md) | Provocar los fallos que pide el enunciado |
| [Registro de fallos](docs/FALLOS.md) | Incidencias que han ido saliendo y su solución |

### Diagramas
| Diagrama | Qué muestra |
| :--- | :--- |
| [Escenario 1](docs/diagrama-1.svg) | Learner Lab |
| [Escenario 2-3](docs/diagrama-2-3.svg) | Cuenta propia, multicloud |
| [DR](docs/diagrama-drp.svg) | Recuperación ante desastres |

## Carpetas

| Carpeta | Contenido |
| :--- | :--- |
| `escenario-1/` | Despliegue para el Learner Lab |
| `escenario-2-3/` | Despliegue en cuenta propia |
| `escenario-dr/` | Recuperación en otra región |
| `modules/` | Piezas de Terraform compartidas |
| `scripts/` | Scripts de nodos, Headscale, despliegue y DR |
| `.github/workflows/` | CI/CD |
