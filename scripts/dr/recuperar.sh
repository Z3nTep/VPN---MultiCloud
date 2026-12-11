#!/usr/bin/env bash
# DR: levanta Headscale en us-west-2 con la última copia de la base de datos.
#   bash scripts/dr/recuperar.sh                 ensayo: no toca el DNS ni el servicio principal
#   bash scripts/dr/recuperar.sh --cambiar-dns   desastre real: además dirige los clientes a us-west-2
set -euo pipefail
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
export AWS_PAGER=''
INICIO=$(date +%s)

read -r ARN FECHA < <(aws backup list-recovery-points-by-backup-vault --region us-west-2 \
  --backup-vault-name z3nvpn-copias-prod \
  --query "sort_by(RecoveryPoints[?Status=='COMPLETED' && ResourceType=='Aurora'], &CreationDate)[-1].[RecoveryPointArn,CreationDate]" \
  --output text)
[ -n "${FECHA:-}" ] || { echo "No hay ninguna copia completada en us-west-2"; exit 1; }
echo "Copia elegida: $FECHA (se perdería lo cambiado desde entonces: $(( (INICIO - $(date -d "$FECHA" +%s)) / 60 )) min)"

terraform -chdir="$RAIZ/escenario-dr" init -input=false >/dev/null
terraform -chdir="$RAIZ/escenario-dr" apply -input=false -auto-approve -var "punto_recuperacion=$ARN"

NLB=$(terraform -chdir="$RAIZ/escenario-dr" output -raw nlb_dns_name)
ZONA_NLB=$(terraform -chdir="$RAIZ/escenario-dr" output -raw nlb_zone_id)
DOMINIO=$(terraform -chdir="$RAIZ/escenario-dr" output -raw dominio)
NOMBRE="vpn.$DOMINIO"

# Se pregunta directamente al balanceador de us-west-2, sin depender del DNS
until [ "$(curl -s -m 5 -o /dev/null -w '%{http_code}' --connect-to "$NOMBRE:443:$NLB:443" "https://$NOMBRE/health")" = 200 ]; do
  sleep 10
  [ $(( $(date +%s) - INICIO )) -lt 3600 ] || { echo "Headscale no responde tras 1 h"; exit 1; }
done
echo "Headscale responde en us-west-2. Tiempo de recuperación: $(( ($(date +%s) - INICIO) / 60 )) min"

if [ "${1:-}" = "--cambiar-dns" ]; then
  ZONA=$(aws route53 list-hosted-zones-by-name --dns-name "$DOMINIO." --query "HostedZones[0].Id" --output text)
  aws route53 change-resource-record-sets --hosted-zone-id "$ZONA" --change-batch "{\"Changes\":[{\"Action\":\"UPSERT\",\"ResourceRecordSet\":{\"Name\":\"$NOMBRE\",\"Type\":\"A\",\"AliasTarget\":{\"HostedZoneId\":\"$ZONA_NLB\",\"DNSName\":\"$NLB\",\"EvaluateTargetHealth\":true}}}]}" >/dev/null
  echo "DNS de $NOMBRE dirigido a us-west-2"
else
  echo "Ensayo: el DNS no se ha cambiado. Al terminar: bash scripts/dr/volver.sh"
fi
