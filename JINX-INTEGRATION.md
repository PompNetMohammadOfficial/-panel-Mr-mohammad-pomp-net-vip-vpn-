# POMP NET MOHAMMAD Control Plane Integration

The Docker image contains a pinned copy of the POMP NET Jinx/FastAPI control plane and runs it beside the existing 3x-ui core. The two processes share one container, but the control plane is isolated by host name so the existing panel, WebSocket/XHTTP routes and native subscription paths are not shadowed.

## Enable the control plane

1. Keep the existing Railway persistent volume mounted at `/etc/x-ui`. The original SQLite database remains at `/etc/x-ui/x-ui.db`; Jinx metadata and its signing secret are stored separately under `/etc/x-ui/pomp-jinx-data`.
2. Add a dedicated DNS name, for example `control.mohammadpompnetpanel.paroond.ir`, as a CNAME to the same Railway service domain. Add that hostname as a custom domain on the Railway service so TLS is issued for it.
3. Set Railway variable `JINX_DOMAIN=control.mohammadpompnetpanel.paroond.ir`.
4. Ensure `XUI_USERNAME` and `XUI_PASSWORD` contain the actual administrator credentials for the existing 3x-ui database. The entrypoint does not invent or reset credentials when these variables are absent; when explicitly supplied on an existing database, the existing entrypoint behavior updates the panel login to those values.
5. Set `POMP_JINX_ADMIN_USERNAME` and `POMP_JINX_ADMIN_PASSWORD` for the Jinx login. If omitted, the control plane falls back to the configured core username/password.
6. `XUI_INBOUND_ID` is optional: startup selects the managed POMP NET WS inbound, then the managed XHTTP inbound. Set it explicitly only when a different existing inbound is intended.

The container derives the internal core API base URL and private subscription-fetch URL from the panel's configured base path and subscription port. The public subscription URLs are generated on the dedicated control hostname.

## Safety and verification

- The Jinx service is disabled unless a real control hostname, core credentials and inbound ID are available. The 3x-ui panel continues to start independently.
- No Jinx migration writes to the original 3x-ui SQLite database. Existing users, inbounds, subscription tokens and admin credentials are not bulk-imported or replaced.
- The Jinx JSON store contains only control-plane metadata such as subscription-group membership and presentation details; the core API is authoritative for client UUIDs, enablement, quotas, expiry and traffic.
- CI starts a disposable container, checks the Jinx host route, and exercises 3x-ui API login/list/create/read/delete against the disposable CI database. This is not a production live-device test.
- Per-client speed shaping and Clash/Sing-box group conversion are not advertised as available until implemented and verified against supported core APIs. Unknown telemetry is displayed as unknown, not as invented zero values.
- QR generation is local to the service; subscription tokens are not sent to a third-party QR website.

Control panel URL: `https://<JINX_DOMAIN>/login`
Original core panel URL remains: `https://<RAILWAY_PUBLIC_DOMAIN>/pomp-panel/`
