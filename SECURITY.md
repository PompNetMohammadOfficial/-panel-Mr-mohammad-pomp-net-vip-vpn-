# POMP NET MOHAMMAD — Security notes

## Changes in this hardening branch

- New installations are refused unless `XUI_PASSWORD` is set to a value of at least 16 characters. The check runs before database migration, so a failed first boot does not create a database and silently bypass the guard.
- Existing non-empty databases are not reset by the entrypoint. `XUI_USERNAME` and `XUI_PASSWORD` are applied only when initializing a brand-new database; they do not overwrite credentials in an existing database. Existing database subscription settings are preserved while their public host URLs are updated. POMP seed inbounds are created only for a brand-new database. The panel listener/base path is set to the POMP Caddy route. Caddy keeps hidden compatibility aliases for the source distribution inbound paths (`/jinx` and `/jinx-x`) while the visible UI and newly generated configurations use only POMP paths. These aliases preserve routing for source configurations that already use those paths; live client connectivity still requires deployment-level verification. To keep the source project's administrator login, the source database file must be carried over to the persistent volume at `/etc/x-ui/x-ui.db` before the first start of this service. A fresh empty volume cannot contain the source project's password.
- Caddy adds browser security headers: `X-Frame-Options`, `X-Content-Type-Options`, `Permissions-Policy`, and `Strict-Transport-Security`.

## Important limits

These repository changes do **not** provide a complete bot/WAF or request-rate-limiting system. The stock Caddy binary in this image does not include a rate-limit plugin, and this branch does not pretend otherwise. To mitigate automated login attempts and HTTP floods, configure rate limiting and managed bot/WAF rules at the public edge (for example, Cloudflare when the hostname is proxied through it), especially for the panel login route. Keep the panel's internal ports 2053 and 2096 private and expose only the intended Caddy entry point.

Do not expose the Xray inbound ports as administrative interfaces. Use host firewall rules, SSH key authentication, timely OS/container updates, and off-host encrypted backups.

## Deployment checklist

1. For a brand-new empty database only, set a unique `XUI_PASSWORD` of at least 16 characters before first start. For migration, restore the source database to `/etc/x-ui/x-ui.db` first and do not expect environment variables to recreate its administrator login.
2. Keep the original persistent volume/database mounted at `/etc/x-ui`. Do not remove, recreate, or replace it with an empty volume during migration or upgrade.
3. Confirm only the public Caddy port is reachable from the internet; restrict direct access to ports 2053 and 2096.
4. Enable edge WAF/bot protection and rate-limit repeated login attempts on the public hostname.
5. After deployment, verify login, user/inbound management, subscription URLs, and QR output before promoting this branch. Existing-database migration must also verify that original inbound count and subscription settings remain unchanged.

No password, token, subscription ID, or private key belongs in Git.
