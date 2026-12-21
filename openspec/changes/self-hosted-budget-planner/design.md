## Context

Rue wants one view over Sparkasse, Revolut and Scalable with automated import and category budgets, private and self-hosted (see [scope.md](scope.md) for problem, flows and risks). The repo already deploys five SvelteKit apps app-per-LXC: pinned release tarball, `/opt/<svc>/releases/<ts>` + `current`, nginx in front, smoke check with rollback, `sqlite_snapshot`/`sqlite_backup` for data, Tailscale Services on `tailscale01` for HTTPS names, nginx locked to `tailscale01` + loopback. Firefly III and its Data Importer are PHP (Laravel) apps, so this change adds a PHP runtime and a fastcgi mode to nginx. Spike S1 (a)+(b) is done ([spike-s1.md](spike-s1.md)): Debian 13 trixie, Sury PHP 8.5.14, Firefly III v6.7.22 and Data Importer v2.3.12 both need PHP ≥ 8.5, both releases publish `<file>.sha256` (`<hash> *<file>`), importer CLI is `php artisan importer:auto-import <dir>`, the importer keeps no database. S1 (c) (proxmox1 storage) is open.

## Goals / Non-Goals

**Goals:** everything under "In scope" in scope.md (S1–S20), shipped as two PRs, built in parallel worktree units.

