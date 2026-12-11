# Contenedor "headscale": arranca el servidor, crea el usuario de los nodos de salida y genera
# la pre-auth key (efímera, 7 días, renovada cada 3). La deja en /shared para publicarla en SSM.
set -eu
# Recuperación (DR): si llega la clave de identidad del servidor original, se usa esa en vez de generar
# otra. Con la misma clave, los equipos ya registrados reconocen el servidor y no tienen que repetir el alta
case "${CLAVE_NOISE:-}" in
  privkey:*)
    if [ ! -s /var/lib/headscale/noise_private.key ]; then
      (umask 077; printf '%s' "$CLAVE_NOISE" > /var/lib/headscale/noise_private.key)
    fi ;;
esac
headscale serve --config /etc/headscale/config.yaml &
PID=$!
until headscale users list -c /etc/headscale/config.yaml >/dev/null 2>&1; do
  sleep 2
done
headscale users create exit-nodes -c /etc/headscale/config.yaml >/dev/null 2>&1 || true
cp /var/lib/headscale/noise_private.key /shared/noise.key # para copiarla a la región de DR

rotate_key() {
  FICHERO=/var/lib/headscale/exit-authkey-efimera.txt
  if [ ! -s "$FICHERO" ] || [ -n "$(find "$FICHERO" -mtime +2 2>/dev/null)" ]; then
    headscale preauthkeys create --user exit-nodes --reusable --ephemeral --expiration 168h -c /etc/headscale/config.yaml | tail -n 1 | tr -d '[:space:]' > "$FICHERO"
  fi
  cp "$FICHERO" /shared/authkey
}
rotate_key
(
  while kill -0 "$PID" 2>/dev/null; do
    sleep 86400
    rotate_key || true
  done
) &
wait "$PID"
