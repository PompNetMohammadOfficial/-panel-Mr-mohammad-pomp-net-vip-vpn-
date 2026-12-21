#!/bin/bash
# POMP NET MOHAMMAD panel entrypoint.
set -euo pipefail
umask 077
# Respect Railway/runtime TZ variable; default to Berlin with DST rules.
export TZ="${TZ:-Europe/Berlin}"
DB=/etc/x-ui/x-ui.db
export XUI_DB_FOLDER=/etc/x-ui
mkdir -p /etc/x-ui
export PORT="${PORT:-8080}"
DOMAIN="${RAILWAY_PUBLIC_DOMAIN:-localhost}"
U="${XUI_USERNAME:-POMP_NET_ADMIN}"
P="${XUI_PASSWORD:-}"

rnd() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-"$1"; }
secret() {
  local f="/etc/x-ui/pompnet-$1" v="${2:-}"
  if [ -n "$v" ]; then printf '%s' "$v" > "$f"; elif [ ! -s "$f" ]; then rnd "$3" > "$f"; fi
  tr -cd 'A-Za-z0-9_-' < "$f"
}
q() { sqlite3 "$DB" "$1"; }
set_default() {
  local key="$1" value="$2"
  if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$key';")" = "0" ]; then
    q "INSERT INTO settings(key,value) VALUES('$key','$value');"
  fi
}
backup_existing_database() {
  local backup_dir=/etc/x-ui/backups backup_file integrity stamp
  mkdir -p "$backup_dir"
  chmod 700 "$backup_dir"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
  backup_file="$backup_dir/x-ui-$stamp.db"
  sqlite3 "$DB" ".timeout 10000" ".backup '$backup_file'" || {
    echo "ERROR: SQLite backup failed; migration stopped." >&2; exit 1;
  }
  chmod 600 "$backup_file"
  integrity="$(sqlite3 "$backup_file" "PRAGMA integrity_check;" 2>/dev/null || true)"
  [ "$integrity" = "ok" ] || {
    echo "ERROR: SQLite backup integrity check failed; migration stopped." >&2
    rm -f "$backup_file"; exit 1;
  }
  echo "==> Verified pre-migration backup: $backup_file"
}
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+$'; then
    echo "ERROR: unsafe subscription path in database setting $key" >&2
    exit 1
  fi
  printf '%s' "${value#/}"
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
  echo "ERROR: XUI_PASSWORD must be at least 16 characters for a new database." >&2
  exit 1
fi

PANEL_PATH="$(secret panelpath "${XUI_PANEL_PATH:-pompnet}" 16)"
SUB_DEFAULT="${XUI_SUB_PATH:-sub}"
if ! printf '%s' "$SUB_DEFAULT" | grep -Eq '^[A-Za-z0-9._~-]+(/[A-Za-z0-9._~-]+)*$'; then
  echo "ERROR: invalid XUI_SUB_PATH" >&2; exit 1
fi
export PANEL_PATH WS_PATH="${WS_PATH:-/pomp-ws}" XHTTP_PATH="${XHTTP_PATH:-/pomp-xhttp}"

/app/x-ui migrate >/dev/null 2>&1 || {
  echo "ERROR: x-ui database migration failed; startup stopped." >&2; exit 1;
}
[ -s "$DB" ] || { echo "ERROR: x-ui database was not created." >&2; exit 1; }
/app/x-ui setting -port 2053 -listenIP 127.0.0.1 -webBasePath "/$PANEL_PATH/" >/dev/null

# Defaults are inserted only when absent. Existing user settings and subscription
# paths remain the source of truth across upgrades.
set_default subEnable true
set_default subListen 127.0.0.1
set_default subPort 2096
set_default subPath "/$SUB_DEFAULT/"
set_default subJsonPath "/$SUB_DEFAULT-json/"
set_default subClashPath "/$SUB_DEFAULT-clash/"
set_default subURI "https://$DOMAIN/$SUB_DEFAULT/"
set_default subJsonURI "https://$DOMAIN/$SUB_DEFAULT-json/"
set_default subClashURI "https://$DOMAIN/$SUB_DEFAULT-clash/"
set_default subDomain "$DOMAIN"

SUB_PATH="$(route_path subPath "/$SUB_DEFAULT")"
SUB_JSON_PATH="$(route_path subJsonPath "/$SUB_DEFAULT-json")"
SUB_CLASH_PATH="$(route_path subClashPath "/$SUB_DEFAULT-clash")"
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH

# Existing administrator credentials are never reset by an upgrade.
if [ "$DB_EXISTED" = "0" ]; then
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
  echo "==> Initial admin username (shown once): $U"
  if [ "$GENPW" = "1" ]; then
    echo "==> Initial admin password (shown once): $P"
  fi
