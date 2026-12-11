# Contenedor "authkey-publisher" (AWS CLI): copia en SSM la pre-auth key cada vez que cambia.
# Variables: REGION_CLAVE y PARAMETRO_CLAVE. Con DR, además REGION_DR y PARAMETRO_NOISE: copia en
# la otra región la clave de identidad del servidor.
LAST=''
NOISE=''
while true; do
  if [ -s /shared/authkey ]; then
    CUR=$(cat /shared/authkey)
    if [ "$CUR" != "$LAST" ]; then
      if aws ssm put-parameter --region "$REGION_CLAVE" --name "$PARAMETRO_CLAVE" --value "$CUR" --type SecureString --overwrite; then
        LAST="$CUR"
      fi
    fi
  fi
  if [ -n "${REGION_DR:-}" ] && [ -s /shared/noise.key ]; then
    CUR=$(cat /shared/noise.key)
    if [ "$CUR" != "$NOISE" ]; then
      if aws ssm put-parameter --region "$REGION_DR" --name "$PARAMETRO_NOISE" --value "$CUR" --type SecureString --overwrite >/dev/null; then
        NOISE="$CUR"
      fi
    fi
  fi
  sleep 60
done
