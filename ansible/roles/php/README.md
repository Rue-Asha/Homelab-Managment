php
===

Install PHP-FPM, the CLI and the extensions PHP apps need from the
[Sury](https://packages.sury.org/php/) apt repository. Each consuming role
adds its own pool file to `php_fpm_pool_dir` and restarts `php_fpm_service`
through its own handler.

Requirements
------------

- Debian 13 (trixie) host.
- Network access to `packages.sury.org`.
- Ansible ≥ 2.15 (uses `deb822_repository`). The role installs `python3-debian`
  on the host, which that module requires.

Role Variables
--------------

| Variable | Default | Description |
|---|---|---|
| `php_version` | `"8.5"` | PHP minor version in the package names. |
| `php_fpm_service` | `php8.5-fpm` | systemd unit of php-fpm. |
| `php_fpm_pool_dir` | `/etc/php/8.5/fpm/pool.d` | Where apps drop their pool files. |
| `php_bin` | `/usr/bin/php8.5` | PHP CLI binary. |
| `php_packages` | fpm, cli, common, bcmath, curl, gd, intl, mbstring, sqlite3, xml, zip | Packages installed in one `apt` call. |
| `php_keyring_url` | Sury keyring `.deb` | Download URL of the signing keyring package. |
| `php_keyring_sha256` | pinned hash | sha256 of that `.deb`; the download fails on a mismatch. |
| `php_keyring_path` | `/usr/share/keyrings/debsuryorg-archive-keyring.gpg` | Keyring the apt source is signed by. |
| `php_repo_uri` | `https://packages.sury.org/php/` | Repo URI. |
| `php_repo_suite` | `trixie` | Repo suite. |

When Sury rotates its key, the steps are in the comment above
`php_keyring_sha256` in `defaults/main.yml`.

Notes:

- The Sury licensing terms are unverified (the GitHub repo is archived and
  moved to GitLab). Check them before relying on this repo long term.
- Packages install with `state: present`, so a new `php_version` adds the new
  version but does not remove the old one.

Dependencies
------------

None.

Example Playbook
----------------

    - name: Install the PHP runtime
      hosts: <service_group>
      become: true
      roles:
        - php

License
-------

MIT
