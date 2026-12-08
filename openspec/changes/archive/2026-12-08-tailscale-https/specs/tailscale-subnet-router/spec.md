## RENAMED Requirements

- FROM: `### Requirement: CD never configures the router`
- TO: `### Requirement: CD configures only the router's Tailscale Services`

## MODIFIED Requirements

### Requirement: CD configures only the router's Tailscale Services

The only playbook under `ansible/playbooks/02_SERVICES/` that targets the `tailscale` group SHALL be `tailnet-services.yml`, which applies only the `tailscale_services` role (see `app-https`). A merge SHALL never run the `tailscale` role or the operator playbook `01_BASE_CONFIGURATION/tailscale.yml`, never run `tailscale up` and never restart the VPN. A diff that changes only `ansible/roles/tailscale/` or `01_BASE_CONFIGURATION/tailscale.yml` SHALL select no playbook; a diff that changes `ansible/inventory/host_vars/tailscale01/` SHALL select only `tailnet-services.yml`. When the runner's `apply` creates `tailscale01`, `scripts/deploy-targets.sh` SHALL select `tailnet-services.yml` for it and print no `has no 02_SERVICES playbook` warning for it.

#### Scenario: A merge never runs the operator playbook
- **WHEN** a diff changes `ansible/roles/tailscale/` and `ansible/playbooks/01_BASE_CONFIGURATION/tailscale.yml`
- **THEN** `scripts/deploy-targets.sh` prints no playbook
- **proof:** unit ("Scenario: A merge never runs the operator playbook" in `scripts/tests/deploy-targets.sh`)

#### Scenario: tailscale01 vars select only the services playbook
- **WHEN** a diff changes `ansible/inventory/host_vars/tailscale01/vars.yml`, `ansible/roles/tailscale/tasks/main.yml` and `ansible/playbooks/01_BASE_CONFIGURATION/tailscale.yml`
- **THEN** `scripts/deploy-targets.sh` prints exactly `ansible/playbooks/02_SERVICES/tailnet-services.yml`
- **proof:** unit ("Scenario: tailscale01 vars select only the services playbook" in `scripts/tests/deploy-targets.sh`)

#### Scenario: A created tailscale01 gets only the services playbook
- **WHEN** `--created tailscale01` is passed with a terraform-only diff
- **THEN** stdout is exactly `ansible/playbooks/02_SERVICES/tailnet-services.yml`, stderr is empty and the exit status is 0
- **proof:** unit ("Scenario: A created tailscale01 gets only the services playbook" in `scripts/tests/deploy-targets.sh`)

#### Scenario: The merge's deploy run touches tailscale01 only for services
- **WHEN** the PR's merge run deploys
- **THEN** the log shows `tailnet-services.yml` running on `tailscale01` with only `tailscale_services` tasks, no `tailscale up` and no `tailscaled` restart, and the run is green
- **proof:** manual (post-merge; needs the live runner)

### Requirement: Off-LAN tailnet clients reach the homelab services by IP

With `tailscale01` up and its route approved, a tailnet client outside the home network that accepts subnet routes SHALL reach `http://192.168.0.223`, `http://192.168.0.227`, `http://192.168.0.225/admin` and `https://192.168.0.22:8006` without any static route on the home router. When `tailscale01` is down, only off-LAN access SHALL be lost. Access by IP is no longer the only way: the 5 apps are additionally reachable over HTTPS by their Tailscale Services names from clients with Tailscale DNS on (see `app-https`); `tailscale01` itself keeps `--accept-dns=false`.

#### Scenario: Services answer from an off-LAN client
- **WHEN** the GrapheneOS phone with Wi-Fi off and Tailscale subnets on opens the four URLs
- **THEN** each answers; the same holds from the E-Ink tablet
- **proof:** manual (post-merge; real devices on a foreign network, Done criterion)

#### Scenario: The laptop reaches a guest from a foreign network
- **WHEN** the Arch laptop is on a foreign network with `tailscale set --accept-routes=true`
- **THEN** `ssh` to a guest succeeds
- **proof:** manual (post-merge; real device on a foreign network, Done criterion)

#### Scenario: A stopped router only cuts off-LAN access
- **WHEN** `tailscale01` is stopped
- **THEN** off-LAN clients lose access to `192.168.0.0/24`, and LAN hosts and other guests keep working
- **proof:** manual (post-merge; needs the live node, checked together with the laptop Done criterion)

