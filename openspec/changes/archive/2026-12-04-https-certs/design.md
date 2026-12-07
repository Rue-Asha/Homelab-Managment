## Context

The 5 app LXCs (Debian 13 trixie) run nginx as a plain-HTTP reverse proxy (`reverse_proxy.conf.j2`, `:80 → 127.0.0.1:<port>`). `nginx_server_name` defaults to the host IP; each host adds a `*.home.arpa` alias that nothing resolves. `nginx_tls_enabled` exists in the nginx defaults but nothing reads it. Each service role ends with a smoke check against `http://127.0.0.1/healthz` with `Host: {{ nginx_server_name }}`; `sqlite_restore.yml` does the same. Pi-hole (192.168.0.225) converges settings with `pihole-FTL --config` through `pihole_settings` (key/value/compare). Merging to `main` deploys every affected `02_SERVICES` playbook (`deploy.yml`, `scripts/deploy-targets.sh`, which follows `role:` entries). The proof is static: lint, syntax-check, `scripts/tests/*.sh` fixtures; nothing contacts a host.

## Goals / Non-Goals

**Goals:** S1–S10 of `scope.md`: publicly trusted, self-renewing TLS for the 5 apps under `<app>.rue-asha.dedyn.io`, resolved by Pi-hole, opt-in per host, with offline proof for everything that does not need a live host.

**Non-Goals:**
- Pi-hole admin UI and Proxmox UI on HTTPS.
- Public A records at deSEC / reachability from the internet.
- Automating router DHCP or Tailscale Split DNS.
- HSTS.
- Wildcard cert / central cert host.
- App-repo docs ("plain HTTP, no secure context").
- Rue-Asha.github.io.

## Decisions

### D1 (S1, settled at planning): certbot + `python3-certbot-dns-desec` from trixie apt

Evidence (packages.debian.org, trixie, checked 2026-12-04):
- `certbot` 4.0.0 and `python3-certbot-dns-desec` 1.2.1-4 ("desec.io DNS plugin for Certbot", arch all) are both in trixie main. The plugin is a real authenticator (`--authenticator dns-desec --dns-desec-credentials <ini> --dns-desec-propagation-seconds <n>`, credentials file `dns_desec_token = …`), built on certbot's `dns_common`, which deletes the TXT record in its cleanup step after validation.
- Debian's `certbot` ships `certbot.timer` (`OnCalendar=*-*-* 00,12:00:00`, `RandomizedDelaySec=43200`, `Persistent=true`) running `certbot -q renew`; certbot renews a lineage when ≤ 30 days remain (its default `renew_before_expiry`). That is S6 without writing our own unit.
- Alternatives: `lego` 4.9.1-2 is in trixie with a desec provider, but ships no timer and no renewal state, so we would write the unit, the "is it due" logic and the reload hook ourselves. `acme.sh` 3.1.1-1 is in trixie too, but wants its own cron/home layout and a `dns_desec` hook script per account. A certbot manual hook calling the deSEC API is strictly more code than the packaged plugin.
- Nothing left to prove offline: the plugin and certbot come from the same suite, so their versions are dependency-compatible. The live proof is the staging run in the runbook (post-merge). No spike unit.

### D2: role `acme_cert`, before `nginx` in the 5 app playbooks, gated on `nginx_tls_enabled`

`- role: acme_cert` with `when: nginx_tls_enabled | default(false) | bool`, placed between `nodejs` and `nginx`. The cert exists before nginx writes the TLS vhost (S4 edge), and a failed issue stops the play before nginx changes (S3 edge: nginx stays HTTP). Rolling back to HTTP is one flag (`nginx_tls_enabled: false`): nginx renders the old vhost and the cert role no longer runs, so a broken token cannot block it. Tasks split per AGENTS.md: `assert.yml`, `install.yml`, `credentials.yml`, `certificate.yml`, `renewal.yml`.

