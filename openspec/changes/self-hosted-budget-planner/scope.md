# Scope: self-hosted-budget-planner

Triage: feature (live) — Firefly III + Data Importer in a new LXC, new PHP runtime and php-fpm nginx mode, Enable Banking import on a timer, encrypted backups, LUKS-encrypted data volume on proxmox1, account seed. Appetite: roughly 4–5 sessions, phase by phase with Rue's go; ships as two PRs (see Decisions).

## Problem
Rue tracks money across three accounts (Sparkasse main, Revolut spending, Scalable Tagesgeld + ETF depot) with no single view. Rue wants automated tracking plus category budgets (savings goals, leisure, fixed costs), self-hosted, private, viewable from GrapheneOS, with as little manual entry as possible.

## Flows
- Daily import: systemd timer (06:00, 12:00, 18:00, 23:00) → Data Importer auto-import via Enable Banking → new Sparkasse and Revolut transactions land in Firefly → rules categorise them.
- Viewing: GrapheneOS Vanadium (Tailscale app on) → `https://firefly.<tailnet>.ts.net` → login → dashboard, budgets, reports. View only.
- Bank (re-)consent, every 90–180 days: Rue opens the importer over the tailnet in a browser → picks bank → approves (Sparkasse S-pushTAN, Revolut app) → redirect back to the importer's tailnet URL → timer imports again.
- Monthly Scalable update: Rue enters two balances (Tagesgeld, Depot) as reconciliation in the two Scalable asset accounts.
- Node reboot: `firefly01` stays stopped (no autostart) → Rue runs `00_OPERATIONAL/firefly_unlock.yml` → passphrase from the vault opens the LUKS volume on proxmox1, mounts it, starts `firefly01` → timer resumes at the next slot.
- Backup: deploy takes a pre-deploy snapshot; the nightly node job pulls, integrity-checks, then encrypts with the age public key and stores only ciphertext on proxmox1.
- Restore: `sqlite_restore.yml` locates the encrypted snapshot, decrypts it off-node with the age private key from the vault, pushes it, health check.
- Version bump: Rue opens a PR changing the pinned Firefly or importer version → merge deploys → smoke check, rollback on failure.

## Entities (Rue's model)
Firefly holds 4 asset accounts: Sparkasse Giro, Revolut, Scalable Tagesgeld, Scalable Depot. Revolut is funded by a monthly transfer from Sparkasse (a transfer, not spending). Budgets group spending categories per month; savings goals are piggy banks on the Scalable accounts. The importer writes into Sparkasse and Revolut only; Scalable is manual.

## In scope
- **S1** spike (wave 1, before any build): (a) PHP 8.5 is installable on the guest's Debian release (Sury repo or other); (b) the Firefly III and Data Importer release artifacts publish a sha256 (else the hash is pinned in vars); (c) read-only check on proxmox1 (`pvesm status`, `cat /etc/pve/storage.cfg`, `vgs`, `lvs -a`, `lsblk -f`, `findmnt /var/backups`, `dpkg -l cryptsetup`) confirms LVM-thin, free space for a ~10 GB thin LV, and how `cryptsetup` gets installed → unblocks the runtime role, the fetch tasks and S17. The proxmox1 check is read-only SSH and runs only with Rue's go.
  - edges: no PHP 8.5 build for the Debian release → stop, back to Rue (options: newer template, older Firefly that runs on 8.4); storage is not LVM-thin or has no room → back to Rue.
- **S2** A new LXC `firefly01` is declared in Terraform (`hosts.auto.tfvars`, own group, static IP from the free plan) and appears in the rendered inventory.
  - edges: IP collision (.231 is taken by a LAN device) → planner picks a verified-free address.
- **S3** A reusable `php` runtime role installs PHP 8.5 FPM with the extensions Firefly and the importer need (bcmath, curl, intl, mbstring, xml, sqlite/pdo, zip, gd as the docs require) from a pinned apt repo, same pattern as `nodejs`.
  - edges: re-run → no change; repo key rotation → documented in the role defaults.
- **S4** The nginx role gains a php-fpm (fastcgi) vhost mode next to `proxy_pass`, keeping the trusted-proxy allow/deny lockdown and `X-Forwarded-*` handling; existing hosts render unchanged.
  - edges: existing proxy hosts → byte-identical config (test asserts it).
