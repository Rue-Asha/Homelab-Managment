## MODIFIED Requirements

### Requirement: One registry entry per service host drives every backup step

Each service host whose service keeps a SQLite database SHALL declare one inventory variable, `sqlite_backups`, holding its database path(s), systemd unit and owner, and optionally `encrypt` (default `false`) with an `age_recipient` public key, and this variable SHALL be the single source the guest-side role, the node-side role and the restore playbook read. Life-Manager (`life-manager01`), Rues-Arcade (`rues-arcade01`), Rues-Cooking-Hub (`rues-cooking-hub01`), Creative-Archive (`creative-archive01`), Notes-Archive (`notes-archive01`) and Firefly III (`firefly01`, encrypted) SHALL be registered, and `scripts/tests/sqlite-snapshot.sh` SHALL check each of their registry entries. A host without the variable SHALL be ignored by both roles. A host that has the variable but no `lxc_ctid` SHALL make the node playbook fail with a message naming that host.

#### Scenario: Life-Manager and Rues-Arcade are registered
- **WHEN** `host_vars/life-manager01/vars.yml` and `host_vars/rues-arcade01/vars.yml` are read
- **THEN** each defines `sqlite_backups` with unit, owner and the literal database path `/var/lib/life-manager/life-manager.db` resp. `/var/lib/rues-arcade/rues-arcade.db`
- **proof:** unit

#### Scenario: Rues-Cooking-Hub is registered
- **WHEN** `host_vars/rues-cooking-hub01/vars.yml` is read
- **THEN** it defines `sqlite_backups` with unit `rues-cooking-hub.service`, owner `rues-cooking-hub` and the literal database path `/var/lib/rues-cooking-hub/rues-cooking-hub.db`
- **proof:** unit ("Scenario: Rues-Cooking-Hub is registered" in `scripts/tests/sqlite-snapshot.sh`)

#### Scenario: Creative-Archive is registered
- **WHEN** `host_vars/creative-archive01/vars.yml` is read
- **THEN** it defines `sqlite_backups` with unit `creative-archive.service`, owner `creative-archive` and the literal database path `/var/lib/creative-archive/creative-archive.db`; while the file is missing the check fails naming that path
- **proof:** unit ("Scenario: Creative-Archive is registered" in `scripts/tests/sqlite-snapshot.sh`, red before the host_vars file exists)

#### Scenario: Notes-Archive is registered
- **WHEN** `host_vars/notes-archive01/vars.yml` is read
- **THEN** it defines `sqlite_backups` with unit `notes-archive.service`, owner `notes-archive` and the literal database path `/var/lib/notes-archive/notes-archive.db` (the database only, never its `-wal`/`-shm` files); while the file is missing the check fails naming that path
- **proof:** unit ("Scenario: Notes-Archive is registered" in `scripts/tests/sqlite-snapshot.sh`, red before the host_vars file exists)

#### Scenario: Firefly is registered encrypted
- **WHEN** `host_vars/firefly01/vars.yml` is read
- **THEN** it defines `sqlite_backups` with unit `php8.5-fpm.service`, owner `firefly`, the literal database path `/var/lib/firefly/firefly.db`, `healthz_url: http://127.0.0.1/health`, `encrypt: true` and an `age_recipient` starting with `age1`; while the file is missing the check fails naming that path
- **proof:** unit ("Scenario: Firefly is registered encrypted" in `scripts/tests/sqlite-snapshot.sh`, red before the host_vars file exists)

#### Scenario: Guest role skips a host without a registry entry
- **WHEN** `sqlite_snapshot` is applied to a host that has no `sqlite_backups`
- **THEN** no task of the role runs (no package, no script, no snapshot) and the play succeeds
- **proof:** unit

#### Scenario: Node playbook ignores a host without a registry entry
- **WHEN** the node playbook's preflight runs against an inventory where one guest has `sqlite_backups` and another has none
- **THEN** only the registered guest is listed for the nightly job and the preflight succeeds
- **proof:** unit

#### Scenario: Registered host without a container ID
- **WHEN** a host has `sqlite_backups` but no `lxc_ctid` (not an LXC in `proxmox_guest`) and the node playbook runs
- **THEN** the play fails before changing anything, with a message naming that host
- **proof:** unit

#### Scenario: Registered database path without .db suffix
- **WHEN** a host registers a database path that does not end in `.db` and the node playbook runs
- **THEN** the play fails in preflight before anything is installed, with a message naming that host and `.db`
- **proof:** unit

#### Scenario: Role rejects a database path without .db suffix
- **WHEN** `sqlite_snapshot` is applied to a host whose registered database path does not end in `.db`
- **THEN** the role fails before any snapshot is taken, with a message naming the path
- **proof:** unit