- Issue: `certbot certonly --non-interactive --agree-tos --register-unsafely-without-email --authenticator dns-desec --dns-desec-credentials /etc/letsencrypt/desec.ini --dns-desec-propagation-seconds {{ acme_cert_propagation_seconds }} --server {{ acme_cert_directory }} --cert-name {{ acme_cert_domain }} -d {{ acme_cert_domain }} --keep-until-expiring`. `--keep-until-expiring` makes a re-run a local no-op when the cert is not due (S3 idempotency, LE rate limits); `changed_when` keys on certbot's output. No email: Let's Encrypt stopped sending expiry mail in 2025, the expiry check (S7) replaces it.
- Directory switch: when `/etc/letsencrypt/renewal/<domain>.conf` names a different `server` than `acme_cert_directory`, the run adds `--force-renewal` once, so the staging → prod step in the runbook actually re-issues. Without it `--keep-until-expiring` would keep the staging cert.
- Propagation: `acme_cert_propagation_seconds: 60` set explicitly, not left to the plugin default.
- Token: `acme_cert_desec_token` (no default). `assert.yml` fails with a clear message when it is undefined or empty; that assert has **no** `no_log` (repo learning: `no_log` censors `fail_msg`), and its condition and message never template the value, only test definedness/length. Every other task that references the token (`credentials.yml` writing `/etc/letsencrypt/desec.ini`, mode `0600`, and the certbot call) has `no_log: true`.
- Renewal: `certbot.timer` enabled + started; nginx reload via `/etc/letsencrypt/renewal-hooks/deploy/reload-nginx` (0755), which certbot runs only after a successful renewal, never on a failed one and not on `certonly`. A failed renewal leaves the old cert in place and logs to `certbot.service`'s journal; the next timer run retries.

### D3: nginx vhost — `nginx_tls_enabled` branches the template

`nginx_tls_enabled: false` (default) renders byte-for-byte today's vhost, proven by a golden rendered from the template at `origin/main`. With it on:
- `:80` server, `default_server`, `server_name` = name + aliases: `location = /healthz` proxies to the backend as today; `location /` returns `301 https://{{ nginx_server_name }}$request_uri` (fixed name, not `$host`, so IP-only and unknown Host land on the real name). No HSTS header.
- `:443 ssl default_server` with `ssl_certificate`/`ssl_certificate_key` from `nginx_tls_certificate` / `nginx_tls_certificate_key`, `ssl_protocols TLSv1.2 TLSv1.3`, `ssl_prefer_server_ciphers off`, shared session cache, the same proxy block (incl. `X-Forwarded-Proto $scheme`, which yields `https` here and satisfies SvelteKit's CSRF origin check via the apps' `PROTOCOL_HEADER`).
- TLS on removes the stock default site (it also claims `default_server` on :80, nginx -t would refuse both).
- The existing order stays: template → `nginx -t` → unconditional reload; a failing `nginx -t` fails the play before the reload.
- Verify: new `tasks/verify.yml` (imported last, `when: nginx_tls_enabled | bool`) runs `openssl x509 -checkend {{ nginx_tls_min_validity_seconds }} -noout -in {{ nginx_tls_certificate }}` with `nginx_tls_min_validity_seconds: 1209600`; a missing file makes openssl fail too. openssl CLI, no `community.crypto`, no new collection.

### D4: names and host vars

Each app host sets `nginx_server_name: <app>.rue-asha.dedyn.io`, drops `nginx_server_aliases`, sets `nginx_tls_enabled: true`. Smoke headers already read `Host: {{ nginx_server_name }}`, so they move with it; `sqlite_backups.healthz_url` stays `http://127.0.0.1/healthz` (exempt from the redirect). `acme_cert_domain` defaults to `{{ nginx_server_name }}`, so the name is typed once per host.

### D5: Pi-hole records from the inventory

pihole role default `pihole_dns_hosts: []` and one more `pihole_settings` entry: key `dns.hosts`, value `pihole_dns_hosts | to_json`, compare `pihole_dns_hosts | map('replace', ' ', '') | join(',')` (the compare regex strips whitespace, quotes and brackets from `--config -q`, so `"192.168.0.223 life…"` reads back as `192.168.0.223life…`). `host_vars/pihole01/vars.yml` derives the list: for every inventory host with `nginx_tls_enabled` true, `"{{ hostvars[h]['ansible_host'] }} {{ hostvars[h]['nginx_server_name'] }}"`, sorted, so neither IPs nor names are typed twice and the order is stable (no change, no FTL restart on re-run). The list is authoritative: records added by hand in the Pi-hole UI are replaced (runbook says so).

