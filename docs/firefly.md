# Firefly III and the Data Importer (`firefly01`)

`firefly01` (192.168.0.234) runs Firefly III and its Data Importer in one LXC, behind
php-fpm and nginx. Both are reachable only over the tailnet, as
`https://firefly.<tailnet>.ts.net` and `https://firefly-importer.<tailnet>.ts.net`.
Firefly's data (SQLite file, storage, env files, importer state, guest-local snapshots)
lives on a LUKS volume on proxmox1 that is opened by hand after every node reboot.
Backups are age-encrypted on the node. The design is in
`openspec/changes/self-hosted-budget-planner/`; this page is the operating manual.

This page covers PR 1. The import timer, Firefly's cron timer, the seed and daily use
come with PR 2.

| Piece | Where |
|---|---|
| Roles | `php`, `nginx` (fastcgi mode), `firefly`, `firefly_importer`, `proxmox_luks_volume`, `sqlite_snapshot` |
| Deploy playbook | `ansible/playbooks/02_SERVICES/firefly.yml`, run by CD on merge |
| Volume and unlock | `ansible/playbooks/00_OPERATIONAL/firefly_volume.yml`, `firefly_unlock.yml`, by hand |
| Tailnet names | `svc:firefly`, `svc:firefly-importer` via `tailnet-services.yml` (`docs/tailscale-https.md`) |
| Secrets | `ansible/inventory/host_vars/firefly01/vault.yml` |
| Backups | `docs/backups.md`, entry `sqlite_backups` in `host_vars/firefly01/vars.yml` |

Live steps are marked ⚠. A step marked irreversible cannot be undone with `git revert`.
Run each only with Rue's go.

## Vault variables

Rue creates `ansible/inventory/host_vars/firefly01/vault.yml` by hand with inline-vaulted
strings (`ansible-vault encrypt_string`), appended last, never committed unencrypted.
Every name below is the one the roles and `host_vars/firefly01/vars.yml` read; if code and
this table ever differ, the code wins.

| Variable | Value and how to make it |
|---|---|
| `firefly_app_key` | `base64:` followed by `openssl rand -base64 32`. Changing it later invalidates Firefly's encrypted fields, so never rotate it casually. |
| `vault_firefly_tailnet_domain` | `<tailnet>.ts.net`, read from the admin console or `tailscale status`. The repo never names the tailnet. |
| `proxmox_luks_volume_passphrase` | The LUKS passphrase. Make it long and random (`openssl rand -base64 32`) and keep an offline copy. Losing it loses the data. |
| `sqlite_restore_age_identity` | The `AGE-SECRET-KEY-1...` line from the age identity file, as a single line. Generate a classic X25519 key with `age-keygen -pq=false` (see `docs/backups.md`, Encryption). The public half goes into `age_recipient` in `vars.yml`. |
| `vault_firefly_importer_basic_auth_password` | Password for the importer's nginx basic auth (user `importer`). `openssl rand -base64 24`. |
| `firefly_importer_enable_banking_app_id` | Application ID from the Enable Banking control panel. |
| `firefly_importer_enable_banking_private_key` | The private key PEM from the same panel, as a multi-line vaulted string. |
| `firefly_importer_access_token` | Personal access token created in Firefly after the first login. Not available yet at the first rollout; see below. |

Create the entries without plaintext in shell history. `ansible.cfg` sets
`vault_password_file = ~/.config/homelab/vault_pass`, so no password prompt appears.
`--stdin-name` names the variable and the value comes from stdin; each call appends one
`name: !vault |` block:

```
V=ansible/inventory/host_vars/firefly01/vault.yml
printf 'base64:%s' "$(openssl rand -base64 32)" | ansible-vault encrypt_string --stdin-name firefly_app_key >> "$V"
printf '%s' "$(openssl rand -base64 24)" | ansible-vault encrypt_string --stdin-name vault_firefly_importer_basic_auth_password >> "$V"
printf '%s' '<tailnet>.ts.net' | ansible-vault encrypt_string --stdin-name vault_firefly_tailnet_domain >> "$V"
grep '^AGE-SECRET-KEY-' ~/firefly-backup.key | tr -d '\n' | ansible-vault encrypt_string --stdin-name sqlite_restore_age_identity >> "$V"
```