#### Scenario: Encrypted entries reach the node config with their recipient
- **WHEN** the node playbook's preflight runs with one guest registered `encrypt: true` with `age_recipient: age1fixture` and one plain guest
- **THEN** the rendered config has `GUEST=<host> <ctid> encrypt=age1fixture` for the first and `GUEST=<host> <ctid>` for the second, and `age` is in the node role's package list
- **proof:** unit ("Scenario: Encrypted entries reach the node config with their recipient" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: The Firefly playbook runs the snapshot role before its service roles
- **WHEN** `02_SERVICES/firefly.yml` is read
- **THEN** it lists `sqlite_snapshot` before `firefly` and `firefly_importer`; while the playbook is missing the check fails naming it
- **proof:** unit ("Scenario: The Firefly playbook runs the snapshot role before its service roles" in `scripts/tests/sqlite-snapshot.sh`, red before the playbook exists)

## ADDED Requirements

### Requirement: Encrypted entries keep only ciphertext on the node

For a guest registered with `encrypt: true`, the node job SHALL, for every snapshot kind (daily, pre-deploy, pre-restore), pull the snapshot into a temporary location, run `PRAGMA integrity_check`, then encrypt it with `age` to the entry's recipient and keep only `<stem>-<stamp>.db.age` with its `.meta` under `/var/backups/homelab/<host>/<kind>/`; the plaintext temp file SHALL be removed whether the run succeeds or fails. When encryption fails, the snapshot SHALL be discarded and the guest reported `FAILED (<reason>)`. When the config marks a guest encrypted but gives no recipient, only that guest SHALL fail. A guest registered without `encrypt` SHALL be handled exactly as before. Rotation, the pre-deploy "already held" check, the `-corrupt` marking and `locate` SHALL treat `.db.age` names like `.db` names.

#### Scenario: An encrypted daily snapshot is stored as ciphertext only
- **WHEN** `homelab-sqlite-backup run` collects a guest configured `encrypt=<recipient>` whose snapshot passes the integrity check
- **THEN** `daily/` holds `<stem>-<stamp>.db.age` and `<stem>-<stamp>.meta`, no `.db` or temp file under that name remains anywhere under `/var/backups/homelab/`, the stub `age` was called with `-r <recipient>`, and stderr has `<host>: ok`
- **proof:** unit ("Scenario: An encrypted daily snapshot is stored as ciphertext only" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: A failed encryption discards the snapshot
- **WHEN** the stub `age` exits non-zero for an encrypted guest
- **THEN** no `.db`, `.db.age` or `.meta` of that snapshot is kept, no plaintext temp file remains, the guest is logged `FAILED (<reason naming age>)` and the run exits non-zero while the other guests are still collected
- **proof:** unit ("Scenario: A failed encryption discards the snapshot" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: A mixed registry handles each guest by its flag
- **WHEN** the run collects one encrypted and one plain guest
- **THEN** the encrypted guest's dirs hold only `.db.age` + `.meta`, the plain guest's hold `.db` + `.meta` as before, and both are logged `ok`
- **proof:** unit ("Scenario: A mixed registry handles each guest by its flag" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: A missing recipient fails only that guest
- **WHEN** the config has `GUEST=<host> <ctid> encrypt=` with an empty recipient next to a plain guest
- **THEN** that guest is logged `FAILED (no age recipient)` without any `pct` call for it, the plain guest is collected, and the run exits non-zero
- **proof:** unit ("Scenario: A missing recipient fails only that guest" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Encrypted pre-deploy snapshots are copied once
- **WHEN** an encrypted guest lists three pre-deploy snapshots and the node holds one of them as `.db.age` and another as `-corrupt.db.age`
- **THEN** only the third is pulled, encrypted and stored as `.db.age`
- **proof:** unit ("Scenario: Encrypted pre-deploy snapshots are copied once" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: A corrupt encrypted pre-deploy snapshot is kept marked
- **WHEN** a pre-deploy snapshot of an encrypted guest fails the integrity check
- **THEN** it is kept as `<stem>-<stamp>-corrupt.db.age` with its `.meta`, with a warning, and no plaintext remains
- **proof:** unit ("Scenario: A corrupt encrypted pre-deploy snapshot is kept marked" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Rotation counts encrypted snapshots
- **WHEN** a successful run adds an encrypted daily snapshot while 14 `.db.age` already exist for that database, next to corrupt-marked files
- **THEN** the oldest `.db.age` and its `.meta` are deleted, 14 remain, and the corrupt-marked files are untouched
- **proof:** unit ("Scenario: Rotation counts encrypted snapshots" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Locate finds and lists encrypted snapshots
- **WHEN** `homelab-sqlite-backup locate <host> <name>.db.age` and `locate <host> daily/<name>.db.age` are called for an existing snapshot, and `locate <host> <name>.db` for the same stamp
- **THEN** the first two print the absolute path and the `.meta` and exit 0; the third prints `not found` and lists the available `<kind>/<name>.db.age` entries
- **proof:** unit ("Scenario: Locate finds and lists encrypted snapshots" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: An encrypted pre-restore snapshot is stored as ciphertext
- **WHEN** `homelab-sqlite-backup pre-restore <host> <ctid>` runs for an encrypted guest
- **THEN** `pre-restore/` holds the new `.db.age` + `.meta`, its name is printed on stdout, and no plaintext remains
- **proof:** unit ("Scenario: An encrypted pre-restore snapshot is stored as ciphertext" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Only ciphertext is on the node for Firefly
- **WHEN** `ls /var/backups/homelab/firefly01/daily/` runs on proxmox1 after a nightly run
- **THEN** it lists only `firefly-<stamp>.db.age` and `firefly-<stamp>.meta` files
- **proof:** manual (post-merge; needs proxmox1, Done criterion)

### Requirement: An encrypted snapshot is restored without plaintext on the node

For a host registered with `encrypt: true`, `sqlite_restore.yml` SHALL accept `<name>.db.age` (or `<kind>/<name>.db.age`), fetch the ciphertext from the node to the workstation, check that `age` is available there and that `sqlite_restore_age_identity` is defined, decrypt it locally with that identity, and only then save the pre-restore snapshot and stop the unit; it SHALL copy the decrypted file straight to the guest's database path, never through the node, and SHALL remove the local identity file and plaintext in every outcome. A missing or wrong key, or a missing `age`, SHALL fail the run before the unit is stopped. Restores of plain snapshots SHALL work as before.

#### Scenario: Missing key fails before the unit stops
- **WHEN** the restore runs for an encrypted host without `sqlite_restore_age_identity`
- **THEN** it fails naming `sqlite_restore_age_identity` and `host_vars/<host>/vault.yml`, before the pre-restore call and before "Stop the service"
- **proof:** unit ("Scenario: Missing key fails before the unit stops" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Wrong key fails before the unit stops
- **WHEN** the stub `age -d` exits non-zero for the fetched ciphertext
- **THEN** the run fails before the pre-restore call and before "Stop the service", and no identity file or plaintext remains in the local temp dir
- **proof:** unit ("Scenario: Wrong key fails before the unit stops" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Decrypted snapshot goes to the guest, not through the node
- **WHEN** the restore runs for an encrypted host with a working stub `age`
- **THEN** no `pct push` is called, the decrypted file is copied to the guest's registered database path with the registry's owner and mode, the local plaintext and identity file are removed, and the unit is started and health-checked as for plain restores
- **proof:** unit ("Scenario: Decrypted snapshot goes to the guest, not through the node" in `scripts/tests/sqlite-backup.sh`)

#### Scenario: Plain restores are unchanged
- **WHEN** the existing restore scenarios run for a plain host
- **THEN** they pass unchanged, with `pct push` from the node as before
- **proof:** unit ("Scenario: Plain restores are unchanged" in `scripts/tests/sqlite-backup.sh`; the other restore scenarios there stay green)

#### Scenario: The restore drill brings Firefly's data back
- **WHEN** Rue restores last night's encrypted Firefly snapshot onto `firefly01` with `sqlite_restore.yml`
- **THEN** the run ends healthy and the data of that night is visible in Firefly's UI
- **proof:** manual (⚠ live restore drill with Rue's go, after PR 1 is deployed; Done criterion)

### Requirement: The Firefly database joins the nightly backup encrypted

After the first healthy Firefly deploy and a manual `00_OPERATIONAL/sqlite_backup.yml` run, the nightly node job SHALL collect `firefly01`'s database encrypted. `docs/backups.md` SHALL name Firefly III among the backed-up apps, describe the `encrypt` flag and `age_recipient`, where the private key lives, the encrypted restore, and that losing the private key makes the encrypted backups unreadable.

#### Scenario: docs/backups.md covers Firefly and encryption
- **WHEN** `docs/backups.md` is read
- **THEN** the intro names Firefly III, an encryption section names `encrypt`, `age_recipient`, `sqlite_restore_age_identity`, the `.db.age` names and the key-loss consequence, and the onboarding steps mention the flag
- **proof:** manual (doc review at Gate 2)

#### Scenario: The Firefly database joins the nightly backup
- **WHEN** after the first healthy deploy Rue runs `scripts/fetch-inventory.sh` and `00_OPERATIONAL/sqlite_backup.yml`
- **THEN** the next nightly run logs `firefly01: ok` and `daily/` holds a `firefly-<stamp>.db.age` with its `.meta`
- **proof:** manual (post-merge; needs proxmox1 and the live guest)
