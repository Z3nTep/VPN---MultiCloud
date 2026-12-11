#!/bin/bash
# Convierte un escenario 1 ya desplegado en escenario 2-3 SIN recrearlo.
# Solo sirve en la MISMA cuenta AWS (propia, desplegado con usar_labrole = false).
# De Learner Lab a tu cuenta personal no se puede: destruye en el lab y despliega 2-3 desde cero.
set -euo pipefail

raiz="$(cd "$(dirname "$0")/.." && pwd)"
origen="$raiz/escenario-1"
destino="$raiz/escenario-2-3"
fallo() { echo "ERROR: $1" >&2; exit 1; }

[ -f "$origen/terraform.tfstate" ] || fallo "no hay estado en escenario-1 (no está desplegado)"
[ ! -f "$destino/terraform.tfstate" ] || fallo "escenario-2-3 ya tiene estado; no lo sobrescribo"

labrole=$(terraform -chdir="$origen" output -raw usar_labrole)
[ "$labrole" = "false" ] || fallo "el escenario 1 usa LabRole (Learner Lab); el 2-3 necesita crear usuarios y roles IAM"

cuenta_estado=$(terraform -chdir="$origen" output -raw aws_account_id)
if command -v aws >/dev/null; then
  cuenta_actual=$(aws sts get-caller-identity --query Account --output text)
  [ "$cuenta_estado" = "$cuenta_actual" ] || fallo "las credenciales son de la cuenta $cuenta_actual y el estado de la $cuenta_estado"
fi

entorno=$(terraform -chdir="$origen" output -raw environment)
prefijo=$(terraform -chdir="$origen" output -raw aws_subdomain_prefix)

cp "$origen/terraform.tfstate" "$destino/terraform.tfstate"
mv "$origen/terraform.tfstate" "$origen/terraform.tfstate.migrado"
printf '# Generado por migrar-desde-escenario-1.sh. Bórralo tras un destroy.\nenvironment          = "%s"\naws_subdomain_prefix = "%s"\n' \
  "$entorno" "$prefijo" > "$destino/migracion.auto.tfvars"

echo "Estado movido. Ahora revisa el plan antes de aplicar (no debe recrear el NLB ni la zona DNS; la RDS se sustituye por Aurora, ver docs/DESPLIEGUE.md):"
echo "  terraform -chdir=escenario-2-3 init"
echo "  terraform -chdir=escenario-2-3 plan"
