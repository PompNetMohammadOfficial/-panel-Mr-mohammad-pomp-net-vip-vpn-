#!/bin/sh
# POMP NET MOHAMMAD init (oneshot): prepare everything before services start.
export PYTHONUNBUFFERED=1
exec 2>&1   # everything to normal log (Railway shows stderr in red)
ulimit -n "$(ulimit -Hn 2>/dev/null || echo 65535)" 2>/dev/null || ulimit -n 65535 2>/dev/null || true
mkdir -p /run/pompnet /etc/x-ui /var/log/x-ui
for d in ngx-body ngx-proxy ngx-fcgi ngx-uwsgi ngx-scgi; do mkdir -p "/tmp/$d"; chmod 1777 "/tmp/$d"; done
i=0
until python3 /opt/pompnet/bootstrap.py; do
  i=$((i+1))
  if [ "$i" -ge 3 ]; then echo "[pompnet] bootstrap failed 3 times"; exit 1; fi
  echo "[pompnet] bootstrap retry $i"; sleep 3
done
if ! nginx -t -c /run/pompnet/nginx.conf; then
  echo "[pompnet] nginx rejected the tuned config -> switching to safe config"
  python3 /opt/pompnet/render.py --safe || exit 1
  nginx -t -c /run/pompnet/nginx.conf || { echo "[pompnet] nginx config invalid"; exit 1; }
fi
exit 0
