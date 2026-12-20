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
q() { sqlite3 "$DB" "$1"; }
set_kv() {
  local key="$1" value="$2" hex
  hex="$(printf '%s' "$value" | od -An -tx1 | tr -d ' \n')"
  if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$key';")" = "0" ]; then
    q "INSERT INTO settings(key,value) VALUES('$key',CAST(X'$hex' AS TEXT));"
  else
    q "UPDATE settings SET value=CAST(X'$hex' AS TEXT) WHERE key='$key';"
  fi
}

PANEL_PATH="pomp-panel"
SUB_DEFAULT="pomp-sub"
WS_PATH="${WS_PATH:-/pomp-ws}"
XHTTP_PATH="${XHTTP_PATH:-/pomp-xhttp}"
export PANEL_PATH WS_PATH XHTTP_PATH

DB_EXISTED=0
[ -s "$DB" ] && DB_EXISTED=1

# Snapshot subscription settings BEFORE migration. The migration command may
# normalize defaults, so capturing them afterward can already be too late.
declare -A SAVED_SETTING_PRESENT=()
declare -A SAVED_SETTING_VALUE=()
PRESERVED_KEYS=(subPath subJsonPath subClashPath subPort subJsonEnable subClashEnable subDomain subURI subJsonURI subClashURI)
if [ "$DB_EXISTED" = "1" ]; then
  for key in "${PRESERVED_KEYS[@]}"; do
    if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$key';")" != "0" ]; then
      SAVED_SETTING_PRESENT["$key"]=1
      SAVED_SETTING_VALUE["$key"]="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
    fi
  done
fi

# Never initialize a publicly reachable panel with the upstream admin/admin default.
if [ "$DB_EXISTED" = "0" ]; then
  if [ -z "$P" ] || [ "${#P}" -lt 16 ]; then
    echo "ERROR: first deployment requires XUI_PASSWORD with at least 16 characters; no database was initialized." >&2
    exit 1
  fi
fi

/app/x-ui migrate >/dev/null 2>&1 || { echo "ERROR: database migration failed; refusing to start" >&2; exit 1; }
[ -s "$DB" ] || { echo "ERROR: database was not created at $DB" >&2; exit 1; }

# Restore the pre-migration subscription settings after applying panel web settings.
# Keep the panel's private listener and branded web route stable.
# Existing administrator credentials are not modified by this command.
/app/x-ui setting -port 2053 -listenIP 127.0.0.1 -webBasePath "/$PANEL_PATH/" >/dev/null


if [ "$DB_EXISTED" = "0" ]; then
  set_kv subEnable true
  set_kv subListen 127.0.0.1
  set_kv subPort 2096
  set_kv subPath "/$SUB_DEFAULT/"
  set_kv subJsonPath "/$SUB_DEFAULT-json/"
  set_kv subClashPath "/$SUB_DEFAULT-clash/"
  set_kv subURI "https://$DOMAIN/$SUB_DEFAULT/"
  set_kv subJsonURI "https://$DOMAIN/$SUB_DEFAULT-json/"
  set_kv subClashURI "https://$DOMAIN/$SUB_DEFAULT-clash/"
  set_kv subDomain "$DOMAIN"

  # Credentials are initialized only once, on a brand-new database.
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
fi

if [ "$DB_EXISTED" = "0" ] && [ "$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp');")" = "0" ]; then
  UUID=$(cat /proc/sys/kernel/random/uuid)
  SUBID=$(rnd 32)
  NOW=$(($(date +%s) * 1000))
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
    local IID
    IID=$(q "SELECT id FROM inbounds WHERE tag='$3';")
    q "INSERT INTO client_traffics(inbound_id,enable,email,up,down,all_time,expiry_time,total,reset,last_online) VALUES($IID,1,'$5',0,0,0,0,0,0,0);"
  }
  ins 10001 '💎 POMP NET MOHAMMAD | VIP VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VIP VLESS WS'
  ins 10002 '⚡ POMP NET MOHAMMAD | PRIME VLESS XHTTP' inbound-pomp-xhttp "$XH" '⚡ POMP NET MOHAMMAD | PRIME VLESS XHTTP'
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_DEFAULT/$SUBID"
fi