### D6: vault location

`acme_cert_desec_token` lives as an inline `!vault` value (precedent `host_vars/pihole01/vault.yml`) in `ansible/inventory/group_vars/proxmox_guest/vault.yml`, one value for all 5 hosts. Inline vault decrypts lazily, so CI, lint and syntax-check never need the vault password, and only `acme_cert` reads it. The file is created by Rue with the real token before merge (runbook step); no builder writes a placeholder token, and tests use a fixture value.

## Contracts

Shared names between units (no stub unit needed, they are plain variables and paths):

| Name | Owner | Used by |
|---|---|---|
| `acme_cert_domain` (default `{{ nginx_server_name }}`) → certbot `--cert-name` | U1 | U2 (cert path), U4 |
| cert files `/etc/letsencrypt/live/{{ nginx_server_name }}/fullchain.pem`, `…/privkey.pem` = nginx defaults `nginx_tls_certificate`, `nginx_tls_certificate_key` | U2 | U1 (must write there) |
| `acme_cert_desec_token` (vault, `group_vars/proxmox_guest/vault.yml`) | U1 (assert) | runbook (U4), Rue |
| `acme_cert_directory` default `https://acme-v02.api.letsencrypt.org/directory`; staging `https://acme-staging-v02.api.letsencrypt.org/directory` | U1 | runbook (U4) |
| playbook entry `- role: acme_cert` + `when: nginx_tls_enabled \| default(false) \| bool`, between `nodejs` and `nginx` | U4 | — |
| `nginx_tls_enabled`, `nginx_server_name` in app host_vars | U4 | U2 (template), U3 (pihole derivation) |
| `pihole_dns_hosts` (list of `"<ip> <name>"`) | U3 | — |
| new test scripts `scripts/tests/acme-cert.sh`, `nginx-tls.sh`, `pihole-dns-hosts.sh`, each executable and printing `ok: Scenario: <title>` like `nginx-reload.sh` | U1/U2/U3 | U4 wires them into `scripts/proof.sh` |

## Risks / Trade-offs

- [Merge auto-deploys to live hosts] → ship `pr`, Rue merges after the pre-merge prerequisites; the staging trial is a manual `-e` run (runbook).
- [LE duplicate-cert limit 5/week] → `--keep-until-expiring`, staging first, force re-issue only on a directory change.
- [Missing/invalid token blocks all 5 app deploys] → clear assert message; rollback is `nginx_tls_enabled: false`.
- [Expiry < 14 days blocks app deploys] → intended (S7): surfaces a stuck renewal.
- [Hand-added Pi-hole local records are overwritten by `dns.hosts`] → runbook warns; add them to the derivation instead.
- [Pi-hole down → names don't resolve] → existing DNS-outage risk in `docs/pihole.md`; IP access still works (redirects, then fails to resolve — accepted, R6).
- [CT logs publish the 5 hostnames] → accepted (R5).
- [Leaked token rewrites the zone] → vault + `no_log`; deSEC token scoping to `_acme-challenge` records where deSEC allows (runbook).
- Offline proof cannot run certbot or `nginx -t` on the TLS vhost; live behaviour is proven only post-merge (verification checklist).

## Migration Plan

Pre-merge (Rue): deSEC account + `rue-asha.dedyn.io` + token; vault the token into the branch; Pi-hole as DNS for clients (router DHCP, Tailscale Split DNS) — or accept that names don't resolve until then. Staging trial: Rue runs one app playbook by hand from the branch with `-e acme_cert_directory=<staging URL>` (the runbook gives the line); the next prod run re-issues once (D2 directory switch). Merge deploys pihole.yml and the 5 app playbooks with the prod directory. Rollback: `nginx_tls_enabled: false` on a host → HTTP-only vhost restored on the next deploy.

## Open Questions

None blocking. Whether deSEC token policies can restrict to `_acme-challenge.<app>` TXT records is checked during the runbook step; if not, the token is account-wide and the runbook says so.
