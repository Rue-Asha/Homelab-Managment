# Tasks: self-hosted-budget-planner

Two PRs. **PR 1** = units 1–12 (waves 1–4). Then the live steps between the PRs (not units; they live in `docs/firefly.md` and `verification.md`). **PR 2** = units 13–15 (wave 5), marked `[PR 2]`, briefed only after the S9 spike succeeded.

Waves (max 3 builders, disjoint files per wave):
- Wave 1: U1 ∥ U2 ∥ U3
- Wave 2: U4 ∥ U5 ∥ U9
- Wave 3: U6 ∥ U7 ∥ U8
- Wave 4: U10 ∥ U11 ∥ U12 → ship PR 1
- Live, between the PRs: rollout, S9 spike, S14 restore drill
- Wave 5 `[PR 2]`: U13 ∥ U14 ∥ U15 → ship PR 2

Every builder: contracts in `design.md` ## Contracts; `export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg` in the worktree; `git add` new files before a proof run; write each scenario's test ("Scenario: <title>") from its THEN clauses before the code; `ansible --check` is not proof for `command`/`shell` tasks.

## 1. Harness and shared wiring
> unit: depends=none · scope=S16 · files=scripts/proof.sh, scripts/tests/php.sh, scripts/tests/nginx-fastcgi.sh, scripts/tests/firefly.sh, scripts/tests/firefly-importer.sh, scripts/tests/luks-volume.sh, scripts/tests/firefly-host.sh, scripts/tests/firefly-playbook.sh, scripts/tests/firefly-import-timer.sh, scripts/tests/firefly-seed.sh, AGENTS.md

- [x] 1.1 Create the nine skeleton fixture files from C9 (executable, `set -uo pipefail`, the `check` helper as in `scripts/tests/app-https.sh`, no scenarios, exit 0) and `git add` them. proof: each runs and exits 0.
- [x] 1.2 Wire them into `scripts/proof.sh` with the trigger paths (incl. `ansible/roles/firefly_cron/*` for `firefly-import-timer.sh`), flags, sensor names and violation codes from C9, run in `--all` mode; extend the `app_https` trigger with `ansible/inventory/host_vars/firefly01/*`, `ansible/roles/firefly/templates/*`, `ansible/roles/firefly_importer/templates/*`. proof: `scripts/tests/proof-branch.sh` green; `scripts/proof.sh --all` (background) prints `PASS:` for each new sensor.
- [x] 1.3 Add "Before changing firefly, read openspec/specs/firefly/spec.md." to `AGENTS.md` `## Specs`. proof: diff review.

## 2. Spike S1
> unit: depends=none · scope=S1 · files=openspec/changes/self-hosted-budget-planner/spike-s1.md

- [x] 2.1 S1(a) PHP 8.5 on Debian 13 trixie from Sury — done, see `spike-s1.md` (a).
- [x] 2.2 S1(b) both releases publish `.sha256` (`<hash> *<file>`), importer CLI and no own DB — done, see `spike-s1.md` (b).
- [x] 2.3 ⚠ Rue's go (read-only SSH): run `pvesm status`, `cat /etc/pve/storage.cfg`, `vgs`, `lvs -a`, `lsblk -f`, `findmnt /var/backups`, `dpkg -l cryptsetup` on proxmox1 and record output, VG and thin-pool names, free space, chosen LV size (target 10G) and how `cryptsetup` is installed in `spike-s1.md` (c). proof: manual (document review before U4/U9 are briefed).
- [x] 2.4 Verify `192.168.0.233` is silent on the LAN (ping/arping from the workstation, router and Pi-hole lease lists); if it answers, take the next silent address. Record it in `spike-s1.md`. proof: manual (recorded commands and output).
- [x] 2.5 Apply the stop rule: storage not LVM-thin or without room → stop and report to Rue; no further unit is briefed. proof: manual.

## 3. Encrypted backups and restore
> unit: depends=none · scope=S12,S13 · files=ansible/roles/sqlite_backup/files/homelab-sqlite-backup, ansible/roles/sqlite_backup/templates/homelab-sqlite-backup.conf.j2, ansible/roles/sqlite_backup/tasks/preflight.yml, ansible/roles/sqlite_backup/tasks/install.yml, ansible/roles/sqlite_backup/defaults/main.yml, ansible/roles/sqlite_backup/README.md, ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml, scripts/tests/sqlite-backup.sh, docs/backups.md

