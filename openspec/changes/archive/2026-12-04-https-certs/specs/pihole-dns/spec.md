## ADDED Requirements

### Requirement: Pi-hole answers the app names from the inventory
The pihole role SHALL converge `dns.hosts` through `pihole_settings` from `pihole_dns_hosts` (default `[]`), a list of `"<ip> <name>"` entries. `host_vars/pihole01/vars.yml` SHALL derive that list from the inventory: one entry per host with `nginx_tls_enabled` true, IP from its `ansible_host`, name from its `nginx_server_name`, sorted. No IP or app name SHALL be typed into the pihole vars by hand. The entry's `compare` SHALL equal what `pihole-FTL --config -q dns.hosts` prints once whitespace, quotes and brackets are stripped, so a converged Pi-hole is left unchanged.

#### Scenario: All 5 app names resolve to their LAN IPs
- **WHEN** `pihole_settings` is rendered for pihole01 against a fixture inventory shaped like the one `terraform/environments/homelab/ansible.tf` renders (the 5 app hosts at .223, .227, .228, .229, .232, plus non-app hosts)
- **THEN** the `dns.hosts` value is the JSON list `["192.168.0.223 life.rue-asha.dedyn.io", …]` with exactly the 5 app hosts, sorted, and no non-app host
- **proof:** unit (scripts/tests/pihole-dns-hosts.sh)

#### Scenario: Converged Pi-hole is not touched again
- **WHEN** the configure task's comparison is evaluated against the `--config -q` output Pi-hole prints for that same list (`[ "192.168.0.223 life.rue-asha.dedyn.io", … ]`, multi-line)
- **THEN** the "Set the settings that differ" condition is false for `dns.hosts`, so nothing is set and `pihole_restart_ftl` is not notified
- **proof:** unit (scripts/tests/pihole-dns-hosts.sh)

#### Scenario: A changed record is set
- **WHEN** the `--config -q` output lists a different IP for one name
- **THEN** the condition is true for `dns.hosts`
- **proof:** unit (scripts/tests/pihole-dns-hosts.sh)

#### Scenario: Default invocation keeps dns.hosts empty
- **WHEN** the pihole role runs with its defaults only (no `pihole_dns_hosts` override)
- **THEN** the `dns.hosts` value is `[]`, its compare is the empty string, and the existing `dns.upstreams` and `dns.interface` entries are unchanged
- **proof:** unit (scripts/tests/pihole-dns-hosts.sh)

#### Scenario: Names resolve on the live Pi-hole
- **WHEN** Rue runs `dig +short life.rue-asha.dedyn.io @192.168.0.225` (and the other 4) after the deploy
- **THEN** each answers the host's LAN IP
- **proof:** manual (post-merge: live Pi-hole)

### Requirement: Pi-hole local records are documented
`docs/pihole.md` SHALL describe the `dns.hosts` records, that they come from the inventory, that hand-added records in the Pi-hole UI are replaced on the next deploy, and link `docs/https-certs.md`.

#### Scenario: pihole doc names the records
- **WHEN** `docs/pihole.md` is read
- **THEN** it mentions `dns.hosts`, `pihole_dns_hosts`, the replacement of hand-added records, and links `docs/https-certs.md`
- **proof:** unit (scripts/tests/pihole-dns-hosts.sh)
