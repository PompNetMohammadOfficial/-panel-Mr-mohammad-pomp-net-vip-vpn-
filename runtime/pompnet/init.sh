#!/bin/sh
# POMP NET MOHAMMAD init (oneshot): prepare everything before services start.
export PYTHONUNBUFFERED=1
exec 2>&1   # everything to normal log (Railway shows stderr in red)
ulimit -n "$(ulimit -Hn 2>/dev/null || echo 65535)" 2>/dev/null || ulimit -n 65535 2>/dev/null || true

# Production must never silently start on Railway's ephemeral container filesystem.
# Railway injects these volume variables only when a persistent volume is attached.
DB_DIR="${XUI_DB_FOLDER:-/etc/x-ui}"
if [ "${RAILWAY_ENVIRONMENT_NAME:-}" = "production" ]; then
  if [ "${RAILWAY_VOLUME_MOUNT_PATH:-}" != "$DB_DIR" ] || ! mountpoint -q "$DB_DIR"; then
    echo "[pompnet] FATAL: production requires a Railway persistent volume mounted exactly at $DB_DIR; refusing to start on ephemeral storage."
    exit 1
  fi
  echo "[pompnet] verified Railway production volume mount at $DB_DIR"
fi

mkdir -p /run/jinx "$DB_DIR" /var/log/x-ui
for d in ngx-body ngx-proxy ngx-fcgi ngx-uwsgi ngx-scgi; do mkdir -p "/tmp/$d"; chmod 1777 "/tmp/$d"; done
i=0
until python3 /opt/pompnet/bootstrap.py; do
  i=$((i+1))
  if [ "$i" -ge 3 ]; then echo "[pompnet] bootstrap failed 3 times"; exit 1; fi
  echo "[pompnet] bootstrap retry $i"; sleep 3
done
if ! nginx -t -c /run/jinx/nginx.conf; then
  echo "[pompnet] nginx rejected the tuned config -> switching to safe config"
  python3 /opt/pompnet/render.py --safe || exit 1
  nginx -t -c /run/jinx/nginx.conf || { echo "[pompnet] nginx config invalid"; exit 1; }
fi
exit 0
