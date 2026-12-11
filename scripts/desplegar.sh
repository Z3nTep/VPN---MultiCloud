#!/bin/bash
# Uso (en WSL, desde la raíz del proyecto):
#   bash scripts/desplegar.sh escenario-1
#   bash scripts/desplegar.sh escenario-2-3
# Si los únicos errores son "Out of host capacity" (no hay Ampere libres en OCI), se ignoran:
# el resto de la infraestructura queda desplegado y basta con repetirlo más tarde.
set -uo pipefail

escenario="${1:-}"
raiz="$(cd "$(dirname "$0")/.." && pwd)"
if [ -z "$escenario" ] || [ ! -d "$raiz/$escenario" ]; then
  echo "Uso: bash scripts/desplegar.sh escenario-1|escenario-2-3 [opciones de terraform apply]" >&2
  exit 2
fi
shift

terraform -chdir="$raiz/$escenario" init -input=false || exit 1

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
terraform -chdir="$raiz/$escenario" apply -no-color "$@" 2>&1 | tee "$log"
rc=${PIPESTATUS[0]}
[ "$rc" -eq 0 ] && exit 0

total=$(grep -cE '^(│ )?Error:' "$log")
sin_capacidad=$(grep -cE '^(│ )?Error:.*Out of host capacity' "$log")
if [ "$total" -gt 0 ] && [ "$total" -eq "$sin_capacidad" ]; then
  echo
  echo "AVISO: OCI no tiene capacidad Ampere ahora. Se ignora; el resto está desplegado."
  echo "Para reintentar más tarde, ejecuta este mismo comando."
  exit 0
fi
exit "$rc"
