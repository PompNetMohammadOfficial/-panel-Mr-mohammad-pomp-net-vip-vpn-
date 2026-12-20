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
WS_PATH="${WS_PATH:-/jinx}"
XHTTP_PATH="${XHTTP_PATH:-/jinx-x}"
JINX_DOMAIN="${JINX_DOMAIN:-pomp-control.invalid}"
export JINX_DOMAIN

# Validate externally supplied values before they reach SQLite, JSON or Caddy.
if [ "$DOMAIN" != "localhost" ] && ! printf '%s' "$DOMAIN" | grep -Eq '^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?\.)*[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$'; then
  echo "ERROR: invalid Railway public domain; refusing to initialize panel routes" >&2
  exit 1
fi
validate_transport_path() {
  local name="$1" value="$2"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+$'; then
    echo "ERROR: invalid $name; use a simple absolute URL path such as /pomp-ws" >&2
    exit 1
  fi
  printf '%s' "$value"
}
WS_PATH="$(validate_transport_path WS_PATH "$WS_PATH")"
XHTTP_PATH="$(validate_transport_path XHTTP_PATH "$XHTTP_PATH")"
if ! printf '%s' "$JINX_DOMAIN" | grep -Eq '^([A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?[.])*[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$'; then
  echo "ERROR: invalid JINX_DOMAIN; use a valid dedicated DNS host name" >&2
  exit 1
fi
if [ "$WS_PATH" = "$XHTTP_PATH" ]; then
  echo "ERROR: WS_PATH and XHTTP_PATH must be different" >&2
  exit 1
