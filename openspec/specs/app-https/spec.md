# app-https Specification

## Purpose
TBD - created by archiving change https-certs. Update Purpose after archive.
## Requirements
### Requirement: The ACME client is certbot with the deSEC plugin from Debian apt
The `acme_cert` role SHALL install `certbot` and `python3-certbot-dns-desec` with `ansible.builtin.apt` from the host's Debian 13 (trixie) repositories, as one package list, and SHALL NOT download any client, script or binary outside apt.

#### Scenario: Client comes from apt only
- **WHEN** the `acme_cert` role's install tasks are read
- **THEN** one `ansible.builtin.apt` task installs `certbot` and `python3-certbot-dns-desec`, and no task in the role uses `get_url`, `uri` downloads, `git` or `pip`
- **proof:** unit (scripts/tests/acme-cert.sh)

### Requirement: Each app host is served under its own dedyn.io name
Each of the 5 app hosts (life-manager01, rues-arcade01, rues-cooking-hub01, creative-archive01, notes-archive01) SHALL set `nginx_server_name` to `<app>.rue-asha.dedyn.io` (life, arcade, cooking, creative, notes) and SHALL NOT keep any `*.home.arpa` alias. Smoke checks and `sqlite_backups` health checks SHALL keep working under the new name.

#### Scenario: App hosts carry their dedyn.io name
- **WHEN** the host_vars of the 5 app hosts are read
- **THEN** `nginx_server_name` is `life.rue-asha.dedyn.io`, `arcade.rue-asha.dedyn.io`, `cooking.rue-asha.dedyn.io`, `creative.rue-asha.dedyn.io` and `notes.rue-asha.dedyn.io` respectively, and no file under `ansible/` contains `home.arpa`
- **proof:** unit (scripts/tests/https-wiring.sh)

#### Scenario: Smoke Host header follows the new name
- **WHEN** a service role's smoke check runs on an app host with TLS on
- **THEN** it requests `http://127.0.0.1/healthz` with `Host` equal to the host's `nginx_server_name` and gets the backend's answer, not a redirect
- **proof:** unit (scripts/tests/https-wiring.sh)

#### Scenario: IP-only access redirects to the https name
- **WHEN** a client requests `http://192.168.0.223/` (no matching Host)
- **THEN** the rendered :80 server is the `default_server` and answers `301` to `https://life.rue-asha.dedyn.io/`
- **proof:** unit (scripts/tests/nginx-tls.sh)

### Requirement: Certificates are issued per host via deSEC DNS-01
On a host with `nginx_tls_enabled` true, the deploy SHALL obtain a Let's Encrypt certificate for `acme_cert_domain` (default `nginx_server_name`) with certbot's `dns-desec` authenticator, reading the deSEC token from the vaulted `acme_cert_desec_token`. Every task that references the token, except the presence assert, SHALL set `no_log: true`; the assert SHALL NOT template the token's value. The ACME directory SHALL be the variable `acme_cert_directory`.

#### Scenario: Default invocation issues against production
- **WHEN** the role runs with only `acme_cert_desec_token` and `nginx_server_name` set (no other variable overridden)
- **THEN** certbot is called with `--server https://acme-v02.api.letsencrypt.org/directory`, `--authenticator dns-desec`, `--cert-name` and `-d` equal to `nginx_server_name`, `--keep-until-expiring`, an explicit `--dns-desec-propagation-seconds`, and `certbot.timer` is enabled
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Token never reaches the log
- **WHEN** the role's tasks are read
- **THEN** every task whose fields reference `acme_cert_desec_token` has `no_log: true`, except the assert, whose `that` and `fail_msg` only test definedness/length and contain no `{{ acme_cert_desec_token }}`; the credentials file is written with mode `0600`
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Valid cert is not re-issued
- **WHEN** the playbook runs again while the cert is present and not due
- **THEN** certbot is called with `--keep-until-expiring` and without `--force-renewal`, and the task reports `ok`, not `changed`, on certbot's "not yet due" output
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Propagation delay is waited out
- **WHEN** certbot writes the `_acme-challenge` TXT record
- **THEN** it waits `acme_cert_propagation_seconds` (default 60, passed explicitly) before Let's Encrypt validates
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Missing token fails clearly and leaves nginx on HTTP
- **WHEN** `acme_cert_desec_token` is undefined or empty
- **THEN** the role's first task fails with a message naming `acme_cert_desec_token` and the vault file, and in the playbooks `acme_cert` runs before `nginx`, so nginx is not reconfigured in that run
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Invalid token fails before nginx changes
- **WHEN** deSEC rejects the token on a real host
- **THEN** certbot exits non-zero, the play fails in `acme_cert`, and nginx keeps serving the previous config
- **proof:** manual (post-merge: needs the live deSEC API; the ordering half is covered by "Missing token fails clearly and leaves nginx on HTTP")

