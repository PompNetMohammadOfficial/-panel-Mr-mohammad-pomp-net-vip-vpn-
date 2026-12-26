# POMP NET MOHAMMAD — Deployment and feature status

## Product identity
The customer-facing product, login screen, panel pages, subscription presentation, inbound remarks and configuration labels are branded **POMP NET MOHAMMAD**. A pinned upstream deployment recipe is used only during the build; the customer-facing product and runtime identity are POMP NET MOHAMMAD. Its upstream repository identity is not the customer-facing product brand.

## What this repository currently runs
- The 3x-ui v2.9.4 core, with the reviewed `x4gpanell/JinX-X4G` runtime components pinned and adapted to POMP NET.
- The POMP NET login template and panel UI overlays.
- Nginx reverse proxy for the panel, subscription routes, WebSocket and XHTTP.
- First-start creation of POMP NET managed VLESS WS and XHTTP inbounds.
- Persistent SQLite database at `/etc/x-ui/x-ui.db`.
- Backup and integrity check before an existing database is migrated.
- Existing administrator credentials, user/client rows, UUIDs, ports, paths and custom inbounds are intended to remain unchanged during branding updates; this must be proven by CI and isolated upgrade tests before production.

## Important feature boundary
The pinned upstream deployment repository is a Docker/Railway packaging project for 3x-ui. It does **not** contain a separate FastAPI control-plane service or the extra group-management API described in older drafts of this document. The current POMP NET runtime does not launch a separate FastAPI control-plane service. Therefore this repository must not claim that a separate control-plane login, group CRUD, QR API or extended client lifecycle API is deployed.

The full native 3x-ui feature set remains the panel core. Additional POMP NET management features must be implemented as real code, integrated with the core API/database, and covered by tests before they are advertised.

## Domains and deployment
- Railway-generated domain: assigned only after a real Railway service is created and deployed.
- Custom domain: must be added to that Railway service and DNS must point to its generated domain.
- Persistent volume: must be mounted at `/etc/x-ui` before production use.
- No live domain, production deployment, or V2RayNG connection is claimed by this repository until separately tested.

## Branding and legal notices
No upstream product branding is used in the customer-facing UI. Legal source notices remain intact. Keep the upstream license and the repository's required legal attribution in `LICENSE` and `NOTICE`; legal provenance is not product branding and must not be removed from redistributed copies.
