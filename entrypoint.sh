#!/bin/bash
# POMP NET MOHAMMAD 3x-ui entrypoint for Railway: seed DB on first start, run x-ui + caddy on $PORT
set -euo pipefail
umask 077
DB=/etc/x-ui/x-ui.db
export XUI_DB_FOLDER=/etc/x-ui
mkdir -p /etc/x-ui
export PORT="${PORT:-8080}"
DOMAIN="${RAILWAY_PUBLIC_DOMAIN:-localhost}"
U="${XUI_USERNAME:-admin}"
P="${XUI_PASSWORD:-}"

rnd() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-"$1"; }
# Persisted secret, overridable by env: keyfile envvalue length
secret() { local f=/etc/x-ui/pompnet-$1 v="${2:-}"
  if [ -n "$v" ]; then printf '%s' "$v" > "$f"; elif [ ! -s "$f" ]; then rnd "$3" > "$f"; fi
  tr -cd 'A-Za-z0-9_-' < "$f"; }
q() { sqlite3 "$DB" "$1"; }
set_kv() { # insert defaults only; never overwrite existing user settings
  if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$1';")" = "0" ]; then
    q "INSERT INTO settings(key,value) VALUES('$1','$2');"
  fi
}
backup_existing_database() {
  local backup_dir=/etc/x-ui/backups backup_file integrity stamp
  mkdir -p "$backup_dir"
  chmod 700 "$backup_dir"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
  backup_file="$backup_dir/x-ui-$stamp.db"
  sqlite3 "$DB" ".timeout 10000" ".backup '$backup_file'" || {
    echo "ERROR: database backup failed; refusing migration" >&2; exit 1;
  }
  chmod 600 "$backup_file"
  integrity="$(sqlite3 "$backup_file" "PRAGMA integrity_check;" 2>/dev/null || true)"
  [ "$integrity" = "ok" ] || {
    echo "ERROR: database backup integrity check failed; refusing migration" >&2
    rm -f "$backup_file"; exit 1;
  }
  echo "==> Verified pre-migration SQLite backup: $backup_file"
  local -a backups=()
  mapfile -t backups < <(ls -1t "$backup_dir"/x-ui-*.db 2>/dev/null || true)
  local i
  for ((i=10; i<${#backups[@]}; i++)); do rm -f -- "${backups[$i]}"; done
}

DB_EXISTED=0
if [ -s "$DB" ]; then
  DB_EXISTED=1
  backup_existing_database
fi
GENPW=0
if [ "$DB_EXISTED" = "0" ] && [ -z "$P" ]; then
  P="$(rnd 48)"
  GENPW=1
elif [ "$DB_EXISTED" = "0" ] && [ "${#P}" -lt 16 ]; then
  echo "ERROR: XUI_PASSWORD must be at least 16 characters for a new database" >&2
  exit 1
fi

# Non-guessable paths (persisted in the volume; override with env vars)
PANEL_PATH=$(secret panelpath "${XUI_PANEL_PATH:-pompnet}" 16)
SUB_PATH=$(secret subpath "${XUI_SUB_PATH:-sub}" 12)
export PANEL_PATH SUB_PATH WS_PATH="${WS_PATH:-/pomp-ws}" XHTTP_PATH="${XHTTP_PATH:-/pomp-xhttp}"

/app/x-ui migrate >/dev/null 2>&1 || { echo "ERROR: x-ui database migration failed" >&2; exit 1; }
[ -s "$DB" ] || { echo "ERROR: x-ui database was not created" >&2; exit 1; }

# Always: panel/sub listen locally behind caddy; sub URL follows Railway domain
/app/x-ui setting -port 2053 -listenIP 127.0.0.1 -webBasePath "/$PANEL_PATH/" >/dev/null
set_kv subEnable true
set_kv subListen 127.0.0.1
set_kv subPort 2096
set_kv subPath "/$SUB_PATH/"
set_kv subJsonPath "/$SUB_PATH-json/"
set_kv subClashPath "/$SUB_PATH-clash/"
set_kv subURI "https://$DOMAIN/$SUB_PATH/"
set_kv subJsonURI "https://$DOMAIN/$SUB_PATH-json/"
set_kv subClashURI "https://$DOMAIN/$SUB_PATH-clash/"
set_kv subDomain "$DOMAIN"

# Route subscription requests using the paths already stored in the user's DB.
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+
if [ "$DB_EXISTED" = "0" ]; then
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
  if [ "$GENPW" = "1" ]; then
    echo "==> Initial admin credentials (shown once): $U / $P"
  fi
else
  echo "==> Existing database detected; administrator credentials were left unchanged."
fi

if [ "$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pompnet-ws','inbound-pompnet-xhttp','inbound-jinx-ws','inbound-jinx-xhttp','inbound-pomp-ws','inbound-pomp-xhttp');")" = "0" ]; then
  UUID=$(cat /proc/sys/kernel/random/uuid)
  SUBID=$(rnd 32)            # 128-bit, not brute-forceable
  NOW=$(($(date +%s) * 1000))
  CL() { printf '{"id":"%s","flow":"","email":"%s","limitIp":0,"totalGB":0,"expiryTime":0,"enable":true,"tgId":0,"subId":"%s","comment":"POMP NET MOHAMMAD","reset":0,"created_at":%s,"updated_at":%s}' "$UUID" "$1" "$SUBID" "$NOW" "$NOW"; }
  EXT="[{\"forceTls\":\"tls\",\"dest\":\"$DOMAIN\",\"port\":443,\"remark\":\"\"}]"
  SNIFF='{"enabled":true,"destOverride":["http","tls","quic"],"metadataOnly":false,"routeOnly":true}'
  SOCK='"sockopt":{"tcpFastOpen":true,"tcpNoDelay":true,"tcpKeepAliveIdle":30,"tcpKeepAliveInterval":15}'
  WS="{\"network\":\"ws\",\"security\":\"none\",\"externalProxy\":$EXT,\"wsSettings\":{\"acceptProxyProtocol\":false,\"path\":\"$WS_PATH\",\"host\":\"\",\"headers\":{},\"heartbeatPeriod\":30},$SOCK}"
  XH="{\"network\":\"xhttp\",\"security\":\"none\",\"externalProxy\":$EXT,\"xhttpSettings\":{\"path\":\"$XHTTP_PATH\",\"host\":\"\",\"headers\":{},\"mode\":\"auto\",\"noSSEHeader\":false,\"xPaddingBytes\":\"100-1000\",\"scMaxEachPostBytes\":\"1000000\",\"scMaxBufferedPosts\":30},$SOCK}"
  ins() { # port remark tag stream email
    q "INSERT INTO inbounds(user_id,up,down,total,all_time,remark,enable,expiry_time,traffic_reset,last_traffic_reset_time,listen,port,protocol,settings,stream_settings,tag,sniffing)
       VALUES(1,0,0,0,0,'$2',1,0,'never',0,'127.0.0.1',$1,'vless','{\"clients\":[$(CL "$5")],\"decryption\":\"none\",\"fallbacks\":[]}','$4','$3','$SNIFF');"
    local IID; IID=$(q "SELECT id FROM inbounds WHERE tag='$3';")
    q "INSERT INTO client_traffics(inbound_id,enable,email,up,down,all_time,expiry_time,total,reset,last_online) VALUES($IID,1,'$5',0,0,0,0,0,0,0);"
  }
  ins 10001 '@pompnet' inbound-pompnet-ws "$WS" pompnet
  ins 10002 '@pompnet XHTTP' inbound-pompnet-xhttp "$XH" pomp-xhttp
  # Printed ONCE (first seed only) – afterwards read it in the panel (client -> QR/info)
  echo "==> Seeded. Sub: https://$DOMAIN/$SUB_PATH/$SUBID"
fi

# Keep externalProxy host in sync with the current Railway domain (seed may have used "localhost")
if [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pompnet-ws','inbound-pompnet-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi
rm -f /etc/x-ui/pompnet-subid   # old versions stored the sub id in plain text

echo "==> Panel: https://$DOMAIN/$PANEL_PATH/"

/app/x-ui &
XUI=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null' TERM INT
wait -n || true
kill $XUI $CAD 2>/dev/null || true
exit 1
; then
    echo "ERROR: unsafe subscription path in database setting $key" >&2
    exit 1
  fi
  printf '%s' "${value#/}"
}
SUB_PATH="$(route_path subPath "/$SUB_PATH")"
SUB_JSON_PATH="$(route_path subJsonPath "/$SUB_PATH-json")"
SUB_CLASH_PATH="$(route_path subClashPath "/$SUB_PATH-clash")"
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH

if [ "$DB_EXISTED" = "0" ]; then
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
  if [ "$GENPW" = "1" ]; then
    echo "==> Initial admin credentials (shown once): $U / $P"
  fi
else
  echo "==> Existing database detected; administrator credentials were left unchanged."
fi

if [ "$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pompnet-ws','inbound-pompnet-xhttp','inbound-jinx-ws','inbound-jinx-xhttp','inbound-pomp-ws','inbound-pomp-xhttp');")" = "0" ]; then
  UUID=$(cat /proc/sys/kernel/random/uuid)
  SUBID=$(rnd 32)            # 128-bit, not brute-forceable
  NOW=$(($(date +%s) * 1000))
  CL() { printf '{"id":"%s","flow":"","email":"%s","limitIp":0,"totalGB":0,"expiryTime":0,"enable":true,"tgId":0,"subId":"%s","comment":"POMP NET MOHAMMAD","reset":0,"created_at":%s,"updated_at":%s}' "$UUID" "$1" "$SUBID" "$NOW" "$NOW"; }
  EXT="[{\"forceTls\":\"tls\",\"dest\":\"$DOMAIN\",\"port\":443,\"remark\":\"\"}]"
  SNIFF='{"enabled":true,"destOverride":["http","tls","quic"],"metadataOnly":false,"routeOnly":true}'
  SOCK='"sockopt":{"tcpFastOpen":true,"tcpNoDelay":true,"tcpKeepAliveIdle":30,"tcpKeepAliveInterval":15}'
  WS="{\"network\":\"ws\",\"security\":\"none\",\"externalProxy\":$EXT,\"wsSettings\":{\"acceptProxyProtocol\":false,\"path\":\"$WS_PATH\",\"host\":\"\",\"headers\":{},\"heartbeatPeriod\":30},$SOCK}"
  XH="{\"network\":\"xhttp\",\"security\":\"none\",\"externalProxy\":$EXT,\"xhttpSettings\":{\"path\":\"$XHTTP_PATH\",\"host\":\"\",\"headers\":{},\"mode\":\"auto\",\"noSSEHeader\":false,\"xPaddingBytes\":\"100-1000\",\"scMaxEachPostBytes\":\"1000000\",\"scMaxBufferedPosts\":30},$SOCK}"
  ins() { # port remark tag stream email
    q "INSERT INTO inbounds(user_id,up,down,total,all_time,remark,enable,expiry_time,traffic_reset,last_traffic_reset_time,listen,port,protocol,settings,stream_settings,tag,sniffing)
       VALUES(1,0,0,0,0,'$2',1,0,'never',0,'127.0.0.1',$1,'vless','{\"clients\":[$(CL "$5")],\"decryption\":\"none\",\"fallbacks\":[]}','$4','$3','$SNIFF');"
    local IID; IID=$(q "SELECT id FROM inbounds WHERE tag='$3';")
    q "INSERT INTO client_traffics(inbound_id,enable,email,up,down,all_time,expiry_time,total,reset,last_online) VALUES($IID,1,'$5',0,0,0,0,0,0,0);"
  }
  ins 10001 '@pompnet' inbound-pompnet-ws "$WS" pompnet
  ins 10002 '@pompnet XHTTP' inbound-pompnet-xhttp "$XH" pomp-xhttp
  # Printed ONCE (first seed only) – afterwards read it in the panel (client -> QR/info)
  echo "==> Seeded. Sub: https://$DOMAIN/$SUB_PATH/$SUBID"
fi

# Keep externalProxy host in sync with the current Railway domain (seed may have used "localhost")
if [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pompnet-ws','inbound-pompnet-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi
rm -f /etc/x-ui/pompnet-subid   # old versions stored the sub id in plain text

echo "==> Panel: https://$DOMAIN/$PANEL_PATH/"

/app/x-ui &
XUI=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null' TERM INT
wait -n || true
kill $XUI $CAD 2>/dev/null || true
exit 1
