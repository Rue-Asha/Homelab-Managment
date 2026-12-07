## Why

Rue's five self-hosted apps (life, arcade, cooking, creative, notes) are only served over plain HTTP on the LAN/Tailscale, by IP or by `*.home.arpa` names that nothing resolves. Rue wants every site reachable over HTTPS with a publicly trusted certificate that renews itself, at zero cost.

## What Changes

- New role `acme_cert`: installs certbot and the deSEC DNS plugin from Debian 13 apt, obtains a Let's Encrypt certificate for the host's own `<app>.rue-asha.dedyn.io` name via DNS-01 against deSEC (token from ansible-vault, `no_log`), keeps Debian's `certbot.timer` running, and reloads nginx only after a successful renewal.
- nginx role: `nginx_tls_enabled` is now consumed. With it on, nginx serves the app on :443 with that certificate (TLS 1.2+), :80 answers 301 to the https name for everything except `/healthz`, and deploy verify fails when the served certificate expires in < 14 days. With it off, the role renders exactly today's HTTP-only vhost.
- The 5 app hosts get `nginx_server_name: <app>.rue-asha.dedyn.io`, lose their `*.home.arpa` aliases and switch on `nginx_tls_enabled`; their playbooks run `acme_cert` before `nginx`.
- pihole role: `dns.hosts` converged through `pihole_settings`, so Pi-hole answers the 5 names with their LAN IPs taken from the inventory.
- Runbook `docs/https-certs.md` (+ nginx README, `docs/pihole.md`, `docs/tailscale-subnet-router.md`): deSEC signup and token, vaulting, router DHCP → Pi-hole, Tailscale Split DNS, staging → prod rollout, checking renewal, rollback to HTTP.
- **BREAKING** (for clients): `life.home.arpa` etc. stop matching a vhost; `http://` on an app now redirects to `https://<app>.rue-asha.dedyn.io`.

## Non-Goals

- Pi-hole admin UI and Proxmox UI on HTTPS — Rue scoped to the 5 apps.
- Public A records at deSEC / reachability from the internet — names resolve only via Pi-hole (Rue's choice); devices not using Pi-hole get no name.
- Automating router DHCP or Tailscale Split DNS — router isn't managed; Tailscale admin is a one-time manual step in the runbook.
- HSTS — hard to undo, Rue chose redirect only.
- Wildcard cert / central cert host — each host gets its own cert, nothing is distributed between LXCs.
- Updating app-repo docs that say "plain HTTP, no secure context" (Rues-Cooking-Hub CLAUDE.md/openspec) — other repo, split off.
- Rue-Asha.github.io — already HTTPS via GitHub Pages.

## Done criteria

- [ ] `https://life.rue-asha.dedyn.io` (and the other 4) opens in a browser on LAN and via Tailscale without a cert warning, issuer Let's Encrypt.
- [ ] `http://…` redirects to https; form actions (e.g. Life-Manager) work over https.
- [ ] `systemctl list-timers` on each app LXC shows the renewal timer; a dry-run renewal succeeds.
- [ ] Deploy verify includes the expiry check and is green; `scripts/proof.sh --all` green.

## Appetite

1-2 sessions.

## Capabilities

### New Capabilities
- `app-https`: per-host Let's Encrypt certificates via deSEC DNS-01, TLS termination and HTTP→HTTPS redirect in nginx, automatic renewal, expiry check in deploy verify, opt-in per host, runbook.

### Modified Capabilities
- `pihole-dns`: Pi-hole additionally serves local DNS records for the app names, derived from the inventory.

## Impact

- `ansible/roles/acme_cert/` (new), `ansible/roles/nginx/` (template, defaults, tasks, README), `ansible/roles/pihole/defaults/main.yml`, `ansible/inventory/host_vars/{life-manager01,rues-arcade01,rues-cooking-hub01,creative-archive01,notes-archive01,pihole01}/vars.yml`, the 5 app playbooks under `ansible/playbooks/02_SERVICES/`, `scripts/proof.sh` + new `scripts/tests/*.sh`, `docs/`.
- New apt packages on the app LXCs: `certbot`, `python3-certbot-dns-desec`. No new Ansible collection.
- External: Let's Encrypt (outbound ACME) and the deSEC API from each app LXC. Hostnames appear in Certificate Transparency logs.
- Live: merging deploys all 5 app playbooks and `pihole.yml`; the vaulted deSEC token and Pi-hole as the clients' DNS must exist before the merge.