# Only update externalProxy for the POMP inbounds created on first install.
if [ "$DB_EXISTED" = "0" ] && [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi


if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/ (new-install username: $U)"
fi

# Start x-ui first. Its own startup may normalize subscription defaults,
# so restore existing database values only after the daemon has completed startup.
 /app/x-ui &
XUI=$!
ready=0
for attempt in $(seq 1 60); do
  if (exec 3<>/dev/tcp/127.0.0.1/2053) 2>/dev/null; then
    exec 3>&-
    exec 3<&-
    ready=1
    break
  fi
  kill -0 "$XUI" 2>/dev/null || { echo "ERROR: x-ui exited before becoming ready" >&2; exit 1; }
  sleep 1
done
[ "$ready" = "1" ] || { echo "ERROR: x-ui did not become ready on 127.0.0.1:2053" >&2; exit 1; }

if [ "$DB_EXISTED" = "1" ]; then
  for key in "${PRESERVED_KEYS[@]}"; do
    if [ "${SAVED_SETTING_PRESENT[$key]:-0}" = "1" ]; then
      set_kv "$key" "${SAVED_SETTING_VALUE[$key]}"
    fi
  done
fi

# Read subscription routing from the database after first-install defaults are seeded.
# Reject unsafe path values before passing them into Caddy environment placeholders.
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+
trap 'kill $XUI $CAD 2>/dev/null || true' TERM INT
wait -n "$XUI" "$CAD" || true
kill "$XUI" "$CAD" 2>/dev/null || true
exit 1
; then
    echo "ERROR: unsafe subscription path in database setting $key; refusing to start" >&2
    exit 1
  fi
  printf '%s' "$value"
}
SUB_PATH="$(route_path subPath "/$SUB_DEFAULT")"
SUB_JSON_PATH="$(route_path subJsonPath "/$SUB_DEFAULT-json")"
SUB_CLASH_PATH="$(route_path subClashPath "/$SUB_DEFAULT-clash")"
SUB_PORT="$(q "SELECT value FROM settings WHERE key='subPort' LIMIT 1;")"
[ -n "$SUB_PORT" ] || SUB_PORT=2096
if ! printf '%s' "$SUB_PORT" | grep -Eq '^[0-9]{1,5}
trap 'kill $XUI $CAD 2>/dev/null || true' TERM INT
wait -n "$XUI" "$CAD" || true
kill "$XUI" "$CAD" 2>/dev/null || true
exit 1
 || [ "$SUB_PORT" -lt 1 ] || [ "$SUB_PORT" -gt 65535 ]; then
  echo "ERROR: invalid subscription port in database; refusing to start" >&2
  exit 1
fi
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH SUB_PORT

# Match the upstream Jinx deployment behavior: subscription links must use
# the current Railway public host after a database migration. Keep the
# original subscription paths, port, tokens and administrator credentials.
if ! printf '%s' "$DOMAIN" | grep -Eq '^[A-Za-z0-9.-]+
trap 'kill $XUI $CAD 2>/dev/null || true' TERM INT
wait -n "$XUI" "$CAD" || true
kill "$XUI" "$CAD" 2>/dev/null || true
exit 1
; then
  echo "ERROR: invalid Railway public domain; refusing to write subscription URLs" >&2
  exit 1
fi
set_kv subDomain "$DOMAIN"
set_kv subURI "https://$DOMAIN$SUB_PATH/"
set_kv subJsonURI "https://$DOMAIN$SUB_JSON_PATH/"
set_kv subClashURI "https://$DOMAIN$SUB_CLASH_PATH/"

caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null || true' TERM INT
wait -n "$XUI" "$CAD" || true
kill "$XUI" "$CAD" 2>/dev/null || true
exit 1
