# Scope: https-certs

Triage: feature + live — publicly trusted TLS with auto-renewal for the 5 app sites via deSEC + Let's Encrypt DNS-01, names resolved by Pi-hole. Appetite: 1-2 sessions.

## Problem
Rue's five self-hosted apps (life, arcade, cooking, creative, notes) are only served over plain HTTP on the LAN/Tailscale, by IP or by `*.home.arpa` names that nothing resolves. Rue wants every site reachable over HTTPS with a publicly trusted certificate that renews itself, at zero cost.

## Flows
- Browse: device (LAN, or remote via Tailscale) → asks Pi-hole for `life.rue-asha.dedyn.io` → 192.168.0.223 → https → nginx terminates TLS → app on 127.0.0.1:3000. `http://` on the same name → 301 to https.
- First issue: deploy playbook on an app LXC → ACME client requests a cert from Let's Encrypt → writes `_acme-challenge` TXT via deSEC API → LE validates → cert on disk → nginx (re)configured with TLS.
- Renewal: systemd timer on each app LXC → client renews when the cert is near expiry → nginx reloaded. No human step.
- Deploy smoke: role verify → `http://127.0.0.1/healthz` still answers 200 (not redirected); cert-expiry check passes.
- One-time manual setup (Rue, runbook): deSEC account + `rue-asha.dedyn.io` + API token → token into ansible-vault; router DHCP hands out Pi-hole (192.168.0.225) as DNS; Tailscale admin Split DNS `rue-asha.dedyn.io` → 192.168.0.225.

## In scope
- **S1** spike: which ACME client with deSEC DNS-01 support is installable from Debian 13 (trixie) apt on the app LXCs (candidates: certbot + manual auth/cleanup hook calling the deSEC API, `lego` with its desec provider, acme.sh) → decides the client role's shape. Prefer apt packages; no unpinned downloads.
- **S2** Each of the 5 app hosts has its own name `<app>.rue-asha.dedyn.io` (life, arcade, cooking, creative, notes) as nginx `server_name`; the old `*.home.arpa` aliases are removed.
  - edges: smoke/backup Host headers in host_vars move to the new name; IP-only access (`http://192.168.0.223`) → redirects to the https name.
- **S3** On deploy, each app host obtains a Let's Encrypt cert for its own name via DNS-01 against deSEC, using a deSEC token from ansible-vault (`no_log` on every task touching it).
  - edges: cert already present and valid → no re-issue (re-running the playbook is idempotent, protects LE rate limits); deSEC propagation delay → client waits long enough before LE validates; token missing/invalid → play fails with a clear message and nginx stays as it was (HTTP); ACME directory is a variable (staging for a first trial, prod by default); TXT challenge records cleaned up after validation; the ACME directory changes (staging → prod) → the cert is re-issued once (Gate 1 addition 1).
- **S4** nginx serves the app on :443 with that cert (TLS 1.2+, modern defaults) and keeps `X-Forwarded-Proto $scheme` so SvelteKit's CSRF origin check passes for form actions (no ORIGIN env added).
  - edges: first deploy → cert is obtained before the TLS server block is written, so nginx never references a missing file; `nginx -t` fails → no reload, play fails.
- **S5** (Gate 1 addition 2: with TLS on, the stock nginx default site is removed so the :80 server can be `default_server`) :80 answers 301 to `https://<name>$request_uri` for every request except `/healthz`, which keeps answering over HTTP so role smoke checks and `sqlite_backups` healthz keep working.
  - edges: no HSTS header (decided); unknown Host on :80 → still redirects to the host's https name.
- **S6** Renewal is automatic: a systemd timer runs at least daily, renews when ≤30 days remain, and reloads nginx after a successful renewal only.
  - edges: renewal fails (deSEC/LE down) → old cert keeps serving, failure visible in the journal, next timer run retries; LXC reboot → timer persists (`Persistent=true`).
- **S7** Deploy verify fails when the served cert expires in < 14 days (e.g. `openssl x509 -checkend 1209600`), so a stuck renewal surfaces at the next deploy.
  - edges: cert file absent on a host with TLS enabled → verify fails.
- **S8** Pi-hole answers `<app>.rue-asha.dedyn.io` with the host's LAN IP for all 5 apps, managed in `pihole_settings` (`dns.hosts`), IPs taken from inventory, not hand-typed twice.
  - edges: the compare regex strips whitespace, so `"IP name"` entries need a compare string that matches; re-run → no change, no FTL restart.
