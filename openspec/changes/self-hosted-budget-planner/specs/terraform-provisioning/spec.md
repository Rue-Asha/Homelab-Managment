## ADDED Requirements

### Requirement: A host can stay stopped after a node reboot

An `lxc_hosts` entry SHALL accept an optional `start_on_boot` (default `true`) that `containers.tf` passes to the `proxmox_lxc` module, so hosts that leave it unset keep starting on node boot with no plan change. `firefly01` SHALL be declared with `start_on_boot = false`, in its own Ansible group `firefly`, with a static address verified free on the LAN, so a node reboot leaves it stopped instead of starting against its locked data volume. Creation still starts the container (`started` is unchanged).

#### Scenario: firefly01 is declared not to start on boot
- **WHEN** `terraform console` evaluates `var.lxc_hosts["firefly01"]` with `hosts.auto.tfvars` after `init -backend=false`
- **THEN** `start_on_boot` is `false`, `groups` is `["firefly"]` and `ipv4` is the address recorded in `spike-s1.md`
- **proof:** unit ("Scenario: firefly01 is declared not to start on boot" in `scripts/tests/firefly-host.sh`)

#### Scenario: Other hosts keep starting on boot
- **WHEN** `terraform console` evaluates `start_on_boot` for every other `lxc_hosts` entry and `containers.tf` is read
- **THEN** each is `true`, and the module call passes `start_on_boot = each.value.start_on_boot`
- **proof:** unit ("Scenario: Other hosts keep starting on boot" in `scripts/tests/firefly-host.sh`); manual (the merge's plan shows a create for `firefly01` and no change for other hosts)

#### Scenario: firefly01 does not collide with another host
- **WHEN** `scripts/proof.sh` runs the unique-hosts check on the branch
- **THEN** it passes, so no other host declares `firefly01`'s address
- **proof:** unit ("Scenario: firefly01 does not collide with another host" in `scripts/tests/firefly-host.sh`; the "Regression: arcade shares IP with check container" sensor runs the same check)

#### Scenario: A node reboot leaves firefly01 stopped
- **WHEN** proxmox1 reboots
- **THEN** every other guest starts and `pct status <firefly01 ctid>` reports `stopped`
- **proof:** manual (⚠ live node reboot with Rue's go; Done criterion)
