# POMP NET MOHAMMAD — Safe Compatibility Repair

Base: `main` at `7fb9fbd8a309c933d2145074662b5393a526012a`.

This branch is intentionally isolated. It does not change `main`, deploy a service, or migrate a database.

## Verified baseline

- The previous PR #22 merge changed only three files; it is not evidence of full upstream feature parity.
- The destination builds the 3x-ui v2.9.4 base image, as does the inspected Jinx source.
- The destination has a separate embedded control-plane service under `/opt/jinx`; it is not the same backend as the upstream Jinx project.
- The destination entrypoint enables that service only when `JINX_DOMAIN`, a supported managed inbound, and the required credentials are configured.
- The destination's `index.html` and `subpage.html` differ from upstream Jinx templates. Their presence does not prove complete feature parity.
- CI success does not prove a live Railway deployment, persistent-data safety, or a real V2RayNG connection.

## Repair gates (must all pass before release)

1. **Inventory parity:** map every upstream route, API, page, setting, background task, and client workflow to destination implementation or an explicitly documented POMP NET equivalent.
2. **Control-plane integration:** trace link/group CRUD and subscription requests end-to-end. No feature may silently use local JSON state when the authoritative 3x-ui database is expected.
3. **Persistence safety:** back up the existing SQLite database and volume; verify a restore in an isolated copy; prove startup does not overwrite existing admin credentials, users, inbounds, client traffic, subscription tokens, or custom paths.
4. **Health semantics:** health checks must fail when required processes or database access fail; an unconditional HTTP 200 is not sufficient.
5. **UI parity and branding:** compare login, dashboard, subscription, QR, and announcement flows. Public UI uses POMP NET MOHAMMAD; preserve all legally required LICENSE/NOTICE/copyright notices.
6. **CI:** add integration tests for the verified behaviors above and run them against a disposable database.
7. **Live validation:** only after backup/restore and CI pass, deploy to a separate test environment and verify admin login, user lifecycle, subscription formats, QR decoding, and a real V2RayNG connection.

## Safety rule

Do not merge this branch or deploy it to the production service until all applicable gates pass. No production database or user data is to be modified by this repair branch.
