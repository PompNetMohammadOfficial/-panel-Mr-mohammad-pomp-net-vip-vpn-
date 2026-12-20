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
set_kv() { # key value (value must not contain single quotes)
  if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$1';")" = "0" ]; then
    q "INSERT INTO settings(key,value) VALUES('$1','$2');"
  else
    q "UPDATE settings SET value='$2' WHERE key='$1';"
  fi
}

GENPW=0

# Stable branded routes shared with Caddy; panel authentication remains enforced by 3x-ui.
PANEL_PATH="pomp-panel"
SUB_PATH="pomp-sub"
export PANEL_PATH SUB_PATH WS_PATH="${WS_PATH:-/pomp-ws}" XHTTP_PATH="${XHTTP_PATH:-/pomp-xhttp}"

DB_EXISTED=0
[ -s "$DB" ] && DB_EXISTED=1

# Never initialize a publicly reachable panel with the upstream admin/admin default.
# Check BEFORE migration creates a new database, so a failed first boot cannot bypass this guard.
if [ "$DB_EXISTED" = "0" ]; then
  if [ -z "$P" ] || [ "${#P}" -lt 16 ]; then
    echo "ERROR: first deployment requires XUI_PASSWORD with at least 16 characters; no database was initialized." >&2
    exit 1
  fi
fi

/app/x-ui migrate >/dev/null 2>&1 || { echo "ERROR: database migration failed; refusing to start" >&2; exit 1; }
[ -s "$DB" ] || { echo "ERROR: database was not created at $DB" >&2; exit 1; }

# Keep the panel's private listener and branded web route stable.
# For an existing database, do not rewrite subscription settings or create
# extra inbounds: those belong to the owner's source panel and must survive migration.
/app/x-ui setting -port 2053 -listenIP 127.0.0.1 -webBasePath "/$PANEL_PATH/" >/dev/null

# Route subscription URLs using the paths stored in the mounted database.
# Validate each value before exporting it to Caddy so database content cannot
# inject Caddy directives. Preserve legacy source paths; use POMP defaults only
# when a setting is absent/empty (new installs already seed these defaults).
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+
if [ "$DB_EXISTED" = "0" ]; then
  # POMP subscription defaults are applied only to a brand-new database.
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

  # Credentials are initialized only once, on a brand-new database.
  # On every later start, environment variables must never rotate or overwrite
  # credentials: the owner changes the password from inside the panel.
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
fi

if [ "$DB_EXISTED" = "0" ] && [ "$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp');")" = "0" ]; then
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
  ins 10001 '💎 POMP NET MOHAMMAD | VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VLESS WS'
  ins 10002 '🚀 POMP NET MOHAMMAD | VLESS XHTTP' inbound-pomp-xhttp "$XH" '🚀 POMP NET MOHAMMAD | VLESS XHTTP'
  # Printed ONCE (first seed only) – afterwards read it in the panel (client -> QR/info)
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_PATH/$SUBID"
fi

# Keep externalProxy host in sync only for the POMP inbounds created on first install.
if [ "$DB_EXISTED" = "0" ] && [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi
# Do not remove or rewrite files in a migrated data directory.

if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
  echo "==> Use the administrator credentials already stored in the mounted /etc/x-ui/x-ui.db."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/  (new-install username: $U)"
fi

/app/x-ui &
XUI=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null' TERM INT
wait -n || true
kill $XUI $CAD 2>/dev/null || true
exit 1
; then
    echo "ERROR: unsafe subscription path in database setting $key; refusing to start" >&2
    exit 1
  fi
  printf '%s' "$value"
}
SUB_PATH="$(route_path subPath /pomp-sub)"
SUB_JSON_PATH="$(route_path subJsonPath /pomp-sub-json)"
SUB_CLASH_PATH="$(route_path subClashPath /pomp-sub-clash)"
SUB_PORT="$(q "SELECT value FROM settings WHERE key='subPort' LIMIT 1;")"
[ -n "$SUB_PORT" ] || SUB_PORT=2096
if ! printf '%s' "$SUB_PORT" | grep -Eq '^[0-9]{1,5}
if [ "$DB_EXISTED" = "0" ]; then
  # POMP subscription defaults are applied only to a brand-new database.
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

  # Credentials are initialized only once, on a brand-new database.
  # On every later start, environment variables must never rotate or overwrite
  # credentials: the owner changes the password from inside the panel.
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
fi

if [ "$DB_EXISTED" = "0" ] && [ "$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp');")" = "0" ]; then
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
  ins 10001 '💎 POMP NET MOHAMMAD | VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VLESS WS'
  ins 10002 '🚀 POMP NET MOHAMMAD | VLESS XHTTP' inbound-pomp-xhttp "$XH" '🚀 POMP NET MOHAMMAD | VLESS XHTTP'
  # Printed ONCE (first seed only) – afterwards read it in the panel (client -> QR/info)
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_PATH/$SUBID"
fi

# Keep externalProxy host in sync only for the POMP inbounds created on first install.
if [ "$DB_EXISTED" = "0" ] && [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi
# Do not remove or rewrite files in a migrated data directory.

if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
  echo "==> Use the administrator credentials already stored in the mounted /etc/x-ui/x-ui.db."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/  (new-install username: $U)"
fi

/app/x-ui &
XUI=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null' TERM INT
wait -n || true
kill $XUI $CAD 2>/dev/null || true
exit 1
 || [ "$SUB_PORT" -lt 1 ] || [ "$SUB_PORT" -gt 65535 ]; then
  echo "ERROR: invalid subscription port in database; refusing to start" >&2
  exit 1
fi
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH SUB_PORT

if [ "$DB_EXISTED" = "0" ]; then
  # POMP subscription defaults are applied only to a brand-new database.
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

  # Credentials are initialized only once, on a brand-new database.
  # On every later start, environment variables must never rotate or overwrite
  # credentials: the owner changes the password from inside the panel.
  /app/x-ui setting -username "$U" -password "$P" >/dev/null
fi

if [ "$DB_EXISTED" = "0" ] && [ "$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp');")" = "0" ]; then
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
  ins 10001 '💎 POMP NET MOHAMMAD | VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VLESS WS'
  ins 10002 '🚀 POMP NET MOHAMMAD | VLESS XHTTP' inbound-pomp-xhttp "$XH" '🚀 POMP NET MOHAMMAD | VLESS XHTTP'
  # Printed ONCE (first seed only) – afterwards read it in the panel (client -> QR/info)
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_PATH/$SUBID"
fi

# Keep externalProxy host in sync only for the POMP inbounds created on first install.
if [ "$DB_EXISTED" = "0" ] && [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi
# Do not remove or rewrite files in a migrated data directory.

if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
  echo "==> Use the administrator credentials already stored in the mounted /etc/x-ui/x-ui.db."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/  (new-install username: $U)"
fi

/app/x-ui &
XUI=$!
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill $XUI $CAD 2>/dev/null' TERM INT
wait -n || true
kill $XUI $CAD 2>/dev/null || true
exit 1