- **S5** Firefly III is deployed from a pinned upstream release tarball (sha256 verified) into `/opt/firefly/releases/<ts>` with a `current` symlink; SQLite DB and storage live in `/var/lib/firefly/`, untouched by redeploys; `APP_KEY` and secrets come from `host_vars/firefly01/vault.yml`; migrations run on deploy.
  - edges: same version re-run → no download, no restart; tarball hash mismatch → play fails before unpack; first run → empty DB created and migrated.
- **S6** The Data Importer is deployed the same way (own pin, own release dir, own state dir in `/var/lib/firefly-importer/`) and talks to Firefly with a personal access token from the vault; the Enable Banking app ID and private key come from the vault into its env.
  - edges: token missing in vault → the importer role is skipped with a visible notice and Firefly still deploys; the next run after the token is vaulted deploys the importer (Gate 1 decision, replaces the hard fail).
- **S7** Both apps are reachable only through the tailnet: two Tailscale Services `svc:firefly` and `svc:firefly-importer` on `tailscale01`, nginx locked to the trusted proxy; LAN HTTP to the guest is refused. The importer has no login of its own, so its vhost requires nginx basic auth (password in the vault).
  - edges: LAN client hits :80 → 403; importer without credentials → 401.
- **S8** A failed deploy smoke check (health URL through nginx) points `current` back to the previous release of the failing app, restarts it and fails the play.
  - edges: first deploy has no previous release → play fails, nothing to roll back to. A failed upgrade after a non-additive upstream migration → rollback restores code only; recovery is the pre-deploy snapshot restore (see R3).
- **S9** spike (live, after S5–S7 are up): with an Enable Banking app registered by Rue, the importer links Sparkasse and Revolut through the tailnet-only redirect URL, and a command-line auto-import runs unattended and imports new transactions → unblocks S10 and S11. If the redirect or unattended import fails: stop, back to Rue (fallback option: importer CSV/CAMT import).
  - edges: a bank missing from Enable Banking's DE coverage → reported per bank.
- **S10** A systemd timer on `firefly01` runs the importer's auto-import at 06:00, 12:00, 18:00 and 23:00 (≤ 4 unattended fetches/day, PSD2), as a non-root user, logging to journald; a failed run exits non-zero and shows as a failed unit.
  - edges: consent expired → run fails, transactions stop arriving, journal names the cause; host down at a slot → no catch-up beyond `Persistent=` once; overlapping runs → prevented (lock).
- **S11** First-run seed, idempotent via the Firefly API: the 4 asset accounts, a starter category list and starter budgets (names only, amounts set in the UI). Existing objects with the same name are left alone.
  - edges: re-run → creates nothing; Rue renamed a seeded item → seed creates the original name again (documented: seed is first-run only, guarded by a marker).
  - starter categories: Einkommen, Miete, Nebenkosten, Versicherungen, Abos, Mobilität, Lebensmittel, Restaurants, Freizeit, Shopping, Gesundheit, Sparen, Taschengeld (Revolut transfer), Sonstiges. Budgets: Fixkosten, Lebensmittel, Freizeit, Sparen.
- **S12** `firefly01` is registered in `sqlite_backups` with a new per-entry `encrypt: true`; the node job encrypts each snapshot with the age public key after `PRAGMA integrity_check` and stores only `.db.age` (+ `.meta`); the plaintext temp file is removed; other services are unchanged. Rotation, locate and corrupt handling accept the encrypted names.
  - edges: encryption fails → snapshot discarded, guest reported `FAILED`; mixed encrypted/plain registry → each handled by its flag; public key missing in config → node job fails for that guest only.
- **S13** `sqlite_restore.yml` restores an encrypted snapshot: it fetches the ciphertext, decrypts it off the node with the age private key from the vault, pushes it, health-checks; plain snapshots of other services restore as before.
  - edges: wrong or missing key → play fails before stopping the unit.
