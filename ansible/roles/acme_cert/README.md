acme_cert
=========

Obtain and renew a Let's Encrypt certificate for one host name with `certbot` and
the deSEC DNS-01 plugin (`python3-certbot-dns-desec`), both from Debian 13 apt.
The role runs before `nginx` in the app playbooks, gated on `nginx_tls_enabled`,
so the cert exists before the TLS vhost is written and a failed issue stops the
play before nginx changes.

Requirements
------------

- Debian 13 (trixie) host.
- A deSEC account with the zone `rue-asha.dedyn.io` and an API token.
- `acme_cert_desec_token`, vaulted (see below).

Role Variables
--------------

| Variable | Default | Description |
|---|---|---|
| `acme_cert_domain` | `{{ nginx_server_name }}` | Name of the certificate (`--cert-name` and `-d`). Lands in `/etc/letsencrypt/live/<name>/`. |
| `acme_cert_directory` | `https://acme-v02.api.letsencrypt.org/directory` | ACME directory (Let's Encrypt production). |
| `acme_cert_propagation_seconds` | `60` | Seconds certbot waits after writing the `_acme-challenge` TXT record. |
| `acme_cert_credentials_file` | `/etc/letsencrypt/desec.ini` | Where the token is written (mode `0600`). |
| `acme_cert_desec_token` | none, required | deSEC API token. The first task fails with a message when it is undefined or empty. |

Token and vault
---------------

`acme_cert_desec_token` lives as an inline `!vault` value in
`ansible/inventory/group_vars/proxmox_guest/vault.yml`, one value for all app
hosts (create it with `ansible-vault encrypt_string`). Every task that touches
the token has `no_log: true`; the presence assert is the one exception, because
`no_log` would censor its message, and it never templates the value.

Renewal
-------

Debian's `certbot.timer` is enabled and started (twice daily, `Persistent=true`).
certbot renews when 30 days or fewer remain (its default, not overridden). A
deploy hook, `/etc/letsencrypt/renewal-hooks/deploy/reload-nginx`, runs
`systemctl reload nginx` only after a successful renewal. A failed renewal keeps
the old cert and logs to `journalctl -u certbot`; the next timer run retries.

Re-runs are no-ops while the cert is not due (`--keep-until-expiring`). If the
lineage in `/etc/letsencrypt/renewal/<domain>.conf` was issued from another
directory than `acme_cert_directory`, one `--force-renewal` re-issues it.

Staging trial
-------------

```
ansible-playbook ansible/playbooks/02_SERVICES/<app>.yml \
  -e acme_cert_directory=https://acme-staging-v02.api.letsencrypt.org/directory
```

The next run with the default directory re-issues once against production.

Rollback
--------

Set `nginx_tls_enabled: false` on the host. nginx renders the plain-HTTP vhost on
the next deploy and this role no longer runs, so a broken token cannot block it.
