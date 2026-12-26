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

## File-level transfer audit

The reviewed source tree was checked against the destination at the file level:

- The executable Python/runtime modules, Nginx template, init script, subscription template, diagnostic page, lock script, and QR encoder modules are present under `runtime/pompnet/`.
- The six `segno-*.py` QR encoder modules are byte-for-byte identical to the reviewed source. The other runtime modules were adapted for the POMP NET layout, naming, database preservation, and transport routes; `xhttp.py` is the POMP NET XHTTP integration.
- The root `Dockerfile`, `README.md`, and `railway.json` are purpose-built/adapted for this distribution rather than copied unchanged. The source `LICENSE` is preserved byte-for-byte; `NOTICE` records additional provenance.
- The source's promotional graphics (`collab.svg`, `features.svg`, `flow.svg`, `footer.svg`, `header.svg`, `locations.svg`, `preview-sub.png`, `stats.svg`, `steps.svg`, and `telegram.svg`) are not copied into customer-facing pages because they carry the source product's visual identity. POMP NET's own branded assets are used instead.
- The source `README.md` and `راهنمای-نصب.txt` are not reused as deployment instructions: they contain source-brand copy and obsolete/default credential guidance. The destination README and Persian deployment guide document the actual POMP NET configuration and do not recommend the old `admin/admin` credential.
- The source files named `download` and `download (1)` contain ignore/attribute rules, not runtime features; they are not copied under those misleading filenames.

This audit distinguishes executable runtime parity from upstream promotional material. Claims in the upstream marketing README (for example, multiple independent Telegram bots) are not treated as implemented features unless the actual source code contains them.