The Enable Banking PEM is multi-line: `ansible-vault encrypt_string --stdin-name
firefly_importer_enable_banking_private_key < key.pem >> "$V"`, then shred `key.pem`. For the
LUKS passphrase, generate it into a temp file (`openssl rand -base64 32 > /dev/shm/luks`),
copy it offline, then `tr -d '\n' < /dev/shm/luks | ansible-vault encrypt_string --stdin-name
proxmox_luks_volume_passphrase >> "$V"` and `shred -u /dev/shm/luks`.

Without `firefly_importer_access_token` the playbook skips the importer and prints a
notice naming the variable. Firefly deploys anyway. Once the token is in the vault, the
next run deploys the importer; if an Enable Banking variable is missing at that point, the
importer role fails and names it.

Keep an offline copy of the vault password (paper or a password manager that does not
live in this vault). The LUKS passphrase and the age private key are both inside the
vault, so without the vault password the volume and every backup are unreadable.

## Before the merge

1. ⚠ Check the router's client list for 192.168.0.234. The address looked free in an ARP
   check, but a sleeping device or a DHCP lease cannot be ruled out from the repo. If it
   is taken, pick another address in `terraform/environments/homelab/hosts.auto.tfvars`
   before the first apply.
2. Create `host_vars/firefly01/vault.yml` with every variable above except
   `firefly_importer_access_token`. Fill `age_recipient` in `host_vars/firefly01/vars.yml`
   with the public key.
3. In the Tailscale admin console, define the two services and extend the policy, as in
   `docs/tailscale-https.md`, Admin console: `svc:firefly` and `svc:firefly-importer`,
   each with endpoint `tcp:443`, a grant from `autogroup:member` on `443`, and an entry
   under `autoApprovers.services` for `tag:subnet-router`.

## First rollout

The merge deploy is expected to fail until the volume exists. `firefly.yml` stops at the
mount assert, and `tailnet-services.yml` stops at Firefly's health check. That is not a
bug; the order below fixes it.

1. ⚠ irreversible: merge PR 1 and approve the `infrastructure` apply. It creates
   `firefly01` with `start_on_boot = false`. The deploy then runs and goes red as above.
2. On the workstation, refresh the inventory: `scripts/fetch-inventory.sh`.
3. ⚠ irreversible: create and format the volume on proxmox1.
   ```
   ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_volume.yml
   ```
   This installs `cryptsetup` on the node, creates a 10 GB thin LV in `pve/data`,
   LUKS-formats it with `proxmox_luks_volume_passphrase`, makes ext4 and the three
   subdirs, and writes the three `lxc.mount.entry` lines into `/etc/pve/lxc/<ctid>.conf`.
   Re-runs never reformat; an LV that exists but is not LUKS fails with nothing written.
   If `firefly01` is already running when the mount block is first written, the run
   reboots it so the binds take effect.
4. ⚠ Unlock and start:
   ```
   ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml
   ```
   On this first unlock Firefly is not deployed yet, so the play skips the health wait and
   says so.
5. Re-dispatch the `deploy` workflow (`workflow_dispatch`) for playbook `firefly`.
   Firefly deploys, the importer is skipped with the notice about the token. Then
   re-dispatch it for `tailnet-services`. It still fails on `svc:firefly-importer`,
   because nothing answers on :8081 yet.
6. Open `https://firefly.<tailnet>.ts.net` from a tailnet device and do the first login
   below.
7. Put the token into `vault.yml` locally (it ships with PR 2, so do not commit it into
   PR 1).