fi
rnd() { head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' | cut -c1-"$1"; }
q() { sqlite3 "$DB" "$1"; }
set_kv() {
  if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$1';")" = "0" ]; then
    q "INSERT INTO settings(key,value) VALUES('$1','$2');"
  else
    q "UPDATE settings SET value='$2' WHERE key='$1';"
  fi
}
set_default_kv() {
  if [ "$(q "SELECT COUNT(*) FROM settings WHERE key='$1';")" = "0" ]; then
    q "INSERT INTO settings(key,value) VALUES('$1','$2');"
  fi
}

PANEL_PATH="${XUI_PANEL_PATH:-pomp-panel}"
SUB_DEFAULT="${XUI_SUB_PATH:-sub}"
if ! printf '%s' "$PANEL_PATH" | grep -Eq '^[A-Za-z0-9_-]{1,64}
WS_PATH="${WS_PATH:-/jinx}"
XHTTP_PATH="${XHTTP_PATH:-/jinx-x}"
export PANEL_PATH WS_PATH XHTTP_PATH

DB_EXISTED=0
[ -s "$DB" ] && DB_EXISTED=1

# A schema migration must never be the first operation against the only copy
# of a user's persistent database. SQLite's backup API includes committed WAL
# pages and produces a consistent snapshot while the database is online.
backup_existing_database() {
  local backup_dir="/etc/x-ui/backups"
  local backup_file integrity stamp
  mkdir -p "$backup_dir"
  chmod 700 "$backup_dir"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
  backup_file="$backup_dir/x-ui-$stamp.db"
  if ! sqlite3 "$DB" ".timeout 10000" ".backup '$backup_file'"; then
    echo "ERROR: could not create a pre-migration database backup; refusing to continue" >&2
    exit 1
  fi
  chmod 600 "$backup_file"
  integrity="$(sqlite3 "$backup_file" "PRAGMA integrity_check;" 2>/dev/null || true)"
  if [ "$integrity" != "ok" ]; then
    echo "ERROR: pre-migration database backup failed integrity_check; refusing to continue" >&2
    rm -f "$backup_file"
    exit 1
  fi
  echo "==> Verified pre-migration database backup: $backup_file"
  # Retain the ten newest verified snapshots; never touch the live database.
  local -a backups=()
  mapfile -t backups < <(ls -1t "$backup_dir"/x-ui-*.db 2>/dev/null || true)
  local i
  for ((i=10; i<${#backups[@]}; i++)); do
    rm -f -- "${backups[$i]}"
  done
}

if [ "$DB_EXISTED" = "1" ]; then
  backup_existing_database
fi

# A fresh installation must never expose the panel with admin/admin.
# Generate a high-entropy password when none is supplied; accept explicit
# passwords only when they meet the documented minimum length.
GENPW=0
if [ "$DB_EXISTED" = "0" ]; then
  if [ -z "$P" ]; then
    P="$(rnd 48)"
    GENPW=1
  elif [ "${#P}" -lt 16 ]; then
    echo "ERROR: XUI_PASSWORD must be at least 16 characters for a new installation" >&2
    exit 1
  fi
fi

/app/x-ui migrate >/dev/null 2>&1 || { echo "ERROR: database migration failed; refusing to start" >&2; exit 1; }
[ -s "$DB" ] || { echo "ERROR: database was not created at $DB" >&2; exit 1; }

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
  if [ "$GENPW" = "1" ]; then
    echo "==> Initial admin credentials (shown once): $U / $P"
  fi
fi

# Never overwrite administrator credentials on an existing persistent database.
# Existing installations keep their original administrator login; credentials
# from environment variables are used only when initializing an empty database.
if [ "$DB_EXISTED" = "1" ]; then
  echo "==> Existing database detected: original administrator username/password were left unchanged."
fi

# Make the effective first-install credentials available to the embedded control-plane
# API as well. In particular, P may have been generated above while the incoming
# XUI_PASSWORD environment variable was empty. Existing DB credentials are never
# changed here; for an existing DB, the operator must supply its real credentials.
if [ "$DB_EXISTED" = "0" ]; then
  export XUI_USERNAME="$U"
  export XUI_PASSWORD="$P"
fi

# Fill missing Jinx-compatible subscription defaults without overwriting
# values already stored in the user's persistent database.
set_default_kv subEnable true
set_default_kv subListen 127.0.0.1
set_default_kv subPort 2096
set_default_kv subPath "/$SUB_DEFAULT/"
set_default_kv subJsonPath "/$SUB_DEFAULT-json/"
set_default_kv subClashPath "/$SUB_DEFAULT-clash/"
set_default_kv subJsonEnable true
set_default_kv subClashEnable true

MANAGED_INBOUND_COUNT="$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp','inbound-jinx-ws','inbound-jinx-xhttp');")"
# Match Jinx: seed the two managed transports whenever they are absent,
# including an existing database. Existing custom inbounds are left untouched.
if [ "$MANAGED_INBOUND_COUNT" = "0" ]; then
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
  ins 10001 '💎 POMP NET MOHAMMAD | VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VLESS WS'
  ins 10002 '🚀 POMP NET MOHAMMAD | VLESS XHTTP' inbound-pomp-xhttp "$XH" '🚀 POMP NET MOHAMMAD | VLESS XHTTP'
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_DEFAULT/$SUBID"
fi

# Read subscription routing from the database after first-install defaults are seeded.
# Reject unsafe path values before passing them into Caddy environment placeholders.
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+$'; then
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
if ! printf '%s' "$SUB_PORT" | grep -Eq '^[0-9]{1,5}$' || [ "$SUB_PORT" -lt 1 ] || [ "$SUB_PORT" -gt 65535 ]; then
  echo "ERROR: invalid subscription port in database; refusing to start" >&2
  exit 1
fi
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH SUB_PORT

# Start the Jinx management UI only on an explicitly configured dedicated host.
# The 3x-ui SQLite database remains the single source of truth for VPN clients.
JINX_PID=""
if [ "$JINX_DOMAIN" != "pomp-control.invalid" ] && [ "${POMP_JINX_ENABLED:-1}" = "1" ]; then
  export XUI_BASE_URL="${XUI_BASE_URL:-http://127.0.0.1:2053/$PANEL_PATH/}"
  export XUI_USERNAME="${XUI_USERNAME:-$U}"
  export XUI_PASSWORD="${XUI_PASSWORD:-$P}"
  CORE_INBOUND_ID="${XUI_INBOUND_ID:-$(q "SELECT id FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-jinx-ws') ORDER BY CASE tag WHEN 'inbound-pomp-ws' THEN 0 ELSE 1 END LIMIT 1;")}"
  if [ -z "$CORE_INBOUND_ID" ]; then
    CORE_INBOUND_ID="$(q "SELECT id FROM inbounds WHERE tag IN ('inbound-pomp-xhttp','inbound-jinx-xhttp') ORDER BY CASE tag WHEN 'inbound-pomp-xhttp' THEN 0 ELSE 1 END LIMIT 1;")"
  fi
  export XUI_INBOUND_ID="$CORE_INBOUND_ID"
  export XUI_SUB_URL_TEMPLATE="${XUI_SUB_URL_TEMPLATE:-https://$JINX_DOMAIN$SUB_PATH/{sub_id}}"
  export XUI_SUB_FETCH_TEMPLATE="${XUI_SUB_FETCH_TEMPLATE:-http://127.0.0.1:$SUB_PORT$SUB_PATH/{sub_id}}"
  export XUI_SUB_FETCH_HOST="${XUI_SUB_FETCH_HOST:-$DOMAIN}"
  export ADMIN_USERNAME="${POMP_JINX_ADMIN_USERNAME:-$XUI_USERNAME}"
  export ADMIN_PASSWORD="${POMP_JINX_ADMIN_PASSWORD:-}"
  export DATA_DIR="${POMP_JINX_DATA_DIR:-/etc/x-ui/pomp-jinx-data}"
  export POMP_CORE_PORT=443
  case "$XUI_INBOUND_ID" in
    ""|*[!0-9]*)
      POMP_JINX_ENABLED=0
      echo "WARNING: Jinx control plane disabled: no numeric managed inbound was found."
      ;;
    *)
      CORE_PROTOCOL="$(q "SELECT protocol FROM inbounds WHERE id=$XUI_INBOUND_ID LIMIT 1;")"
      CORE_NETWORK="$(q "SELECT json_extract(stream_settings,'$.network') FROM inbounds WHERE id=$XUI_INBOUND_ID LIMIT 1;")"
      if [ "$CORE_PROTOCOL" = "vless" ] && [ "$CORE_NETWORK" = "ws" ]; then
        export POMP_CORE_PROTOCOL="vless-ws"
      elif [ "$CORE_PROTOCOL" = "vless" ] && [ "$CORE_NETWORK" = "xhttp" ]; then
        export POMP_CORE_PROTOCOL="xhttp-stream-up"
      elif [ "$CORE_PROTOCOL" = "trojan" ] && [ "$CORE_NETWORK" = "ws" ]; then
        export POMP_CORE_PROTOCOL="trojan-ws"
      else
        echo "WARNING: Jinx control plane disabled: selected inbound protocol/transport is not supported."
        XUI_INBOUND_ID=""
        export XUI_INBOUND_ID
      fi
      if [ -n "$XUI_INBOUND_ID" ] && [ -n "$ADMIN_USERNAME" ] && [ -n "$POMP_JINX_ADMIN_PASSWORD" ] && [ -n "$XUI_USERNAME" ] && [ -n "$XUI_PASSWORD" ]; then
        mkdir -p "$DATA_DIR"
        chmod 700 "$DATA_DIR"
        # Import an optional legacy Jinx data volume without overwriting either
        # an existing destination or the original source files.
        LEGACY_DATA_DIR="${POMP_JINX_LEGACY_DATA_DIR:-/data}"
        python3 - "$LEGACY_DATA_DIR" "$DATA_DIR" <<'PY'
import json
import os
import pathlib
import sys

source = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2])
state_source = source / "technamooz_state.json"
state_target = target / "technamooz_state.json"
if state_source.is_file() and not state_target.exists():
    raw = state_source.read_bytes()
    data = json.loads(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise SystemExit("Legacy Jinx state root is not an object; refusing import")
    for key in ("links", "subs", "telegram"):
        value = data.get(key, {})
        if not isinstance(value, dict):
            raise SystemExit(f"Legacy Jinx state {key} is invalid; refusing import")
        if key in ("links", "subs") and any(not isinstance(item, dict) for item in value.values()):
            raise SystemExit(f"Legacy Jinx state {key} contains invalid entries; refusing import")
    tmp = state_target.with_suffix(".import.tmp")
    with tmp.open("wb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp, 0o600)
    os.replace(tmp, state_target)
    print(f"==> Imported legacy Jinx metadata: {len(data.get('links', {}))} links, {len(data.get('subs', {}))} groups; source retained.")

secret_source = source / "technamooz_secret.key"
secret_target = target / "technamooz_secret.key"
if secret_source.is_file() and not secret_target.exists():
    secret = secret_source.read_text(encoding="utf-8").strip()
    if not secret:
        raise SystemExit("Legacy Jinx secret is empty; refusing import")
    tmp = secret_target.with_suffix(".import.tmp")
    with tmp.open("w", encoding="utf-8") as stream:
        stream.write(secret + "\n")
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp, 0o600)
    os.replace(tmp, secret_target)
    print("==> Imported legacy Jinx secret; source retained.")
PY
        POMP_JINX_ENABLED=1
        echo "==> POMP NET MOHAMMAD control plane enabled on https://$JINX_DOMAIN"
      else
        POMP_JINX_ENABLED=0
        echo "WARNING: Jinx control plane disabled: configure the core credentials and POMP_JINX_ADMIN_PASSWORD securely."
      fi
      ;;
  esac
else
  POMP_JINX_ENABLED=0
  echo "==> Embedded control plane disabled; configure JINX_DOMAIN to a dedicated DNS host to enable it."
fi

# Public host was validated before any database writes above.

# Keep managed transports on the Jinx-compatible WS/XHTTP endpoints.
# Only project-managed tags are migrated; custom inbounds remain untouched.
q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.wsSettings.path','$WS_PATH') WHERE tag IN ('inbound-pomp-ws','inbound-jinx-ws') AND json_valid(stream_settings);"
q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.xhttpSettings.path','$XHTTP_PATH') WHERE tag IN ('inbound-pomp-xhttp','inbound-jinx-xhttp') AND json_valid(stream_settings);"

# Keep the public proxy destination in sync for only managed inbounds.
if [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp','inbound-jinx-ws','inbound-jinx-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi


# Preserve source subscription paths, port and tokens while updating only the
# public host and absolute URLs for this deployment.
set_kv subDomain "$DOMAIN"
set_kv subURI "https://$DOMAIN$SUB_PATH/"
set_kv subJsonURI "https://$DOMAIN$SUB_JSON_PATH/"
set_kv subClashURI "https://$DOMAIN$SUB_CLASH_PATH/"

if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/ (new-install username: $U)"
fi

/app/x-ui &
XUI=$!
if [ "${POMP_JINX_ENABLED:-0}" = "1" ]; then
  cd /opt/jinx
  /opt/jinx-venv/bin/uvicorn main:app --host 127.0.0.1 --port 8000 &
  JINX_PID=$!
  cd /app
fi
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill "$XUI" "$CAD" ${JINX_PID:-} 2>/dev/null || true' TERM INT
if [ -n "$JINX_PID" ]; then
  wait -n "$XUI" "$CAD" "$JINX_PID" || true
else
  wait -n "$XUI" "$CAD" || true
fi
kill "$XUI" "$CAD" ${JINX_PID:-} 2>/dev/null || true
exit 1
; then
  echo "ERROR: invalid XUI_PANEL_PATH" >&2
  exit 1
fi
if ! printf '%s' "$SUB_DEFAULT" | grep -Eq '^[A-Za-z0-9_-]{1,64}
WS_PATH="${WS_PATH:-/jinx}"
XHTTP_PATH="${XHTTP_PATH:-/jinx-x}"
export PANEL_PATH WS_PATH XHTTP_PATH

DB_EXISTED=0
[ -s "$DB" ] && DB_EXISTED=1

# A schema migration must never be the first operation against the only copy
# of a user's persistent database. SQLite's backup API includes committed WAL
# pages and produces a consistent snapshot while the database is online.
backup_existing_database() {
  local backup_dir="/etc/x-ui/backups"
  local backup_file integrity stamp
  mkdir -p "$backup_dir"
  chmod 700 "$backup_dir"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
  backup_file="$backup_dir/x-ui-$stamp.db"
  if ! sqlite3 "$DB" ".timeout 10000" ".backup '$backup_file'"; then
    echo "ERROR: could not create a pre-migration database backup; refusing to continue" >&2
    exit 1
  fi
  chmod 600 "$backup_file"
  integrity="$(sqlite3 "$backup_file" "PRAGMA integrity_check;" 2>/dev/null || true)"
  if [ "$integrity" != "ok" ]; then
    echo "ERROR: pre-migration database backup failed integrity_check; refusing to continue" >&2
    rm -f "$backup_file"
    exit 1
  fi
  echo "==> Verified pre-migration database backup: $backup_file"
  # Retain the ten newest verified snapshots; never touch the live database.
  local -a backups=()
  mapfile -t backups < <(ls -1t "$backup_dir"/x-ui-*.db 2>/dev/null || true)
  local i
  for ((i=10; i<${#backups[@]}; i++)); do
    rm -f -- "${backups[$i]}"
  done
}

if [ "$DB_EXISTED" = "1" ]; then
  backup_existing_database
fi

# A fresh installation must never expose the panel with admin/admin.
# Generate a high-entropy password when none is supplied; accept explicit
# passwords only when they meet the documented minimum length.
GENPW=0
if [ "$DB_EXISTED" = "0" ]; then
  if [ -z "$P" ]; then
    P="$(rnd 48)"
    GENPW=1
  elif [ "${#P}" -lt 16 ]; then
    echo "ERROR: XUI_PASSWORD must be at least 16 characters for a new installation" >&2
    exit 1
  fi
fi

/app/x-ui migrate >/dev/null 2>&1 || { echo "ERROR: database migration failed; refusing to start" >&2; exit 1; }
[ -s "$DB" ] || { echo "ERROR: database was not created at $DB" >&2; exit 1; }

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
  if [ "$GENPW" = "1" ]; then
    echo "==> Initial admin credentials (shown once): $U / $P"
  fi
fi

# Never overwrite administrator credentials on an existing persistent database.
# Existing installations keep their original administrator login; credentials
# from environment variables are used only when initializing an empty database.
if [ "$DB_EXISTED" = "1" ]; then
  echo "==> Existing database detected: original administrator username/password were left unchanged."
fi

# Make the effective first-install credentials available to the embedded control-plane
# API as well. In particular, P may have been generated above while the incoming
# XUI_PASSWORD environment variable was empty. Existing DB credentials are never
# changed here; for an existing DB, the operator must supply its real credentials.
if [ "$DB_EXISTED" = "0" ]; then
  export XUI_USERNAME="$U"
  export XUI_PASSWORD="$P"
fi

# Fill missing Jinx-compatible subscription defaults without overwriting
# values already stored in the user's persistent database.
set_default_kv subEnable true
set_default_kv subListen 127.0.0.1
set_default_kv subPort 2096
set_default_kv subPath "/$SUB_DEFAULT/"
set_default_kv subJsonPath "/$SUB_DEFAULT-json/"
set_default_kv subClashPath "/$SUB_DEFAULT-clash/"
set_default_kv subJsonEnable true
set_default_kv subClashEnable true

MANAGED_INBOUND_COUNT="$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp','inbound-jinx-ws','inbound-jinx-xhttp');")"
# Match Jinx: seed the two managed transports whenever they are absent,
# including an existing database. Existing custom inbounds are left untouched.
if [ "$MANAGED_INBOUND_COUNT" = "0" ]; then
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
  ins 10001 '💎 POMP NET MOHAMMAD | VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VLESS WS'
  ins 10002 '🚀 POMP NET MOHAMMAD | VLESS XHTTP' inbound-pomp-xhttp "$XH" '🚀 POMP NET MOHAMMAD | VLESS XHTTP'
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_DEFAULT/$SUBID"
fi

# Read subscription routing from the database after first-install defaults are seeded.
# Reject unsafe path values before passing them into Caddy environment placeholders.
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+$'; then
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
if ! printf '%s' "$SUB_PORT" | grep -Eq '^[0-9]{1,5}$' || [ "$SUB_PORT" -lt 1 ] || [ "$SUB_PORT" -gt 65535 ]; then
  echo "ERROR: invalid subscription port in database; refusing to start" >&2
  exit 1
fi
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH SUB_PORT

# Start the Jinx management UI only on an explicitly configured dedicated host.
# The 3x-ui SQLite database remains the single source of truth for VPN clients.
JINX_PID=""
if [ "$JINX_DOMAIN" != "pomp-control.invalid" ] && [ "${POMP_JINX_ENABLED:-1}" = "1" ]; then
  export XUI_BASE_URL="${XUI_BASE_URL:-http://127.0.0.1:2053/$PANEL_PATH/}"
  export XUI_USERNAME="${XUI_USERNAME:-$U}"
  export XUI_PASSWORD="${XUI_PASSWORD:-$P}"
  CORE_INBOUND_ID="${XUI_INBOUND_ID:-$(q "SELECT id FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-jinx-ws') ORDER BY CASE tag WHEN 'inbound-pomp-ws' THEN 0 ELSE 1 END LIMIT 1;")}"
  if [ -z "$CORE_INBOUND_ID" ]; then
    CORE_INBOUND_ID="$(q "SELECT id FROM inbounds WHERE tag IN ('inbound-pomp-xhttp','inbound-jinx-xhttp') ORDER BY CASE tag WHEN 'inbound-pomp-xhttp' THEN 0 ELSE 1 END LIMIT 1;")"
  fi
  export XUI_INBOUND_ID="$CORE_INBOUND_ID"
  export XUI_SUB_URL_TEMPLATE="${XUI_SUB_URL_TEMPLATE:-https://$JINX_DOMAIN$SUB_PATH/{sub_id}}"
  export XUI_SUB_FETCH_TEMPLATE="${XUI_SUB_FETCH_TEMPLATE:-http://127.0.0.1:$SUB_PORT$SUB_PATH/{sub_id}}"
  export XUI_SUB_FETCH_HOST="${XUI_SUB_FETCH_HOST:-$DOMAIN}"
  export ADMIN_USERNAME="${POMP_JINX_ADMIN_USERNAME:-$XUI_USERNAME}"
  export ADMIN_PASSWORD="${POMP_JINX_ADMIN_PASSWORD:-}"
  export DATA_DIR="${POMP_JINX_DATA_DIR:-/etc/x-ui/pomp-jinx-data}"
  export POMP_CORE_PORT=443
  case "$XUI_INBOUND_ID" in
    ""|*[!0-9]*)
      POMP_JINX_ENABLED=0
      echo "WARNING: Jinx control plane disabled: no numeric managed inbound was found."
      ;;
    *)
      CORE_PROTOCOL="$(q "SELECT protocol FROM inbounds WHERE id=$XUI_INBOUND_ID LIMIT 1;")"
      CORE_NETWORK="$(q "SELECT json_extract(stream_settings,'$.network') FROM inbounds WHERE id=$XUI_INBOUND_ID LIMIT 1;")"
      if [ "$CORE_PROTOCOL" = "vless" ] && [ "$CORE_NETWORK" = "ws" ]; then
        export POMP_CORE_PROTOCOL="vless-ws"
      elif [ "$CORE_PROTOCOL" = "vless" ] && [ "$CORE_NETWORK" = "xhttp" ]; then
        export POMP_CORE_PROTOCOL="xhttp-stream-up"
      elif [ "$CORE_PROTOCOL" = "trojan" ] && [ "$CORE_NETWORK" = "ws" ]; then
        export POMP_CORE_PROTOCOL="trojan-ws"
      else
        echo "WARNING: Jinx control plane disabled: selected inbound protocol/transport is not supported."
        XUI_INBOUND_ID=""
        export XUI_INBOUND_ID
      fi
      if [ -n "$XUI_INBOUND_ID" ] && [ -n "$ADMIN_USERNAME" ] && [ -n "$POMP_JINX_ADMIN_PASSWORD" ] && [ -n "$XUI_USERNAME" ] && [ -n "$XUI_PASSWORD" ]; then
        mkdir -p "$DATA_DIR"
        chmod 700 "$DATA_DIR"
        # Import an optional legacy Jinx data volume without overwriting either
        # an existing destination or the original source files.
        LEGACY_DATA_DIR="${POMP_JINX_LEGACY_DATA_DIR:-/data}"
        python3 - "$LEGACY_DATA_DIR" "$DATA_DIR" <<'PY'
import json
import os
import pathlib
import sys

source = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2])
state_source = source / "technamooz_state.json"
state_target = target / "technamooz_state.json"
if state_source.is_file() and not state_target.exists():
    raw = state_source.read_bytes()
    data = json.loads(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise SystemExit("Legacy Jinx state root is not an object; refusing import")
    for key in ("links", "subs", "telegram"):
        value = data.get(key, {})
        if not isinstance(value, dict):
            raise SystemExit(f"Legacy Jinx state {key} is invalid; refusing import")
        if key in ("links", "subs") and any(not isinstance(item, dict) for item in value.values()):
            raise SystemExit(f"Legacy Jinx state {key} contains invalid entries; refusing import")
    tmp = state_target.with_suffix(".import.tmp")
    with tmp.open("wb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp, 0o600)
    os.replace(tmp, state_target)
    print(f"==> Imported legacy Jinx metadata: {len(data.get('links', {}))} links, {len(data.get('subs', {}))} groups; source retained.")

secret_source = source / "technamooz_secret.key"
secret_target = target / "technamooz_secret.key"
if secret_source.is_file() and not secret_target.exists():
    secret = secret_source.read_text(encoding="utf-8").strip()
    if not secret:
        raise SystemExit("Legacy Jinx secret is empty; refusing import")
    tmp = secret_target.with_suffix(".import.tmp")
    with tmp.open("w", encoding="utf-8") as stream:
        stream.write(secret + "\n")
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp, 0o600)
    os.replace(tmp, secret_target)
    print("==> Imported legacy Jinx secret; source retained.")
PY
        POMP_JINX_ENABLED=1
        echo "==> POMP NET MOHAMMAD control plane enabled on https://$JINX_DOMAIN"
      else
        POMP_JINX_ENABLED=0
        echo "WARNING: Jinx control plane disabled: configure the core credentials and POMP_JINX_ADMIN_PASSWORD securely."
      fi
      ;;
  esac
else
  POMP_JINX_ENABLED=0
  echo "==> Embedded control plane disabled; configure JINX_DOMAIN to a dedicated DNS host to enable it."
fi

# Public host was validated before any database writes above.

# Keep managed transports on the Jinx-compatible WS/XHTTP endpoints.
# Only project-managed tags are migrated; custom inbounds remain untouched.
q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.wsSettings.path','$WS_PATH') WHERE tag IN ('inbound-pomp-ws','inbound-jinx-ws') AND json_valid(stream_settings);"
q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.xhttpSettings.path','$XHTTP_PATH') WHERE tag IN ('inbound-pomp-xhttp','inbound-jinx-xhttp') AND json_valid(stream_settings);"

# Keep the public proxy destination in sync for only managed inbounds.
if [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp','inbound-jinx-ws','inbound-jinx-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi


# Preserve source subscription paths, port and tokens while updating only the
# public host and absolute URLs for this deployment.
set_kv subDomain "$DOMAIN"
set_kv subURI "https://$DOMAIN$SUB_PATH/"
set_kv subJsonURI "https://$DOMAIN$SUB_JSON_PATH/"
set_kv subClashURI "https://$DOMAIN$SUB_CLASH_PATH/"

if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/ (new-install username: $U)"
fi

/app/x-ui &
XUI=$!
if [ "${POMP_JINX_ENABLED:-0}" = "1" ]; then
  cd /opt/jinx
  /opt/jinx-venv/bin/uvicorn main:app --host 127.0.0.1 --port 8000 &
  JINX_PID=$!
  cd /app
fi
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill "$XUI" "$CAD" ${JINX_PID:-} 2>/dev/null || true' TERM INT
if [ -n "$JINX_PID" ]; then
  wait -n "$XUI" "$CAD" "$JINX_PID" || true
else
  wait -n "$XUI" "$CAD" || true
fi
kill "$XUI" "$CAD" ${JINX_PID:-} 2>/dev/null || true
exit 1
; then
  echo "ERROR: invalid XUI_SUB_PATH" >&2
  exit 1
fi
WS_PATH="${WS_PATH:-/jinx}"
XHTTP_PATH="${XHTTP_PATH:-/jinx-x}"
export PANEL_PATH WS_PATH XHTTP_PATH

DB_EXISTED=0
[ -s "$DB" ] && DB_EXISTED=1

# A schema migration must never be the first operation against the only copy
# of a user's persistent database. SQLite's backup API includes committed WAL
# pages and produces a consistent snapshot while the database is online.
backup_existing_database() {
  local backup_dir="/etc/x-ui/backups"
  local backup_file integrity stamp
  mkdir -p "$backup_dir"
  chmod 700 "$backup_dir"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$RANDOM"
  backup_file="$backup_dir/x-ui-$stamp.db"
  if ! sqlite3 "$DB" ".timeout 10000" ".backup '$backup_file'"; then
    echo "ERROR: could not create a pre-migration database backup; refusing to continue" >&2
    exit 1
  fi
  chmod 600 "$backup_file"
  integrity="$(sqlite3 "$backup_file" "PRAGMA integrity_check;" 2>/dev/null || true)"
  if [ "$integrity" != "ok" ]; then
    echo "ERROR: pre-migration database backup failed integrity_check; refusing to continue" >&2
    rm -f "$backup_file"
    exit 1
  fi
  echo "==> Verified pre-migration database backup: $backup_file"
  # Retain the ten newest verified snapshots; never touch the live database.
  local -a backups=()
  mapfile -t backups < <(ls -1t "$backup_dir"/x-ui-*.db 2>/dev/null || true)
  local i
  for ((i=10; i<${#backups[@]}; i++)); do
    rm -f -- "${backups[$i]}"
  done
}

if [ "$DB_EXISTED" = "1" ]; then
  backup_existing_database
fi

# A fresh installation must never expose the panel with admin/admin.
# Generate a high-entropy password when none is supplied; accept explicit
# passwords only when they meet the documented minimum length.
GENPW=0
if [ "$DB_EXISTED" = "0" ]; then
  if [ -z "$P" ]; then
    P="$(rnd 48)"
    GENPW=1
  elif [ "${#P}" -lt 16 ]; then
    echo "ERROR: XUI_PASSWORD must be at least 16 characters for a new installation" >&2
    exit 1
  fi
fi

/app/x-ui migrate >/dev/null 2>&1 || { echo "ERROR: database migration failed; refusing to start" >&2; exit 1; }
[ -s "$DB" ] || { echo "ERROR: database was not created at $DB" >&2; exit 1; }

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
  if [ "$GENPW" = "1" ]; then
    echo "==> Initial admin credentials (shown once): $U / $P"
  fi
fi

# Never overwrite administrator credentials on an existing persistent database.
# Existing installations keep their original administrator login; credentials
# from environment variables are used only when initializing an empty database.
if [ "$DB_EXISTED" = "1" ]; then
  echo "==> Existing database detected: original administrator username/password were left unchanged."
fi

# Make the effective first-install credentials available to the embedded control-plane
# API as well. In particular, P may have been generated above while the incoming
# XUI_PASSWORD environment variable was empty. Existing DB credentials are never
# changed here; for an existing DB, the operator must supply its real credentials.
if [ "$DB_EXISTED" = "0" ]; then
  export XUI_USERNAME="$U"
  export XUI_PASSWORD="$P"
fi

# Fill missing Jinx-compatible subscription defaults without overwriting
# values already stored in the user's persistent database.
set_default_kv subEnable true
set_default_kv subListen 127.0.0.1
set_default_kv subPort 2096
set_default_kv subPath "/$SUB_DEFAULT/"
set_default_kv subJsonPath "/$SUB_DEFAULT-json/"
set_default_kv subClashPath "/$SUB_DEFAULT-clash/"
set_default_kv subJsonEnable true
set_default_kv subClashEnable true

MANAGED_INBOUND_COUNT="$(q "SELECT COUNT(*) FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp','inbound-jinx-ws','inbound-jinx-xhttp');")"
# Match Jinx: seed the two managed transports whenever they are absent,
# including an existing database. Existing custom inbounds are left untouched.
if [ "$MANAGED_INBOUND_COUNT" = "0" ]; then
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
  ins 10001 '💎 POMP NET MOHAMMAD | VLESS WS' inbound-pomp-ws "$WS" '💎 POMP NET MOHAMMAD | VLESS WS'
  ins 10002 '🚀 POMP NET MOHAMMAD | VLESS XHTTP' inbound-pomp-xhttp "$XH" '🚀 POMP NET MOHAMMAD | VLESS XHTTP'
  echo "==> POMP NET MOHAMMAD inbounds ready. Sub: https://$DOMAIN/$SUB_DEFAULT/$SUBID"
fi

# Read subscription routing from the database after first-install defaults are seeded.
# Reject unsafe path values before passing them into Caddy environment placeholders.
route_path() {
  local key="$1" fallback="$2" value
  value="$(q "SELECT value FROM settings WHERE key='$key' LIMIT 1;")"
  [ -n "$value" ] || value="$fallback"
  case "$value" in /*) ;; *) value="/$value" ;; esac
  value="${value%/}"
  if ! printf '%s' "$value" | grep -Eq '^(/[A-Za-z0-9._~-]+)+$'; then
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
if ! printf '%s' "$SUB_PORT" | grep -Eq '^[0-9]{1,5}$' || [ "$SUB_PORT" -lt 1 ] || [ "$SUB_PORT" -gt 65535 ]; then
  echo "ERROR: invalid subscription port in database; refusing to start" >&2
  exit 1
fi
export SUB_PATH SUB_JSON_PATH SUB_CLASH_PATH SUB_PORT

# Start the Jinx management UI only on an explicitly configured dedicated host.
# The 3x-ui SQLite database remains the single source of truth for VPN clients.
JINX_PID=""
if [ "$JINX_DOMAIN" != "pomp-control.invalid" ] && [ "${POMP_JINX_ENABLED:-1}" = "1" ]; then
  export XUI_BASE_URL="${XUI_BASE_URL:-http://127.0.0.1:2053/$PANEL_PATH/}"
  export XUI_USERNAME="${XUI_USERNAME:-$U}"
  export XUI_PASSWORD="${XUI_PASSWORD:-$P}"
  CORE_INBOUND_ID="${XUI_INBOUND_ID:-$(q "SELECT id FROM inbounds WHERE tag IN ('inbound-pomp-ws','inbound-jinx-ws') ORDER BY CASE tag WHEN 'inbound-pomp-ws' THEN 0 ELSE 1 END LIMIT 1;")}"
  if [ -z "$CORE_INBOUND_ID" ]; then
    CORE_INBOUND_ID="$(q "SELECT id FROM inbounds WHERE tag IN ('inbound-pomp-xhttp','inbound-jinx-xhttp') ORDER BY CASE tag WHEN 'inbound-pomp-xhttp' THEN 0 ELSE 1 END LIMIT 1;")"
  fi
  export XUI_INBOUND_ID="$CORE_INBOUND_ID"
  export XUI_SUB_URL_TEMPLATE="${XUI_SUB_URL_TEMPLATE:-https://$JINX_DOMAIN$SUB_PATH/{sub_id}}"
  export XUI_SUB_FETCH_TEMPLATE="${XUI_SUB_FETCH_TEMPLATE:-http://127.0.0.1:$SUB_PORT$SUB_PATH/{sub_id}}"
  export XUI_SUB_FETCH_HOST="${XUI_SUB_FETCH_HOST:-$DOMAIN}"
  export ADMIN_USERNAME="${POMP_JINX_ADMIN_USERNAME:-$XUI_USERNAME}"
  export ADMIN_PASSWORD="${POMP_JINX_ADMIN_PASSWORD:-}"
  export DATA_DIR="${POMP_JINX_DATA_DIR:-/etc/x-ui/pomp-jinx-data}"
  export POMP_CORE_PORT=443
  case "$XUI_INBOUND_ID" in
    ""|*[!0-9]*)
      POMP_JINX_ENABLED=0
      echo "WARNING: Jinx control plane disabled: no numeric managed inbound was found."
      ;;
    *)
      CORE_PROTOCOL="$(q "SELECT protocol FROM inbounds WHERE id=$XUI_INBOUND_ID LIMIT 1;")"
      CORE_NETWORK="$(q "SELECT json_extract(stream_settings,'$.network') FROM inbounds WHERE id=$XUI_INBOUND_ID LIMIT 1;")"
      if [ "$CORE_PROTOCOL" = "vless" ] && [ "$CORE_NETWORK" = "ws" ]; then
        export POMP_CORE_PROTOCOL="vless-ws"
      elif [ "$CORE_PROTOCOL" = "vless" ] && [ "$CORE_NETWORK" = "xhttp" ]; then
        export POMP_CORE_PROTOCOL="xhttp-stream-up"
      elif [ "$CORE_PROTOCOL" = "trojan" ] && [ "$CORE_NETWORK" = "ws" ]; then
        export POMP_CORE_PROTOCOL="trojan-ws"
      else
        echo "WARNING: Jinx control plane disabled: selected inbound protocol/transport is not supported."
        XUI_INBOUND_ID=""
        export XUI_INBOUND_ID
      fi
      if [ -n "$XUI_INBOUND_ID" ] && [ -n "$ADMIN_USERNAME" ] && [ -n "$POMP_JINX_ADMIN_PASSWORD" ] && [ -n "$XUI_USERNAME" ] && [ -n "$XUI_PASSWORD" ]; then
        mkdir -p "$DATA_DIR"
        chmod 700 "$DATA_DIR"
        # Import an optional legacy Jinx data volume without overwriting either
        # an existing destination or the original source files.
        LEGACY_DATA_DIR="${POMP_JINX_LEGACY_DATA_DIR:-/data}"
        python3 - "$LEGACY_DATA_DIR" "$DATA_DIR" <<'PY'
import json
import os
import pathlib
import sys

source = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2])
state_source = source / "technamooz_state.json"
state_target = target / "technamooz_state.json"
if state_source.is_file() and not state_target.exists():
    raw = state_source.read_bytes()
    data = json.loads(raw.decode("utf-8"))
    if not isinstance(data, dict):
        raise SystemExit("Legacy Jinx state root is not an object; refusing import")
    for key in ("links", "subs", "telegram"):
        value = data.get(key, {})
        if not isinstance(value, dict):
            raise SystemExit(f"Legacy Jinx state {key} is invalid; refusing import")
        if key in ("links", "subs") and any(not isinstance(item, dict) for item in value.values()):
            raise SystemExit(f"Legacy Jinx state {key} contains invalid entries; refusing import")
    tmp = state_target.with_suffix(".import.tmp")
    with tmp.open("wb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp, 0o600)
    os.replace(tmp, state_target)
    print(f"==> Imported legacy Jinx metadata: {len(data.get('links', {}))} links, {len(data.get('subs', {}))} groups; source retained.")

secret_source = source / "technamooz_secret.key"
secret_target = target / "technamooz_secret.key"
if secret_source.is_file() and not secret_target.exists():
    secret = secret_source.read_text(encoding="utf-8").strip()
    if not secret:
        raise SystemExit("Legacy Jinx secret is empty; refusing import")
    tmp = secret_target.with_suffix(".import.tmp")
    with tmp.open("w", encoding="utf-8") as stream:
        stream.write(secret + "\n")
        stream.flush()
        os.fsync(stream.fileno())
    os.chmod(tmp, 0o600)
    os.replace(tmp, secret_target)
    print("==> Imported legacy Jinx secret; source retained.")
PY
        POMP_JINX_ENABLED=1
        echo "==> POMP NET MOHAMMAD control plane enabled on https://$JINX_DOMAIN"
      else
        POMP_JINX_ENABLED=0
        echo "WARNING: Jinx control plane disabled: configure the core credentials and POMP_JINX_ADMIN_PASSWORD securely."
      fi
      ;;
  esac
else
  POMP_JINX_ENABLED=0
  echo "==> Embedded control plane disabled; configure JINX_DOMAIN to a dedicated DNS host to enable it."
fi

# Public host was validated before any database writes above.

# Keep managed transports on the Jinx-compatible WS/XHTTP endpoints.
# Only project-managed tags are migrated; custom inbounds remain untouched.
q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.wsSettings.path','$WS_PATH') WHERE tag IN ('inbound-pomp-ws','inbound-jinx-ws') AND json_valid(stream_settings);"
q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.xhttpSettings.path','$XHTTP_PATH') WHERE tag IN ('inbound-pomp-xhttp','inbound-jinx-xhttp') AND json_valid(stream_settings);"

# Keep the public proxy destination in sync for only managed inbounds.
if [ "$DOMAIN" != "localhost" ]; then
  q "UPDATE inbounds SET stream_settings=json_set(stream_settings,'\$.externalProxy[0].dest','$DOMAIN') WHERE tag IN ('inbound-pomp-ws','inbound-pomp-xhttp','inbound-jinx-ws','inbound-jinx-xhttp') AND json_valid(stream_settings) AND json_type(stream_settings,'\$.externalProxy[0]') IS NOT NULL;"
fi


# Preserve source subscription paths, port and tokens while updating only the
# public host and absolute URLs for this deployment.
set_kv subDomain "$DOMAIN"
set_kv subURI "https://$DOMAIN$SUB_PATH/"
set_kv subJsonURI "https://$DOMAIN$SUB_JSON_PATH/"
set_kv subClashURI "https://$DOMAIN$SUB_CLASH_PATH/"

if [ "$DB_EXISTED" = "1" ]; then
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/"
  echo "==> Existing database detected: original administrator username/password were left unchanged."
else
  echo "==> POMP NET MOHAMMAD Panel: https://$DOMAIN/$PANEL_PATH/ (new-install username: $U)"
fi

/app/x-ui &
XUI=$!
if [ "${POMP_JINX_ENABLED:-0}" = "1" ]; then
  cd /opt/jinx
  /opt/jinx-venv/bin/uvicorn main:app --host 127.0.0.1 --port 8000 &
  JINX_PID=$!
  cd /app
fi
caddy run --config /etc/caddy/Caddyfile --adapter caddyfile &
CAD=$!
trap 'kill "$XUI" "$CAD" ${JINX_PID:-} 2>/dev/null || true' TERM INT
if [ -n "$JINX_PID" ]; then
  wait -n "$XUI" "$CAD" "$JINX_PID" || true
else
  wait -n "$XUI" "$CAD" || true
fi
kill "$XUI" "$CAD" ${JINX_PID:-} 2>/dev/null || true
exit 1
