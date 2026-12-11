# Contenedor "config-init" (busybox): escribe la configuración y la política de Headscale
# en el volumen compartido. Llegan en base64 por las variables CONFIG_B64 y ACL_B64.
set -eu
echo "$CONFIG_B64" | base64 -d > /etc/headscale/config.yaml
echo "$ACL_B64" | base64 -d > /etc/headscale/acl.hujson