- **S14** Restore drill (live, ⚠ Rue's go): restore last night's encrypted Firefly snapshot onto `firefly01` and see the data in the UI.
- **S15** Runbook `docs/firefly.md`: first login/owner account and closing registration, creating the personal access token, registering the Enable Banking app (key, redirect URL), linking banks, re-consent every 90–180 days, monthly Scalable balance entry, rules and piggy banks in the UI, version bump by PR, restore. Plus GrapheneOS check: add to home screen in Vanadium, dashboard readable at phone width.
- **S21** A systemd timer runs Firefly's daily `firefly-iii:cron` (recurring transactions, auto-budgets, bill reminders) as the app user, logging to journald (Gate 1 addition, PR 2).
  - edges: host down at the slot → `Persistent=` catches up once; failed run → failed unit in the journal.
- **S17** A one-time node playbook (⚠ Rue's go) creates a thin LV on proxmox1's LVM-thin pool, LUKS-formats it with the passphrase from the vault, creates ext4 and the directory layout owned by `firefly01`'s mapped uids. Re-run on an existing LUKS volume never reformats.
  - edges: LV already exists and is LUKS → no change; LV exists but is not LUKS → play fails, nothing written; wrong passphrase → fails without touching data.
- **S18** `firefly01`'s persistent data lives only on the decrypted volume: Firefly DB and storage, importer state and config, the env files holding `APP_KEY`, token and Enable Banking key, and the guest-local sqlite snapshots. The volume reaches the guest through raw `lxc.mount.entry` keys managed by Ansible on the node (same exception pattern as `proxmox_lxc_tun`, invisible to Terraform drift).
  - edges: volume locked → container refuses to start (mount source missing, not `optional`); the service playbook asserts the mount is present before any deploy step and fails with a message naming the unlock playbook, so no DB is ever created on the plaintext rootfs.
- **S19** `firefly01` is declared with `start_on_boot = false` in Terraform, so a node reboot leaves it stopped instead of starting against a locked volume.
  - edges: deploy while stopped → the run fails at the mount assert; the runbook says unlock first.
- **S20** `00_OPERATIONAL/firefly_unlock.yml` (run by hand from the workstation): opens the LUKS volume with the passphrase from the vault, mounts it, starts `firefly01`, waits for the health URL. A `lock` mode stops `firefly01`, unmounts and closes the volume.
  - edges: already unlocked → no change, container started if stopped; wrong passphrase → fails, container stays stopped; lock while the import runs → container stop waits for the unit.
- **S16** Specs and docs: new `openspec/specs/firefly/spec.md`; deltas to `sqlite-backups`, `app-https`, `terraform-provisioning` (and others the planner finds); `docs/backups.md`, `README.md`, `AGENTS.md` spec line; test fixtures that hardcode the service list (`scripts/tests/tailnet-services.sh`, `scripts/tests/app-https.sh`, `scripts/proof.sh` app_https trigger) include the new services.

## Non-goals
- Alerting (push, mail) for failed imports or expiring consent — Rue: visible in Firefly for now, a mechanism later (no alerting exists repo-wide).
- Automatic bump PRs for upstream Firefly/importer releases — the bump workflow only serves Rue's own repos; bumps are manual PRs.
- Encrypting other guests, the whole proxmox1 disk or `firefly01`'s rootfs (code, packages) — only Firefly's data volume is LUKS-encrypted (S17, S18).
- Automatic unlock after reboot (keyfile, runner, TPM) — Rue chose manual unlock with the vault passphrase.
- Offsite backups — Rue: later, for all services.
- Scalable Capital automation — PSD2 has no depot access; `scalable-cli` needs an interactive login weekly; two manual balances a month is less work.
- FinTS, Portfolio Performance integration, mobile data entry, multi-user, public internet exposure, OIDC/SSO.
- Rules and budget amounts as code — rules evolve in the UI; the seed only covers the first run.

## Codebase touchpoints
- `terraform/environments/homelab/hosts.auto.tfvars` — new `firefly01` entry (explorer: service touchpoints)
- `ansible/playbooks/02_SERVICES/firefly.yml` — new: common, php, nginx, sqlite_snapshot, firefly roles
- `ansible/inventory/host_vars/firefly01/{vars,vault}.yml` — pins, nginx vars, `sqlite_backups`, secrets
- `ansible/roles/php/` — new runtime role (pattern: `ansible/roles/nodejs/tasks/{repository,install}.yml`)
- `ansible/roles/nginx/` — fastcgi vhost mode (today proxy_pass only)
- `ansible/roles/firefly/` (+ importer, one or two roles; planner decides) — pattern `ansible/roles/notes_archive/` (fetch, release, verify, prune)
- `ansible/inventory/host_vars/tailscale01/vars.yml` — two `tailscale_services_services` entries
- `ansible/roles/sqlite_backup/` (`files/homelab-sqlite-backup`, conf template), `ansible/roles/sqlite_snapshot/`, `ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml` — encrypt flag (explorer: backup encryption)
- `scripts/tests/sqlite-backup.sh`, `scripts/tests/sqlite-snapshot.sh`, `scripts/tests/tailnet-services.sh`, `scripts/tests/app-https.sh`, `scripts/proof.sh` — new scenarios and service lists
- `terraform/environments/homelab/containers.tf`, `terraform/modules/proxmox_lxc/` — per-host `start_on_boot` (explorer: proxmox1 storage)
- `ansible/roles/proxmox_lxc_tun/` — pattern for node-side `<ctid>.conf` edits (raw `lxc.*` keys)
- new node role for the LUKS volume + mount entry, `ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml`
- `scripts/deploy-targets.sh` — no change expected (discovers playbooks); `.github/workflows/deploy.yml` — none

## Risks
- R1 Data at rest → resolved: Firefly's data, secrets and guest snapshots sit on a LUKS volume with a vault-held passphrase (S17–S20); node backups are age-encrypted (S12). Remaining plaintext: `firefly01`'s rootfs (code, packages), and the decrypted volume while unlocked and running. Accepted at Gate 0 round 2.
- R8 After every proxmox1 reboot Firefly and the import are down until Rue unlocks → accepted: Rue chose manual unlock over a keyfile.
- R9 Losing the LUKS passphrase or the age private key makes data and backups unrecoverable → accepted: both live in the vault; the runbook says to keep an offline copy of the vault password.
- R10 proxmox1 storage type and free space are only inferred from the name `local-lvm` → spike S1(c).
- R2 PHP 8.5 not packaged for the guest's Debian → spike S1.
- R3 Upstream Firefly migrations are not guaranteed additive, so the code rollback in S8 may not run on a migrated DB → accepted: pre-deploy snapshot + S13 restore is the recovery path, documented in the runbook.
- R4 Enable Banking via the importer is new (since importer 2.1.0, 2026-02); tailnet-only redirect not documented as allowed; unattended import untested → spike S9.
- R5 Enable Banking private key and Firefly token sit in env files → resolved: on the LUKS volume (S18); plaintext only while unlocked; keys revocable in the Enable Banking portal and in Firefly.
- R6 Firefly releases several times a week → accepted: pinned, bumped deliberately.
- R7 The importer has no auth → resolved: nginx basic auth (S7).

## Decisions
- Firefly III over Actual Budget — stronger rules, reports and CAMT import, documented auto-import; Rue accepts the PHP stack.
- Ingestion: Enable Banking (option A) for Sparkasse and Revolut — maximum automation; Scalable manual.
- Tailnet-only via Tailscale Services — existing pattern; the bank redirect is a browser redirect.
- Single user; phone is view-only.
- Scalable as two asset accounts (Tagesgeld, Depot).
- Pinned upstream release tarballs, no own wrapper repo.
- Import 4× daily at 06/12/18/23 — PSD2 cap of 4 unattended fetches.
- Backups encrypted with age (option b + per-entry flag c): node encrypts after the integrity check, public key on proxmox1, private key in Ansible Vault — keeps the node's integrity gate, a proxmox1 compromise can't read backups.
- SQLite for Firefly — fits `sqlite_backups`.
- Data volume: LUKS on a thin LV on proxmox1, passphrase in the vault, manual unlock — proxmox1 is LVM-thin (no ZFS native encryption); unprivileged LXCs can't run dm-crypt themselves.
- Volume into the guest via raw `lxc.mount.entry`, not Terraform `mount_point` — Proxmox allows bind mounts only for root@pam, not the Terraform API token; raw keys stay outside Terraform's drift.
- Two PRs: PR 1 (infra, both apps, backups, LUKS volume, unlock) is merged and deployed first, because Terraform applies and deploys run only on runner01 after a merge; the live spike S9 and restore drill S14 run against it; PR 2 brings the timer (S10) and seed (S11). Each merge goes through Rue.
- Build runs in parallel units, each in its own worktree — Rue's request.
- Finance setup in this change as seed (accounts, categories, budget names) plus runbook.

## Done when
- Rue opens `https://firefly.<tailnet>.ts.net` on GrapheneOS and sees Sparkasse and Revolut transactions that arrived without any manual step, categorised by rules.
- The 4 accounts and starter categories/budgets exist; Rue can enter Scalable balances.
- `ls /var/backups/homelab/firefly01/daily/` on proxmox1 shows only `.db.age` files, and the restore drill brought the data back.
- After a proxmox1 reboot `firefly01` is stopped; `firefly_unlock.yml` brings it back with the data intact; `lsblk -f` on the node shows the volume as `crypto_LUKS`.
- `proof.sh --all` is green; the runbook covers re-consent and restore.

## Split off
- Alerting for failed timers/imports across all services.
- Upstream release tracking (scheduled bump PRs) for third-party apps.
- Offsite encrypted backups for all services.
