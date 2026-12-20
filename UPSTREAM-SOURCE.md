# Upstream source and build provenance

This distribution is branded **POMP NET MOHAMMAD**. The web templates, deployment wrapper, Caddy routing, first-boot integration, subscription presentation, and project documentation in this repository are maintained as POMP NET MOHAMMAD-specific work.

The panel core is obtained during the Docker build from:

- Repository: https://github.com/MHSanaei/3x-ui
- Tag: `v2.9.4`
- License: GNU GPL version 3 (GPL-3.0)

The Dockerfile deliberately names this upstream source and version so builds can be reproduced and security updates can be reviewed. Do not remove this provenance or the applicable upstream license notices. POMP NET MOHAMMAD is the product/distribution brand; it is not the original author of the upstream panel core.

For changes to the upstream core, consult its own history and license. For changes specific to this distribution, consult the commit history of this repository.
