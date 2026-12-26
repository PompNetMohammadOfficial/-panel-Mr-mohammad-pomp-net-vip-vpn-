#!/usr/bin/env python3
"""POMP NET MOHAMMAD first-stage init: prepare DB, settings, locked inbound and nginx config.
Runs before every start. Idempotent: safe to run any number of times."""
import os, sys, secrets, string, subprocess, json, re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import settings as S, inbound as IB, render, xraytpl as XT, xhttp as XH


def rnd(n):
    a = string.ascii_lowercase + string.digits
    return "".join(secrets.choice(a) for _ in range(n))


def create_db(base):
    log("creating panel database (first run)")
    u = os.environ.get("XUI_USERNAME", "POMP_NET_ADMIN") or "POMP_NET_ADMIN"
    p = os.environ.get("XUI_PASSWORD", "")
    generated = not bool(p)
    if generated:
        p = secrets.token_urlsafe(36)
    elif len(p) < 16:
        raise SystemExit("ERROR: XUI_PASSWORD must be at least 16 characters on first install.")
    try:
        subprocess.run([XUI_BIN, "setting", "-username", u, "-password", p, "-port", str(PANEL_PORT),
                        "-webBasePath", base, "-listenIP", "127.0.0.1"], cwd=os.path.dirname(XUI_BIN) or "/",
                       timeout=120, check=False, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    except Exception as e:
        log("x-ui setting failed:", e)
    if not integrity_ok():
        # fallback: let x-ui create its own schema once, then stop it
        log("fallback: starting x-ui once to build schema")
        pr = subprocess.Popen([XUI_BIN], cwd=os.path.dirname(XUI_BIN) or "/")
        for _ in range(60):
            time.sleep(1)
            if integrity_ok(): break
        pr.terminate()
        try: pr.wait(15)
        except Exception: pr.kill()
        subprocess.run([XUI_BIN, "setting", "-username", u, "-password", p], cwd=os.path.dirname(XUI_BIN) or "/",
                       timeout=120, check=False)
    if generated:
        log("Initial admin username (shown once):", u)
        log("Initial admin password (shown once):", p)


def main():
    os.makedirs(DB_DIR, exist_ok=True); os.makedirs(BK_DIR, exist_ok=True); os.makedirs(RUN, exist_ok=True)
    try: os.makedirs("/var/log/x-ui", exist_ok=True)
    except OSError: pass
    st = load_state()

    # 1) stable secrets (survive redeploys because they live on the volume)
    existing_base = ""
    if os.path.exists(DB) and integrity_ok():
        try:
            c0 = db()
            existing_base = get_setting(c0, "webBasePath", "") or ""
            c0.close()
        except Exception:
            existing_base = ""
    base = os.environ.get("XUI_PANEL_PATH") or os.environ.get("JX_PANEL_PATH") or st.get("base") or existing_base or "/pompnet/"
    base = "/" + base.strip("/") + "/"
    path_re = re.compile(r"^/(?:[A-Za-z0-9._~-]+/)+$")
    transport_re = re.compile(r"^/(?:[A-Za-z0-9._~-]+/)*[A-Za-z0-9._~-]+$")
    host_re = re.compile(r"^([A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?\.)*[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$")
    if not path_re.fullmatch(base):
        log("FATAL: unsafe panel base path; refusing to start")
        sys.exit(1)
    # Back up a healthy existing database BEFORE any setting or inbound mutation.
    if os.path.exists(DB) and integrity_ok():
        if not backup():
            log("FATAL: could not create a verified pre-migration database backup")
            sys.exit(1)
    # 2) database health
    if os.path.exists(DB) and not integrity_ok():
        log("database damaged -> restoring last good backup")
        if not restore_backup():
            log("FATAL: database is damaged and no verified backup exists; preserving the original file and stopping")
            sys.exit(1)
    if not os.path.exists(DB):
        if not restore_backup():
            create_db(base)
    if not integrity_ok():
        log("FATAL: panel database could not be prepared"); sys.exit(1)
    # If a verified backup was restored, use the base path stored in that database.
    if not os.environ.get("XUI_PANEL_PATH") and not os.environ.get("JX_PANEL_PATH") and not st.get("base"):
        c0 = db()
        restored_base = get_setting(c0, "webBasePath", "") or ""
        c0.close()
        if restored_base:
            base = "/" + restored_base.strip("/") + "/"
            if not path_re.fullmatch(base):
                log("FATAL: restored database contains an unsafe panel base path")
                sys.exit(1)

    existing_ws = ""
    try:
        c0 = db()
        row = c0.execute("SELECT stream_settings FROM inbounds WHERE remark=? OR tag=? ORDER BY id LIMIT 1",
                         (INBOUND_REMARK, INBOUND_TAG)).fetchone()
        c0.close()
        if row and row[0]:
            existing_ws = (json.loads(row[0]).get("wsSettings") or {}).get("path", "")
    except Exception:
        existing_ws = ""
    ws = st.get("ws") or existing_ws or "/pomp-ws"
    dom = domain(st)
    if dom and not host_re.fullmatch(dom):
        log("FATAL: invalid public domain; refusing to render proxy configuration")
        sys.exit(1)
    fast = turbo()
    # Capture the previous public host before replacing it in persistent state.
    # settings.ensure uses this value to refresh only POMP NET-managed subscription URLs;
    # custom administrator URLs remain untouched.
    previous_domain = st.get("domain", "")
    st.update({"base": base, "ws": ws, "domain": dom, "region": region(), "turbo": fast, "nginx_safe": False})

    # 3) settings + inbound
    c = db()
    with c:
        c.execute("PRAGMA journal_mode=WAL")
        S.ensure(c, base, dom, previous_domain)
        XT.ensure(c, fast)
        iid, _ = IB.ensure(c, dom, ws, fast, st.get("clients"))
        xhttp_id, xhttp_path, _ = XH.ensure(c, dom, st.get("xhttp_path") or "/pomp-xhttp")
        sub_path = get_setting(c, "subPath", "/sub/") or "/sub/"
        sub_path = "/" + sub_path.strip("/") + "/"
        if not transport_re.fullmatch(ws) or not transport_re.fullmatch(xhttp_path) or not path_re.fullmatch(sub_path):
            log("FATAL: unsafe transport or subscription path in database; refusing to render proxy configuration")
            sys.exit(1)
        snap = IB.snapshot(c, iid)
        if snap: st["clients"] = snap
    c.close()
    st["inbound_id"] = iid
    st["xhttp_inbound_id"] = xhttp_id
    st["xhttp_path"] = xhttp_path
    st["sub_path"] = sub_path
    save_state(st)

    # 4) nginx + runtime files
    render.nginx(st)
    backup()

    url = ("https://%s%s" % (dom, base)) if dom else ("https://<your-railway-domain>%s" % base)
    bar = "=" * 60
    log(bar)
    log("POMP NET MOHAMMAD is ready")
    log("Panel   :", url)
    log("Login   :", os.environ.get("XUI_USERNAME", "POMP_NET_ADMIN"))

    log("Region  :", region() or "unknown", "| turbo:", "ON" if fast else "off")
    if not dom:
        log("NOTE: no public domain yet. Generate a domain (port 8080) in Railway > Networking;")
        log("      open the panel once (or redeploy) and it is picked up automatically.")
    log(bar)


if __name__ == "__main__":
    main()
