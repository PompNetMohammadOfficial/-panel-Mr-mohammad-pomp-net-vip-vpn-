# POMP NET MOHAMMAD — Control Plane Integration

The Docker image contains a pinned copy of the POMP NET Jinx/FastAPI control plane and runs it beside the existing 3x-ui core. The two processes share one container, but the control plane is isolated by host name so the existing panel, WebSocket/XHTTP routes and native subscription paths are not shadowed.

## Enable the control plane

1. Keep the existing Railway persistent volume mounted at `/etc/x-ui`. The original SQLite database remains at `/etc/x-ui/x-ui.db`; Jinx metadata and its signing secret are stored separately under `/etc/x-ui/pomp-jinx-data`.
2. Add a dedicated DNS name, for example `control.mohammadpompnetpanel.paroond.ir`, as a CNAME to the same Railway service domain. Add that hostname as a custom domain on the Railway service so TLS is issued for it.
3. Set Railway variable `JINX_DOMAIN=control.mohammadpompnetpanel.paroond.ir`.
4. For an existing 3x-ui database, set `XUI_USERNAME` and `XUI_PASSWORD` to the credentials already stored in that database so the control plane can authenticate to the core API. These variables do not change the existing core login. On a fresh database, `XUI_USERNAME` defaults to `admin`; `XUI_PASSWORD` may be supplied (minimum 16 characters) or omitted to generate a random 48-character password shown once in the first-start logs.
5. Set `POMP_JINX_ADMIN_PASSWORD` as a separate secret for the control-plane login; it is required to enable that service. `POMP_JINX_ADMIN_USERNAME` is optional and defaults to the configured core username. The control-plane password does not fall back to the core password.
6. `XUI_INBOUND_ID` is optional: startup selects the managed POMP NET WS inbound, then the managed XHTTP inbound. Set it explicitly only when a different existing inbound is intended.

The container derives the internal core API base URL and private subscription-fetch URL from the panel's configured base path and subscription port. The public subscription URLs are generated on the dedicated control hostname.

## Safety and verification

- The Jinx service is disabled unless a real control hostname, core credentials and inbound ID are available. The 3x-ui panel continues to start independently.
- The legacy Jinx JSON metadata and signing key are stored separately from the core SQLite database; they are not bulk-imported as VPN users. Before changing an existing database, startup creates and integrity-checks a private SQLite backup. Startup intentionally updates the public subscription host URLs and synchronizes only managed POMP/Jinx inbound paths and external-proxy hosts; it preserves existing subscription paths/tokens, custom inbounds, clients and administrator credentials. Keep the original persistent volume attached.
- The Jinx JSON store contains only control-plane metadata such as subscription-group membership and presentation details; the core API is authoritative for client UUIDs, enablement, quotas, expiry and traffic.
- CI builds and starts disposable containers, verifies the panel and native subscription endpoints, checks database backup/integrity and restart preservation, then exercises the control-plane login, core API, client create/edit/renew/reset/delete, decoded VLESS subscription, group output and local QR generation. These are isolated CI tests, not a production server or live V2RayNG connection test.
- Per-client speed shaping and Clash/Sing-box group conversion are not advertised as available until implemented and verified against supported core APIs. Unknown telemetry is displayed as unknown, not as invented zero values.
- QR generation is local to the service; subscription tokens are not sent to a third-party QR website.

Control panel URL: `https://<JINX_DOMAIN>/login`
Original core panel URL remains: `https://<RAILWAY_PUBLIC_DOMAIN>/pomp-panel/`