- **S9** Runbook in `docs/` (includes a warning that `dns.hosts` replaces records added by hand in the Pi-hole UI — Gate 1 addition 3) (+ nginx/README, docs/pihole.md, tailscale doc updated): deSEC signup and a token restricted to the challenge records if deSEC token policies allow it, vaulting the token, router DHCP DNS → Pi-hole, Tailscale Split DNS, first rollout order (staging → prod), how to check renewal (`systemctl list-timers`, journal), how to roll back to HTTP (`nginx_tls_enabled: false`).
- **S10** TLS is opt-in per host via the existing `nginx_tls_enabled` flag (now actually consumed) and switched on for the 5 app hosts; hosts without it render exactly the current HTTP-only config.
  - edges: none (golden render of the old template proves it).

## Non-goals
- Pi-hole admin UI and Proxmox UI on HTTPS — Rue scoped to the 5 apps.
- Public A records at deSEC / reachability from the internet — names resolve only via Pi-hole (Rue's choice); devices not using Pi-hole get no name.
- Automating router DHCP or Tailscale Split DNS — router isn't managed; Tailscale admin is a one-time manual step in the runbook.
- HSTS — hard to undo, Rue chose redirect only.
- Wildcard cert / central cert host — each host gets its own cert, nothing is distributed between LXCs.
- Updating app-repo docs that say "plain HTTP, no secure context" (Rues-Cooking-Hub CLAUDE.md/openspec) — other repo, see Split off.
- Rue-Asha.github.io — already HTTPS via GitHub Pages.

## Codebase touchpoints
- `ansible/roles/nginx/templates/reverse_proxy.conf.j2`, `defaults/main.yml`, `tasks/configure.yml`, `README.md` — 443 server block, redirect with /healthz exemption, consume `nginx_tls_enabled` (explorer 1+2)
- new role for the ACME client + renewal timer + expiry verify (explorer 2: no central smoke, per-role `tasks/verify.yml`)
- `ansible/playbooks/02_SERVICES/<app>.yml` — add the cert role before nginx (explorer 1)
- `ansible/inventory/host_vars/<app-host>/vars.yml` — server_name, drop home.arpa aliases, smoke Host headers, `nginx_tls_enabled: true`; vault file for the deSEC token (explorer 1+2)
- `ansible/roles/pihole/defaults/main.yml` (`pihole_settings` → `dns.hosts`), `docs/pihole.md` (explorer 2)
- `ansible/collections/requirements.yml` — only if a new collection (e.g. community.crypto) is used; must be pinned exactly (collection-pins.py)
- `scripts/tests/*.sh` — render/behaviour tests for the nginx template and redirect, in the style of `nginx-reload.sh`
- `docs/` runbook; `docs/tailscale-subnet-router.md` (Split DNS)

## Risks
- R1 ACME client availability on trixie → spike S1.
- R2 Let's Encrypt rate limits (duplicate cert 5/week) during trial runs → resolved: idempotent no-reissue (S3) + staging directory variable + runbook order.
- R3 Merge to main auto-deploys to live hosts (deploy.yml) → accepted: ship is `pr`, Rue merges; prerequisites (deSEC account, vaulted token, Pi-hole as DNS) must be done before merge — runbook says so, post-merge steps go into the runbook and verification.md checklist, not tasks.md.
- R4 Smoke checks get redirected and roll back releases → resolved: `/healthz` exempt from the redirect (S5).
- R5 Certificate Transparency logs make the 5 hostnames public → accepted (IPs stay private, names resolve only on Pi-hole).
- R6 Devices that don't use Pi-hole (router not switched yet) can't resolve names → accepted; IP access still redirects, runbook names the router step as prerequisite.
- R7 A leaked deSEC token could rewrite the zone → mitigated: vaulted, `no_log`, token policy scoped to challenge records where deSEC supports it (S9).

## Decisions
- deSEC free `rue-asha.dedyn.io` + Let's Encrypt DNS-01 — free, publicly trusted, no inbound port needed (Rue).
- Name resolution via Pi-hole local records + router DHCP + Tailscale Split DNS (Rue), not public A records.
- Only the 5 apps (Rue).
- :80 redirects to https, no HSTS; `/healthz` stays HTTP for local checks (Rue + explorer finding).
- Expiry < 14 days fails deploy verify (Rue).
- Per-host certs, no ORIGIN env — PROTOCOL_HEADER + forwarded proto already cover SvelteKit CSRF (explorer).

## Done when
- `https://life.rue-asha.dedyn.io` (and the other 4) opens in a browser on LAN and via Tailscale without a cert warning, issuer Let's Encrypt.
- `http://…` redirects to https; form actions (e.g. Life-Manager) work over https.
- `systemctl list-timers` on each app LXC shows the renewal timer; a dry-run renewal succeeds.
- Deploy verify includes the expiry check and is green; `scripts/proof.sh --all` green.

## Split off
- App-repo docs (Rues-Cooking-Hub "plain HTTP, not a secure context") — small chore in that repo after rollout.
- HTTPS for Pi-hole admin and Proxmox UI — later change if wanted.
