## ADDED Requirements

### Requirement: The build starts from recorded spike answers

Before any unit that depends on them is briefed, spike S1 SHALL record in `openspec/changes/self-hosted-budget-planner/spike-s1.md`: (a) that PHP 8.5 FPM and the needed extensions install on the guest's Debian release and from which repo, (b) whether the Firefly III and Data Importer release artifacts publish a sha256, and (c) from a read-only check on proxmox1 (`pvesm status`, `cat /etc/pve/storage.cfg`, `vgs`, `lvs -a`, `lsblk -f`, `findmnt /var/backups`, `dpkg -l cryptsetup`), run only with Rue's go, that the storage is LVM-thin with room for a ~10 GB thin LV and how `cryptsetup` gets installed. The spike SHALL also record that the planned address of `firefly01` does not answer on the LAN. When PHP 8.5 is not available, or the storage is not LVM-thin or has no room, the change SHALL stop and go back to Rue.

#### Scenario: PHP and artifact answers are recorded
- **WHEN** `spike-s1.md` is read
- **THEN** it names Debian 13 trixie, the Sury repo with suite `trixie` and PHP 8.5.14, and the `.sha256` files of both releases with their line format
- **proof:** manual (document review; recorded 2026-12-20)

#### Scenario: The proxmox1 storage check is recorded
- **WHEN** the read-only commands have run on proxmox1 after Rue's go
- **THEN** `spike-s1.md` section (c) holds their output, the VG and thin-pool names, the free space, the chosen LV size, the way `cryptsetup` is installed, and the verified-free address for `firefly01`
- **proof:** manual (⚠ read-only SSH to proxmox1 with Rue's go; document review before U4 and U9 are briefed)

#### Scenario: Storage that cannot hold the volume stops the change
- **WHEN** the storage is not LVM-thin or has less free space than the volume needs
- **THEN** no further unit is briefed and the change goes back to Rue with the finding
- **proof:** manual (decided at the spike)

### Requirement: A PHP runtime role installs PHP 8.5 FPM

A reusable role `php` SHALL install PHP 8.5 FPM, CLI and the extensions Firefly III and the Data Importer need (bcmath, curl, gd, intl, mbstring, sqlite3, xml, zip, plus those in `php8.5-common`) from the Sury apt repo declared as a deb822 source with a keyring whose sha256 is pinned in the role defaults, following the `nodejs` role's `repository.yml`/`install.yml` split. Packages SHALL be passed to `ansible.builtin.apt` as one list. The role SHALL expose `php_version`, `php_fpm_service`, `php_fpm_pool_dir` and `php_bin`. The role defaults SHALL document what to do when the repo key rotates.

#### Scenario: The role installs FPM and every needed extension from the pinned repo
- **WHEN** the role's tasks and defaults are read
- **THEN** the repo is a `deb822_repository` with URI `https://packages.sury.org/php/`, suite `trixie` and `signed_by` the downloaded keyring, the keyring download has a `sha256:` checksum, and `php_packages` holds `php8.5-fpm`, `php8.5-cli` and each listed extension, installed by one `apt` task
- **proof:** unit ("Scenario: The role installs FPM and every needed extension from the pinned repo" in `scripts/tests/php.sh`)

#### Scenario: The php role follows the repo's role conventions
- **WHEN** `ansible/roles/php/` is read
- **THEN** `tasks/main.yml` contains only `ansible.builtin.import_tasks`, every module is FQCN, every role variable starts with `php_`, no task uses `lineinfile` or `loop` over packages
- **proof:** unit ("Scenario: The php role follows the repo's role conventions" in `scripts/tests/php.sh`)

#### Scenario: Key rotation is documented
- **WHEN** `ansible/roles/php/defaults/main.yml` is read
- **THEN** a comment next to the keyring checksum says how to fetch the new keyring and update the checksum when Sury rotates its key
- **proof:** manual (doc review at Gate 2; a comment)

#### Scenario: A re-run changes nothing
- **WHEN** `02_SERVICES/firefly.yml` runs a second time against the converged `firefly01`
- **THEN** every `php` role task reports `ok`
- **proof:** manual (post-merge; needs the live guest)

### Requirement: Firefly III is deployed from a pinned upstream release

The role `firefly` SHALL deploy the Firefly III release named by `firefly_version` from its GitHub release tarball, verified against the published `.sha256` before unpacking, into `/opt/firefly/releases/<UTC ts>` with `/opt/firefly/current` pointing at the active release and a `.deployed_version` marker inside it. The SQLite database, `storage/` and the env file SHALL live under `/var/lib/firefly/` and be linked into the release, so a redeploy never touches them. `APP_KEY` and the tailnet name SHALL come from `host_vars/firefly01/vault.yml`, and every task that renders or registers them SHALL set `no_log: true`. A redeploy SHALL run the database migrations of the new release; a first run SHALL create the empty database file before migrating. A run with the version already deployed SHALL download nothing and restart nothing. Firefly SHALL run as its own user in its own php-fpm pool.

#### Scenario: A tarball whose hash does not match fails before unpack
- **WHEN** `tasks/fetch.yml` runs against a `file://` fixture release whose `.sha256` (in the `<hash> *<file>` form) does not match the tarball
- **THEN** the download task fails, no release directory is created and nothing is unpacked
- **proof:** unit ("Scenario: A tarball whose hash does not match fails before unpack" in `scripts/tests/firefly.sh`)

#### Scenario: A matching tarball is unpacked into a timestamped release
- **WHEN** `tasks/fetch.yml` runs against a `file://` fixture release with a matching `<hash> *<file>` checksum file and no deployed version
- **THEN** the tarball is unpacked into `releases/<ts>/`, the tarball is removed and `.deployed_version` holds `firefly_version`
- **proof:** unit ("Scenario: A matching tarball is unpacked into a timestamped release" in `scripts/tests/firefly.sh`)

#### Scenario: The same version re-run downloads and restarts nothing
- **WHEN** the role's fetch and release steps run while `current/.deployed_version` already equals `firefly_version`
- **THEN** no download, unpack, migration or php-fpm restart happens
- **proof:** unit ("Scenario: The same version re-run downloads and restarts nothing" in `scripts/tests/firefly.sh`)

#### Scenario: First run creates and migrates an empty database
- **WHEN** the release step runs and `/var/lib/firefly/firefly.db` does not exist
- **THEN** the empty database file is created with owner `firefly` before the migration commands run, and the migrations run as `firefly` against the new release
- **proof:** unit ("Scenario: First run creates and migrates an empty database" in `scripts/tests/firefly.sh`, fixture run with a stubbed `php_bin`); manual (first live deploy)

#### Scenario: Data and secrets live outside the release
- **WHEN** the role's defaults, templates and release tasks are read
- **THEN** the release's `storage` and `.env` are symlinks into `/var/lib/firefly/`, `DB_DATABASE` is `/var/lib/firefly/firefly.db`, the env holds `APP_KEY` from `firefly_app_key` and `APP_URL` built from `vault_firefly_tailnet_domain`, and every task rendering the env sets `no_log: true`
- **proof:** unit ("Scenario: Data and secrets live outside the release" in `scripts/tests/firefly.sh`)

#### Scenario: Firefly runs in its own php-fpm pool
- **WHEN** the role's pool template is rendered with the `php` role defaults
- **THEN** it writes `firefly.conf` into `php_fpm_pool_dir` with `user = firefly`, `listen = /run/php/firefly.sock` and `listen.owner = www-data`
- **proof:** unit ("Scenario: Firefly runs in its own php-fpm pool" in `scripts/tests/firefly.sh`)

### Requirement: The Data Importer is deployed the same way

The role `firefly_importer` SHALL deploy the Data Importer release named by `firefly_importer_version` exactly like Firefly (own pin, sha256-verified tarball, `/opt/firefly-importer/releases/<ts>` + `current`, own user, own pool) with its state under `/var/lib/firefly-importer/` (storage, env file, import configs). Its env SHALL point at Firefly (`FIREFLY_III_URL` on loopback, `VANITY_URL` from the tailnet name), carry the personal access token `firefly_importer_access_token` and the Enable Banking app ID and private key from the vault, and allow the import config dir in `IMPORT_DIR_ALLOWLIST`; every task rendering it SHALL set `no_log: true`. When `firefly_importer_access_token` is missing or empty, `02_SERVICES/firefly.yml` SHALL skip the importer role with a visible notice naming that variable and `host_vars/firefly01/vault.yml`, Firefly SHALL still deploy, and the next run after the token is vaulted SHALL deploy the importer. When the token is present but another required vault variable is missing, the role SHALL fail before any change with a message naming that variable, and that assert SHALL NOT use `no_log`.

#### Scenario: A missing token skips the importer with a notice
- **WHEN** `02_SERVICES/firefly.yml` runs against a fixture host with the volume mounts present and no `firefly_importer_access_token`
- **THEN** the output shows a notice naming `firefly_importer_access_token` and `host_vars/firefly01/vault.yml`, no `firefly_importer` task runs, the `firefly` role's tasks still run, and the play does not fail on the missing token
- **proof:** unit ("Scenario: A missing token skips the importer with a notice" in `scripts/tests/firefly-playbook.sh`, roles stubbed down to their entry points)

#### Scenario: A missing importer password fails before any role
- **WHEN** `02_SERVICES/firefly.yml` runs without `vault_firefly_importer_basic_auth_password`
- **THEN** the play fails before any role runs, its message names that variable and `host_vars/firefly01/vault.yml`, and the output is not censored
- **proof:** unit ("Scenario: A missing importer password fails before any role" in `scripts/tests/firefly-playbook.sh`)

#### Scenario: The next run with a vaulted token deploys the importer
- **WHEN** the same playbook runs with `firefly_importer_access_token` set
- **THEN** no skip notice is printed and the `firefly_importer` role's tasks run
- **proof:** unit ("Scenario: The next run with a vaulted token deploys the importer" in `scripts/tests/firefly-playbook.sh`); manual (the hand run after vaulting the token in the first rollout)

#### Scenario: A missing Enable Banking key fails naming the variable
- **WHEN** the role's preflight runs with the token set and without `firefly_importer_enable_banking_private_key`
- **THEN** the play fails before any download, its message names `firefly_importer_enable_banking_private_key` and `host_vars/firefly01/vault.yml`, and the output is not censored
- **proof:** unit ("Scenario: A missing Enable Banking key fails naming the variable" in `scripts/tests/firefly-importer.sh`)

#### Scenario: The importer env carries token, Enable Banking keys and the import dir
- **WHEN** the env template is rendered with fixture values for every vault variable
- **THEN** it holds `FIREFLY_III_URL` on loopback, `FIREFLY_III_ACCESS_TOKEN`, the Enable Banking app ID and private key, `VANITY_URL` with the Firefly ts.net name, and `IMPORT_DIR_ALLOWLIST` containing `/var/lib/firefly-importer/import-configs`; the rendering task sets `no_log: true`
- **proof:** unit ("Scenario: The importer env carries token, Enable Banking keys and the import dir" in `scripts/tests/firefly-importer.sh`)

#### Scenario: The importer has its own pin, release dir and state dir
- **WHEN** the role's defaults are read
- **THEN** `firefly_importer_version`, `/opt/firefly-importer/releases`, `/opt/firefly-importer/current`, `/var/lib/firefly-importer` and the user `firefly-importer` are its own, sharing no path with the `firefly` role
- **proof:** unit ("Scenario: The importer has its own pin, release dir and state dir" in `scripts/tests/firefly-importer.sh`)

#### Scenario: An importer tarball whose hash does not match fails before unpack
- **WHEN** the importer's `tasks/fetch.yml` runs against a `file://` fixture release with a wrong `.sha256`
- **THEN** the download fails and nothing is unpacked
- **proof:** unit ("Scenario: An importer tarball whose hash does not match fails before unpack" in `scripts/tests/firefly-importer.sh`)

### Requirement: A failed smoke check rolls the failing app back

Each of `firefly` and `firefly_importer` SHALL end with a smoke check through nginx on the host (`http://127.0.0.1/health` resp. `http://127.0.0.1:8081/health`) within bounded retries. A failing check SHALL point that app's `current` back at the release active before the run, restart php-fpm and fail the play; with no previous release it SHALL fail without rolling back. Old releases SHALL be pruned only after the check. Because upstream migrations are not guaranteed additive, the recovery from a failed upgrade after a migration SHALL be the pre-deploy snapshot restore, as the runbook states.

#### Scenario: A failed Firefly check points current back
- **WHEN** `tasks/verify.yml` of `firefly` runs with a previous release recorded and the health URL answers 500
- **THEN** `current` points at the previous release, the php-fpm restart is called and the play fails naming the failed release
- **proof:** unit ("Scenario: A failed Firefly check points current back" in `scripts/tests/firefly.sh`, fixture run with a local HTTP stub and a stubbed restart)

#### Scenario: A failed importer check points its own current back
- **WHEN** `tasks/verify.yml` of `firefly_importer` runs with a previous release and the health URL answers 500
- **THEN** only `/opt/firefly-importer/current` moves back, Firefly's `current` is untouched, and the play fails
- **proof:** unit ("Scenario: A failed importer check points its own current back" in `scripts/tests/firefly-importer.sh`)

#### Scenario: First deploy without a previous release fails without rollback
- **WHEN** the smoke check fails on the first release of an app
- **THEN** the play fails, says there is no release to roll back to, and `current` is not changed by the rescue
- **proof:** unit ("Scenario: First deploy without a previous release fails without rollback" in `scripts/tests/firefly.sh`)

#### Scenario: Recovery after a non-additive migration is documented
- **WHEN** `docs/firefly.md` is read
- **THEN** its version-bump section says a code rollback may not run on a migrated database and gives the `sqlite_restore.yml` command for the pre-deploy snapshot
- **proof:** manual (doc review at Gate 2)

### Requirement: Firefly and the importer are reachable only through the tailnet

`firefly01`'s nginx SHALL serve Firefly on :80 and the importer on :8081 in fastcgi mode, each the only server on its port, with the IP and the ts.net alias (`firefly.<tailnet>.ts.net` resp. `firefly-importer.<tailnet>.ts.net`) as `server_name`, and SHALL allow only `tailscale01` and loopback on both, every path included. The importer server SHALL require HTTP basic auth (password from the vault) on every path except `/health`. Both apps SHALL be published as Tailscale Services `svc:firefly` and `svc:firefly-importer` on `tailscale01`.

#### Scenario: A LAN client gets 403 on both ports
- **WHEN** `firefly01`'s rendered fastcgi config is evaluated, allow/deny in order, for `192.168.0.143` and `192.168.0.50` on :80 and :8081, `/health` included
- **THEN** each request is denied, and `192.168.0.230`, `127.0.0.1` and `::1` are allowed
- **proof:** unit ("Scenario: A LAN client gets 403 on both ports" in `scripts/tests/app-https.sh`)

#### Scenario: The importer without credentials gets 401
- **WHEN** the rendered importer server is read
- **THEN** `auth_basic` and `auth_basic_user_file` sit at server level, only `location = /health` turns it off, and the Firefly server has no `auth_basic`
- **proof:** unit ("Scenario: The importer without credentials gets 401" in `scripts/tests/app-https.sh`); manual (post-merge `curl` from a tailnet device answers 401 without and 200 with credentials)

#### Scenario: The importer vhost waits as long as its pool allows
- **WHEN** `firefly01`'s fastcgi config is rendered with its real host vars
- **THEN** the :8081 server's `fastcgi_read_timeout` equals `firefly_importer_request_timeout` and the :80 server keeps `60s`, so a long browser import is not cut off by nginx before php-fpm
- **proof:** unit ("Scenario: The importer vhost waits as long as its pool allows" in `scripts/tests/app-https.sh`)

#### Scenario: Each vhost answers to its own ts.net name only
- **WHEN** `firefly01`'s fastcgi config is rendered with its real host vars
- **THEN** the :80 server's `server_name` holds the IP and a regex for `firefly.<tailnet>.ts.net`, the :8081 server holds the IP and a regex for `firefly-importer.<tailnet>.ts.net`, and neither matches the other's name or any `.home.arpa` name
- **proof:** unit ("Scenario: Each vhost answers to its own ts.net name only" in `scripts/tests/app-https.sh`)

#### Scenario: Firefly opens on the phone over HTTPS
- **WHEN** Rue opens `https://firefly.<tailnet>.ts.net` in Vanadium on GrapheneOS with the Tailscale app on
- **THEN** the login page loads with a valid certificate and, after login, the dashboard is readable at phone width
- **proof:** manual (post-merge; real device, Done criterion)

### Requirement: Firefly's persistent data lives only on the decrypted volume

All of `firefly01`'s persistent data (Firefly DB and storage, importer state and config, both env files, the guest-local SQLite snapshots) SHALL live below the three bind targets of the data volume (`/var/lib/firefly`, `/var/lib/firefly-importer`, `/var/backups/sqlite-snapshot`). The node SHALL add the bind mounts as raw `lxc.mount.entry` keys in a managed block of `/etc/pve/lxc/<ctid>.conf`, without `optional`. `02_SERVICES/firefly.yml` SHALL assert, before any role runs, that all three are mount points and SHALL fail with a message naming `00_OPERATIONAL/firefly_unlock.yml` otherwise.

#### Scenario: The mount entries bind the three dirs without optional
- **WHEN** the volume role's mount-entry block is rendered with the Firefly host vars
- **THEN** it has exactly three `lxc.mount.entry` lines from `/mnt/firefly01-data/{firefly,importer,snapshots}` to `var/lib/firefly`, `var/lib/firefly-importer` and `var/backups/sqlite-snapshot`, each `bind,create=dir`, none with `optional`, inside the managed marker
- **proof:** unit ("Scenario: The mount entries bind the three dirs without optional" in `scripts/tests/luks-volume.sh`)

#### Scenario: A deploy without the volume fails before any role
- **WHEN** `02_SERVICES/firefly.yml` runs against a fixture host whose `ansible_facts['mounts']` lacks `/var/lib/firefly`
- **THEN** the play fails in `pre_tasks` before `common`, and the message names `/var/lib/firefly` and `00_OPERATIONAL/firefly_unlock.yml`
- **proof:** unit ("Scenario: A deploy without the volume fails before any role" in `scripts/tests/firefly-playbook.sh`)

#### Scenario: Every data path is below a bind target
- **WHEN** the `firefly` and `firefly_importer` defaults and `host_vars/firefly01/vars.yml` are read
- **THEN** the DB, storage dirs, env files, import config dir and `sqlite_snapshot_dir` all start with one of the three bind targets
- **proof:** unit ("Scenario: Every data path is below a bind target" in `scripts/tests/firefly-playbook.sh`)

#### Scenario: A locked volume keeps the container from starting
- **WHEN** the volume is closed and `pct start <ctid>` runs on proxmox1
- **THEN** the start fails because the mount source is missing, and no DB appears on the rootfs
- **proof:** manual (post-merge; needs proxmox1)

### Requirement: A one-time node playbook creates the encrypted volume

`00_OPERATIONAL/firefly_volume.yml`, run by hand from the workstation, SHALL create a thin LV on proxmox1's LVM-thin pool, LUKS-format it with `proxmox_luks_volume_passphrase` from the vault (passed on stdin, never on a command line or in a log), create ext4, mount it, create the subdirectories owned by `firefly01`'s mapped root, and write the mount-entry block. A re-run on an existing LUKS volume SHALL NOT reformat. An LV that exists but is not LUKS SHALL fail the run with nothing written. A wrong passphrase SHALL fail without touching data.

#### Scenario: A fresh volume is created and formatted once
- **WHEN** `homelab-luks-volume create` runs with stubbed LVM, cryptsetup and mkfs, no existing LV and a passphrase on stdin
- **THEN** it calls `lvcreate -V <size> -T <vg>/<pool> -n <name>`, `cryptsetup luksFormat` reading the key from stdin, `cryptsetup open`, `mkfs.ext4` on the mapper, mounts it and creates `firefly`, `importer`, `snapshots` with owner `100000:100000`; the passphrase appears in no stub's argv
- **proof:** unit ("Scenario: A fresh volume is created and formatted once" in `scripts/tests/luks-volume.sh`)

#### Scenario: Re-run on an existing LUKS volume changes nothing
- **WHEN** `create` runs and `blkid` reports the LV as `crypto_LUKS`
- **THEN** no `lvcreate`, `luksFormat` or `mkfs.ext4` is called and it exits 0
- **proof:** unit ("Scenario: Re-run on an existing LUKS volume changes nothing" in `scripts/tests/luks-volume.sh`)

#### Scenario: An existing LV that is not LUKS fails with nothing written
- **WHEN** `create` runs and the LV exists with an `ext4` or empty `blkid` type
- **THEN** it exits non-zero with `error:` naming the LV, and no `luksFormat`, `mkfs.ext4` or mount is called
- **proof:** unit ("Scenario: An existing LV that is not LUKS fails with nothing written" in `scripts/tests/luks-volume.sh`)

#### Scenario: A wrong passphrase fails without touching data
- **WHEN** `create` or `open` runs on an existing LUKS volume and the stub `cryptsetup open` rejects the key
- **THEN** it exits non-zero, and no `luksFormat`, `mkfs.ext4` or `chown` is called
- **proof:** unit ("Scenario: A wrong passphrase fails without touching data" in `scripts/tests/luks-volume.sh`)

#### Scenario: A wrong passphrase on an already open volume fails without touching data
- **WHEN** `create` or `open` runs while the mapper is already open and the stub `cryptsetup open --test-passphrase` rejects the key
- **THEN** it exits non-zero with one error line naming `proxmox_luks_volume_passphrase`, and no `luksFormat`, `mkfs.ext4` or `chown` is called; the right key on an open volume still succeeds
- **proof:** unit ("Scenario: A wrong passphrase on an already open volume fails without touching data" in `scripts/tests/luks-volume.sh`)

#### Scenario: The passphrase never reaches a log
- **WHEN** both volume playbooks are read
- **THEN** every task that passes `proxmox_luks_volume_passphrase` uses `stdin` and sets `no_log: true`, and no assert with a `fail_msg` sets `no_log`
- **proof:** unit ("Scenario: The passphrase never reaches a log" in `scripts/tests/luks-volume.sh`)

#### Scenario: The volume shows as LUKS on the node
- **WHEN** `lsblk -f` runs on proxmox1 after the first `firefly_volume.yml` run
- **THEN** the thin LV shows `crypto_LUKS` with the opened ext4 mapper below it
- **proof:** manual (⚠ irreversible LUKS format on proxmox1 with Rue's go; Done criterion)

### Requirement: The volume is unlocked and locked by hand

`00_OPERATIONAL/firefly_unlock.yml`, run by hand from the workstation, SHALL open the LUKS volume with the vault passphrase, mount it, start `firefly01` and wait until Firefly's health URL answers 200 on the guest. With `-e firefly_unlock_action=lock` it SHALL stop `firefly01` with `pct shutdown` (graceful, waiting for running units), unmount and close the volume. An already unlocked volume SHALL report no change and the container SHALL be started if it is stopped. A wrong passphrase SHALL fail the run with the container left stopped.

#### Scenario: Unlock opens, mounts and starts
- **WHEN** `homelab-luks-volume open` runs on a closed volume with the right key and the unlock playbook's task order is read
- **THEN** the script opens and mounts it and exits 0, and the playbook calls `pct start` only after the open task and waits for `/health` on `firefly01` after the start
- **proof:** unit ("Scenario: Unlock opens, mounts and starts" in `scripts/tests/luks-volume.sh`)

#### Scenario: Already unlocked is a no-op that still starts the container
- **WHEN** `open` runs while the mapper exists and the mount point is mounted, and the container status is `stopped`
- **THEN** no `cryptsetup open` or `mount` is called, the open task reports `ok`, and `pct start` is still called
- **proof:** unit ("Scenario: Already unlocked is a no-op that still starts the container" in `scripts/tests/luks-volume.sh`)

#### Scenario: A wrong passphrase leaves the container stopped
- **WHEN** the unlock run's `open` exits non-zero
- **THEN** the play fails before `pct start`
- **proof:** unit ("Scenario: A wrong passphrase leaves the container stopped" in `scripts/tests/luks-volume.sh`)

#### Scenario: Lock stops gracefully, unmounts and closes
- **WHEN** the unlock playbook runs with `firefly_unlock_action=lock`
- **THEN** it calls `pct shutdown <ctid>` with a timeout and without `--forceStop`, then `homelab-luks-volume close`, which unmounts and calls `cryptsetup close`
- **proof:** unit ("Scenario: Lock stops gracefully, unmounts and closes" in `scripts/tests/luks-volume.sh`)

#### Scenario: A reboot cycle brings the data back
- **WHEN** proxmox1 reboots, `firefly01` is found stopped, and Rue runs `firefly_unlock.yml`
- **THEN** `firefly01` runs, Firefly's dashboard shows the data from before the reboot
- **proof:** manual (⚠ live node reboot with Rue's go; Done criterion)

### Requirement: The Enable Banking path is proven live before the timer is built

After PR 1 is deployed, with an Enable Banking app registered by Rue, the importer SHALL link Sparkasse and Revolut through its tailnet-only redirect URL, and one command-line `importer:auto-import` run SHALL import new transactions unattended. The result SHALL be recorded in `openspec/changes/self-hosted-budget-planner/spike-s9.md`, per bank. When the redirect or the unattended import fails, the change SHALL stop and go back to Rue (fallback: importer CSV/CAMT import) before PR 2 is built.

#### Scenario: Both banks link and import unattended
- **WHEN** Rue links Sparkasse (S-pushTAN) and Revolut through `https://firefly-importer.<tailnet>.ts.net` and runs the auto-import command once on `firefly01`
- **THEN** new transactions of both accounts appear in Firefly and `spike-s9.md` records the command, its exit status and the transaction counts per bank
- **proof:** manual (⚠ live, Enable Banking registration and bank consent by Rue)

#### Scenario: A bank missing from the coverage is reported
- **WHEN** Enable Banking does not offer one of the banks for DE
- **THEN** `spike-s9.md` names that bank and the change goes back to Rue before PR 2
- **proof:** manual (decided at the spike)

### Requirement: A timer runs the import four times a day

A systemd timer on `firefly01` SHALL run the importer's auto-import at 06:00, 12:00, 18:00 and 23:00 local time, with `Persistent=true`, as the non-root user `firefly-importer`, logging to journald. A failing run SHALL exit non-zero, so the service shows as failed. Overlapping runs SHALL be prevented by a lock; a run that finds the lock held SHALL skip and exit 0. Like the importer, the timer role SHALL be skipped while `firefly_importer_access_token` is missing.

#### Scenario: The timer fires at the four slots and catches up once
- **WHEN** the timer unit is rendered
- **THEN** `OnCalendar` covers exactly 06:00, 12:00, 18:00 and 23:00 daily and `Persistent=true` is set
- **proof:** unit ("Scenario: The timer fires at the four slots and catches up once" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: The import runs as the importer user and logs to the journal
- **WHEN** the service unit is rendered
- **THEN** it is `Type=oneshot` with `User=firefly-importer`, no `StandardOutput=` redirection to a file, and `ExecStart` is the wrapper
- **proof:** unit ("Scenario: The import runs as the importer user and logs to the journal" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: A failed import fails the unit with the cause in the journal
- **WHEN** the wrapper runs and the stubbed `php artisan importer:auto-import` exits 1 with a consent-expired message on stderr
- **THEN** the wrapper exits non-zero and that message is on its stderr
- **proof:** unit ("Scenario: A failed import fails the unit with the cause in the journal" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: Overlapping runs are prevented
- **WHEN** the wrapper starts while another instance holds the lock
- **THEN** it does not call `php`, prints `skip: import already running` and exits 0
- **proof:** unit ("Scenario: Overlapping runs are prevented" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: Without a token the import timer is not installed
- **WHEN** `02_SERVICES/firefly.yml` is read
- **THEN** `firefly_import_timer` carries the same token condition as `firefly_importer` and comes after it
- **proof:** unit ("Scenario: Without a token the import timer is not installed" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: Transactions arrive without a manual step
- **WHEN** a timer slot passes after PR 2 is deployed
- **THEN** `journalctl -u firefly-import` shows a successful run and new Sparkasse and Revolut transactions are in Firefly, categorised by Rue's rules
- **proof:** manual (post-merge; live banks, Done criterion)

### Requirement: A daily timer runs Firefly's cron

A systemd timer on `firefly01` SHALL run `php artisan firefly-iii:cron` in `/opt/firefly/current` once a day with `Persistent=true`, as the user `firefly`, logging to journald, so recurring transactions, auto-budgets and bill reminders are processed. A failing run SHALL exit non-zero, so the service shows as failed. The cron timer SHALL be installed whether or not the importer token is present.

#### Scenario: The cron timer runs daily and catches up once
- **WHEN** `firefly-cron.timer` is rendered
- **THEN** `OnCalendar` fires once a day at 05:00 and `Persistent=true` is set
- **proof:** unit ("Scenario: The cron timer runs daily and catches up once" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: The cron runs as the Firefly user and logs to the journal
- **WHEN** `firefly-cron.service` is rendered
- **THEN** it is `Type=oneshot` with `User=firefly`, `WorkingDirectory=/opt/firefly/current`, `ExecStart` calling `php_bin artisan firefly-iii:cron`, and no output redirection to a file
- **proof:** unit ("Scenario: The cron runs as the Firefly user and logs to the journal" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: The cron role does not depend on the token
- **WHEN** `02_SERVICES/firefly.yml` is read
- **THEN** `firefly_cron` comes after `firefly` and has no condition on `firefly_importer_access_token`
- **proof:** unit ("Scenario: The cron role does not depend on the token" in `scripts/tests/firefly-import-timer.sh`)

#### Scenario: Recurring transactions are created by the cron
- **WHEN** a recurring transaction is due and the next 05:00 run has passed after PR 2's deploy
- **THEN** `journalctl -u firefly-cron` shows a successful run and the transaction exists in Firefly
- **proof:** manual (post-merge; needs the live app)

### Requirement: A first-run seed creates the starter finance setup

A hand-run playbook `00_OPERATIONAL/firefly_seed.yml` SHALL create through the Firefly API, as named in scope.md: the asset accounts Sparkasse Giro, Revolut, Scalable Tagesgeld and Scalable Depot; the categories Einkommen, Miete, Nebenkosten, Versicherungen, Abos, Mobilität, Lebensmittel, Restaurants, Freizeit, Shopping, Gesundheit, Sparen, Taschengeld, Sonstiges; and the budgets Fixkosten, Lebensmittel, Freizeit, Sparen (names only). An object whose name already exists SHALL be left alone. After a successful run it SHALL write the marker `/var/lib/firefly/.seeded`; with the marker present it SHALL make no API call.

#### Scenario: An empty Firefly gets the full starter set
- **WHEN** `firefly-seed` runs against a fake Firefly API with no accounts, categories or budgets
- **THEN** it creates exactly the 4 asset accounts, 14 categories and 4 budgets with the listed names (umlaut in `Mobilität` intact) and writes the marker
- **proof:** unit ("Scenario: An empty Firefly gets the full starter set" in `scripts/tests/firefly-seed.sh`)

#### Scenario: Existing names are left alone
- **WHEN** the fake API already holds the account `Revolut` and the category `Miete`
- **THEN** neither is created or changed, the rest is created
- **proof:** unit ("Scenario: Existing names are left alone" in `scripts/tests/firefly-seed.sh`)

#### Scenario: A re-run with the marker creates nothing
- **WHEN** `firefly-seed` runs while the marker exists
- **THEN** it makes no API request and exits 0
- **proof:** unit ("Scenario: A re-run with the marker creates nothing" in `scripts/tests/firefly-seed.sh`)

#### Scenario: A failed API call writes no marker
- **WHEN** the fake API answers 500 to one create request
- **THEN** the script exits non-zero and no marker is written
- **proof:** unit ("Scenario: A failed API call writes no marker" in `scripts/tests/firefly-seed.sh`)

### Requirement: A runbook covers setup and operation

`docs/firefly.md` SHALL cover: the first-rollout order (apply, inventory, volume, unlock, deploy, first login and owner account, closing registration, personal access token into the vault, importer deploy, backup registration); the vault variables to create; registering the Enable Banking app (key, redirect URL); linking banks and re-consent every 90–180 days; the monthly Scalable balance entry as reconciliation; rules and piggy banks in the UI; the import timer, the daily Firefly cron and how to read their journals; that the importer is skipped with a notice until the token is vaulted; the seed; version bump by PR; unlock, lock and the reboot behaviour; restore of an encrypted snapshot; keeping an offline copy of the vault password; and the GrapheneOS home-screen check. `README.md` SHALL list the new roles.

#### Scenario: The PR 1 runbook is complete
- **WHEN** `docs/firefly.md` is read on the PR 1 branch
- **THEN** it has the first-rollout order with the live steps marked ⚠ (incl. the importer skipped until the token is vaulted), the vault variable list, Enable Banking registration and bank linking, unlock/lock/reboot, version bump with the migration caveat, the encrypted restore and the S9/S14 procedures
- **proof:** manual (doc review at Gate 2 of PR 1)

#### Scenario: The PR 2 runbook is complete
- **WHEN** `docs/firefly.md` is read on the PR 2 branch
- **THEN** it also covers the import timer, the Firefly cron and their journals, re-consent, the seed and its marker, the monthly Scalable entry, rules and piggy banks, and the GrapheneOS check
- **proof:** manual (doc review at Gate 2 of PR 2)