8. ⚠ Hand-run the playbook, which now deploys the importer, then re-run the tailnet
   playbook, which goes green:
   ```
   ansible-playbook ansible/playbooks/02_SERVICES/firefly.yml
   ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml
   ```
9. ⚠ After the first healthy deploy, register the node job so the nightly backup covers
   Firefly:
   ```
   ansible-playbook ansible/playbooks/00_OPERATIONAL/sqlite_backup.yml
   ```
   Check that its preflight lists `firefly01`. Running it earlier would register a guest
   with no database yet.

## First login, closing registration, token

1. Open `https://firefly.<tailnet>.ts.net`. The first account you register becomes the
   owner. Use a long password and store it in your password manager.
2. Close registration right away: under Options, Administration, turn single-user mode
   on (menu path to be confirmed at first login, it differs between Firefly versions), then log out and check the login page offers no register link. Firefly is
   single-user in practice; a second account is never needed.
3. Create the token: Options, Profile, OAuth, Personal Access Tokens, Create new token,
   name it `importer`. Copy it once; Firefly does not show it again. It is the value of
   `firefly_importer_access_token`.
4. Firefly's own phone use is view only. Add it to the home screen in Vanadium later; the
   GrapheneOS check belongs to PR 2.

## Enable Banking app and bank linking

The importer reads Sparkasse and Revolut through Enable Banking (PSD2). Scalable has no
bank API access and stays manual.

1. In the Enable Banking control panel, register an application. Use restricted mode, which
   is enough for your own accounts and needs no business verification.
2. Register the redirect URL exactly as
   `https://firefly-importer.<tailnet>.ts.net/eb-callback`. The importer (v2.3.12) builds it
   from its route `eb-connect.callback`; a mismatch fails the bank redirect.
3. Download the application's private key and note the application ID. They become
   `firefly_importer_enable_banking_private_key` and
   `firefly_importer_enable_banking_app_id` in the vault.
4. Open `https://firefly-importer.<tailnet>.ts.net`. nginx asks for basic auth first (user
   `importer`, password `vault_firefly_importer_basic_auth_password`).
5. In the importer, pick the bank, approve the consent (Sparkasse with S-pushTAN, Revolut
   in the app), and let it redirect back. Link each bank once. The consent lasts 90 to 180
   days; see PR 2's runbook for re-consent.
6. Save the import configuration in the importer (the downloadable JSON) as a file in
   `/var/lib/firefly-importer/import-configs/` on `firefly01`, owned by `firefly-importer`.
   The auto-import reads the configurations from that directory.

## S9 spike: unattended import

⚠ irreversible. This is a gate: PR 2 (timer and seed) is briefed only after it succeeds.

1. Do the Enable Banking steps above for both banks.
2. On `firefly01`, run one auto-import by hand as the importer's user:
   ```
   cd /opt/firefly-importer/current
   sudo -u firefly-importer /usr/bin/php8.5 artisan importer:auto-import /var/lib/firefly-importer/import-configs
   ```
   Run it once; the PSD2 limit is four unattended fetches per account and day, and the
   timer will use all four.
3. Check in Firefly that the new Sparkasse and Revolut transactions arrived.
4. Write the result per bank into `openspec/changes/self-hosted-budget-planner/spike-s9.md`:
   what was registered, whether the tailnet redirect worked, the command, the exit code,
   the transaction count.

Stop rule: if the redirect to the tailnet URL fails, or the command-line import does not
run unattended, stop. Do not start PR 2. Go back to Rue; the fallback is the importer's CSV
or CAMT import. A bank missing from Enable Banking's German coverage is reported per bank
and does not by itself stop the other.

## Unlock, lock, reboot

`firefly01` does not start on boot, because the volume is locked after every proxmox1
reboot. Until you unlock it, Firefly and any import are down; nothing else is affected.

- Unlock (opens and mounts the volume, starts the container, waits for `/health`):
  ```
  ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml
  ```
