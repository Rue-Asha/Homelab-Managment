verified-at: 0b53251
## Proof
proof-full: reused 30e2709a7fa2-b330c4404fb1 · exit 0
PASS: nginx-reload fixtures
PASS: app-https fixtures
PASS: check-runner-instances fixtures
PASS: github-settings fixtures
PASS: ci-workflow fixtures
PASS: proof-branch fixtures
PASS: php fixtures
PASS: nginx-fastcgi fixtures
PASS: firefly fixtures
PASS: firefly-importer fixtures
PASS: luks-volume fixtures
PASS: firefly-host fixtures
PASS: firefly-playbook fixtures
PASS: firefly-import-timer fixtures
PASS: firefly-seed fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 52 sensor(s), 0 failed
## Coverage
| Scenario | proof | Evidence |
|---|---|---|
| The seven services render with their LAN targets | unit ("Scenario: The seven services render with their LAN targets" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: The seven services render with their LAN targets` |
| An entry without a port keeps the default target port | unit ("Scenario: An entry without a port keeps the default target port" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: An entry without a port keeps the default target port` |
| The role follows the repo's role conventions | unit ("Scenario: The role follows the repo's role conventions" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: The role follows the repo's role conventions` |
| All configured services present passes the check | unit ("Scenario: All configured services present passes the check" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: All configured services present passes the check` |
| A service missing after apply fails the play | unit ("Scenario: A service missing after apply fails the play" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: A service missing after apply fails the play` |
| Verify fails when a service is not in HTTPS mode | unit ("Scenario: Verify fails when a service is not in HTTPS mode" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: Verify fails when a service is not in HTTPS mode` |
| Every service's backend answers its health check | unit ("Scenario: Every service's backend answers its health check" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: Every service's backend answers its health check` |
| A service with its own health path is probed there | unit ("Scenario: A service with its own health path is probed there" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: A service with its own health path is probed there` |
| A backend that does not answer /healthz fails the play | unit ("Scenario: A backend that does not answer /healthz fails the play" in `scripts/tests/tailnet-services.sh`) | `[tests] PASS: Scenario: A backend that does not answer /healthz fails the play` |
| The merge's deploy run is green on tailscale01 | manual (post-merge; needs the live runner and node, Done criterion) | manual |
| Existing proxy hosts render byte-identical | unit ("Scenario: Existing proxy hosts render byte-identical" in `scripts/tests/nginx-fastcgi.sh`) | `[tests] PASS: Scenario: Existing proxy hosts render byte-identical` |
| A fastcgi site renders with lockdown and php-fpm | unit ("Scenario: A fastcgi site renders with lockdown and php-fpm" in `scripts/tests/nginx-fastcgi.sh`) | `[tests] PASS: Scenario: A fastcgi site renders with lockdown and php-fpm` |
| Only the trusted proxy can make PHP see https | unit ("Scenario: Only the trusted proxy can make PHP see https" in `scripts/tests/nginx-fastcgi.sh`) | `[tests] PASS: Scenario: Only the trusted proxy can make PHP see https` |
| Basic auth covers every path but the exempt ones | unit ("Scenario: Basic auth covers every path but the exempt ones" in `scripts/tests/nginx-fastcgi.sh`) | `[tests] PASS: Scenario: Basic auth covers every path but the exempt ones` |
| Both modes on one host fail | unit ("Scenario: Both modes on one host fail" in `scripts/tests/nginx-fastcgi.sh`) | `[tests] PASS: Scenario: Both modes on one host fail` |
| Both names open over HTTPS without a warning | manual (post-merge; real devices and browsers) | manual |
| PHP and artifact answers are recorded | manual (document review; recorded 2026-12-20) | manual |
| The proxmox1 storage check is recorded | manual (⚠ read-only SSH to proxmox1 with Rue's go; document review before U4 and U9 are briefed) | manual |
| Storage that cannot hold the volume stops the change | manual (decided at the spike) | manual |
| The role installs FPM and every needed extension from the pinned repo | unit ("Scenario: The role installs FPM and every needed extension from the pinned repo" in `scripts/tests/php.sh`) | `[tests] PASS: Scenario: The role installs FPM and every needed extension from the pinned repo` |
| The php role follows the repo's role conventions | unit ("Scenario: The php role follows the repo's role conventions" in `scripts/tests/php.sh`) | `[tests] PASS: Scenario: The php role follows the repo's role conventions` |
| Key rotation is documented | manual (doc review at Gate 2; a comment) | manual |
| A re-run changes nothing | manual (post-merge; needs the live guest) | manual |
| A tarball whose hash does not match fails before unpack | unit ("Scenario: A tarball whose hash does not match fails before unpack" in `scripts/tests/firefly.sh`) | `[tests] PASS: Scenario: A tarball whose hash does not match fails before unpack` |
| A matching tarball is unpacked into a timestamped release | unit ("Scenario: A matching tarball is unpacked into a timestamped release" in `scripts/tests/firefly.sh`) | `[tests] PASS: Scenario: A matching tarball is unpacked into a timestamped release` |
| The same version re-run downloads and restarts nothing | unit ("Scenario: The same version re-run downloads and restarts nothing" in `scripts/tests/firefly.sh`) | `[tests] PASS: Scenario: The same version re-run downloads and restarts nothing` |
| First run creates and migrates an empty database | unit ("Scenario: First run creates and migrates an empty database" in `scripts/tests/firefly.sh`, fixture run with a stubbed `php_bin`); manual (first live deploy) | `[tests] PASS: Scenario: First run creates and migrates an empty database` |
| Data and secrets live outside the release | unit ("Scenario: Data and secrets live outside the release" in `scripts/tests/firefly.sh`) | `[tests] PASS: Scenario: Data and secrets live outside the release` |
| Firefly runs in its own php-fpm pool | unit ("Scenario: Firefly runs in its own php-fpm pool" in `scripts/tests/firefly.sh`) | `[tests] PASS: Scenario: Firefly runs in its own php-fpm pool` |
| A missing token skips the importer with a notice | unit ("Scenario: A missing token skips the importer with a notice" in `scripts/tests/firefly-playbook.sh`, roles stubbed down to their entry points) | `[tests] PASS: Scenario: A missing token skips the importer with a notice` |
| A missing importer password fails before any role | unit ("Scenario: A missing importer password fails before any role" in `scripts/tests/firefly-playbook.sh`) | `[tests] PASS: Scenario: A missing importer password fails before any role` |
| The next run with a vaulted token deploys the importer | unit ("Scenario: The next run with a vaulted token deploys the importer" in `scripts/tests/firefly-playbook.sh`); manual (the hand run after vaulting the token in the first rollout) | `[tests] PASS: Scenario: The next run with a vaulted token deploys the importer` |
| A missing Enable Banking key fails naming the variable | unit ("Scenario: A missing Enable Banking key fails naming the variable" in `scripts/tests/firefly-importer.sh`) | `[tests] PASS: Scenario: A missing Enable Banking key fails naming the variable` |
| The importer env carries token, Enable Banking keys and the import dir | unit ("Scenario: The importer env carries token, Enable Banking keys and the import dir" in `scripts/tests/firefly-importer.sh`) | `[tests] PASS: Scenario: The importer env carries token, Enable Banking keys and the import dir` |
| The importer has its own pin, release dir and state dir | unit ("Scenario: The importer has its own pin, release dir and state dir" in `scripts/tests/firefly-importer.sh`) | `[tests] PASS: Scenario: The importer has its own pin, release dir and state dir` |
| An importer tarball whose hash does not match fails before unpack | unit ("Scenario: An importer tarball whose hash does not match fails before unpack" in `scripts/tests/firefly-importer.sh`) | `[tests] PASS: Scenario: An importer tarball whose hash does not match fails before unpack` |
| A failed Firefly check points current back | unit ("Scenario: A failed Firefly check points current back" in `scripts/tests/firefly.sh`, fixture run with a local HTTP stub and a stubbed restart) | `[tests] PASS: Scenario: A failed Firefly check points current back` |
| A failed importer check points its own current back | unit ("Scenario: A failed importer check points its own current back" in `scripts/tests/firefly-importer.sh`) | `[tests] PASS: Scenario: A failed importer check points its own current back` |
| First deploy without a previous release fails without rollback | unit ("Scenario: First deploy without a previous release fails without rollback" in `scripts/tests/firefly.sh`) | `[tests] PASS: Scenario: First deploy without a previous release fails without rollback` |
| Recovery after a non-additive migration is documented | manual (doc review at Gate 2) | manual |
| A LAN client gets 403 on both ports | unit ("Scenario: A LAN client gets 403 on both ports" in `scripts/tests/app-https.sh`) | `[tests] PASS: Scenario: A LAN client gets 403 on both ports` |
| The importer without credentials gets 401 | unit ("Scenario: The importer without credentials gets 401" in `scripts/tests/app-https.sh`); manual (post-merge `curl` from a tailnet device answers 401 without and 200 with credentials) | `[tests] PASS: Scenario: The importer without credentials gets 401` |
| The importer vhost waits as long as its pool allows | unit ("Scenario: The importer vhost waits as long as its pool allows" in `scripts/tests/app-https.sh`) | `[tests] PASS: Scenario: The importer vhost waits as long as its pool allows` |
| Each vhost answers to its own ts.net name only | unit ("Scenario: Each vhost answers to its own ts.net name only" in `scripts/tests/app-https.sh`) | `[tests] PASS: Scenario: Each vhost answers to its own ts.net name only` |
| Firefly opens on the phone over HTTPS | manual (post-merge; real device, Done criterion) | manual |
| The mount entries bind the three dirs without optional | unit ("Scenario: The mount entries bind the three dirs without optional" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: The mount entries bind the three dirs without optional` |
| A deploy without the volume fails before any role | unit ("Scenario: A deploy without the volume fails before any role" in `scripts/tests/firefly-playbook.sh`) | `[tests] PASS: Scenario: A deploy without the volume fails before any role` |
| Every data path is below a bind target | unit ("Scenario: Every data path is below a bind target" in `scripts/tests/firefly-playbook.sh`) | `[tests] PASS: Scenario: Every data path is below a bind target` |
| A locked volume keeps the container from starting | manual (post-merge; needs proxmox1) | manual |
| A fresh volume is created and formatted once | unit ("Scenario: A fresh volume is created and formatted once" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: A fresh volume is created and formatted once` |
| Re-run on an existing LUKS volume changes nothing | unit ("Scenario: Re-run on an existing LUKS volume changes nothing" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: Re-run on an existing LUKS volume changes nothing` |
| An existing LV that is not LUKS fails with nothing written | unit ("Scenario: An existing LV that is not LUKS fails with nothing written" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: An existing LV that is not LUKS fails with nothing written` |
| A wrong passphrase fails without touching data | unit ("Scenario: A wrong passphrase fails without touching data" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: A wrong passphrase fails without touching data` |
| A wrong passphrase on an already open volume fails without touching data | unit ("Scenario: A wrong passphrase on an already open volume fails without touching data" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: A wrong passphrase on an already open volume fails without touching data` |
| The passphrase never reaches a log | unit ("Scenario: The passphrase never reaches a log" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: The passphrase never reaches a log` |
| The volume shows as LUKS on the node | manual (⚠ irreversible LUKS format on proxmox1 with Rue's go; Done criterion) | manual |
| Unlock opens, mounts and starts | unit ("Scenario: Unlock opens, mounts and starts" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: Unlock opens, mounts and starts` |
| Already unlocked is a no-op that still starts the container | unit ("Scenario: Already unlocked is a no-op that still starts the container" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: Already unlocked is a no-op that still starts the container` |
| A wrong passphrase leaves the container stopped | unit ("Scenario: A wrong passphrase leaves the container stopped" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: A wrong passphrase leaves the container stopped` |
| Lock stops gracefully, unmounts and closes | unit ("Scenario: Lock stops gracefully, unmounts and closes" in `scripts/tests/luks-volume.sh`) | `[tests] PASS: Scenario: Lock stops gracefully, unmounts and closes` |
| A reboot cycle brings the data back | manual (⚠ live node reboot with Rue's go; Done criterion) | manual |
| Both banks link and import unattended | manual (⚠ live, Enable Banking registration and bank consent by Rue) | manual |
| A bank missing from the coverage is reported | manual (decided at the spike) | manual |
| The timer fires at the four slots and catches up once | unit ("Scenario: The timer fires at the four slots and catches up once" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| The import runs as the importer user and logs to the journal | unit ("Scenario: The import runs as the importer user and logs to the journal" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| A failed import fails the unit with the cause in the journal | unit ("Scenario: A failed import fails the unit with the cause in the journal" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| Overlapping runs are prevented | unit ("Scenario: Overlapping runs are prevented" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| Without a token the import timer is not installed | unit ("Scenario: Without a token the import timer is not installed" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| Transactions arrive without a manual step | manual (post-merge; live banks, Done criterion) | manual |
| The cron timer runs daily and catches up once | unit ("Scenario: The cron timer runs daily and catches up once" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| The cron runs as the Firefly user and logs to the journal | unit ("Scenario: The cron runs as the Firefly user and logs to the journal" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| The cron role does not depend on the token | unit ("Scenario: The cron role does not depend on the token" in `scripts/tests/firefly-import-timer.sh`) | ✗ gap |
| Recurring transactions are created by the cron | manual (post-merge; needs the live app) | manual |
| An empty Firefly gets the full starter set | unit ("Scenario: An empty Firefly gets the full starter set" in `scripts/tests/firefly-seed.sh`) | ✗ gap |
| Existing names are left alone | unit ("Scenario: Existing names are left alone" in `scripts/tests/firefly-seed.sh`) | ✗ gap |
| A re-run with the marker creates nothing | unit ("Scenario: A re-run with the marker creates nothing" in `scripts/tests/firefly-seed.sh`) | ✗ gap |
| A failed API call writes no marker | unit ("Scenario: A failed API call writes no marker" in `scripts/tests/firefly-seed.sh`) | ✗ gap |
| The PR 1 runbook is complete | manual (doc review at Gate 2 of PR 1) | manual |
| The PR 2 runbook is complete | manual (doc review at Gate 2 of PR 2) | manual |
| Life-Manager and Rues-Arcade are registered | unit | `[tests] PASS: Scenario: Life-Manager and Rues-Arcade are registered` |
| Rues-Cooking-Hub is registered | unit ("Scenario: Rues-Cooking-Hub is registered" in `scripts/tests/sqlite-snapshot.sh`) | `[tests] PASS: Scenario: Rues-Cooking-Hub is registered` |
| Creative-Archive is registered | unit ("Scenario: Creative-Archive is registered" in `scripts/tests/sqlite-snapshot.sh`, red before the host_vars file exists) | `[tests] PASS: Scenario: Creative-Archive is registered` |
| Notes-Archive is registered | unit ("Scenario: Notes-Archive is registered" in `scripts/tests/sqlite-snapshot.sh`, red before the host_vars file exists) | `[tests] PASS: Scenario: Notes-Archive is registered` |
| Firefly is registered encrypted | unit ("Scenario: Firefly is registered encrypted" in `scripts/tests/sqlite-snapshot.sh`, red before the host_vars file exists) | `[tests] PASS: Scenario: Firefly is registered encrypted` |
| Guest role skips a host without a registry entry | unit | `[tests] PASS: Scenario: Guest role skips a host without a registry entry` |
| Node playbook ignores a host without a registry entry | unit | `[tests] PASS: Scenario: Node playbook ignores a host without a registry entry` |
| Registered host without a container ID | unit | `[tests] PASS: Scenario: Registered host without a container ID` |
| Registered database path without .db suffix | unit | `[tests] PASS: Scenario: Registered database path without .db suffix` |
| Role rejects a database path without .db suffix | unit | `[tests] PASS: Scenario: Role rejects a database path without .db suffix` |
| Encrypted entries reach the node config with their recipient | unit ("Scenario: Encrypted entries reach the node config with their recipient" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Encrypted entries reach the node config with their recipient` |
| The Firefly playbook runs the snapshot role before its service roles | unit ("Scenario: The Firefly playbook runs the snapshot role before its service roles" in `scripts/tests/sqlite-snapshot.sh`, red before the playbook exists) | `[tests] PASS: Scenario: The Firefly playbook runs the snapshot role before its service roles` |
| An encrypted daily snapshot is stored as ciphertext only | unit ("Scenario: An encrypted daily snapshot is stored as ciphertext only" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: An encrypted daily snapshot is stored as ciphertext only` |
| A failed encryption discards the snapshot | unit ("Scenario: A failed encryption discards the snapshot" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: A failed encryption discards the snapshot` |
| A mixed registry handles each guest by its flag | unit ("Scenario: A mixed registry handles each guest by its flag" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: A mixed registry handles each guest by its flag` |
| A missing recipient fails only that guest | unit ("Scenario: A missing recipient fails only that guest" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: A missing recipient fails only that guest` |
| Encrypted pre-deploy snapshots are copied once | unit ("Scenario: Encrypted pre-deploy snapshots are copied once" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Encrypted pre-deploy snapshots are copied once` |
| A corrupt encrypted pre-deploy snapshot is kept marked | unit ("Scenario: A corrupt encrypted pre-deploy snapshot is kept marked" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: A corrupt encrypted pre-deploy snapshot is kept marked` |
| Rotation counts encrypted snapshots | unit ("Scenario: Rotation counts encrypted snapshots" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Rotation counts encrypted snapshots` |
| Locate finds and lists encrypted snapshots | unit ("Scenario: Locate finds and lists encrypted snapshots" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Locate finds and lists encrypted snapshots` |
| An encrypted pre-restore snapshot is stored as ciphertext | unit ("Scenario: An encrypted pre-restore snapshot is stored as ciphertext" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: An encrypted pre-restore snapshot is stored as ciphertext` |
| Only ciphertext is on the node for Firefly | manual (post-merge; needs proxmox1, Done criterion) | manual |
| Missing key fails before the unit stops | unit ("Scenario: Missing key fails before the unit stops" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Missing key fails before the unit stops` |
| Wrong key fails before the unit stops | unit ("Scenario: Wrong key fails before the unit stops" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Wrong key fails before the unit stops` |
| Decrypted snapshot goes to the guest, not through the node | unit ("Scenario: Decrypted snapshot goes to the guest, not through the node" in `scripts/tests/sqlite-backup.sh`) | `[tests] PASS: Scenario: Decrypted snapshot goes to the guest, not through the node` |
| Plain restores are unchanged | unit ("Scenario: Plain restores are unchanged" in `scripts/tests/sqlite-backup.sh`; the other restore scenarios there stay green) | `[tests] PASS: Scenario: Plain restores are unchanged` |
| The restore drill brings Firefly's data back | manual (⚠ live restore drill with Rue's go, after PR 1 is deployed; Done criterion) | manual |
| docs/backups.md covers Firefly and encryption | manual (doc review at Gate 2) | manual |
| The Firefly database joins the nightly backup | manual (post-merge; needs proxmox1 and the live guest) | manual |
| firefly01 is declared not to start on boot | unit ("Scenario: firefly01 is declared not to start on boot" in `scripts/tests/firefly-host.sh`) | `[tests] PASS: Scenario: firefly01 is declared not to start on boot` |
| Other hosts keep starting on boot | unit ("Scenario: Other hosts keep starting on boot" in `scripts/tests/firefly-host.sh`); manual (the merge's plan shows a create for `firefly01` and no change for other hosts) | `[tests] PASS: Scenario: Other hosts keep starting on boot` |
| firefly01 does not collide with another host | unit ("Scenario: firefly01 does not collide with another host" in `scripts/tests/firefly-host.sh`; the "Regression: arcade shares IP with check container" sensor runs the same check) | `[tests] PASS: Scenario: firefly01 does not collide with another host` |
| A node reboot leaves firefly01 stopped | manual (⚠ live node reboot with Rue's go; Done criterion) | manual |
## Manual
- [ ] The merge's deploy run is green on tailscale01 — post-merge; needs the live runner and node, Done criterion
- [ ] Both names open over HTTPS without a warning — post-merge; real devices and browsers
- [ ] PHP and artifact answers are recorded — document review; recorded 2026-12-20
- [ ] The proxmox1 storage check is recorded — ⚠ read-only SSH to proxmox1 with Rue's go; document review before U4 and U9 are briefed
- [ ] Storage that cannot hold the volume stops the change — decided at the spike
- [ ] Key rotation is documented — doc review at Gate 2; a comment
- [ ] A re-run changes nothing — post-merge; needs the live guest
- [ ] Recovery after a non-additive migration is documented — doc review at Gate 2
- [ ] Firefly opens on the phone over HTTPS — post-merge; real device, Done criterion
- [ ] A locked volume keeps the container from starting — post-merge; needs proxmox1
- [ ] The volume shows as LUKS on the node — ⚠ irreversible LUKS format on proxmox1 with Rue's go; Done criterion
- [ ] A reboot cycle brings the data back — ⚠ live node reboot with Rue's go; Done criterion
- [ ] Both banks link and import unattended — ⚠ live, Enable Banking registration and bank consent by Rue
- [ ] A bank missing from the coverage is reported — decided at the spike
- [ ] Transactions arrive without a manual step — post-merge; live banks, Done criterion
- [ ] Recurring transactions are created by the cron — post-merge; needs the live app
- [ ] The PR 1 runbook is complete — doc review at Gate 2 of PR 1
- [ ] The PR 2 runbook is complete — doc review at Gate 2 of PR 2
- [ ] Only ciphertext is on the node for Firefly — post-merge; needs proxmox1, Done criterion
- [ ] The restore drill brings Firefly's data back — ⚠ live restore drill with Rue's go, after PR 1 is deployed; Done criterion
- [ ] docs/backups.md covers Firefly and encryption — doc review at Gate 2
- [ ] The Firefly database joins the nightly backup — post-merge; needs proxmox1 and the live guest
- [ ] A node reboot leaves firefly01 stopped — ⚠ live node reboot with Rue's go; Done criterion
## Diffstat
 AGENTS.md                                          |   4 +-
 README.md                                          |   4 +
 ansible/inventory/host_vars/firefly01/vars.yml     |  56 ++
 ansible/inventory/host_vars/firefly01/vault.yml    |  42 ++
 ansible/inventory/host_vars/tailscale01/vars.yml   |   5 +-
 .../playbooks/00_OPERATIONAL/firefly_unlock.yml    | 137 +++++
 .../playbooks/00_OPERATIONAL/firefly_volume.yml    |  18 +
 .../playbooks/00_OPERATIONAL/sqlite_restore.yml    | 243 +++++---
 ansible/playbooks/02_SERVICES/firefly.yml          |  42 ++
 ansible/roles/firefly/README.md                    |  70 +++
 ansible/roles/firefly/defaults/main.yml            |  70 +++
 ansible/roles/firefly/handlers/main.yml            |   8 +
 ansible/roles/firefly/meta/main.yml                |  22 +
 ansible/roles/firefly/tasks/config.yml             |  30 +
 ansible/roles/firefly/tasks/directories.yml        |  38 ++
 ansible/roles/firefly/tasks/fetch.yml              |  80 +++
 ansible/roles/firefly/tasks/main.yml               |  31 +
 ansible/roles/firefly/tasks/prune.yml              |  23 +
 ansible/roles/firefly/tasks/release.yml            |  70 +++
 ansible/roles/firefly/tasks/service.yml            |   9 +
 ansible/roles/firefly/tasks/user.yml               |  17 +
 ansible/roles/firefly/tasks/verify.yml             |  52 ++
 ansible/roles/firefly/templates/env.j2             |  19 +
 ansible/roles/firefly/templates/pool.conf.j2       |  12 +
 ansible/roles/firefly_importer/README.md           |  91 +++
 ansible/roles/firefly_importer/defaults/main.yml   |  64 ++
 ansible/roles/firefly_importer/handlers/main.yml   |   7 +
 ansible/roles/firefly_importer/meta/main.yml       |  20 +
 ansible/roles/firefly_importer/tasks/config.yml    |  20 +
 .../roles/firefly_importer/tasks/directories.yml   |  43 ++
 ansible/roles/firefly_importer/tasks/fetch.yml     |  75 +++
 ansible/roles/firefly_importer/tasks/main.yml      |  34 ++
 ansible/roles/firefly_importer/tasks/preflight.yml |  13 +
 ansible/roles/firefly_importer/tasks/prune.yml     |  23 +
 ansible/roles/firefly_importer/tasks/release.yml   |  45 ++
 ansible/roles/firefly_importer/tasks/service.yml   |   9 +
 ansible/roles/firefly_importer/tasks/user.yml      |  17 +
 ansible/roles/firefly_importer/tasks/verify.yml    |  48 ++
 ansible/roles/firefly_importer/templates/env.j2    |  16 +
 .../roles/firefly_importer/templates/pool.conf.j2  |  12 +
 ansible/roles/nginx/README.md                      |  31 +
 ansible/roles/nginx/defaults/main.yml              |   8 +
 ansible/roles/nginx/tasks/configure.yml            |  49 ++
 .../roles/nginx/templates/fastcgi_sites.conf.j2    |  91 +++
 ansible/roles/php/README.md                        |  60 ++
 ansible/roles/php/defaults/main.yml                |  29 +
 ansible/roles/php/handlers/main.yml                |   5 +
 ansible/roles/php/meta/main.yml                    |  18 +
 ansible/roles/php/tasks/install.yml                |   7 +
 ansible/roles/php/tasks/main.yml                   |  13 +
 ansible/roles/php/tasks/repository.yml             |  35 ++
 ansible/roles/php/tasks/service.yml                |   7 +
 ansible/roles/proxmox_luks_volume/README.md        |  70 +++
 .../roles/proxmox_luks_volume/defaults/main.yml    |  25 +
 .../proxmox_luks_volume/files/homelab-luks-volume  | 158 +++++
 .../roles/proxmox_luks_volume/handlers/main.yml    |  18 +
 ansible/roles/proxmox_luks_volume/meta/main.yml    |  21 +
 .../roles/proxmox_luks_volume/tasks/configure.yml  |  11 +
 .../roles/proxmox_luks_volume/tasks/install.yml    |  11 +
 ansible/roles/proxmox_luks_volume/tasks/main.yml   |  17 +
 .../proxmox_luks_volume/tasks/mount_entries.yml    |  18 +
 .../roles/proxmox_luks_volume/tasks/preflight.yml  |  33 +
 ansible/roles/proxmox_luks_volume/tasks/volume.yml |  28 +
 ansible/roles/sqlite_backup/README.md              |  20 +-
 ansible/roles/sqlite_backup/defaults/main.yml      |   4 +
 .../sqlite_backup/files/homelab-sqlite-backup      | 124 +++-
 ansible/roles/sqlite_backup/tasks/install.yml      |   6 +-
 ansible/roles/sqlite_backup/tasks/preflight.yml    |  16 +-
 .../templates/homelab-sqlite-backup.conf.j2        |   1 +
 ansible/roles/tailscale_services/README.md         |  10 +-
 ansible/roles/tailscale_services/defaults/main.yml |   8 +-
 ansible/roles/tailscale_services/tasks/verify.yml  |   4 +-
 .../templates/serve_plan.json.j2                   |   4 +-
 docs/backups.md                                    |  68 ++-
 docs/firefly.md                                    | 273 +++++++++
 docs/tailscale-https.md                            |  26 +-
 docs/terraform-ansible-split.md                    |  11 +
 .../self-hosted-budget-planner/.openspec.yaml      |   2 +
 .../changes/self-hosted-budget-planner/design.md   | 129 ++++
 .../changes/self-hosted-budget-planner/flow.yaml   |  19 +
 .../changes/self-hosted-budget-planner/proposal.md |  56 ++
 .../changes/self-hosted-budget-planner/scope.md    | 126 ++++
 .../specs/app-https/spec.md                        |  99 +++
 .../specs/firefly/spec.md                          | 372 ++++++++++++
 .../specs/sqlite-backups/spec.md                   | 164 +++++
 .../specs/terraform-provisioning/spec.md           |  25 +
 .../changes/self-hosted-budget-planner/spike-s1.md |  40 ++
 .../changes/self-hosted-budget-planner/tasks.md    | 140 +++++
 .../self-hosted-budget-planner/verification.md     | 303 ++++++++++
 scripts/proof.sh                                   |  86 ++-
 scripts/tests/app-https.sh                         | 129 ++++
 scripts/tests/firefly-host.sh                      |  71 +++
 scripts/tests/firefly-import-timer.sh              |  27 +
 scripts/tests/firefly-importer.sh                  | 304 ++++++++++
 scripts/tests/firefly-playbook.sh                  | 168 ++++++
 scripts/tests/firefly-seed.sh                      |  27 +
 scripts/tests/firefly.sh                           | 457 ++++++++++++++
 .../fixtures/nginx/creative-archive01.nginx.conf   |  30 +
 .../nginx/creative-archive01.reverse_proxy.conf    |  33 +
 .../tests/fixtures/nginx/life-manager01.nginx.conf |  30 +
 .../nginx/life-manager01.reverse_proxy.conf        |  33 +
 .../fixtures/nginx/notes-archive01.nginx.conf      |  30 +
 .../nginx/notes-archive01.reverse_proxy.conf       |  33 +
 .../tests/fixtures/nginx/rues-arcade01.nginx.conf  |  30 +
 .../nginx/rues-arcade01.reverse_proxy.conf         |  33 +
 .../fixtures/nginx/rues-cooking-hub01.nginx.conf   |  30 +
 .../nginx/rues-cooking-hub01.reverse_proxy.conf    |  33 +
 scripts/tests/luks-volume.sh                       | 672 +++++++++++++++++++++
 scripts/tests/nginx-fastcgi.sh                     | 329 ++++++++++
 scripts/tests/php.sh                               | 117 ++++
 scripts/tests/sqlite-backup.sh                     | 390 +++++++++++-
 scripts/tests/sqlite-snapshot.sh                   |  33 +
 scripts/tests/tailnet-services.sh                  |  79 ++-
 terraform/environments/homelab/containers.tf       |   5 +-
 terraform/environments/homelab/hosts.auto.tfvars   |  15 +
 terraform/environments/homelab/variables.tf        |   2 +
 116 files changed, 7534 insertions(+), 144 deletions(-)
non-test lines changed: 4560

## Review

Three Layer 3 rounds (Opus, fresh context each), PR 1 scope.

- Round 1 — blocker: `/health` location in `fastcgi_sites.conf.j2` set its own `fastcgi_param` and lost the inherited set (REQUEST_METHOD, REQUEST_URI, …), so every smoke check, unlock wait, tailnet verify and restore health check would fail live. Resolved in fdfd629 (shared Jinja macro for every PHP location; test "Every PHP location passes the full FastCGI parameter set", red on the old template).
- Round 2 — four weak tests (data paths below bind targets, restore owner/mode, importer rollback leaving Firefly's current, mount-assert message naming /var/lib/firefly) plus two coverage gaps (plain restores, firefly01 collision). Resolved in 7ef9c6a, each with a mutation check.
- Round 3 — two weak tests left open (round limit reached), see Nits 1–2. No correctness bug with a concrete failing input.

Coverage: the 12 remaining gaps are PR 2 scenarios (import timer, Firefly cron, seed); their tests are built on unmerged unit branches U13/U14 and join with PR 2.

### Nits
1. (weak test, round 3) `scripts/tests/app-https.sh` t_firefly_lan reads only server-level allow/deny; an `allow all;` inside `location = /health` would stay green.
2. (weak test, round 3) `scripts/tests/nginx-fastcgi.sh` t_golden doesn't assert the fastcgi vhost task is skipped on the five proxy hosts.
3. `ansible/roles/nginx/tasks/configure.yml` htpasswd task is `no_log`; a missing `vault_firefly_importer_basic_auth_password` hides the variable name (needs a preceding assert).
4. `02_SERVICES/firefly.yml` skip notice is in post_tasks; it doesn't print if an earlier role fails.
5. Importer pool allows 300 s, the fastcgi vhost keeps nginx's 60 s `fastcgi_read_timeout` → 504 on long browser imports.
6. `docs/firefly.md` version-bump recovery: a pre-deploy snapshot reaches the node only with the next nightly run; the doc doesn't say so.
7. `homelab-sqlite-backup`: no trap; a killed run leaves `pull.*/db` plaintext on /run until reboot.
8. `homelab-sqlite-backup` pre-restore encrypts by the node config; a Firefly restore before `sqlite_backup.yml` re-rendered it leaves a plaintext pre-restore snapshot.
9. `sqlite_restore.yml` decrypt step is `no_log`, hiding age's own error.
10. `proof.sh` triggers: firefly-playbook sensor misses role defaults; luks-volume sensor misses `host_vars/firefly01/vars.yml` (only --all catches it).
11. `homelab-luks-volume` open returns 0 if already open, so a re-run of `firefly_volume.yml` with a wrong passphrase passes until the next reboot (`cryptsetup open --test-passphrase` would close it).
12. php role `main.yml` also holds `meta: flush_handlers` (like nodejs); spec THEN says import_tasks only.
13. `app-https.sh` t_firefly_names tests `.example.com`, THEN names `.home.arpa`.
14. Sury PHP repo key fingerprint and licensing unverified (php role README).

### Gate 2 (2026-12-21)
Rue approved PR 1. Nits 1, 2, 3, 5, 6, 9, 10, 11 fixed in 3228152..0bea2f4 (each test change mutation-checked); scoped Layer 3 review of that range: no blockers. Follow-up issue: nits 7, 8, 12, 13, 14 plus three from the scoped review:
15. `app-https.sh` per-location check fails only on `allow`; a lone `deny` in a location (which replaces the server list) would pass; the body regex stops at a nested `}`.
16. `proof.sh` app_https trigger misses `ansible/roles/firefly_importer/defaults/*`; nginx_fastcgi trigger misses proxy hosts' role defaults/host_vars read by t_golden_skip.
17. `host_vars/firefly01/vars.yml` nginx site config depends on a `firefly_importer` role default (works with `roles:` and private_role_vars off; untested coupling).
