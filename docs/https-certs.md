# HTTPS for the 5 apps

Each app host serves `https://<app>.rue-asha.dedyn.io` (life, arcade, cooking,
creative, notes) with a publicly trusted Let's Encrypt certificate. The
`acme_cert` role obtains it with certbot's deSEC plugin (DNS-01, so nothing
needs to be reachable from the internet), `certbot.timer` renews it, and
`nginx` terminates TLS and redirects `:80` to https (except `/healthz`).
Pi-hole answers the names with the hosts' LAN IPs ([docs/pihole.md](pihole.md)).
TLS is opt-in per host through `nginx_tls_enabled`; the 5 app hosts set it.

| Piece | Where |
|---|---|
| Certificate | role `ansible/roles/acme_cert`, played before `nginx` in the 5 `02_SERVICES` playbooks |
| TLS vhost, redirect, expiry check | role `ansible/roles/nginx` |
| Names | `nginx_server_name` in each app's `host_vars/<host>/vars.yml` |
| deSEC token | `acme_cert_desec_token` in `ansible/inventory/group_vars/proxmox_guest/vault.yml` |
| DNS records | `dns.hosts` on `pihole01`, derived from the inventory |

> ⚠ **`dns.hosts` replaces hand-made Pi-hole records.** Pi-hole's `dns.hosts`
> is converged from the inventory on every `pihole.yml` run. Local DNS records
> added by hand in the Pi-hole UI are replaced by it. Add such records to the
> inventory-derived list in `host_vars/pihole01/vars.yml` instead. Read this
> before the first deploy: merging runs `pihole.yml`.

## Before merge

Merging to `main` deploys `pihole.yml` and all 5 app playbooks and publishes the
5 names to the public Certificate Transparency logs. These steps are done by
Rue first:

- ⚠ **deSEC account and token.** Account at desec.io, domain
  `rue-asha.dedyn.io`, one API token. If deSEC token policies allow it, restrict
  the token to `TXT` records at `_acme-challenge.<app>` for the 5 names; if not,
  the token is account-wide and a leak could rewrite the zone, so keep it in
  the vault only.
- ⚠ **Vaulted `acme_cert_desec_token`, committed to the branch.** See
  *Vault the token*.
- ⚠ **Clients on Pi-hole DNS.** Router DHCP DNS and Tailscale Split DNS point
  at Pi-hole, or accept that the names do not resolve until they do. See
  *Router DHCP DNS* and *Tailscale Split DNS*.

## deSEC account and token

1. Sign up at desec.io, create the domain `rue-asha.dedyn.io` (the dedyn.io
   subdomain is free). No A records are needed there: the names resolve through
   Pi-hole, never publicly.
2. Create a token (Token Management). Prefer a token with a policy limited to
   `TXT` at `_acme-challenge` names if the UI offers it; otherwise it is
   account-wide.

## Vault the token

From the repo root, with the vault password available:

```sh
ansible-vault encrypt_string --name acme_cert_desec_token '<token>'
```

Paste the `!vault` value into
`ansible/inventory/group_vars/proxmox_guest/vault.yml` (one value for all 5
hosts), as the inline `!vault` in `host_vars/pihole01/vault.yml` does, and
commit it to the branch. Without it, the `acme_cert` role fails in its first
task naming the variable and this file; nginx stays untouched.

## Router DHCP DNS

In the router, hand out `192.168.0.225` (Pi-hole) as the LAN's DNS server. The
outage risk is in [docs/pihole.md](pihole.md): when `pihole01` is down, names
stop resolving. Reaching the apps by IP still redirects to the https name.

## Tailscale Split DNS

For clients off the LAN, forward `rue-asha.dedyn.io` to `192.168.0.225` in the
Tailscale admin console. The steps are in
[docs/tailscale-subnet-router.md](tailscale-subnet-router.md), *Split DNS for
the app names*.

## Staging, then production

The ACME directory is the variable `acme_cert_directory`; the default is
production. Do the first trial on staging so a mistake does not burn the
Let's Encrypt limit (5 duplicate certificates per week).

1. Staging trial, one app, from the branch with the vault password:

   ```sh
   ansible-playbook ansible/playbooks/02_SERVICES/life-manager.yml \
     -e acme_cert_directory=https://acme-staging-v02.api.letsencrypt.org/directory
   ```

   The browser will warn (the staging CA is untrusted); that is expected. The
   run must end with the nginx expiry check green.
2. Merge. The deploy runs with the production directory
   (`https://acme-v02.api.letsencrypt.org/directory`). The role sees the
   different `server` in `/etc/letsencrypt/renewal/<name>.conf` and re-issues
   once, so the staging cert is replaced. Later runs keep the cert until it is
   due (`--keep-until-expiring`).

## Checking renewal

On each app LXC, after the deploy:

```sh
systemctl list-timers certbot.timer     # listed, with a next run
certbot renew --dry-run                 # success for the host's name
journalctl -u certbot -n 50             # renewal history and failures
```

Certbot renews when 30 days or less remain; the nginx role reloads only after a
successful renewal (deploy hook). A failed renewal leaves the old cert in place
and the next timer run retries. Every app deploy also fails when the cert has
less than 14 days left, which surfaces a stuck renewal.

## Rollback to HTTP

Set `nginx_tls_enabled: false` in the host's `host_vars/<host>/vars.yml`. The
next deploy renders the old HTTP-only vhost and no longer runs `acme_cert`, so
a broken token cannot block it. The Pi-hole record disappears from `dns.hosts`
too (it is derived from hosts with TLS on). Certificates stay in
`/etc/letsencrypt`.

## After merge

- [ ] Deploy workflow log: the expiry check is green on all 5 app runs.
- [ ] `https://life.rue-asha.dedyn.io` (and the other 4) open without a warning
  on the LAN and via Tailscale; issuer Let's Encrypt; a Life-Manager form
  action works.
- [ ] `dig +short life.rue-asha.dedyn.io @192.168.0.225` (and the other 4)
  answers the host's LAN IP.
- [ ] `http://192.168.0.223/` answers `301` to the https name.
- [ ] `systemctl list-timers certbot.timer` and `certbot renew --dry-run` on
  each app LXC.
- [ ] No `_acme-challenge` TXT record is left in the `rue-asha.dedyn.io` zone at
  deSEC.