- [x] 3.1 Write the sqlite-backups encryption scenarios into `scripts/tests/sqlite-backup.sh` (stub `age` succeeds by default and fails on opt-in; a scenario shows it reached the encrypt/decrypt step): "Encrypted entries reach the node config with their recipient", all of "Encrypted entries keep only ciphertext on the node" and the unit scenarios of "An encrypted snapshot is restored without plaintext on the node". proof: they fail on the current code.
- [x] 3.2 Node script: parse `GUEST=<host> <ctid>[ encrypt=<recipient>]`, pull encrypted guests into a tmpfs temp dir, integrity check, `age -r`, `.db.age` + `.meta` under temp names then rename, plaintext removed on every path; missing recipient fails only that guest; rotation, pre-deploy held check, `-corrupt` marking and `locate` accept `.db.age`. proof: `scripts/tests/sqlite-backup.sh` green, existing scenarios unchanged.
- [x] 3.3 Role: preflight renders the `encrypt=` suffix from `sqlite_backups.encrypt`/`age_recipient` (assert a recipient when `encrypt` is true, naming the host, no `no_log`), `age` joins the apt list, defaults for the temp dir. proof: fixture tests green; `ansible-lint`.
- [x] 3.4 Restore playbook encrypted path per D10: accept `.db.age` names, check `age` on the workstation and `sqlite_restore_age_identity`, fetch, decrypt locally (identity in a 0600 temp file, `no_log`), all before the pre-restore call; copy plaintext to the guest; clean up in `always`; plain path untouched. proof: fixture tests green; `ansible-playbook --syntax-check`.
- [x] 3.5 `docs/backups.md` (Firefly III in the intro, encryption section, key-loss consequence, onboarding mentions the flag) and the role README, through the `humanizer` and `clean-user-facing-text` passes. proof: manual (doc review at Gate 2).

## 4. Terraform host firefly01
> unit: depends=1,2 · scope=S2,S19 · files=terraform/environments/homelab/hosts.auto.tfvars, terraform/environments/homelab/variables.tf, terraform/environments/homelab/containers.tf, scripts/tests/firefly-host.sh

- [x] 4.1 Write "firefly01 is declared not to start on boot" and "Other hosts keep starting on boot" into `scripts/tests/firefly-host.sh` (`terraform console` after `init -backend=false`). proof: red before 4.2/4.3.
- [x] 4.2 `variables.tf`: `start_on_boot = optional(bool, true)` in `lxc_hosts`; `containers.tf` passes it to the module. proof: `terraform fmt -check`, `validate`, `tflint`, `checkov` green.
- [x] 4.3 `hosts.auto.tfvars`: `firefly01` with the address from `spike-s1.md`, `groups = ["firefly"]`, `tags = ["web", "terraform"]`, 2 cores, 2048 MB, swap 512, disk 8 GB, `start_on_boot = false`, comment saying why (locked data volume, manual unlock via `00_OPERATIONAL/firefly_unlock.yml`) and which playbook configures it. proof: fixture tests and unique-hosts sensor green; restore a rewritten `.terraform.lock.hcl`, never stage it.

## 5. PHP runtime role
> unit: depends=1 · scope=S3 · files=ansible/roles/php/README.md, ansible/roles/php/defaults/main.yml, ansible/roles/php/meta/main.yml, ansible/roles/php/handlers/main.yml, ansible/roles/php/tasks/main.yml, ansible/roles/php/tasks/repository.yml, ansible/roles/php/tasks/install.yml, ansible/roles/php/tasks/service.yml, scripts/tests/php.sh

- [x] 5.1 Write "The role installs FPM and every needed extension from the pinned repo" and "The php role follows the repo's role conventions" into `scripts/tests/php.sh`. proof: red before 5.2.
- [x] 5.2 Role per C3 and `spike-s1.md` (a): Sury keyring `.deb` downloaded with a pinned sha256 and installed, deb822 source for `trixie`, one `apt` task with `php_packages`, `php8.5-fpm` enabled and started, key-rotation comment in defaults, README (incl. the unverified Sury licensing note). proof: `scripts/tests/php.sh` green, `ansible-lint`.