#### Scenario: Staging directory for a trial, switch re-issues
- **WHEN** the role runs with `acme_cert_directory` set to the staging URL, and later with the default
- **THEN** the first run passes the staging `--server`; the later run sees a different `server` in `/etc/letsencrypt/renewal/<domain>.conf` and adds `--force-renewal` once
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Challenge records are cleaned up
- **WHEN** a live issue or renewal finishes
- **THEN** no `_acme-challenge` TXT record remains in the `rue-asha.dedyn.io` zone at deSEC
- **proof:** manual (post-merge: needs the live deSEC zone; certbot's dns_common cleanup is not reproducible offline)

### Requirement: nginx terminates TLS on :443
With `nginx_tls_enabled` true, the nginx vhost SHALL listen on 443 with `ssl`, use `nginx_tls_certificate` / `nginx_tls_certificate_key` (default `/etc/letsencrypt/live/{{ nginx_server_name }}/fullchain.pem` / `privkey.pem`), allow only TLSv1.2 and TLSv1.3, and proxy to the backend with `X-Forwarded-Proto $scheme`. The cert SHALL exist before the TLS vhost is written, and a failing `nginx -t` SHALL stop the play before the reload.

#### Scenario: TLS vhost renders with the cert and modern protocols
- **WHEN** the vhost template is rendered with `nginx_tls_enabled: true` for life-manager01
- **THEN** the output matches the golden `tls.conf`: `listen 443 ssl default_server`, the live cert paths for `life.rue-asha.dedyn.io`, `ssl_protocols TLSv1.2 TLSv1.3`, and `proxy_set_header X-Forwarded-Proto $scheme` in the proxied location
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: Cert role runs before nginx
- **WHEN** the 5 app playbooks are read
- **THEN** each lists `acme_cert` (gated on `nginx_tls_enabled`) after `nodejs` and before `nginx`
- **proof:** unit (scripts/tests/https-wiring.sh)

#### Scenario: nginx -t failure stops the reload
- **WHEN** the nginx role's tasks are flattened in run order
- **THEN** the `nginx -t` validation comes after the vhost template and before the unconditional reload, and has no `ignore_errors`/`failed_when`
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: Site opens over https without a warning
- **WHEN** Rue opens `https://life.rue-asha.dedyn.io` (and the other 4) on LAN and via Tailscale
- **THEN** the browser shows no cert warning, issuer Let's Encrypt, and a Life-Manager form action succeeds
- **proof:** manual (post-merge: real browser, real cert, live DNS)

### Requirement: :80 redirects to https except /healthz
With `nginx_tls_enabled` true, the :80 server SHALL answer `301` to `https://{{ nginx_server_name }}$request_uri` for every request except `location = /healthz`, which SHALL proxy to the backend over HTTP. No `Strict-Transport-Security` header SHALL be sent. With TLS on, the nginx role SHALL remove the stock default site, so the vhost's :80 server is the only `default_server` on :80.

#### Scenario: Stock default site removed with TLS on
- **WHEN** the nginx role's tasks are flattened and the vhost is rendered with `nginx_tls_enabled: true` and `nginx_remove_default_site` left at its default `false`
- **THEN** `/etc/nginx/sites-enabled/default` is removed (state `absent`) when TLS is on, before the `nginx -t` validation; the rendered vhost has exactly one `listen 80 default_server` (and one on 443), so with the stock site gone nginx -t sees a single `default_server` per port; an IP-only :80 request (Host `192.168.0.223`) matches that server and gets `301 https://life.rue-asha.dedyn.io$request_uri`; with TLS off the removal still follows `nginx_remove_default_site` alone
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: /healthz on :80 is not redirected
- **WHEN** the TLS vhost is rendered
- **THEN** the :80 server has `location = /healthz` with `proxy_pass` to the backend and no `return 301`, and its `location /` returns `301 https://life.rue-asha.dedyn.io$request_uri`
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: Unknown Host on :80 redirects to the host's name
- **WHEN** the TLS vhost is rendered
- **THEN** the redirect target is the literal `nginx_server_name`, never `$host`, and the :80 server is `default_server`, with the stock default site removed when TLS is on
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: No HSTS
- **WHEN** the TLS vhost is rendered
- **THEN** it contains no `Strict-Transport-Security`
- **proof:** unit (scripts/tests/nginx-tls.sh)

### Requirement: Renewal is automatic
Each TLS host SHALL run Debian's `certbot.timer` (at least daily, `Persistent=true`), renew when ≤ 30 days remain (certbot's default, not overridden), and reload nginx only after a successful renewal, via a deploy hook in `/etc/letsencrypt/renewal-hooks/deploy/`.

#### Scenario: Timer enabled and nginx reloaded only on success
- **WHEN** the role's renewal tasks are read
- **THEN** `certbot.timer` is enabled and started, a reload-nginx script is installed under `renewal-hooks/deploy/` (not `pre/` or `post/`), and no task sets `renew_before_expiry`
- **proof:** unit (scripts/tests/acme-cert.sh)

