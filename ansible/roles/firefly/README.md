firefly
=======

Deploy [Firefly III](https://www.firefly-iii.org/) from its pinned GitHub release
tarball: the sha256 published next to it is verified before unpacking, the
release goes into `/opt/firefly/releases/<ts>`, and `/opt/firefly/current` is
flipped to it. The SQLite database, `storage/` and the env file live in
`/var/lib/firefly/` (a bind mount of the encrypted data volume) and are linked
into the release, so a redeploy never touches them. Firefly runs in its own
php-fpm pool under its own user.

Requirements
------------

- The `php` role ran on the host first (`php_fpm_service`, `php_fpm_pool_dir`, `php_bin`).
- nginx in fastcgi mode serves `/opt/firefly/current/public` through the pool socket on :80.
- `/var/lib/firefly` is the mounted data volume (the playbook asserts this).
- `firefly_app_key` and `vault_firefly_tailnet_domain` in `host_vars/firefly01/vault.yml`.

Role Variables
--------------

| Variable | Default | Description |
|---|---|---|
| `firefly_version` | `v6.7.22` | Release tag to deploy; bumping it is the upgrade. |
| `firefly_releases_url` | upstream GitHub releases | Base URL; assets are `FireflyIII-<tag>.tar.gz` and `.sha256`. |
| `firefly_user`, `firefly_group` | `firefly` | Service identity and pool user. |
| `firefly_base_dir` | `/opt/firefly` | Holds `releases/` and the `current` link. |
| `firefly_data_dir` | `/var/lib/firefly` | Holds `firefly.db`, `storage/` and `config/firefly.env`. |
| `firefly_app_key` | none, vault | `APP_KEY`; the role fails naming it when empty. |
| `vault_firefly_tailnet_domain` | none, vault | `<tailnet>.ts.net`; `APP_URL` is `https://firefly.<it>`. |
| `firefly_site_owner`, `firefly_timezone`, `firefly_default_language` | `firefly@localhost`, `Europe/Berlin`, `en_US` | Env values. |
| `firefly_pool_socket` | `/run/php/firefly.sock` | Pool socket nginx talks to. |
| `firefly_artisan_commands` | migrate, upgrade-database, passport keys, cache and view clear | Upstream's upgrade steps, run in the new release as `firefly` before `current` moves. |
| `firefly_keep_releases` | `5` | Releases kept by the prune step. |
| `firefly_smoke_url` | `http://127.0.0.1/health` | Checked through nginx after every run. |
| `firefly_smoke_retries`, `firefly_smoke_delay` | `10`, `3` | Retry budget for the check. |

Deploy and rollback
-------------------

A run with the version already deployed downloads and restarts nothing. A new
version is unpacked, linked to the data directory, migrated and activated; php-fpm
restarts through the role's own handler (`Restart php-fpm for firefly`). The
smoke check then requests `/health`; on failure `current` goes back to the
release that was active before the run, php-fpm restarts and the play fails.
With no previous release it fails without rolling back. Migrations are not
undone: after a failed upgrade that migrated, restore the pre-deploy snapshot
with `sqlite_restore.yml`.

Dependencies
------------

None declared; the play runs `php`, `firefly` and `nginx`.

Example Playbook
----------------

    - name: Deploy Firefly III
      hosts: firefly01
      become: true
      roles:
        - php
        - firefly
        - nginx

License
-------

MIT
