#!/usr/bin/env bash
# DR: vuelve a la región principal y borra lo levantado en us-west-2.
# Lo que haya cambiado en la base de datos de us-west-2 NO vuelve a us-east-1.
#   bash scripts/dr/volver.sh                 tras un desastre: el apply del principal devuelve el DNS
#   bash scripts/dr/volver.sh --solo-borrar   tras un ensayo sin cambio de DNS
set -euo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)

if [ "${1:-}" != "--solo-borrar" ]; then
  terraform -chdir="$RAIZ/escenario-2-3" apply -input=false
fi
terraform -chdir="$RAIZ/escenario-dr" destroy -input=false -auto-approve -var "punto_recuperacion=borrado"
