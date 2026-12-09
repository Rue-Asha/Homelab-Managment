# app-https Specification

## Purpose
TBD - created by archiving change tailscale-https. Update Purpose after archive.
## Requirements
### Requirement: The pilot proves Tailscale Services on tailscale01 with arcade

Before the merge, the operator SHALL run `ansible/playbooks/02_SERVICES/tailnet-services.yml` from the branch against `tailscale01` with only `arcade` enabled (`-e '{"tailscale_services_only": ["arcade"]}'`), after Rue's go and after the admin-console prerequisites in `docs/tailscale-https.md` are done. `tailscale01` SHALL then publish `svc:arcade` at `https://arcade.<tailnet>.ts.net`, proxying to `http://192.168.0.227:80`. The evidence SHALL be recorded in `openspec/changes/tailscale-https/spike.md`: the `tailscale version` of `tailscale01`, whether the plan allows Services, whether HTTPS to a LAN (non-localhost) target works, which `Host` and `X-Forwarded-*` headers reach nginx on `rues-arcade01`, and the result of a form POST over HTTPS. When the client is older than 1.86, the upgrade SHALL be its own ⚠ step through the existing `tailscale` role before the pilot is retried. When the plan has no Services, the pilot SHALL stop and go back to Rue. When Serve refuses the LAN (non-localhost) target, the pilot SHALL stop at that first refusal and go back to Rue, without trying `--tls-terminated-tcp`, other endpoint forms or any other workaround. A form POST answered with 403 SHALL NOT stop the pilot; it is the input for the origin-check requirement.