#### Scenario: Pi-hole answers queries arriving from the router
- **WHEN** a tailnet client sends a DNS query to `192.168.0.225` through the tunnel
- **THEN** Pi-hole sees it from `192.168.0.230` (SNAT) and answers
- **proof:** manual (post-merge; `dig @192.168.0.225 example.org` from the phone or laptop off-LAN)

#### Scenario: The router keeps accept-dns off with Services published
- **WHEN** `ansible/roles/tailscale/defaults/main.yml` is read after this change
- **THEN** `tailscale_accept_dns` is still `false` and its comment no longer calls remote access IP-only
- **proof:** manual (diff review; the existing tailscale fixtures still pass)

### Requirement: Tailscale docs match the tree

`docs/tailscale-subnet-router.md` SHALL describe the first-rollout and rebuild flows of this change (policy edit, merge, runner plan and `infrastructure` approval, tagged pre-auth key, operator playbook with the key at the prompt; on rebuild, remove the stale node in the admin console first) and the rerun with an empty prompt. It SHALL NOT mention CT 230, `partygames01`, `03_SERVICES`, `02_SERVICES/tailscale.yml`, a manual bootstrap step, a workstation `terraform apply` or a vaulted key. It SHALL contain a post-merge runbook that lists the live rollout steps in order, marks each irreversible or live step ⚠ and names the spec scenario each step answers. It SHALL state that the operator playbook is workstation-only and that a deploy touches `tailscale01` only through `02_SERVICES/tailnet-services.yml` (Tailscale Services, linking `docs/tailscale-https.md`); it SHALL NOT call a `tailscale01 has no 02_SERVICES playbook` warning expected. It SHALL NOT describe remote access as IP-only. `README.md`, `terraform/README.md`, `docs/terraform-ansible-split.md` and the comments in `ansible/roles/proxmox_lxc_tun/` SHALL point to `01_BASE_CONFIGURATION/tailscale.yml` where they mention Tailscale.

#### Scenario: No stale reference remains
- **WHEN** `rg -n 'partygames01|03_SERVICES|02_SERVICES/tailscale|CT 230|tailscale01/vault|bootstrap.yml -l tailscale01|terraform -chdir|has no 02_SERVICES playbook|IP-only' docs/tailscale-subnet-router.md README.md terraform/README.md docs/terraform-ansible-split.md ansible/roles/proxmox_lxc_tun` is run
- **THEN** it finds no Tailscale-related match
- **proof:** manual (doc review at Gate 2; the reviewer runs the rg line)

#### Scenario: Rollout and rebuild flows are described
- **WHEN** `docs/tailscale-subnet-router.md` is read
- **THEN** it walks through first rollout, rerun with an empty prompt and rebuild (stale node removed, fresh key, route auto-approved again) in the order of the flows above, and says the playbook runs from the workstation only
- **proof:** manual (doc review at Gate 2; prose)

#### Scenario: Other docs point to the operator playbook
- **WHEN** `README.md`, `terraform/README.md`, `docs/terraform-ansible-split.md` and the `proxmox_lxc_tun` comments are read
- **THEN** every Tailscale mention names `01_BASE_CONFIGURATION/tailscale.yml` as the run that applies TUN and Tailscale, and the key is described as prompted, not vaulted
- **proof:** manual (doc review at Gate 2; prose)

#### Scenario: The post-merge runbook lists every live step
- **WHEN** the "Post-merge runbook" section of `docs/tailscale-subnet-router.md` is read
- **THEN** it lists, in order and marked ⚠ where live: policy paste, merge with plan check and `infrastructure` approval, inventory fetch, tagged key, first operator run with on-box and console checks, second run with `changed=0`, client checks, and the `pct stop`/`pct start` laptop-at-home check, each naming the scenario it answers, and says the services deploy on `tailscale01` is expected
- **proof:** manual (doc review at Gate 2; prose)

#### Scenario: The router doc links the HTTPS runbook
- **WHEN** `docs/tailscale-subnet-router.md` is read
- **THEN** it says deploys configure only the router's Tailscale Services via `02_SERVICES/tailnet-services.yml` and links `docs/tailscale-https.md`
- **proof:** manual (doc review at Gate 2; prose)
