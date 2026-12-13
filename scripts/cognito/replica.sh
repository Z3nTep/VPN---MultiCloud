#!/bin/bash
# Réplica del user pool de Cognito en una segunda región. La llama Terraform
# (modules/aws-cognito-replica) porque el proveedor de AWS 5.x no la gestiona.
#
#   replica.sh activar <pool> <región> <réplica> <clave_kms_arn> <dominio> <health_check_id> <client_id>
#   replica.sh retirar <pool> <región> <réplica>
#
# Se puede repetir: solo cambia lo que falta.
set -euo pipefail
export AWS_PAGER=""

accion="$1"; pool="$2"; region="$3"; replica="$4"

estado_replica() {
  aws cognito-idp list-user-pool-replicas --region "$region" --user-pool-id "$pool" --output json |
    python3 -c 'import json,sys
d=json.load(sys.stdin)
lista=next((v for v in d.values() if isinstance(v,list)), [])
print(next((r.get("Status","") for r in lista if r.get("RegionName")==sys.argv[1]), ""))' "$replica"
}

esperar_replica() {
  local estado
  for _ in $(seq 1 120); do
    estado=$(estado_replica)
    case "$estado" in
      *PENDING*|*CREATING*|*UPDATING*|*DELETING*) sleep 15 ;;
      *) echo "$estado"; return 0 ;;
    esac
  done
  echo "La réplica sigue en $estado tras 30 minutos" >&2
  return 1
}

# update-user-pool pone por defecto todo lo que no se envía: se manda la configuración actual completa.
# $1 = propia (clave KMS indicada en $2) | aws (vuelve a la clave de AWS)
actualizar_pool() {
  local modo="$1" kms="${2:-}" tmp
  tmp=$(mktemp -d)
  aws cognito-idp describe-user-pool --region "$region" --user-pool-id "$pool" --output json > "$tmp/pool.json"
  python3 - "$tmp" "$pool" "$modo" "$kms" <<'PY'
import json, sys
tmp, pool, modo, kms = sys.argv[1:]
p = json.load(open(f"{tmp}/pool.json"))["UserPool"]
clave = p.get("KeyConfiguration", {})
emisor = p.get("IssuerConfiguration", {})
if modo == "propia" and clave.get("KmsKeyArn") == kms and emisor.get("Type") == "UPDATED":
    sys.exit(0)
if modo == "aws" and clave.get("KeyType", "AWS_OWNED_KEY") == "AWS_OWNED_KEY":
    sys.exit(0)
campos = ["Policies", "DeletionProtection", "LambdaConfig", "AutoVerifiedAttributes", "SmsVerificationMessage",
          "EmailVerificationMessage", "EmailVerificationSubject", "VerificationMessageTemplate",
          "SmsAuthenticationMessage", "UserAttributeUpdateSettings", "MfaConfiguration", "DeviceConfiguration",
          "EmailConfiguration", "SmsConfiguration", "UserPoolTags", "AdminCreateUserConfig", "UserPoolAddOns",
          "AccountRecoverySetting", "UserPoolTier", "AcrConfiguration"]
nuevo = {c: p[c] for c in campos if c in p}
# Valor antiguo que choca con Policies.PasswordPolicy.TemporaryPasswordValidityDays
nuevo.get("AdminCreateUserConfig", {}).pop("UnusedAccountValidityDays", None)
nuevo["UserPoolId"] = pool
nuevo["PoolName"] = p["Name"]
if modo == "propia":
    nuevo["KeyConfiguration"] = {"KeyType": "CUSTOMER_MANAGED_KEY", "KmsKeyArn": kms}
    nuevo["IssuerConfiguration"] = {"Type": "UPDATED"}
else:
    nuevo["KeyConfiguration"] = {"KeyType": "AWS_OWNED_KEY"}
    if emisor:
        nuevo["IssuerConfiguration"] = emisor
json.dump(nuevo, open(f"{tmp}/update.json", "w"))
PY
  if [ -f "$tmp/update.json" ]; then
    aws cognito-idp update-user-pool --region "$region" --cli-input-json "file://$tmp/update.json"
    echo "Pool: clave $modo"
  fi
  rm -rf "$tmp"
}
if [ "$accion" = "retirar" ]; then
  estado=$(estado_replica)
  if [ -z "$estado" ]; then actualizar_pool aws; exit 0; fi
  if [ "$estado" = "ACTIVE" ]; then
    aws cognito-idp update-user-pool-replica --region "$region" --user-pool-id "$pool" --region-name "$replica" --status INACTIVE >/dev/null
    esperar_replica >/dev/null
  fi
  aws cognito-idp delete-user-pool-replica --region "$region" --user-pool-id "$pool" --region-name "$replica" >/dev/null
  esperar_replica >/dev/null
  actualizar_pool aws
  exit 0
fi

kms="$5"; dominio="$6"; health="$7"; cliente="$8"

# 1. Clave KMS propia y emisor multirregión
actualizar_pool propia "$kms"

# 2. Réplica y activación
if [ -z "$(estado_replica)" ]; then
  aws cognito-idp create-user-pool-replica --region "$region" --user-pool-id "$pool" --region-name "$replica" >/dev/null
  echo "Réplica creada en $replica"
fi
estado=$(esperar_replica)
if [ "$estado" != "ACTIVE" ]; then
  aws cognito-idp update-user-pool-replica --region "$region" --user-pool-id "$pool" --region-name "$replica" --status ACTIVE >/dev/null
  estado=$(esperar_replica)
fi
echo "Réplica en $replica: $estado"

# 3. Managed login (versión 2, la pone Terraform) necesita un estilo por cliente: el de Cognito por defecto
if ! aws cognito-idp describe-managed-login-branding-by-client --region "$region" --user-pool-id "$pool" --client-id "$cliente" >/dev/null 2>&1; then
  aws cognito-idp create-managed-login-branding --region "$region" --user-pool-id "$pool" --client-id "$cliente" --use-cognito-provided-values >/dev/null
  echo "Estilo de inicio de sesión creado"
fi

# 4. Si la región principal falla, el dominio de inicio de sesión pasa a la réplica
version=$(aws cognito-idp describe-user-pool-domain --region "$region" --domain "$dominio" \
  --query DomainDescription.ManagedLoginVersion --output text)
aws cognito-idp update-user-pool-domain --region "$region" --domain "$dominio" --user-pool-id "$pool" \
  --managed-login-version "$version" \
  --routing "{\"Failover\":{\"SecondaryRegion\":\"$replica\",\"PrimaryRoute53HealthCheckId\":\"$health\"}}" >/dev/null
echo "Dominio $dominio: conmuta a $replica según la comprobación $health"
