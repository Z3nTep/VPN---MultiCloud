#!/bin/bash
# Convierte una máquina Debian o Ubuntu (AWS, OCI o cualquier VPS) en nodo de salida de Z3nVPN.
# Terraform lo usa para sus nodos; en un VPS ajeno se lanza a mano:
#
#   sudo Z3N_DOMINIO=lab.dominio.com Z3N_NOMBRE=hetzner-01 Z3N_AUTHKEY=<clave> bash exit-node.sh
#
# Variables:
#   Z3N_DOMINIO     (obligatoria) subdominio del despliegue: se conecta a https://vpn.<dominio>
#   Z3N_NOMBRE      nombre del nodo. Por defecto, el de la máquina. Si acaba en "-auto",
#                   esa parte se cambia por un identificador de la máquina
#   Z3N_AUTHKEY     pre-auth key escrita a mano; o bien
#   Z3N_SSM_PARAM   parámetro de SSM del que leerla, con Z3N_SSM_REGION. Fuera de AWS necesita
#                   además AWS_ACCESS_KEY_ID y AWS_SECRET_ACCESS_KEY (solo lectura de ese parámetro)
#
# La clave cambia cada pocos días. Con Z3N_SSM_PARAM el nodo se vuelve a registrar solo;
# con Z3N_AUTHKEY, cuando caduque habrá que ejecutar el script de nuevo.
set -uo pipefail

CONF=/etc/z3nvpn.env
BIN=/usr/local/sbin/z3nvpn-nodo

fallo() { echo "ERROR: $1" >&2; exit 1; }

leer_clave() {
  if [ -n "${Z3N_AUTHKEY:-}" ]; then
    echo "$Z3N_AUTHKEY"
  else
    /usr/local/bin/aws ssm get-parameter --region "$Z3N_SSM_REGION" --name "$Z3N_SSM_PARAM" \
      --with-decryption --query Parameter.Value --output text 2>/dev/null || true
  fi
}

# Registra el nodo. Reintenta releyendo la clave: el parámetro vale "pendiente" hasta que Headscale
# la publica, y una clave antigua hace fallar a "tailscale up". Los argumentos se pasan a tailscale.
registrar() {
  local nombre="${Z3N_NOMBRE:-$(hostname)}" clave
  case "$nombre" in
    *-auto) nombre="${nombre%auto}$(tr -dc '0-9a-f' < /etc/machine-id | tail -c 4)" ;;
  esac
  while true; do
    clave=$(leer_clave)
    if [ -n "$clave" ] && [ "$clave" != "None" ] && [ "$clave" != "pendiente" ]; then
      tailscale up \
        --login-server="https://vpn.$Z3N_DOMINIO" \
        --authkey="$clave" \
        --hostname="$nombre" \
        --advertise-exit-node \
        --advertise-tags=tag:exit-node \
        --timeout=60s "$@" && break
    fi
    sleep 15
  done
}

# El nodo es efímero: si Headscale responde pero este nodo lleva 3 minutos sin estar conectado
# (puede que lo haya borrado), se vuelve a registrar. Con Headscale caído no se toca nada,
# porque los túneles abiertos siguen funcionando.
vigilar() {
  local contador=/run/z3nvpn-sin-conexion online n
  online=$(tailscale status --json 2>/dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["Online"])' 2>/dev/null || true)
  if [ "$online" = "True" ] || ! curl -sf -m 5 -o /dev/null "https://vpn.$Z3N_DOMINIO/health"; then
    rm -f "$contador"
    return 0
  fi
  n=$(( $(cat "$contador" 2>/dev/null || echo 0) + 1 ))
  echo "$n" > "$contador"
  if [ "$n" -ge 3 ]; then
    rm -f "$contador"
    registrar --force-reauth
  fi
}

instalar() {
  [ "$(id -u)" = 0 ] || fallo "hay que ejecutarlo como root (sudo)"
  [ -n "${Z3N_DOMINIO:-}" ] || fallo "falta Z3N_DOMINIO"
  if [ -z "${Z3N_AUTHKEY:-}" ]; then
    [ -n "${Z3N_SSM_PARAM:-}" ] && [ -n "${Z3N_SSM_REGION:-}" ] || fallo "indica Z3N_AUTHKEY, o Z3N_SSM_PARAM y Z3N_SSM_REGION"
  fi
  set -e

  # Se guarda la configuración para el vigilante y los reinicios (solo la lee root)
  install -m 600 /dev/null "$CONF"
  for v in Z3N_DOMINIO Z3N_NOMBRE Z3N_AUTHKEY Z3N_SSM_PARAM Z3N_SSM_REGION AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY; do
    if [ -n "${!v:-}" ]; then printf 'export %s=%q\n' "$v" "${!v}" >> "$CONF"; fi
  done
  [ "$(readlink -f "$0")" = "$BIN" ] || install -m 700 "$0" "$BIN"

  printf 'net.ipv4.ip_forward = 1\nnet.ipv6.conf.all.forwarding = 1\n' > /etc/sysctl.d/99-tailscale.conf
  sysctl -p /etc/sysctl.d/99-tailscale.conf

  # Con 512 MB (t4g.nano) la instalación puede dejar la máquina colgada: se le añade intercambio
  if [ "$(awk '/MemTotal/{print $2}' /proc/meminfo)" -lt 1000000 ] && [ "$(wc -l < /proc/swaps)" -le 1 ]; then
    fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile &&
      echo '/swapfile none swap sw 0 0' >> /etc/fstab || echo "AVISO: no se ha podido crear el intercambio"
  fi

  apt-get -o DPkg::Lock::Timeout=300 update -qq
  apt-get -o DPkg::Lock::Timeout=300 install -y -qq curl unzip python3

  # AWS CLI v2 oficial, solo si la clave se lee de SSM (el paquete apt "awscli" no existe en Ubuntu 24.04)
  if [ -z "${Z3N_AUTHKEY:-}" ] && [ ! -x /usr/local/bin/aws ]; then
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip
    unzip -q -o /tmp/awscliv2.zip -d /tmp
    /tmp/aws/install --update
    rm -rf /tmp/aws /tmp/awscliv2.zip
  fi

  command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh

  cat > /etc/systemd/system/z3nvpn-vigilar.service <<UNIT
[Unit]
Description=Vuelve a registrar el exit node si Headscale lo ha borrado
[Service]
Type=oneshot
ExecStart=$BIN vigilar
UNIT
  cat > /etc/systemd/system/z3nvpn-vigilar.timer <<'UNIT'
[Unit]
Description=Comprueba cada minuto que el exit node sigue registrado
[Timer]
OnBootSec=5min
OnUnitActiveSec=1min
[Install]
WantedBy=timers.target
UNIT

  set +e
  registrar
  systemctl daemon-reload
  systemctl enable --now z3nvpn-vigilar.timer
}

case "${1:-instalar}" in
  instalar) instalar ;;
  registrar) . "$CONF"; shift; registrar "$@" ;;
  vigilar) . "$CONF"; vigilar ;;
  *) fallo "uso: exit-node.sh [instalar|registrar|vigilar]" ;;
esac