#### Scenario: arcade opens over HTTPS after the pilot
- **WHEN** the pilot run has finished and a tailnet browser with MagicDNS opens `https://arcade.<tailnet>.ts.net`
- **THEN** the arcade app loads with no certificate warning, the certificate is issued by Let's Encrypt for that name, and `tailscale serve status --json` on `tailscale01` lists only `svc:arcade`, with `TCP["443"].HTTPS` true
- **proof:** manual (live tailnet and browser; ⚠ pilot run with Rue's go)

#### Scenario: The spike records the five findings
- **WHEN** `openspec/changes/tailscale-https/spike.md` is read after the pilot
- **THEN** it names the client version, the plan's Services availability, the LAN-target result, the `Host`/`X-Forwarded-*` headers seen on `rues-arcade01`, the form POST status over HTTPS and over LAN HTTP, and the command that produced each
- **proof:** manual (document review before wave 2 is briefed; live evidence)

#### Scenario: An old client fails before any change
- **WHEN** the role runs and `tailscale version` reports a version below `tailscale_services_min_version` (1.86.0)
- **THEN** the play fails before any `tailscale serve` call, and the message names the found version and the upgrade through `01_BASE_CONFIGURATION/tailscale.yml`
- **proof:** unit ("Scenario: An old client fails before any change" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The pilot override applies only arcade
- **WHEN** the role's config is rendered with `tailscale_services_only: ["arcade"]`
- **THEN** the rendered config holds exactly `svc:arcade` → `http://192.168.0.227:80` and no other service
- **proof:** unit ("Scenario: The pilot override applies only arcade" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The pilot override leaves other declared services untouched
- **WHEN** the live config holds all five declared services plus `svc:old-app`, `svc:arcade` is in HTTP mode, and the run uses `tailscale_services_only: ["arcade"]`
- **THEN** the role clears and re-applies only `svc:arcade`, clears `svc:old-app` (not declared), and leaves the other four declared services live and unchanged
- **proof:** unit ("Scenario: The pilot override leaves other declared services untouched" in `scripts/tests/tailnet-services.sh`)

#### Scenario: An unknown name in the override fails the play
- **WHEN** the run uses `tailscale_services_only: ["arcde"]`, which is not a declared service
- **THEN** the play fails before any `tailscale serve` call, naming `arcde`, and the live services are unchanged
- **proof:** unit ("Scenario: An unknown name in the override fails the play" in `scripts/tests/tailnet-services.sh`)

#### Scenario: No Services on the plan stops the rollout
- **WHEN** the admin console has no Services page or `tailscale serve --service` is refused for plan reasons
- **THEN** the pilot stops, `spike.md` records the refusal, and the change goes back to Rue (fallback: `tailscale serve` per LXC, a new scope) before any merge
- **proof:** manual (live tailnet; decided at the pilot)

#### Scenario: A refused LAN target stops the pilot at the first refusal
- **WHEN** the pilot's apply fails because Serve refuses `http://192.168.0.227:80` as a non-localhost target
- **THEN** the pilot stops after that one run, `spike.md` records the CLI's error text, no other endpoint form (`--tls-terminated-tcp`, another endpoint spelling) is tried, and the change goes back to Rue before any merge
- **proof:** manual (live tailnet; decided at the pilot, the orchestrator's pilot log shows one apply attempt)

### Requirement: The 5 services are declared as code on tailscale01

`ansible/inventory/host_vars/tailscale01/vars.yml` SHALL declare `tailscale_services_services` as a list of `{name, host}` entries: `life-manager` → `life-manager01`, `arcade` → `rues-arcade01`, `cooking-hub` → `rues-cooking-hub01`, `creative-archive` → `creative-archive01`, `notes-archive` → `notes-archive01`. The role `tailscale_services` SHALL render one Serve config with one service `svc:<name>` per entry, terminating HTTPS on port 443 and proxying to `http://<hostvars[host].ansible_host>:80`, so each LAN IP is declared only in `hosts.auto.tfvars`. `tailscale_services_only` (default empty = all) SHALL restrict the rendered set to the listed names. The role SHALL follow the repo's role conventions (import-only `tasks/main.yml`, FQCN, `tailscale_services_`-prefixed variables, no `lineinfile`).

#### Scenario: The five services render with their LAN targets
- **WHEN** the role's config is rendered for `tailscale01` against an inventory built in the Terraform group shape from `hosts.auto.tfvars`
- **THEN** it holds exactly `svc:life-manager`, `svc:arcade`, `svc:cooking-hub`, `svc:creative-archive` and `svc:notes-archive`, each with an HTTPS endpoint on 443 proxying to `http://<that host's tfvars IPv4>:80`
- **proof:** unit ("Scenario: The five services render with their LAN targets" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The role follows the repo's role conventions
- **WHEN** `ansible/roles/tailscale_services/` is read
- **THEN** `tasks/main.yml` contains only `ansible.builtin.import_tasks`, every module is FQCN, every role variable starts with `tailscale_services_`, and no task uses `lineinfile`
- **proof:** unit ("Scenario: The role follows the repo's role conventions" in `scripts/tests/tailnet-services.sh`)

### Requirement: The services playbook runs only the services role on tailscale01

`ansible/playbooks/02_SERVICES/tailnet-services.yml` SHALL be one play on `hosts: tailscale` with `become: true` and `roles: [tailscale_services]` only. Neither the playbook nor the role SHALL run `tailscale up`, `tailscale login`, `tailscale set` or `tailscale down`, reference `tailscale_authkey` or prompt for a key. `scripts/deploy-targets.sh` SHALL select it when the playbook, the `tailscale_services` role, `host_vars/tailscale01/` or `group_vars/tailscale` change, and SHALL NOT select it for a `common`, `tailscale` role or `01_BASE_CONFIGURATION/tailscale.yml` change.

#### Scenario: The services playbook runs only the services role
- **WHEN** `tailnet-services.yml` is read
- **THEN** it has one play with `hosts: tailscale`, `become: true` and `roles` equal to `[tailscale_services]`, and no `vars_prompt`
- **proof:** unit ("Scenario: The services playbook runs only the services role" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The services role never joins or re-authenticates
- **WHEN** the role's tasks and the playbook are searched
- **THEN** no task calls `tailscale up`, `login`, `set` or `down`, and nothing references `tailscale_authkey` or `tskey-`
- **proof:** unit ("Scenario: The services role never joins or re-authenticates" in `scripts/tests/tailnet-services.sh`)

#### Scenario: Services paths select the services playbook
- **WHEN** a diff changes, one at a time, `tailnet-services.yml`, `ansible/roles/tailscale_services/tasks/main.yml`, `ansible/inventory/host_vars/tailscale01/vars.yml` or `ansible/inventory/group_vars/tailscale.yml`
- **THEN** `scripts/deploy-targets.sh` prints exactly `ansible/playbooks/02_SERVICES/tailnet-services.yml`
- **proof:** unit ("Scenario: Services paths select the services playbook" in `scripts/tests/deploy-targets.sh`)

#### Scenario: A common change does not deploy tailscale01
- **WHEN** a diff changes only `ansible/roles/common/tasks/main.yml`
- **THEN** `scripts/deploy-targets.sh` prints the service playbooks that use `common` and not `tailnet-services.yml`
- **proof:** unit ("Scenario: A common change does not deploy tailscale01" in `scripts/tests/deploy-targets.sh`)

### Requirement: The services config is applied declaratively and idempotently

The role SHALL first read `tailscale status --json` and fail with a message naming `tailscaled` when it exits non-zero or `BackendState` is not `Running`, before any `tailscale serve` call. It SHALL read `tailscale serve status --json` and treat a service as correct only when `Services["svc:<name>"].TCP["443"].HTTPS` is true and its `Web` entry for `<name>.<tailnet>:443` proxies `/` to `http://<LAN IP>:80`; it SHALL NOT use `get-config` for this, which prints the same JSON for an HTTP and an HTTPS listener. Each service that is not correct SHALL be applied with `tailscale serve --service=svc:<name> --https=443 --bg http://<LAN IP>:80` and `tailscale serve advertise svc:<name>`; a service live in HTTP mode or with another target SHALL be cleared (`tailscale serve clear svc:<name>`) first, since `serve --https` refuses a port already serving "http". A converged node reports no change, and the role SHALL NOT clear a service that is wanted and correct, nor reset anything. A live service that is no longer in the vars SHALL be cleared by the next run. A rejected apply SHALL fail the play with the CLI's error text. The role SHALL NOT use `tailscale serve set-config`, which creates an HTTP listener for an `http://` endpoint.

#### Scenario: A converged node is not changed
- **WHEN** the stub CLI's `serve status --json` shows every wanted service in HTTPS mode with its target
- **THEN** no `serve --service`, `clear` or `advertise` call is made and every task reports `ok`
- **proof:** unit ("Scenario: A converged node is not changed" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A differing live config is replaced
- **WHEN** the stub CLI's `serve status --json` shows no services
- **THEN** `tailscale serve --service=svc:<name> --https=443 --bg <target>` and `advertise` are called once per service, no `clear` is called, and the apply task reports `changed`
- **proof:** unit ("Scenario: A differing live config is replaced" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A service in HTTP mode is switched to HTTPS
- **WHEN** the stub CLI's `serve status --json` shows `svc:arcade` with `TCP["443"].HTTP` true and the other services correct
- **THEN** `serve clear svc:arcade` is called, then `serve --service=svc:arcade --https=443 --bg <target>` and `advertise svc:arcade`, no other service is touched, and the final status shows `svc:arcade` in HTTPS mode
- **proof:** unit ("Scenario: A service in HTTP mode is switched to HTTPS" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A service removed from vars is removed live
- **WHEN** the live config holds `svc:arcade` and `svc:old-app` and the vars declare only `arcade`
- **THEN** the role calls `tailscale serve clear svc:old-app` and nothing else, and the post-apply check passes only when `svc:old-app` is gone
- **proof:** unit ("Scenario: A service removed from vars is removed live" in `scripts/tests/tailnet-services.sh`)

#### Scenario: tailscaled down fails before any change
- **WHEN** the stub `tailscale status --json` exits non-zero or reports `Stopped`
- **THEN** the play fails with a message naming `tailscaled`, and no `tailscale serve` call is made
- **proof:** unit ("Scenario: tailscaled down fails before any change" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A rejected config fails the play visibly
- **WHEN** the stub `tailscale serve --service` exits non-zero with an error message
- **THEN** the play fails, its output contains that error text, and no `clear`, `reset` or `advertise` call was made
- **proof:** unit ("Scenario: A rejected config fails the play visibly" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A second deploy run reports no change
- **WHEN** `tailnet-services.yml` runs again against the converged `tailscale01` after the merge's deploy
- **THEN** the recap for `tailscale01` shows `changed=0`
- **proof:** manual (post-merge; live node, Done criterion)

### Requirement: The deploy verifies the services on tailscale01

After applying, the role SHALL read `tailscale serve status --json` again on `tailscale01` (the LAN runner is not in the tailnet, so the check runs on the box) and fail the play unless every service in the rendered set is present in HTTPS mode with its target and no live service outside the declared services is present; declared services outside a `tailscale_services_only` selection are ignored by the check. It SHALL then request `/healthz` from `tailscale01` through each configured service's target, the same `http://<LAN IP>:80` hop Serve proxies to, and fail the play naming the service unless each answers 200.

#### Scenario: All configured services present passes the check
- **WHEN** the post-apply `serve status --json` shows every configured service in HTTPS mode with its target
- **THEN** the verify task passes and reports no change
- **proof:** unit ("Scenario: All configured services present passes the check" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A service missing after apply fails the play
- **WHEN** the post-apply `serve status --json` lacks `svc:notes-archive` although it is configured
- **THEN** the play fails and the message names `svc:notes-archive`
- **proof:** unit ("Scenario: A service missing after apply fails the play" in `scripts/tests/tailnet-services.sh`)

#### Scenario: Verify fails when a service is not in HTTPS mode
- **WHEN** the post-apply `serve status --json` shows `svc:arcade` with `TCP["443"].HTTP` true
- **THEN** the play fails and the message names `svc:arcade` and that it is not in HTTPS mode
- **proof:** unit ("Scenario: Verify fails when a service is not in HTTPS mode" in `scripts/tests/tailnet-services.sh`)

#### Scenario: Every service's backend answers its health check
- **WHEN** the post-apply config is complete and each configured target answers `/healthz` with 200
- **THEN** the health-check task passes for every configured service and reports no change
- **proof:** unit ("Scenario: Every service's backend answers its health check" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A backend that does not answer /healthz fails the play
- **WHEN** one configured service's target answers `/healthz` with a non-200 status or not at all
- **THEN** the play fails and the message names that service and its target
- **proof:** unit ("Scenario: A backend that does not answer /healthz fails the play" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The merge's deploy run is green on tailscale01
- **WHEN** the merge to `main` runs `deploy.yml` and it selects `tailnet-services.yml`
- **THEN** the run applies all 5 services on `tailscale01`, the verify task passes, and the job is green
- **proof:** manual (post-merge; needs the live runner and node, Done criterion)

### Requirement: The 5 apps answer over HTTPS with certificates tailscaled renews

Each of the 5 apps SHALL answer at `https://<name>.<tailnet>.ts.net` (life-manager, arcade, cooking-hub, creative-archive, notes-archive) from any tailnet device with MagicDNS, with a valid Let's Encrypt certificate issued and renewed by tailscaled. No role, timer or cron job of this repo SHALL issue or renew these certificates.

#### Scenario: All five apps open over HTTPS without a warning
- **WHEN** the phone and the laptop, both with Tailscale DNS on, open the 5 URLs after the merge's deploy
- **THEN** each app loads with no certificate warning and the certificate is issued by Let's Encrypt for that exact name
- **proof:** manual (post-merge; real devices and browsers, Done criterion)

#### Scenario: No certificate handling of our own
- **WHEN** `ansible/roles/tailscale_services/` and `tailnet-services.yml` are searched
- **THEN** there is no `tailscale cert`, `certbot`, `acme`, systemd timer or cron task
- **proof:** unit ("Scenario: No certificate handling of our own" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A device without Tailscale DNS does not resolve the names
- **WHEN** a tailnet device with Tailscale DNS off (e.g. the Arch laptop with `--accept-dns=false`) looks up `arcade.<tailnet>.ts.net`
- **THEN** the name does not resolve, and the runbook says to turn on Tailscale DNS on that device
- **proof:** manual (runbook review at Gate 2 plus one live lookup post-merge)

#### Scenario: tailscale01 down leaves the apps unreachable except via SSH
- **WHEN** `tailscale01` is stopped
- **THEN** the HTTPS names stop answering, `http://<LAN IP>` of each app answers 403 from the LAN (and times out from nowhere else), and the guest stays reachable over SSH
- **proof:** manual (post-merge; needs the live node, briefly cuts off access)

### Requirement: Requests through the Service pass the apps' origin check

On each of the 5 app hosts, nginx SHALL accept the app's ts.net name (`<name>.<tailnet>.ts.net`) as a `server_name` next to the host IP, so a request through the Service reaches the app vhost. The `*.home.arpa` aliases SHALL NOT be `server_name` entries. A form POST through the Service SHALL pass SvelteKit's origin check: the app SHALL see `https` and the ts.net host for those requests. A peer other than `tailscale01` that reaches the vhost (loopback, a `nginx_trusted_proxy_addresses` change) SHALL NOT be able to set the scheme: it keeps `http` and its own host. The mechanism (an nginx rule that forwards the original scheme for requests from `tailscale01`, or per-app `ORIGIN`) SHALL be the one chosen in `design.md` from the pilot's recorded headers.

#### Scenario: The vhost answers to the ts.net name
- **WHEN** the nginx vhost is rendered with each real app host's vars
- **THEN** its `server_name` holds the host IP first and a name matching `<service name>.<tailnet>.ts.net` for that host's service, no other app's service name, and no name ending in `.home.arpa`
- **proof:** unit ("Scenario: The vhost answers to the ts.net name" in `scripts/tests/app-https.sh`)

#### Scenario: Requests via the Service reach the app as https
- **WHEN** the rendered config of an app host is evaluated for a request from `192.168.0.230` carrying the headers recorded in `spike.md`
- **THEN** the app receives scheme `https` and host `<name>.<tailnet>.ts.net` (through the forwarded headers it reads, or its `ORIGIN`)
- **proof:** unit ("Scenario: Requests via the Service reach the app as https" in `scripts/tests/app-https.sh`)

#### Scenario: Other peers cannot set the scheme
- **WHEN** the same config is evaluated for a request from `127.0.0.1` or `192.168.0.50` that sends its own `X-Forwarded-Proto: https`
- **THEN** the scheme map falls back to `$scheme` (`http`), `$http_x_forwarded_proto` is used only in the trusted-peer map entry, and only one address maps to it
- **proof:** unit ("Scenario: Other peers cannot set the scheme" in `scripts/tests/app-https.sh`)

#### Scenario: Saving a form works over HTTPS in every app
- **WHEN** a form is submitted in each of the 5 apps over its HTTPS name
- **THEN** each save succeeds, none answers 403
- **proof:** manual (post-merge; real browser and live apps, Done criterion)

### Requirement: The rollout is documented in a runbook

`docs/tailscale-https.md` SHALL describe: the admin-console steps (MagicDNS on, HTTPS certificates on, defining the 5 services with port 443, approval or `autoApprovers.services` for `tag:subnet-router`, the grant `autogroup:member` → the services on 443); the pilot (prerequisites checklist, the exact command with the `arcade` override, the evidence commands, the stop conditions); the post-merge rollout (deploy on main, browser checks on phone and laptop, rerun with `changed=0`); that clients need Tailscale DNS on; how to check certificate expiry from a tailnet device; and that the tailnet name comes from the admin console or `tailscale status`, not from the repo. The `tailscale01` comment in `terraform/environments/homelab/hosts.auto.tfvars` SHALL say that deploys configure only its Tailscale Services (`02_SERVICES/tailnet-services.yml`) and the operator playbook does everything else. `AGENTS.md` `## Specs` SHALL list `app-https` (pointing to `openspec/specs/app-https/spec.md`) from the build on, not only from the archive.

#### Scenario: The runbook covers admin console, pilot and rollout
- **WHEN** `docs/tailscale-https.md` is read
- **THEN** it has the admin-console checklist, the pilot section with command, evidence and stop conditions, and the post-merge rollout steps with the live ones marked ⚠
- **proof:** manual (doc review at Gate 2; prose)

#### Scenario: The runbook explains the expiry check and client DNS
- **WHEN** the runbook's client and certificate sections are read
- **THEN** they show a command to read the certificate's expiry from a tailnet device (e.g. `openssl s_client … | openssl x509 -noout -enddate`), state that tailscaled renews it, and say a device needs Tailscale DNS on to resolve the names
- **proof:** manual (doc review at Gate 2; prose)

#### Scenario: The tfvars comment names the services deploy
- **WHEN** the comment above `"tailscale01"` in `hosts.auto.tfvars` is read
- **THEN** it no longer says "never by a deploy" and names `02_SERVICES/tailnet-services.yml` for the Services and `01_BASE_CONFIGURATION/tailscale.yml` for the rest
- **proof:** manual (diff review; a comment, no plan change)

#### Scenario: AGENTS.md lists the app-https spec
- **WHEN** the `## Specs` section of `AGENTS.md` is read on the branch before archive
- **THEN** it has the line "Before changing app-https, read openspec/specs/app-https/spec.md." next to the other spec lines
- **proof:** manual (diff review at Gate 2; one line of prose)

### Requirement: HTTP on the app guests answers only tailscale01 and loopback

The app vhosts SHALL keep listening on :80 with no redirect to HTTPS, no `Strict-Transport-Security` header and no :443 listener on the app hosts. With `nginx_restrict_to_trusted_proxies` true (set on the 5 app hosts; role default `false`), the vhost SHALL allow only the peers in `nginx_trusted_proxy_addresses` (default `192.168.0.230`, tailscale01) plus `127.0.0.1` and `::1`, and deny every other peer with 403, for every path including `/healthz`. The same list SHALL drive the scheme map and the allow rules; there SHALL be no second list. An empty list SHALL allow only loopback. The 5 app hosts SHALL remove the stock default site, so the app vhost is the only server on :80 and a request with a foreign `Host` header from a denied peer gets 403 as well, with no `default_server` page and no allow exception. A host that leaves the switch at its default SHALL render the vhost without any `allow` or `deny` line.

#### Scenario: The LAN vhost has no redirect and no HSTS
- **WHEN** the nginx vhost is rendered with each real app host's vars
- **THEN** it listens only on 80, contains no `return 301`/`return 302` or `rewrite … redirect`, no `Strict-Transport-Security` and no `ssl` directive
- **proof:** unit ("Scenario: The LAN vhost has no redirect and no HSTS" in `scripts/tests/app-https.sh`)

#### Scenario: Tailscale01 and loopback are allowed
- **WHEN** the rendered vhost of each app host is evaluated, `allow`/`deny` in order, first match wins, for peers `192.168.0.230`, `127.0.0.1` and `::1`
- **THEN** each peer is allowed, so the Service hop and the deploy smoke check (`http://127.0.0.1/healthz` with `Host: <IP>`) reach the app
- **proof:** unit ("Scenario: Tailscale01 and loopback are allowed" in `scripts/tests/app-https.sh`)

#### Scenario: Other LAN peers get 403
- **WHEN** the same evaluation runs for `192.168.0.143` (workstation), `192.168.0.224` (runner01), `192.168.0.50` and the IPv6 peer `2001:db8::1`, and the vhost is searched for per-location `allow` lines or a `/healthz` location
- **THEN** every one of those peers is denied (403), the `allow`/`deny` lines sit at server level, and no location, `/healthz` included, re-allows a peer
- **proof:** unit ("Scenario: Other LAN peers get 403" in `scripts/tests/app-https.sh`)

#### Scenario: A foreign Host header does not bypass the deny
- **WHEN** each app host's vars and rendered config are read
- **THEN** `nginx_remove_default_site` is true, the rendered file holds exactly one `server` block, and it has no `default_server` or `server_name _`, so a request from a denied peer with any `Host` header lands in the denying block
- **proof:** unit ("Scenario: A foreign Host header does not bypass the deny" in `scripts/tests/app-https.sh`)

#### Scenario: The allow list is the trusted-proxy list
- **WHEN** a vhost is rendered with the switch on and `nginx_trusted_proxy_addresses: [10.9.8.7]`
- **THEN** `10.9.8.7` is allowed, `192.168.0.230` is denied, the scheme map trusts only `10.9.8.7`, and no address appears in the allow rules that is not in that variable or loopback
- **proof:** unit ("Scenario: The allow list is the trusted-proxy list" in `scripts/tests/app-https.sh`)

#### Scenario: An empty list allows only loopback
- **WHEN** a vhost is rendered with the switch on and `nginx_trusted_proxy_addresses: []`
- **THEN** only `127.0.0.1` and `::1` are allowed and every other peer is denied
- **proof:** unit ("Scenario: An empty list allows only loopback" in `scripts/tests/app-https.sh`)

#### Scenario: A host without the switch renders an open vhost
- **WHEN** a vhost is rendered with the role defaults and `nginx_restrict_to_trusted_proxies` unset
- **THEN** it contains no `allow` and no `deny` line, as before this change
- **proof:** unit ("Scenario: A host without the switch renders an open vhost" in `scripts/tests/app-https.sh`)

#### Scenario: The LAN URLs answer 403
- **WHEN** the workstation on the LAN, not through Tailscale, requests `http://<LAN IP>/` and `/healthz` of each app after the merge's deploy, and once with a foreign `Host` header
- **THEN** every request returns 403
- **proof:** manual (post-merge; live guests and a real LAN client, Done criterion)

#### Scenario: The deploy's smoke checks still pass
- **WHEN** the merge to `main` runs `deploy.yml` for the five app playbooks and `tailnet-services.yml`
- **THEN** the loopback smoke checks and the verify task (`/healthz` from tailscale01 to each LAN IP) pass and the job is green
- **proof:** manual (post-merge; needs the live runner and nodes, Done criterion)

### Requirement: The runbook documents the HTTP lockdown and its break-glass paths

`docs/tailscale-https.md` and `ansible/roles/nginx/README.md` SHALL describe that the app guests answer HTTP only to `tailscale01` and loopback, name the variable `nginx_restrict_to_trusted_proxies` and its default, and give the two break-glass paths: SSH to the guest, and `http://<LAN IP>` from a tailnet device with subnet routes (the subnet router makes it arrive from `192.168.0.230`). The docs SHALL NOT call plain LAN HTTP a fallback and SHALL NOT mention `*.home.arpa`; the rollout steps and troubleshooting SHALL expect 403 from the LAN.

#### Scenario: The docs describe the lockdown and break-glass
- **WHEN** `docs/tailscale-https.md` and the nginx README are read
- **THEN** neither contains "fallback" for LAN HTTP or `home.arpa`, both name the allow rule and the switch, the rollout checks expect 403 from the LAN, and the break-glass paths (SSH, subnet-route HTTP) are listed
- **proof:** manual (doc review at Gate 2; prose)

