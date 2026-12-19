# POMP NET MOHAMMAD — Security notes

## Changes in this hardening branch

- New installations are refused unless `XUI_PASSWORD` is set to a value of at least 16 characters. The check runs before database migration, so a failed first boot does not create a database and silently bypass the guard.
- Existing non-empty databases are not reset or migrated differently by this change. Existing usernames and passwords are never overwritten from environment variables on restart; change credentials from inside the panel after logging in. The strong `XUI_PASSWORD` is used only for the first initialization of a brand-new database.
- Caddy adds browser security headers: `X-Frame-Options`, `X-Content-Type-Options`, `Permissions-Policy`, and `Strict-Transport-Security`.

## Important limits

These repository changes do **not** provide a complete bot/WAF or request-rate-limiting system. The stock Caddy binary in this image does not include a rate-limit plugin, and this branch does not pretend otherwise. To mitigate automated login attempts and HTTP floods, configure rate limiting and managed bot/WAF rules at the public edge (for example, Cloudflare when the hostname is proxied through it), especially for the panel login route. Keep the panel's internal ports 2053 and 2096 private and expose only the intended Caddy entry point.

Do not expose the Xray inbound ports as administrative interfaces. Use host firewall rules, SSH key authentication, timely OS/container updates, and off-host encrypted backups.

## Deployment checklist

1. Set a unique `XUI_PASSWORD` of at least 16 characters in the deployment platform's secret/environment settings before the first deployment.
2. Keep the existing persistent volume mounted at `/etc/x-ui`. Do not remove or recreate it during an upgrade.
3. Confirm only the public Caddy port is reachable from the internet; restrict direct access to ports 2053 and 2096.
4. Enable edge WAF/bot protection and rate-limit repeated login attempts on the public hostname.
5. After deployment, verify login, user/inbound management, subscription URLs, and QR output before promoting this branch.

No password, token, subscription ID, or private key belongs in Git.