else
  echo "==> Existing database detected; administrator credentials left unchanged."
fi

# Avoid duplicate managed transports when a previous managed POMP NET tag exists.
MANAGED="$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pompnet-ws','inbound-pompnet-xhttp','inbound-jinx-ws','inbound-jinx-xhttp','inbound-pomp-ws','inbound-pomp-xhttp');")"
if [ "$MANAGED" = "0" ]; then
  UUID="$(cat /proc/sys/kernel/random/uuid)"
  SUBID="$(rnd 32)"
  NOW="$(($(date +%s) * 1000))"
  CL() {
    printf '{"id":"%s","flow":"","email":"%s","limitIp":0,"totalGB":0,"expiryTime":0,"enable":true,"tgId":0,"subId":"%s","comment":"POMP NET MOHAMMAD","reset":0,"created_at":%s,"updated_at":%s}' "$UUID" "$1" "$SUBID" "$NOW" "$NOW"
  }
  EXT="[{\"forceTls\":\"tls\",\"dest\":\"$DOMAIN\",\"port\":443,\"remark\":\"\"}]"
  SNIFF='{"enabled":true,"destOverride":["http","tls","quic"],"metadataOnly":false,"routeOnly":true}'
  SOCK='"sockopt":{"tcpFastOpen":true,"tcpNoDelay":true,"tcpKeepAliveIdle":30,"tcpKeepAliveInterval":15}'
  WS="{\"network\":\"ws\",\"security\":\"none\",\"externalProxy\":$EXT,\"wsSettings\":{\"acceptProxyProtocol\":false,\"path\":\"$WS_PATH\",\"host\":\"\",\"headers\":{},\"heartbeatPeriod\":30},$SOCK}"
  XH="{\"network\":\"xhttp\",\"security\":\"none\",\"externalProxy\":$EXT,\"xhttpSettings\":{\"path\":\"$XHTTP_PATH\",\"host\":\"\",\"headers\":{},\"mode\":\"auto\",\"noSSEHeader\":false,\"xPaddingBytes\":\"100-1000\",\"scMaxEachPostBytes\":\"1000000\",\"scMaxBufferedPosts\":30},$SOCK}"
  ins() {
    q "INSERT INTO inbounds(user_id,up,down,total,all_time,remark,enable,expiry_time,traffic_reset,last_traffic_reset_time,listen,port,protocol,settings,stream_settings,tag,sniffing)
       VALUES(1,0,0,0,0,'$2',1,0,'never',0,'127.0.0.1',$1,'vless','{\"clients\":[$(CL "$5")],\"decryption\":\"none\",\"fallbacks\":[]}','$4','$3','$SNIFF');"
    local iid
    iid="$(q "SELECT id FROM inbounds WHERE tag='$3';")"
    q "INSERT INTO client_traffics(inbound_id,enable,email,up,down,all_time,expiry_time,total,reset,last_online) VALUES($iid,1,'$5',0,0,0,0,0,0,0);"
  }
  ins 10001 '💎 POMP NET MOHAMMAD | VIP · VLESS WS' inbound-pompnet-ws "$WS" 'pompnet-ws'
  ins 10002 '⚡ POMP NET MOHAMMAD | PREMIUM · VLESS XHTTP' inbound-pompnet-xhttp "$XH" 'pompnet-xhttp'
  echo "==> POMP NET managed inbounds created. Subscription: https://$DOMAIN/$SUB_PATH/$SUBID"
fi

# Refresh display names only for panel-managed inbounds; preserve IDs, clients, UUIDs, ports and transports.
q "UPDATE inbounds SET remark='💎 POMP NET MOHAMMAD | VIP · VLESS WS' WHERE tag IN ('inbound-pompnet-ws','inbound-jinx-ws','inbound-pomp-ws');"
q "UPDATE inbounds SET remark='⚡ POMP NET MOHAMMAD | PREMIUM · VLESS XHTTP' WHERE tag IN ('inbound-pompnet-xhttp','inbound-jinx-xhttp','inbound-pomp-xhttp');"

# Update public host only; preserve existing UUIDs, client rows, IDs, tags, ports and paths.
if [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pompnet-ws','inbound-pompnet-xhttp','inbound-jinx-ws','inbound-jinx-xhttp','inbound-pomp-ws','inbound-pomp-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'$.externalProxy[0]') IS NOT NULL;"
fi

echo "==> Panel: https://$DOMAIN/$PANEL_PATH/"
/app/x-ui &
XUI=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null' TERM INT
wait -n || true
kill $XUI $CAD 2>/dev/null || true
exit 1