**Non-Goals:** as listed in the proposal (alerting, auto-bumps, encrypting anything but Firefly's data volume, auto-unlock, offsite backups, Scalable automation, FinTS/PP/mobile entry/multi-user/public exposure/SSO, rules and budget amounts as code).

## Decisions

From Gate 0 (scope.md, unchanged):
- Firefly III over Actual Budget; Rue accepts the PHP stack.
- Ingestion via Enable Banking for Sparkasse and Revolut; Scalable manual (two asset accounts: Tagesgeld, Depot).
- Tailnet-only via Tailscale Services; the bank redirect is a browser redirect to the importer's tailnet URL.
- Single user; phone is view-only.
- Pinned upstream release tarballs, no wrapper repo.
- Import 4× daily at 06/12/18/23 (PSD2 cap of 4 unattended fetches).
- Backups encrypted with age, per-entry `encrypt` flag; node encrypts after the integrity check; public key on proxmox1 (in the node job's config), private key in Ansible Vault.
- SQLite for Firefly.
- Data volume: LUKS on a thin LV on proxmox1, passphrase in the vault, manual unlock.
- Volume into the guest via raw `lxc.mount.entry`, not Terraform `mount_point` (bind mounts need root@pam; raw keys stay outside Terraform drift).
- Two PRs: PR 1 infra, both apps, backups, volume, unlock; then live S9 spike and S14 restore drill; PR 2 timer (S10) and seed (S11) and the remaining runbook.
- Build runs in parallel units, each in its own worktree.
- Finance setup as seed (accounts, categories, budget names) plus runbook.

Planner decisions (approved at Gate 1, 2026-12-20; D13 and D14 added from Rue's Gate 1 answers):
- **D1 IP `192.168.0.233`.** .223–.230 and .232 are taken, .231 answers from an unknown LAN device. .233 is the next candidate; U2 verifies it is free (no ARP/ping answer, not in the router/Pi-hole leases) before U4 writes it. If it answers, U2 picks the next silent address and records it.
- **D2 Two roles, `firefly` and `firefly_importer`.** Separate pins, release dirs, users and state dirs; separate units can build them in parallel. Both follow `notes_archive`'s file split (`user`, `directories`, `fetch`, `config`, `release`, `service`, `verify`, `prune`).
- **D3 One php-fpm service, one pool per app.** The `php` role installs `php8.5-fpm` and the extensions; each app role drops its own pool file (own user, own socket) into the pool dir and owns a uniquely named restart handler. Consequence: a deploy of one app restarts php-fpm for both; the registry's `unit` for Firefly is `php8.5-fpm.service`, so a restore stops both apps for its duration. nginx uses `$realpath_root` for `SCRIPT_FILENAME` so a flipped `current` is picked up after the restart.
- **D4 Two vhosts on two ports.** Firefly on :80, importer on :8081, each the only server on its port (IP as `server_name` plus the ts.net regex alias). `tailscale_services` entries get an optional `port` (target port, default 80) and `health_path` (default `/healthz`), so the verify step from `tailscale01` reaches each app's `/health` without a Host trick. The importer server has `auth_basic` at server level with only `/health` exempt; the allow/deny lockdown stays at server level for both, `/health` included.
- **D5 fastcgi mode is a separate template.** `reverse_proxy.conf.j2` is not edited, so existing hosts render byte-identical by construction; the test still compares every existing host's rendered vhost and `nginx.conf` with golden renders U6 captures from `main`'s templates before editing the role (no `origin/main` lookup at test time, CI checkouts may be shallow). The fastcgi template reuses the scheme map and sets `fastcgi_param HTTPS on` only when the trusted peer forwarded `https`, plus `HTTP_X_FORWARDED_PROTO`/`HTTP_X_FORWARDED_HOST` from nginx's own values (client copies overridden). The role refuses a host that enables both modes (two `$forwarded_proto` maps would break `nginx -t`).
- **D6 Tailnet name lives in the vault.** `APP_URL`, the importer's `VANITY_URL` and the Enable Banking redirect URL need `<tailnet>.ts.net`; the repo never names the tailnet (app-https runbook rule), so it is the vault var `vault_firefly_tailnet_domain`.
- **D7 Volume layout: one LV, three bind mounts.** The node opens `/dev/mapper/firefly01-data` and mounts it at `/mnt/firefly01-data`, with subdirs `firefly/`, `importer/`, `snapshots/` owned by the guest's mapped root (`100000:100000`). Three `lxc.mount.entry` lines bind them to the guest's `/var/lib/firefly`, `/var/lib/firefly-importer` and `/var/backups/sqlite-snapshot` (the `sqlite_snapshot` default dir, so no snapshot-role change), without `optional`, so a locked volume makes `pct start` fail. The app roles create and chown everything below the mount points; env files live on the volume (`/var/lib/<app>/config/*.env`, symlinked as the release's `.env`), as do Firefly's `storage/` and the SQLite DB.
- **D8 Node logic in a script.** `proxmox_luks_volume` installs `/usr/local/sbin/homelab-luks-volume` (`create`, `open`, `close`, `status`), passphrase on stdin only, never argv; the playbooks call it (task with `no_log: true`) and run `pct start`/`pct shutdown`. Same idea as `homelab-sqlite-backup`: the risky paths are proven offline with stubbed `lvs`, `lvcreate`, `cryptsetup`, `mkfs.ext4`, `mount`, `findmnt`, `blkid`. Both playbooks run against host `firefly01` and delegate to `proxmox_node_ip`, like `proxmox_lxc_tun`, so they read `lxc_ctid` and the host's vault directly.
- **D9 Mount assert first.** `02_SERVICES/firefly.yml` asserts in `pre_tasks` (before `common`) that the three mount points are in `ansible_facts['mounts']`, and fails naming `00_OPERATIONAL/firefly_unlock.yml` (and `firefly_volume.yml` for a first rollout). No DB can be created on the plaintext rootfs.
- **D10 Encrypted backups: recipient in the registry, plaintext only in RAM on the node.** `sqlite_backups` gains `encrypt: true` and `age_recipient: age1…` (a public key, committed). The preflight renders `GUEST=<host> <ctid> encrypt=<recipient>`; an empty recipient fails only that guest in the script. For encrypted guests the node pulls into a tmpfs dir under `/run`, checks integrity, runs `age -r`, writes `<name>.db.age` + `.meta` under temp names and renames, then removes the plaintext. The restore fetches the ciphertext to the workstation, decrypts with `sqlite_restore_age_identity` (vault, written to a 0600 temp file, removed in `always`), and copies the plaintext straight to the guest (never back through the node); decryption runs before the pre-restore snapshot and before the unit stops.
- **D11 Seed is a hand-run playbook.** `00_OPERATIONAL/firefly_seed.yml` (role `firefly_seed`, script `firefly-seed` in Python, stdlib only) runs once after the personal access token exists; a marker `/var/lib/firefly/.seeded` makes later runs a no-op. Not part of the deploy, because the token is created by hand after the first login.
- **D12 First-rollout order.** The PR 1 merge deploy is expected to fail before the volume exists: `firefly.yml` at the mount assert, `tailnet-services.yml` at the Firefly health checks. The runbook orders: apply → `fetch-inventory.sh` → `firefly_volume.yml` → `firefly_unlock.yml` → re-dispatch `deploy` for `firefly` (Firefly deploys, the importer is skipped with a notice, D13) and `tailnet-services` (still red on `svc:firefly-importer`, whose :8081 `/health` has no pool behind it yet) → first login, close registration, create token → token into the vault → hand-run `firefly.yml` (deploys the importer) → re-run `tailnet-services` (green) → `sqlite_backup.yml` (only after the first healthy deploy, per the Notes-Archive lesson). The vaulted token reaches `main` with PR 2.
- **D13 Missing token skips the importer (Gate 1).** `firefly.yml` applies `firefly_importer` with `when: firefly_importer_access_token | default('') | length > 0` and, right before it, a `debug` task (runs only when the token is missing) whose message names `firefly_importer_access_token`, `host_vars/firefly01/vault.yml` and that the next run deploys the importer. Firefly's roles run either way. No `meta: end_host` (it would also stop later roles such as the PR 2 cron). With the token present, the importer role's own preflight still fails, naming the variable, when an Enable Banking variable is missing. The PR 2 import timer role carries the same condition; the cron role does not.
- **D14 Daily Firefly cron (Gate 1, S21).** Own small role `firefly_cron` in U13: `firefly-cron.service` (oneshot, `User=firefly`, `php_bin artisan firefly-iii:cron` in `/opt/firefly/current`, journald) and `firefly-cron.timer` (`OnCalendar=*-*-* 05:00:00`, `Persistent=true`), clear of the 03:30 node backup and the 06:00 import slot. Separate from `firefly_import_timer` because only the import timer is skipped without a token.

## Contracts

Shared by several units; the owning unit is named, everyone else only reads.

**C1 Volume layout (owner U9; read by U7, U8, U10, U12).**
Node: thin LV `<vg>/firefly01-data` in the LVM-thin pool found by S1(c), size from S1(c) (target 10 GB), LUKS2, mapper `firefly01-data`, ext4, mount `/mnt/firefly01-data`, subdirs `firefly`, `importer`, `snapshots` owned `100000:100000`, mode `0750`. Guest bind targets: `/var/lib/firefly`, `/var/lib/firefly-importer`, `/var/backups/sqlite-snapshot`. Managed block in `/etc/pve/lxc/<ctid>.conf` with marker `# {mark} ANSIBLE MANAGED - firefly01 data volume`, lines `lxc.mount.entry: /mnt/firefly01-data/<sub> <target without leading slash> none bind,create=dir 0 0`.

**C2 Volume role variables (owner U9 defines, U10 sets in `host_vars/firefly01/vars.yml`).**
`proxmox_luks_volume_name` (`firefly01-data`), `proxmox_luks_volume_vg`, `proxmox_luks_volume_thinpool`, `proxmox_luks_volume_size` (e.g. `10G`), `proxmox_luks_volume_mountpoint` (`/mnt/firefly01-data`), `proxmox_luks_volume_owner` (`100000:100000`), `proxmox_luks_volume_binds` (list of `{src, dest}`), `proxmox_luks_volume_passphrase` (vault). Script CLI: `homelab-luks-volume create|open|close|status <name> …`, exit 0 = done or already in the wanted state, non-zero = failed with one `error: …` line on stderr.

**C3 php role (owner U5; read by U7, U8, U13).**
`php_version: "8.5"`, `php_fpm_service: "php{{ php_version }}-fpm"`, `php_fpm_pool_dir: "/etc/php/{{ php_version }}/fpm/pool.d"`, `php_bin: "/usr/bin/php{{ php_version }}"`, `php_packages` (fpm, cli, common, bcmath, curl, gd, intl, mbstring, sqlite3, xml, zip). Repo: Sury deb822, suite `trixie`, keyring from `debsuryorg-archive-keyring.deb` with a pinned sha256 in defaults.

**C4 nginx fastcgi mode (owner U6; read by U10).**
`nginx_fastcgi_enabled: false`; `nginx_fastcgi_vhost_filename: fastcgi_sites.conf`; `nginx_fastcgi_sites: []`, items `{name, listen_port, root, socket, server_aliases: [], basic_auth_user?, basic_auth_password?, auth_exempt_paths: ['/health'], client_max_body_size?}`. Lockdown reuses `nginx_restrict_to_trusted_proxies` and `nginx_trusted_proxy_addresses`. htpasswd file `/etc/nginx/htpasswd/<name>` rendered with `password_hash('sha512', <stable salt>)` so a re-run reports no change, with `no_log: true`.

**C5 App layout (owners U7 firefly, U8 importer; read by U10, U12, U13, U14).**

| | Firefly | Importer |
|---|---|---|
| user/group | `firefly` | `firefly-importer` |
| pin var | `firefly_version` | `firefly_importer_version` |
| releases / current | `/opt/firefly/releases/<ts>`, `/opt/firefly/current` | `/opt/firefly-importer/releases/<ts>`, `/opt/firefly-importer/current` |
| data | `/var/lib/firefly/{firefly.db,storage/,config/firefly.env}` | `/var/lib/firefly-importer/{storage/,config/importer.env,import-configs/}` |
| pool socket | `/run/php/firefly.sock` | `/run/php/firefly-importer.sock` |
| nginx port | 80 | 8081 |
| health | `GET /health` → 200 `OK` | `GET /health` (confirmed by U8 from upstream routes) |
| smoke URL | `http://127.0.0.1/health` | `http://127.0.0.1:8081/health` |

Env templates are rendered with `no_log: true`; asserts with a `fail_msg` never carry `no_log`.

**C6 Vault variables (Rue creates `host_vars/firefly01/vault.yml` by hand, inline-vaulted strings, appended last).**
`firefly_app_key`, `vault_firefly_tailnet_domain`, `firefly_importer_access_token`, `firefly_importer_enable_banking_app_id`, `firefly_importer_enable_banking_private_key`, `vault_firefly_importer_basic_auth_password`, `proxmox_luks_volume_passphrase`, `sqlite_restore_age_identity`. Builders never invent values; fixture tests pass their own.

**C7 Backup registry extension (owner U3; U10 sets the Firefly entry).**
`sqlite_backups.encrypt` (bool, default false), `sqlite_backups.age_recipient` (string). Node config line `GUEST=<host> <ctid>[ encrypt=<recipient>]`. Encrypted names: `<stem>-<YYYYmmddTHHMMSSZ>.db.age`, corrupt `<stem>-<stamp>-corrupt.db.age`, metadata `<stem>-<stamp>.meta` in plaintext. `locate` and the restore accept `<name>.db.age` and `<kind>/<name>.db.age`.

**C8 Tailscale Services entry (owner U11).**
`{name, host, port?: int, health_path?: str}`; Firefly entries `{name: firefly, host: firefly01, health_path: /health}` and `{name: firefly-importer, host: firefly01, port: 8081, health_path: /health}`.

**C9 Test harness (owner U1).**
New fixture files, each created by U1 as a skeleton (shebang, `set -uo pipefail`, the `check` helper from `app-https.sh`, zero scenarios, exit 0) and wired into `scripts/proof.sh` with the trigger paths below; the owning unit only adds scenarios to its own file.

| File | Owner | Triggers | Sensor / code |
|---|---|---|---|
| `scripts/tests/php.sh` | U5 | `ansible/roles/php/*` | `php fixtures` / `PHP_FIXTURES_FAILED` |
| `scripts/tests/nginx-fastcgi.sh` | U6 | `ansible/roles/nginx/*` | `nginx-fastcgi fixtures` / `NGINX_FASTCGI_FIXTURES_FAILED` |
| `scripts/tests/firefly.sh` | U7 | `ansible/roles/firefly/*` | `firefly fixtures` / `FIREFLY_FIXTURES_FAILED` |
| `scripts/tests/firefly-importer.sh` | U8 | `ansible/roles/firefly_importer/*` | `firefly-importer fixtures` / `FIREFLY_IMPORTER_FIXTURES_FAILED` |
| `scripts/tests/luks-volume.sh` | U9 | `ansible/roles/proxmox_luks_volume/*`, `ansible/playbooks/00_OPERATIONAL/firefly_volume.yml`, `ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml` | `luks-volume fixtures` / `LUKS_VOLUME_FIXTURES_FAILED` |
| `scripts/tests/firefly-host.sh` | U4 | `terraform/environments/homelab/*`, `terraform/modules/proxmox_lxc/*` | `firefly-host fixtures` / `FIREFLY_HOST_FIXTURES_FAILED` |
| `scripts/tests/firefly-playbook.sh` | U10 | `ansible/playbooks/02_SERVICES/firefly.yml`, `ansible/inventory/host_vars/firefly01/*` | `firefly-playbook fixtures` / `FIREFLY_PLAYBOOK_FIXTURES_FAILED` |
| `scripts/tests/firefly-import-timer.sh` | U13 (PR 2) | `ansible/roles/firefly_import_timer/*`, `ansible/roles/firefly_cron/*` | `firefly-import-timer fixtures` / `FIREFLY_IMPORT_TIMER_FIXTURES_FAILED` |
| `scripts/tests/firefly-seed.sh` | U14 (PR 2) | `ansible/roles/firefly_seed/*`, `ansible/playbooks/00_OPERATIONAL/firefly_seed.yml` | `firefly-seed fixtures` / `FIREFLY_SEED_FIXTURES_FAILED` |

U1 also adds `ansible/inventory/host_vars/firefly01/*` and `ansible/roles/firefly/templates/*`, `ansible/roles/firefly_importer/templates/*` to the existing `app_https` trigger (U10 adds the Firefly scenarios to `app-https.sh`), and `ansible/inventory/host_vars/firefly01/*` already reaches `sqlite_snapshot` through `host_vars/*`. In `--all` mode every new sensor runs.

**C10 PR 2 timers and seed (owners U13, U14; read by U15).**
Cron units per D14.
Units `firefly-import.service` (Type=oneshot, `User=firefly-importer`, `ExecStart=/usr/local/bin/firefly-import`) and `firefly-import.timer` (`OnCalendar=*-*-* 06,12,18,23:00:00`, `Persistent=true`); the wrapper takes `flock -n /run/lock/firefly-import.lock` and runs `php_bin artisan importer:auto-import /var/lib/firefly-importer/import-configs` in `/opt/firefly-importer/current`, exit status passed through. A second run while one holds the lock prints `skip: import already running` and exits 0. Seed marker `/var/lib/firefly/.seeded`; seed talks to `http://127.0.0.1/api/v1/` with `firefly_importer_access_token`.

Shared error style: every `fail_msg`/`error:` line names the failing variable, file or host and the next step (the playbook to run, the vault var to set).

## Risks / Trade-offs

- [R1 rootfs and the unlocked volume stay plaintext] → accepted at Gate 0; only Firefly's data volume is encrypted.
- [R2 PHP 8.5 packaging] → resolved by S1(a): Sury trixie has 8.5.14; Sury licensing terms unverified (noted in the role README).
- [R3 Upstream migrations not additive, code rollback may not run on a migrated DB] → pre-deploy snapshot + encrypted restore is the recovery; runbook says so.
- [R4 Enable Banking tailnet redirect and unattended import untested] → live spike S9 between the PRs; stop and go back to Rue on failure (fallback: CSV/CAMT import).
- [R8 Firefly and imports down after every node reboot until unlock] → accepted.
- [R9 Losing the LUKS passphrase or age private key loses data and backups] → both in the vault; runbook: keep an offline copy of the vault password.
- [R10 proxmox1 storage type and free space] → spike S1(c) before U9 is briefed.
- [The merge deploy of PR 1 is red until the volume exists] → expected, D12 runbook order; the tailnet verify fails for Firefly only after the other services were applied, and for `svc:firefly-importer` until the token is vaulted and the importer deployed.
- [A forgotten token silently leaves the importer undeployed] → the skip prints a notice naming the variable on every run; the tailnet verify stays red on `svc:firefly-importer` until it is deployed.
- [A shared php-fpm restart takes the importer down during a Firefly deploy] → seconds; a running import fails and shows as a failed unit, the next slot retries.
- [Plaintext DB briefly on the workstation during a restore] → temp dir removed in `always`; the workstation already holds the vault.
- [`get_url` checksum file uses `<hash> *<file>`] → U7/U8 prove the `*` form with a `file://` fixture; if Ansible does not strip `*`, the role reads the hash itself.

## Migration Plan

PR 1 (units U1–U12) → Rue merges → `infrastructure` approval ⚠ creates `firefly01` → live steps from D12 (⚠ LUKS format, ⚠ unlock, deploy re-dispatch, token, hand-run `firefly.yml` for the importer, ⚠ `sqlite_backup.yml`) → ⚠ S9 spike (Rue registers the Enable Banking app, links both banks, runs one CLI auto-import) → ⚠ S14 restore drill the next day. PR 2 (U13–U15, carrying the vaulted token) only after S9 succeeded → merge deploys the import and cron timers → ⚠ seed run by hand. Rollback: per app, a failed smoke check flips `current` back; data via `sqlite_restore.yml`; `firefly01` can be locked (`firefly_unlock.yml -e firefly_unlock_action=lock`) without touching other guests. The live steps live in `docs/firefly.md` and in `verification.md`'s manual checklist, not as units.

## Open Questions

- S1(c): VG/thin-pool names, free space, how `cryptsetup` gets onto proxmox1 (apt from the PVE/Debian repo expected), whether `/var/backups` is on the root LV.
- Importer `/health` route (U8 confirms from the upstream source at the pinned tag; else the smoke path is the importer's index behind basic auth with credentials).
