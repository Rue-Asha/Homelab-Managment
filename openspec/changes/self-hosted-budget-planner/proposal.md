## Why

Rue tracks money across three accounts (Sparkasse main, Revolut spending, Scalable Tagesgeld + ETF depot) with no single view. Rue wants automated tracking plus category budgets (savings goals, leisure, fixed costs), self-hosted, private, viewable from GrapheneOS, with as little manual entry as possible. Full scope, flows and risks: [scope.md](scope.md).

## What Changes

- New LXC `firefly01` in Terraform (own group, static IP `192.168.0.233` once S1(c) confirms it is free), declared with `start_on_boot = false`.
- New reusable `php` runtime role (PHP 8.5 FPM from the Sury repo for Debian 13 trixie, per [spike-s1.md](spike-s1.md)).
- The `nginx` role gains a php-fpm (fastcgi) vhost mode next to `proxy_pass`, with the same trusted-proxy lockdown and forwarded-scheme handling; existing hosts render byte-identical.
- New roles `firefly` and `firefly_importer`: pinned upstream release tarballs (sha256-verified), `/opt/<app>/releases/<ts>` + `current`, data under `/var/lib/<app>/`, migrations on deploy, smoke check through nginx with rollback; playbook `02_SERVICES/firefly.yml`.
- Two Tailscale Services `svc:firefly` and `svc:firefly-importer` on `tailscale01`; the importer vhost requires nginx basic auth. `tailscale_services` entries gain an optional per-service target port and health path.
- `sqlite_backups` gains a per-entry `encrypt` flag: the node job age-encrypts the snapshot after the integrity check and keeps only `.db.age` (+ `.meta`); `sqlite_restore.yml` decrypts off the node.
- A LUKS-encrypted thin LV on proxmox1 holds all of `firefly01`'s persistent data, bound into the guest with raw `lxc.mount.entry` keys; one-time `00_OPERATIONAL/firefly_volume.yml` creates it, `00_OPERATIONAL/firefly_unlock.yml` unlocks/locks it by hand.
- PR 2: systemd timer for the importer's unattended auto-import (06/12/18/23), a daily timer for Firefly's `firefly-iii:cron` (recurring transactions, auto-budgets, bill reminders), first-run seed (4 asset accounts, starter categories and budget names) via the Firefly API.
- Runbook `docs/firefly.md`, updates to `docs/backups.md`, `README.md`, `AGENTS.md`.

## Non-Goals

- Alerting (push, mail) for failed imports or expiring consent — visible in Firefly for now; no alerting exists repo-wide.
- Automatic bump PRs for upstream Firefly/importer releases — bumps are manual PRs.
- Encrypting other guests, the whole proxmox1 disk or `firefly01`'s rootfs (code, packages) — only Firefly's data volume is LUKS-encrypted.
- Automatic unlock after reboot (keyfile, runner, TPM) — manual unlock with the vault passphrase.
- Offsite backups — later, for all services.
- Scalable Capital automation — two manual balances a month.
- FinTS, Portfolio Performance integration, mobile data entry, multi-user, public internet exposure, OIDC/SSO.
- Rules and budget amounts as code — the seed only covers the first run.

## Done criteria

- [ ] Rue opens `https://firefly.<tailnet>.ts.net` on GrapheneOS and sees Sparkasse and Revolut transactions that arrived without any manual step, categorised by rules.
- [ ] The 4 accounts and starter categories/budgets exist; Rue can enter Scalable balances.
- [ ] `ls /var/backups/homelab/firefly01/daily/` on proxmox1 shows only `.db.age` files (plus `.meta`), and the restore drill brought the data back.
- [ ] After a proxmox1 reboot `firefly01` is stopped; `firefly_unlock.yml` brings it back with the data intact; `lsblk -f` on the node shows the volume as `crypto_LUKS`.
- [ ] `scripts/proof.sh --all` is green; the runbook covers re-consent and restore.

## Appetite

Roughly 4–5 sessions, phase by phase with Rue's go; two PRs (PR 1 infra + both apps + backups + volume, PR 2 timer + seed + remaining runbook).

## Capabilities

### New Capabilities
- `firefly`: Firefly III and the Data Importer on `firefly01` — PHP runtime, release deploy and rollback, tailnet-only access with basic auth on the importer, LUKS data volume with manual unlock, unattended Enable Banking import timer, daily Firefly cron, first-run seed, runbook.

### Modified Capabilities
- `sqlite-backups`: registry gains `firefly01` and a per-entry `encrypt` flag; encrypted entries keep only age ciphertext on the node; restore decrypts off the node.
- `app-https`: two more Tailscale Services with per-service target port and health path; nginx fastcgi vhost mode with the same lockdown.
- `terraform-provisioning`: a host can opt out of starting on node boot; `firefly01` does.

## Impact

- Terraform: `hosts.auto.tfvars`, `variables.tf`, `containers.tf` (one new guest, created on merge after `infrastructure` approval).
- Ansible: new roles `php`, `firefly`, `firefly_importer`, `proxmox_luks_volume`, (PR 2) `firefly_import_timer`, `firefly_cron`, `firefly_seed`; changed roles `nginx`, `tailscale_services`, `sqlite_backup`; new playbooks `02_SERVICES/firefly.yml`, `00_OPERATIONAL/firefly_volume.yml`, `00_OPERATIONAL/firefly_unlock.yml`, (PR 2) `00_OPERATIONAL/firefly_seed.yml`; changed `00_OPERATIONAL/sqlite_restore.yml`; host vars for `firefly01` and `tailscale01`.
- The `nginx` change makes the merge deploy every `02_SERVICES` playbook that applies `nginx` (rendered configs unchanged).
- New external dependencies: Sury PHP apt repo, Firefly III and Data Importer GitHub releases, Enable Banking (PSD2 aggregator), `age` on proxmox1 and the workstation, `cryptsetup` on proxmox1.
- Proof: new fixture tests under `scripts/tests/`, wired into `scripts/proof.sh`.
