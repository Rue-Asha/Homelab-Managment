firefly_importer
================

Deploys the [Firefly III Data Importer](https://github.com/firefly-iii/data-importer)
(PHP/Laravel, no database of its own) onto `firefly01`, next to Firefly III,
using the app-per-LXC model: pinned release tarball, sha256-verified, unpacked
into `/opt/firefly-importer/releases/<ts>`, atomic `current` symlink, its own
php-fpm pool. Nothing is built on the host.

The role owns the importer only. PHP (`php`), the fastcgi vhost on :8081
(`nginx`) and the encrypted data volume are separate units. The role is applied
by `02_SERVICES/firefly.yml`, which skips it with a notice while
`firefly_importer_access_token` is not vaulted.

Health route
------------

The importer answers `GET /health` with 200. Confirmed against the upstream
routes at tag `v2.3.12`:
[`routes/web.php` line 75](https://github.com/firefly-iii/data-importer/blob/v2.3.12/routes/web.php#L75)
(`Route::get('/health', 'HealthcheckController@check')->name('health')`). The
smoke check requests `http://127.0.0.1:8081/health` through nginx; no fallback
to the index page is needed.

Release tarball
---------------

`DataImporter-<tag>.tar.gz` has **no top-level directory** (entries start with
`./`), so it is unpacked without stripping. It ships `vendor/` and built
frontend assets (`public/js/{app,convert,submit}.js` and `public/build/`),
so no node build runs on the host. It also ships empty `storage/` and
`bootstrap/cache/`. The release's `storage/` is replaced by a symlink to
`/var/lib/firefly-importer/storage` and its `.env` by a symlink to the env file
on the volume. `<file>.sha256` holds `<hash> *<file>`.

Enable Banking
--------------

The importer builds the bank redirect from its own route `eb-connect.callback`,
that is `https://firefly-importer.<tailnet>.ts.net/eb-callback`
([`routes/web.php`](https://github.com/firefly-iii/data-importer/blob/v2.3.12/routes/web.php#L54)).
Register exactly that URL for the app at Enable Banking. For the host and
scheme to come out right, nginx must pass the scheme to fastcgi and the env
sets `TRUSTED_PROXIES`.

Requirements
------------

- The `php` role applied first (`php_fpm_service`, `php_fpm_pool_dir`).
- An nginx fastcgi vhost for the importer on :8081 with socket
  `/run/php/firefly-importer.sock`.
- `/var/lib/firefly-importer` is a mount of the data volume (the play asserts it).

Vault variables
---------------

Required by `tasks/preflight.yml`, which fails naming the variable and
`host_vars/firefly01/vault.yml` before any change:

| Variable | Used for |
|---|---|
| `firefly_importer_enable_banking_app_id` | `ENABLE_BANKING_APP_ID` |
| `firefly_importer_enable_banking_private_key` | `ENABLE_BANKING_PRIVATE_KEY` |
| `vault_firefly_tailnet_domain` | `VANITY_URL` (`https://firefly.<tailnet>.ts.net`) |
| `firefly_importer_access_token` | `FIREFLY_III_ACCESS_TOKEN`; not checked by the preflight, the playbook gates the role on it |

Role variables
--------------

| Variable | Default | Description |
|---|---|---|
| `firefly_importer_version` | `v2.3.12` | Release tag to deploy. |
| `firefly_importer_releases_url` | upstream releases URL | Base URL of the release assets. |
| `firefly_importer_user` / `_group` | `firefly-importer` | Service account; runs the pool. |
| `firefly_importer_base_dir` | `/opt/firefly-importer` | Holds `releases/` and `current`. |
| `firefly_importer_data_dir` | `/var/lib/firefly-importer` | Volume mount: `storage/`, `config/importer.env`, `import-configs/`. |
| `firefly_importer_pool_socket` | `/run/php/firefly-importer.sock` | php-fpm pool socket. |
| `firefly_importer_firefly_url` | `http://127.0.0.1` | `FIREFLY_III_URL`, Firefly on loopback. |
| `firefly_importer_trusted_proxies` | `*` | `TRUSTED_PROXIES`. |
| `firefly_importer_keep_releases` | `5` | Releases kept as rollback targets. |
| `firefly_importer_smoke_url` | `http://127.0.0.1:8081/health` | Requested after every run. |
| `firefly_importer_smoke_retries` / `_delay` | `10` / `3` | Retry budget of the check. |

Rollback
--------

A failed smoke check points `current` back at the previous release and
restarts php-fpm (handler `Restart php-fpm for firefly-importer`, unique to this
role), then fails the run. With no previous release it fails without rolling
back. The importer keeps no database, so a code rollback is complete.
Releases are pruned only after the check.