## 6. nginx fastcgi mode
> unit: depends=1 · scope=S4,S7 · files=ansible/roles/nginx/defaults/main.yml, ansible/roles/nginx/tasks/configure.yml, ansible/roles/nginx/templates/fastcgi_sites.conf.j2, ansible/roles/nginx/README.md, scripts/tests/nginx-fastcgi.sh, scripts/tests/fixtures/nginx/

- [x] 6.1 Before editing the role, render `reverse_proxy.conf.j2` and `nginx.conf.j2` for the five existing app hosts into `scripts/tests/fixtures/nginx/` and write "Existing proxy hosts render byte-identical". proof: green on the unchanged role.
- [x] 6.2 Write the other four scenarios of "nginx can serve a PHP app through php-fpm with the same lockdown" into `scripts/tests/nginx-fastcgi.sh` (reuse the allow/deny evaluator approach of `app-https.sh`). proof: red before 6.3.
- [x] 6.3 Implement per C4 and D5: new template, defaults, configure tasks (exclusive-mode assert, htpasswd with stable hash and `no_log`, enable site, `nginx -t`); `reverse_proxy.conf.j2` untouched. proof: `nginx-fastcgi.sh`, `app-https.sh`, `nginx-reload.sh` green; `ansible-lint`.
- [x] 6.4 README section for the fastcgi mode (lockdown and basic auth), through the prose passes. proof: manual (doc review).

## 7. Firefly role
> unit: depends=1,5 · scope=S5,S8 · files=ansible/roles/firefly/, scripts/tests/firefly.sh

