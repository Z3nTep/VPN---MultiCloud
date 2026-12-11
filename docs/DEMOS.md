# Demos y simulacros de fallos (escenario 1)

Probado contra el despliegue en el Learner Lab el 2026-12-11. Cada apartado indica si está **probado** o no.

Sustituye `dominio.com` por tu dominio. Los comandos `aws` se pueden ejecutar en **CloudShell** (botón de la consola del lab) o en WSL con las credenciales de *AWS Details*. Los de `terraform`, en WSL desde la raíz del proyecto.

Comprobación rápida de que el servicio responde:

```bash
curl https://vpn-1.dominio.com/health
```

Debe devolver `{"status":"pass"}`.

---

## 1. Conectar un cliente

### Crear el usuario (una vez)

Consola de AWS → **Cognito** → *User pools* → `capstone-vpn-users-lab` → *Users* → **Create user**:

- *Send an email invitation*.
- **User name:** un nombre corto, por ejemplo `demo` (no hace falta que sea un correo).
- **Email address** y marcar *Mark email address as verified*.
- *Generate a password*.

Llega un correo con la contraseña temporal. En el primer inicio de sesión pide cambiarla (8 caracteres o más, con mayúscula, minúscula, número y símbolo).

### Android

1. Abre Tailscale y entra en el menú de ajustes (arriba a la derecha).
2. **Accounts** → tres puntos → **Use an alternate server**.
3. Escribe `https://vpn-1.dominio.com`.
4. Se abre el navegador: inicia sesión con **tu usuario de Cognito** y la contraseña.
5. En la pantalla principal, elige **Exit node**: `us-virginia-01` o `us-oregon-01`.

### iPhone

1. Abre Tailscale, toca el icono de cuenta (arriba a la derecha) → **Log in…**
2. Menú de opciones (arriba a la derecha) → **Use custom coordination server**.
3. Escribe `https://vpn-1.dominio.com` e inicia sesión.
4. Elige el **Exit node**.

### Windows

```powershell
tailscale login --login-server https://vpn-1.dominio.com
```

```powershell
tailscale set --exit-node=us-virginia-01
```

Para dejar de usarlo: `tailscale set --exit-node=`.

### Comprobar que sales por la VPN

Abre `https://checkip.amazonaws.com` con y sin *exit node*. La IP debe cambiar.

### Si algo no va

| Síntoma | Causa habitual |
| :--- | :--- |
| Pide un **correo** para iniciar sesión | Estás en el servidor de Tailscale (`login.tailscale.com`). Pon primero el servidor alternativo. |
| La pantalla de Cognito pide **Username** | Es el nombre que diste al crear el usuario, no el correo. |
| No carga el servidor | Comprueba `/health` y que la sesión del lab siga activa. |
| Un nodo de salida sale *offline* | Es una entrada antigua de un nodo repuesto: elige el que esté conectado. |
| Tras un día pide iniciar sesión | Es lo previsto: la sesión caduca a las 24 horas. |

---

## 2. Demos para el vídeo

| Hito del enunciado | Qué enseñar |
| :--- | :--- |
| 1. Requisitos y diagrama | `docs/diagrama-1.svg` y `docs/adr/`. El documento de requisitos **falta**. |
| 2. Despliegue desde cero | `bash scripts/desplegar.sh escenario-1` (acelerado en el vídeo). |
| 3. Flujo de usuario real | Crear usuario, conectar el móvil, elegir salida y ver el cambio de IP. |
| 4. Fallo y recuperación | Un apartado de la sección 3. |
| 5. Coste y observabilidad | CloudWatch → *Dashboards* → `Z3nVPN-lab`; presupuesto en la página del lab; `docs/COSTES.md`. |

### Demo de aislamiento — probada

Con dos dispositivos conectados, en uno:

```bash
tailscale status
```

Solo aparecen él mismo y los dos nodos de salida. `tailscale ping <IP del otro>` responde `no matching peer`, y los puertos 22 y 80 del nodo de salida no contestan.

### Tiempos de despliegue — medidos

| Paso | Tiempo |
| :--- | :--- |
| RDS Multi-AZ | 16 min |
| NLB | 2 min 36 s |
| NAT Gateway y EFS | menos de 2 min cada uno |
| **`apply` completo desde cero** | **unos 19 min** (medido en dos tandas) |
| Headscale responde y publica la clave | 1–2 min más |
| `destroy` | sin medir |

---

## 3. Simulacros de fallos

Los fallos que pide el enunciado (zona, servicio, cuenta y despliegue defectuoso) tienen su propio guion: [SIMULACROS.md](SIMULACROS.md). Las incidencias reales están en [FALLOS.md](FALLOS.md).

---

## Al terminar la sesión

```bash
terraform -chdir=escenario-1 destroy
```

- Sin probar todavía. Vacía el bucket de logs con el AWS CLI antes de borrarlo; si falla porque han llegado logs nuevos, repítelo.
- Si cierras la sesión sin destruir, el NAT y la RDS **siguen cobrando**, y las EC2 se paran (el Auto Scaling puede reemplazarlas al volver).
