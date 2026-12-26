"""POMP NET managed VLESS XHTTP inbound. Existing client identities are never rewritten."""
import json, secrets, time, uuid
from common import *

REMARK = "⚡ POMP NET MOHAMMAD | PREMIUM · VLESS XHTTP"
TAG = "inbound-pompnet-xhttp"
PORT = XHTTP_PORT
DEFAULT_PATH = "/pomp-xhttp"

def ensure(c, dom, preferred_path=DEFAULT_PATH):
    row = c.execute(
        "SELECT id,stream_settings,remark,tag,listen,port,protocol FROM inbounds "
        "WHERE tag IN (?, 'inbound-jinx-xhttp') OR remark=? ORDER BY id LIMIT 1",
        (TAG, REMARK)
    ).fetchone()
    if row:
        iid = row[0]
        try:
            ss = json.loads(row[1] or "{}")
            if not isinstance(ss, dict):
                raise ValueError("stream_settings is not an object")
        except Exception as exc:
            raise RuntimeError("Managed XHTTP settings are unreadable; preserving the database and stopping safely") from exc
        xset = ss.get("xhttpSettings")
        if not isinstance(xset, dict):
            xset = {}
            ss["xhttpSettings"] = xset
        path = xset.get("path") or preferred_path or DEFAULT_PATH
        if not xset.get("path"):
            xset["path"] = path
        ss["network"] = "xhttp"
        ss.setdefault("security", "none")
        if dom:
            external = ss.get("externalProxy")
            if not isinstance(external, list):
                external = []
            if not external:
                external = [{"forceTls": "tls", "dest": dom, "port": 443, "remark": ""}]
            else:
                for item in external:
                    if isinstance(item, dict) and (item.get("port") == 443 or item.get("forceTls") == "tls"):
                        item["dest"] = dom
            ss["externalProxy"] = external
        fix = {}
        if row[2] != REMARK: fix["remark"] = REMARK
        if row[3] != TAG: fix["tag"] = TAG
        if (row[4] or "") != "127.0.0.1": fix["listen"] = "127.0.0.1"
        if int(row[5] or 0) != PORT:
            conflict = c.execute(
                "SELECT id FROM inbounds WHERE port=? AND id<>? AND enable=1 AND listen IN ('127.0.0.1','','0.0.0.0') LIMIT 1",
                (PORT, iid)
            ).fetchone()
            if conflict:
                raise RuntimeError("POMP NET XHTTP port %s conflicts with inbound %s; preserving both database rows" %
                                   (PORT, conflict[0]))
            fix["port"] = PORT
        if row[6] != "vless": fix["protocol"] = "vless"
        encoded = json.dumps(ss, ensure_ascii=False)
        if encoded != (row[1] or ""): fix["stream_settings"] = encoded
        if fix:
            cols = set(columns(c, "inbounds"))
            fix = {k:v for k,v in fix.items() if k in cols}
            if fix:
                c.execute("UPDATE inbounds SET %s WHERE id=?" %
                          ",".join("%s=?" % k for k in fix), list(fix.values()) + [iid])
                log("managed XHTTP inbound repaired:", ", ".join(fix))
        return iid, path, bool(fix)

    conflict = c.execute(
        "SELECT id,remark FROM inbounds WHERE port=? AND listen IN ('127.0.0.1','','0.0.0.0') AND enable=1 LIMIT 1",
        (PORT,)
    ).fetchone()
    if conflict:
        raise RuntimeError("POMP NET XHTTP port %s is already used by inbound %s; preserving it and stopping safely" %
                           (PORT, conflict[0]))

    client_id = str(uuid.uuid4())
    sub_id = secrets.token_hex(16)
    now = int(time.time() * 1000)
    client = {
        "id": client_id, "flow": "", "email": "pompnet-xhttp", "limitIp": 0,
        "totalGB": 0, "expiryTime": 0, "enable": True, "tgId": 0,
        "subId": sub_id, "comment": "POMP NET MOHAMMAD", "reset": 0,
        "created_at": now, "updated_at": now
    }
    external = ([{"forceTls": "tls", "dest": dom, "port": 443, "remark": ""}] if dom else [])
    stream = {
        "network": "xhttp", "security": "none", "externalProxy": external,
        "xhttpSettings": {
            "path": preferred_path or DEFAULT_PATH, "host": "", "headers": {},
            "mode": "auto", "noSSEHeader": False, "xPaddingBytes": "100-1000",
            "scMaxEachPostBytes": "1000000", "scMaxBufferedPosts": 30
        },
        "sockopt": {"tcpFastOpen": True, "tcpNoDelay": True,
                    "tcpKeepAliveIdle": 30, "tcpKeepAliveInterval": 15}
    }
    values = {
        "user_id": 1, "up": 0, "down": 0, "total": 0, "all_time": 0,
        "remark": REMARK, "enable": 1, "expiry_time": 0, "traffic_reset": "never",
        "last_traffic_reset_time": 0, "listen": "127.0.0.1", "port": PORT,
        "protocol": "vless",
        "settings": json.dumps({"clients": [client], "decryption": "none", "fallbacks": []}, ensure_ascii=False),
        "stream_settings": json.dumps(stream, ensure_ascii=False),
        "tag": TAG,
        "sniffing": json.dumps({"enabled": True, "destOverride": ["http", "tls", "quic"],
                                "metadataOnly": False, "routeOnly": True})
    }
    cols = set(columns(c, "inbounds"))
    values = {k: v for k, v in values.items() if k in cols}
    cur = c.execute("INSERT INTO inbounds(%s) VALUES(%s)" %
                    (",".join(values), ",".join("?" for _ in values)), list(values.values()))
    iid = cur.lastrowid
    traffic = {
        "inbound_id": iid, "enable": 1, "email": client["email"], "up": 0, "down": 0,
        "all_time": 0, "expiry_time": 0, "total": 0, "reset": 0, "last_online": 0
    }
    tcols = set(columns(c, "client_traffics"))
    traffic = {k: v for k, v in traffic.items() if k in tcols}
    if traffic:
        c.execute("INSERT INTO client_traffics(%s) VALUES(%s)" %
                  (",".join(traffic), ",".join("?" for _ in traffic)), list(traffic.values()))
    log("managed XHTTP inbound created:", REMARK)
    return iid, preferred_path or DEFAULT_PATH, True