- Lock (graceful shutdown of `firefly01`, then unmount and close):
  ```
  ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml -e firefly_unlock_action=lock
  ```
  A shutdown timeout fails the run and leaves the volume open; nothing is forced.
- Already unlocked: the run changes nothing and starts the container if it is stopped.
  A wrong passphrase fails before the container starts.
- Deploying while locked fails at the mount assert, naming the unlock playbook, so no
  database is ever created on the plaintext rootfs. Unlock first.
- Node fallback, if the workstation is unavailable: see the role README
  (`ansible/roles/proxmox_luks_volume/README.md`).

⚠ Reboot test (Done criterion), when you pick a window: reboot proxmox1, check that
`firefly01` stays stopped, run the unlock playbook, check the data is intact. On the node,
`lsblk -f` shows the volume as `crypto_LUKS`.

## Version bump

Firefly and the importer are pinned: `firefly_version` and `firefly_importer_version` in
`host_vars/firefly01/vars.yml`. Releases come out several times a week, so bumps are
deliberate. Open a PR that changes the pin; the merge deploys it.

- The role checks the published sha256 before unpacking and runs the upstream upgrade
  commands (migrate and cache clears) in the new release before `current` moves.
- A failed smoke check points `current` back at the previous release and restarts php-fpm.
  That restores code only. Firefly's migrations are not guaranteed to be additive, so after
  an upgrade that migrated, the old code may not run on the new schema. The recovery is the
  pre-deploy snapshot: restore it as below. That snapshot reaches the node only with the
  next nightly run, and the restore pulls from the node. Right after a failed bump, run the
  node job by hand first: `systemctl start homelab-sqlite-backup.service` on proxmox1, then
  restore.
- Both apps share one php-fpm. A deploy of one restarts it for both, so a running import
  can fail for a few seconds; the next slot retries.
- Check upstream's release notes for the importer and Firefly versions that belong
  together before bumping one of them.

## Backups and restore

The nightly node job (03:30) pulls Firefly's snapshots, checks them, encrypts them with the
age public key and keeps only `<stem>-<stamp>.db.age` plus a plaintext `.meta` in
`/var/backups/homelab/firefly01/`. The plaintext lives briefly in RAM on the node. Details
and the age key generation are in `docs/backups.md`.

Restore from the workstation (needs `age`, and `sqlite_restore_age_identity` in the vault):

```
ansible-playbook ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml \
  -l firefly01 -e sqlite_restore_snapshot=<name>.db.age
```

The playbook decrypts before it saves a pre-restore snapshot and before it stops anything,
so a wrong key stops the run with the guest untouched. Because the registry unit for
Firefly is `php8.5-fpm.service`, the importer is down too while a restore runs. The volume
must be unlocked.

⚠ S14 restore drill, on the morning after the first `sqlite_backup.yml` run and a night
of the job: check `ls /var/backups/homelab/firefly01/daily/` on proxmox1 shows only
`.db.age` files, restore that snapshot, and look at your data in the UI. Record it in
`verification.md`'s manual checklist.

## Troubleshooting

- **`firefly.yml` fails at the mount assert**: the volume is locked or was never created.
  Run `firefly_unlock.yml` (or `firefly_volume.yml` first on a fresh setup).
- **`pct start` fails for `firefly01`**: same cause; the bind source is missing while the
  volume is closed.
- **`tailnet-services.yml` fails on `svc:firefly-importer`**: the importer is not deployed
  (token missing) or its pool is down.
- **The importer is skipped on every run**: `firefly_importer_access_token` is not in the
  vault; the notice names the variable.
- **Bank redirect fails with a mismatch**: compare the registered redirect URL with
  `https://firefly-importer.<tailnet>.ts.net/eb-callback`, character by character.
- **Sury PHP repository**: the key fingerprint and the licensing terms of the Sury repo are
  not verified (see `ansible/roles/php/README.md`). Check them before relying on it long
  term.
