# Upstream source and build provenance

This distribution is branded **POMP NET MOHAMMAD**. The customer-facing login, dashboard, subscription presentation, labels, and visual assets are maintained for POMP NET. Upstream product names are not used as the product identity.

## Panel core

- Repository: https://github.com/MHSanaei/3x-ui
- Tag: `v2.9.4`
- License: GNU General Public License v3.0 (GPL-3.0)

## Transferred runtime components

- Source repository: https://github.com/x4gpanell/JinX-X4G
- Reviewed source commit: `4c499ee90766e681d73dcdf968d800ec843ce335`
- License: GNU General Public License v3.0 (GPL-3.0)
- Transferred components include the Python bootstrap, SQLite backup helpers, inbound and Xray tuning modules, subscription link processing, QR generation, health checks, automatic guardian, Nginx template, and subscription page.
- These components were adapted for the POMP NET directory layout, POMP branding, existing administrator settings, existing subscription path, and both WebSocket and XHTTP transports.

## Data and legal boundaries

The Docker build compiles the pinned 3x-ui tag with the existing POMP NET login and dashboard templates. The transferred runtime is pinned in this repository under `runtime/pompnet/`; builds do not download a moving branch of the source project.

Keep the root `LICENSE`, `NOTICE`, and all applicable upstream copyright and license notices. Product branding and legal source attribution are separate: the UI and customer-facing subscription pages use POMP NET MOHAMMAD, while legal notices continue to identify upstream authors and licenses.

For changes to the upstream panel core, consult its own history and license. For the transferred runtime adaptations and POMP NET-specific changes, consult this repository's commit history.