- [x] 7.1 Write the `firefly` scenarios of "Firefly III is deployed from a pinned upstream release" and "A failed smoke check rolls the failing app back" into `scripts/tests/firefly.sh` (`file://` fixture tarballs with `<hash> *<file>` checksums, stubbed `php_bin` and restart, local HTTP stub). proof: red before 7.2.
- [x] 7.2 `user`, `directories`, `fetch` per C5 (pin `v6.7.22`); prove the `*` checksum form, else read the hash in the role. proof: fetch scenarios green.
- [x] 7.3 `config` (env from C6 vars, pool file, `no_log` on secret tasks), `release` (symlinks `storage`/`.env` into `/var/lib/firefly`, DB file create, Firefly's documented migrate/upgrade commands as `firefly`), `service` (own php-fpm restart handler). proof: release scenarios green.
- [x] 7.4 `verify` (smoke + rollback as in `notes_archive`), `prune`, README. proof: `scripts/tests/firefly.sh` green, `ansible-lint`.

## 8. Data Importer role
> unit: depends=1,5 · scope=S6,S8 · files=ansible/roles/firefly_importer/, scripts/tests/firefly-importer.sh

- [x] 8.1 Confirm the importer's health route at tag `v2.3.12` from upstream routes and record it in the role README (fallback per design Open Questions). proof: manual (link to the route file at the tag).
- [x] 8.2 Write the importer scenarios of "The Data Importer is deployed the same way" and "A failed smoke check rolls the failing app back" into `scripts/tests/firefly-importer.sh`. proof: red before 8.3.
- [x] 8.3 `preflight` (assert the Enable Banking and other C6 importer vars except the token, which the playbook gates per D13; message names the var and `host_vars/firefly01/vault.yml`, no `no_log`), `user`, `directories`, `fetch`, `release` per C5. proof: scenarios green.
- [x] 8.4 `config` (env with `FIREFLY_III_URL`, token, Enable Banking keys, `VANITY_URL`, `IMPORT_DIR_ALLOWLIST`; pool file; `no_log`), `service`, `verify`, `prune`, README. proof: `scripts/tests/firefly-importer.sh` green, `ansible-lint`.

## 9. LUKS data volume and unlock
> unit: depends=1,2 · scope=S17,S18,S20 · files=ansible/roles/proxmox_luks_volume/, ansible/playbooks/00_OPERATIONAL/firefly_volume.yml, ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml, scripts/tests/luks-volume.sh

- [x] 9.1 Write the unit scenarios of "A one-time node playbook creates the encrypted volume", "The volume is unlocked and locked by hand" and "The mount entries bind the three dirs without optional" into `scripts/tests/luks-volume.sh` (stubs succeed by default, record argv and stdin separately). proof: red before 9.2.
- [x] 9.2 `files/homelab-luks-volume` per C2/D8 (`create`, `open`, `close`, `status`; passphrase on stdin; refuses a non-LUKS LV). proof: script scenarios green.
- [x] 9.3 Role: install `cryptsetup` as `spike-s1.md` (c) says, install the script, managed mount-entry block in `/etc/pve/lxc/<ctid>.conf` per C1 (delegated to `proxmox_node_ip`, like `proxmox_lxc_tun`), README. proof: mount-entry scenario green, `ansible-lint`.
- [x] 9.4 `00_OPERATIONAL/firefly_volume.yml` and `00_OPERATIONAL/firefly_unlock.yml` (unlock: open → `pct start` → wait for `/health` on `firefly01`; `firefly_unlock_action=lock`: `pct shutdown` with timeout, no force → close); passphrase tasks `stdin` + `no_log`. proof: playbook scenarios green, `--syntax-check`, `ansible-lint`.

## 10. Firefly playbook and host vars
> unit: depends=3,4,5,6,7,8,9 · scope=S5,S6,S7,S12,S16,S18 · files=ansible/playbooks/02_SERVICES/firefly.yml, ansible/inventory/host_vars/firefly01/vars.yml, scripts/tests/firefly-playbook.sh, scripts/tests/sqlite-snapshot.sh, scripts/tests/app-https.sh

- [x] 10.1 Write "A deploy without the volume fails before any role", "Every data path is below a bind target", "A missing token skips the importer with a notice" and "The next run with a vaulted token deploys the importer" into `firefly-playbook.sh`; "Firefly is registered encrypted" and "The Firefly playbook runs the snapshot role before its service roles" into `sqlite-snapshot.sh`; "A LAN client gets 403 on both ports", "The importer without credentials gets 401" and "Each vhost answers to its own ts.net name only" into `app-https.sh` (render the fastcgi template with the real host vars). proof: red before 10.2.
- [x] 10.2 `host_vars/firefly01/vars.yml`: pins, fastcgi sites per C4/C5 (importer basic auth from `vault_firefly_importer_basic_auth_password`), lockdown on, default site removed, `sqlite_backups` per C7 (`age_recipient` = the public key Rue provides), `proxmox_luks_volume_*` per C2 with the S1(c) values, `common_timezone: Europe/Berlin`. proof: scenarios green.
- [x] 10.3 `02_SERVICES/firefly.yml` on `hosts: firefly`: `pre_tasks` mount assert per D9, then `common`, `php`, `nginx`, `sqlite_snapshot`, `firefly`, the skip notice and `firefly_importer` under the token condition per D13. proof: all fixture files green, `--syntax-check`, `ansible-lint`, `scripts/proof.sh --all` (background) green.

## 11. Tailnet services for Firefly
> unit: depends=4 · scope=S7,S16 · files=ansible/roles/tailscale_services/, ansible/inventory/host_vars/tailscale01/vars.yml, scripts/tests/tailnet-services.sh

- [x] 11.1 Update `scripts/tests/tailnet-services.sh` to the modified app-https requirements: rename "The five services render…" to "The seven services render with their LAN targets", add "An entry without a port keeps the default target port" and "A service with its own health path is probed there", extend the hardcoded service lists. proof: red before 11.2.
- [x] 11.2 Per-entry `port` and `health_path` in compare, plan template and verify (C8); the two Firefly entries in `host_vars/tailscale01/vars.yml`; README. proof: `scripts/tests/tailnet-services.sh` and `deploy-targets.sh` green, `ansible-lint`.

## 12. Runbook and docs for PR 1
> unit: depends=3,7,8,9 · scope=S9,S14,S15,S16 · files=docs/firefly.md, README.md, docs/tailscale-https.md, docs/terraform-ansible-split.md, AGENTS.md

- [x] 12.1 `docs/firefly.md` PR 1 parts: first-rollout order (D12, incl. the importer skipped until the token is vaulted, D13) with ⚠ on live steps, vault variables (C6) and how to create them, Tailscale admin-console entries for the two new services, first login and closing registration, token, Enable Banking app registration and bank linking, the S9 spike procedure and stop rule, unlock/lock/reboot, version bump with the migration caveat, encrypted restore and the S14 drill, offline copy of the vault password. proof: manual (doc review at Gate 2 of PR 1).
- [x] 12.2 `README.md` rows for `php`, `firefly`, `firefly_importer`, `proxmox_luks_volume`; `docs/tailscale-https.md` service list 5 → 7; `docs/terraform-ansible-split.md` and the `AGENTS.md` known-gap paragraph name the Firefly volume's `lxc.mount.entry` next to `proxmox_lxc_tun`. proof: manual (diff review).
- [x] 12.3 Run `humanizer`, then `clean-user-facing-text` on every changed doc. proof: `density_tier` not `high`.

## Between PR 1 and PR 2 — live steps, not units

Each runs only with Rue's go; the record goes into `verification.md`'s manual checklist, the procedure is in `docs/firefly.md`.
- Before the merge: Rue creates `host_vars/firefly01/vault.yml` (C6) and defines `svc:firefly`, `svc:firefly-importer` in the Tailscale admin console.
- ⚠ irreversible: merge PR 1, approve the `infrastructure` apply (creates `firefly01`). The deploy is expected red at the mount assert and the tailnet verify (D12).
- `scripts/fetch-inventory.sh`, then ⚠ irreversible: `00_OPERATIONAL/firefly_volume.yml` (LUKS format on proxmox1).
- ⚠ `00_OPERATIONAL/firefly_unlock.yml`, then re-dispatch `deploy` for `firefly` and `tailnet-services`.
- First login, close registration, create the token, add it to the vault locally, ⚠ hand-run `firefly.yml` (the importer deploys now; it was skipped with a notice until then), re-run `tailnet-services.yml`. The vault change ships with PR 2.
- ⚠ `00_OPERATIONAL/sqlite_backup.yml` after the first healthy deploy.
- ⚠ irreversible: S9 spike (Enable Banking app registration, bank consent, one CLI auto-import) → `spike-s9.md`. Failure stops the change before PR 2.
- ⚠ S14 restore drill of the next night's encrypted snapshot.
- ⚠ proxmox1 reboot test (Done criterion), when Rue picks a window.

## 13. [PR 2] Import timer and Firefly cron
> unit: depends=10 · scope=S10,S21 · files=ansible/roles/firefly_import_timer/, ansible/roles/firefly_cron/, ansible/playbooks/02_SERVICES/firefly.yml, scripts/tests/firefly-import-timer.sh, scripts/tests/firefly-playbook.sh

Gate: brief only after PR 1 is merged and `spike-s9.md` records a successful unattended import.

- [ ] 13.1 Write the unit scenarios of "A timer runs the import four times a day" and "A daily timer runs Firefly's cron" into `scripts/tests/firefly-import-timer.sh`. proof: red before 13.2.
- [ ] 13.2 Role `firefly_import_timer` per C10: wrapper with `flock -n`, units, enable timer; add it after `firefly_importer` in `firefly.yml` under the same token condition (D13). proof: timer scenarios green, `ansible-lint`.
- [ ] 13.3 Role `firefly_cron` per D14 (units, enable timer, README); add it after `firefly` in `firefly.yml` without a token condition; adjust a role-list assertion in `firefly-playbook.sh` if U10 wrote one. proof: fixture files green, `--syntax-check`, `ansible-lint`.

## 14. [PR 2] First-run seed
> unit: depends=10 · scope=S11 · files=ansible/roles/firefly_seed/, ansible/playbooks/00_OPERATIONAL/firefly_seed.yml, scripts/tests/firefly-seed.sh

Gate: brief only after PR 1 is merged and `spike-s9.md` records a successful unattended import.

- [ ] 14.1 Write the four seed scenarios into `scripts/tests/firefly-seed.sh` against a local fake Firefly API (Python `http.server`, stdlib). proof: red before 14.2.
- [ ] 14.2 `files/firefly-seed` (Python stdlib, names from the spec, marker per C10, token from `firefly_importer_access_token` via env or stdin, never argv), role, hand-run playbook on `firefly01`. proof: `scripts/tests/firefly-seed.sh` green, `--syntax-check`, `ansible-lint`.

## 15. [PR 2] Runbook for timer, seed and daily use
> unit: depends=12 · scope=S15 · files=docs/firefly.md, README.md

- [ ] 15.1 `docs/firefly.md`: import timer, Firefly cron and their journals, re-consent every 90–180 days, seed and marker, monthly Scalable reconciliation, rules and piggy banks, GrapheneOS home-screen check; `README.md` rows for `firefly_import_timer`, `firefly_cron` and `firefly_seed`; prose passes. proof: manual (doc review at Gate 2 of PR 2).

After PR 2's merge (live, not a unit): first timer slot imports (journal + Firefly), first cron run in the journal, ⚠ seed run by hand, GrapheneOS check.
