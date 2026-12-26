# POMP NET MOHAMMAD — Safe compatibility and release gates

This branch is isolated from `main`. It does not modify the production database or claim a live deployment.

## Implemented architecture
- Pinned deployment recipe and its documented 3x-ui v2.9.4 core.
- POMP NET MOHAMMAD login and dashboard overlays.
- Nginx reverse proxy for panel, subscriptions, VLESS WebSocket and XHTTP.
- First-install managed inbounds named `💎 POMP NET MOHAMMAD | VIP · VLESS WS` and `⚡ POMP NET MOHAMMAD | PREMIUM · VLESS XHTTP`.
- SQLite persistence at `/etc/x-ui/x-ui.db`, with a verified backup before an existing database is migrated.
- Existing administrator credentials and existing subscription settings are preserved on upgrade. Managed inbound remarks may be rebranded; IDs, client UUIDs, ports, paths, subscription IDs and transport settings must remain unchanged.

## Feature parity requirements
The upstream deployment wrapper is a Docker/Railway packaging layer around the 3x-ui v2.9.4 core. Its relevant runtime behavior includes:
- starting the panel and Nginx behind Railway's `$PORT`;
- persistent non-guessable panel/subscription paths;
- native VLESS WebSocket and XHTTP inbounds;
- native subscription, JSON and Clash endpoints;
- Railway TLS termination and reverse-proxy routing.

The POMP NET implementation provides equivalent branded paths and startup behavior, with additional safeguards for existing databases. It does not include a separate FastAPI control plane, group CRUD API or standalone management service. Those features must not be advertised unless separately implemented and tested.

## Release gates
1. Docker build and Nginx configuration validation pass.
2. Runtime smoke tests verify panel route, subscription endpoints, WebSocket/XHTTP routes and restart behavior.
3. Disposable-database tests prove backup integrity and preservation of admin/client/inbound data.
4. Manual UI review verifies the login, dashboard, subscription page, and POMP NET English branding on mobile.
5. Railway deployment succeeds with a persistent volume mounted at `/etc/x-ui`.
6. The deployed service passes health, login and restart tests.
7. A real subscription is imported into V2RayNG and the connection is tested from an external network.

## Safety
Do not merge or deploy to production while any required CI check fails. Do not alter the user's production volume or credentials as part of CI. If either managed transport port is occupied by an unrelated enabled inbound, abort safely; never disable or overwrite that inbound. Keep all required upstream LICENSE and NOTICE attributions.