#### Scenario: Timer present and dry-run renewal succeeds
- **WHEN** Rue runs `systemctl list-timers certbot.timer` and `certbot renew --dry-run` on each app LXC after the deploy
- **THEN** the timer is listed with a next run, and the dry run reports success for the host's name
- **proof:** manual (post-merge: needs the live host, LE staging and deSEC)

#### Scenario: Failed renewal keeps the old cert
- **WHEN** a renewal fails (deSEC or LE down)
- **THEN** nginx keeps serving the old cert, `journalctl -u certbot` shows the failure, and the next timer run retries
- **proof:** manual (post-merge: certbot behaviour against live services; offline only the deploy-hook placement is checked by "Timer enabled and nginx reloaded only on success")

### Requirement: Deploy verify fails on a near-expiry cert
With `nginx_tls_enabled` true, the nginx role SHALL end with a verify step that fails the play when `nginx_tls_certificate` expires in less than `nginx_tls_min_validity_seconds` (default 1209600, 14 days) or is absent, using the `openssl` CLI.

#### Scenario: Expiry check runs with 14 days
- **WHEN** the nginx role's tasks are flattened
- **THEN** the last task runs `openssl x509 -checkend 1209600 -noout -in <nginx_tls_certificate>` gated on `nginx_tls_enabled`, without `ignore_errors` or `failed_when: false`
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: Cert expiring soon or missing fails the check
- **WHEN** the verify command is run against a fixture cert valid for 7 days, one valid for 60 days, and a missing path
- **THEN** it fails, passes and fails respectively
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: Deploy verify is green on the live hosts
- **WHEN** the merge deploys the 5 app playbooks
- **THEN** each run passes the expiry check
- **proof:** manual (post-merge: deploy workflow log)

### Requirement: TLS is opt-in per host
`nginx_tls_enabled` SHALL default to false. With it false, the nginx role SHALL render exactly the vhost it rendered before this change. The 5 app hosts SHALL set it to true.

#### Scenario: TLS off renders today's config
- **WHEN** the vhost template is rendered with `nginx_tls_enabled: false` and today's life-manager01 inputs
- **THEN** the output is byte-identical to the golden `http-only.conf`, rendered from `reverse_proxy.conf.j2` at `origin/main` before this change
- **proof:** unit (scripts/tests/nginx-tls.sh)

#### Scenario: The 5 app hosts opt in
- **WHEN** the 5 app hosts' host_vars are read
- **THEN** each sets `nginx_tls_enabled: true`, and the nginx role default stays `false`
- **proof:** unit (scripts/tests/https-wiring.sh)

### Requirement: The rollout is documented as a runbook
`docs/https-certs.md` SHALL cover deSEC signup and a token restricted to the challenge records if deSEC token policies allow it, vaulting the token into `group_vars/proxmox_guest/vault.yml`, router DHCP DNS → Pi-hole, Tailscale Split DNS for `rue-asha.dedyn.io` → 192.168.0.225, the staging → prod rollout, checking renewal (`systemctl list-timers`, journal, `certbot renew --dry-run`), rollback to HTTP (`nginx_tls_enabled: false`), and a warning that Pi-hole's `dns.hosts` is converged from the inventory and replaces local DNS records added by hand in the Pi-hole UI. It SHALL mark which steps must be done before merge. The nginx README, `docs/pihole.md` and `docs/tailscale-subnet-router.md` SHALL point to it.

#### Scenario: Runbook covers every step
- **WHEN** `docs/https-certs.md` is read
- **THEN** it has a section for each of: deSEC + token, vault, router DHCP, Tailscale Split DNS, staging → prod, renewal check, rollback to HTTP, and marks deSEC/vault/Pi-hole-as-DNS as "before merge"
- **proof:** unit (scripts/tests/https-wiring.sh)

#### Scenario: Runbook warns that dns.hosts replaces hand-made records
- **WHEN** `docs/https-certs.md` is read
- **THEN** it contains a warning, placed before the first deploy step, that `dns.hosts` is converged from the inventory on every pihole.yml run and replaces local DNS records added by hand in the Pi-hole UI, and says to add such records to the inventory-derived list instead
- **proof:** unit (scripts/tests/https-wiring.sh)

#### Scenario: Related docs link the runbook
- **WHEN** `ansible/roles/nginx/README.md`, `docs/pihole.md` and `docs/tailscale-subnet-router.md` are read
- **THEN** each links `docs/https-certs.md`, and the nginx README documents `nginx_tls_enabled`, `nginx_tls_certificate`, `nginx_tls_certificate_key` and `nginx_tls_min_validity_seconds`
- **proof:** unit (scripts/tests/https-wiring.sh)

