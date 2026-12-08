## Context

The 5 app LXCs (Debian 13) serve their SvelteKit apps through a host-level nginx vhost on :80 (`ansible/roles/nginx/templates/reverse_proxy.conf.j2`, `server_name` = host IP + a `*.home.arpa` alias, `X-Forwarded-Proto $scheme`); the stock Debian default site still claims `default_server`, so an unknown `Host` lands there, not on the app. The apps read `PROTOCOL_HEADER=x-forwarded-proto` and set no `ORIGIN`, so SvelteKit's CSRF check compares the browser's `Origin` with `<proto header>://<Host>`. `tailscale01` (192.168.0.230, group `tailscale`, tagged `tag:subnet-router`, `--accept-dns=false`) is configured only by the operator playbook `01_BASE_CONFIGURATION/tailscale.yml`; no `02_SERVICES` playbook targets it, so the deploy (`.github/workflows/deploy.yml` on the LAN self-hosted `runner01`, not in the tailnet) never touches it. The runner's deploy key reaches it (`guest_bootstrap` default), and `deploy.yml` runs each selected playbook with `--limit proxmox_guest`. CI runs no `terraform plan` here; proof is offline (lint, syntax-check, fixture tests under `scripts/tests/`).

Tailscale Services (client ≥ 1.86, tagged hosts only; kb/1552): a host publishes `svc:<name>` with `tailscale serve --service=svc:<name> --https=443 <target>`, and `tailscale serve advertise svc:<name>`. (The declarative form, a JSON config `{"version": "0.0.1", "services": {"svc:<name>": {"endpoints": {"tcp:443": "<target>"}}}}` applied by `tailscale serve set-config --all <file>`, was tried in the pilot and rejected: with an `http://` endpoint it creates a plain-HTTP listener on 443 and the control plane registers no Service host.) The service gets `https://<name>.<tailnet>.ts.net` with a certificate tailscaled provisions. Services are defined, approved (`autoApprovers.services`) and granted (`{"src": ["autogroup:member"], "dst": ["svc:<name>"], "ip": ["443"]}`) in the admin console. The docs say hosts can advertise remote resources, but a non-localhost Serve target, the exact headers Serve forwards, and whether the plan has Services are unverified here: that is the spike.

## Goals / Non-Goals

**Goals:** S1–S8 of `scope.md`: the 5 apps on HTTPS through Tailscale Services on `tailscale01`, declared as code and deployed by the merge, proven offline where possible and by a one-app pilot before the merge.

**Non-Goals:**
- HTTPS on LAN devices without Tailscale — Rue: every device that uses the apps has Tailscale.
- HTTPS for Pi-hole and Proxmox UIs — not app traffic, separate change if wanted.
- ACL/policy as code — stays pasted by hand in the admin console, as today.
- Automated cert-expiry monitoring from the runner — runner is not in the tailnet; tailscaled renews, runbook has the manual check.
- HSTS or redirecting HTTP to HTTPS — HTTP on the LAN IP stays as fallback.
- Updating the app repos' "plain HTTP / no TLS" README lines — cross-repo docs, separate chore.
- Re-landing anything from the deSEC change (`acme_cert`, `dns.hosts`, dedyn.io names).
- Cleaning up the old `flow/https-certs` and `flow/revert-https-certs` branches/worktrees — separate housekeeping.

## Decisions

Carried from scope (Rue, Gate 0):
- Tailscale Services on `tailscale01` (way A), not tailscale in each LXC or `tailscale cert` + nginx TLS — smallest change, apps untouched, automatic renewal.
- dedyn.io/deSEC dropped — registration closed.
- LAN devices without Tailscale stay on HTTP; HTTP on the LAN IP stays as fallback.
- Service names = full app names: `life-manager`, `arcade`, `cooking-hub`, `creative-archive`, `notes-archive`.
- The services config is applied by the deploy workflow via a `02_SERVICES` playbook, not operator-only.
- Pilot with `arcade` (192.168.0.227) before rolling out all 5.
- Access: grant for all tailnet members (`autogroup:member`).

### D1: role `tailscale_services`, playbook `02_SERVICES/tailnet-services.yml`

The playbook is one play, `hosts: tailscale`, `become: true`, `roles: [tailscale_services]` — no `common`, so a `common` change does not deploy `tailscale01`, and no `tailscale` role, so no `tailscale up`. The file is named `tailnet-services.yml`, not `tailscale*.yml`: `scripts/tests/tailscale.sh` asserts `02_SERVICES/tailscale.yml` does not exist and the router doc's stale-reference check greps `02_SERVICES/tailscale`. `deploy-targets.sh` needs no code change: it already maps playbook, role, `host_vars/<target>` and `group_vars/<ancestor group>` changes and `--created` hosts to playbooks (`scripts/deploy-targets.sh:182–190`); only its fixtures and the two `tailscale-subnet-router` scenarios that expected "no playbook" change.

Tasks, per-function files behind an import-only `main.yml`:
- `preflight.yml`: `tailscale status --json` must exit 0 with `BackendState` `Running`, else fail naming `tailscaled` (no `no_log` on the assert); `tailscale version` must be ≥ `tailscale_services_min_version` (1.86.0), else fail naming the upgrade via `01_BASE_CONFIGURATION/tailscale.yml`. Both before any `serve` call.
- `compare.yml` (imported by `configure.yml` and `verify.yml`): read `tailscale serve status --json` (`changed_when: false`, `check_mode: false`) and compute a plan with `templates/serve_plan.json.j2`: a service is correct iff `Services["svc:<name>"].TCP["443"].HTTPS` is true and `Web["<name>.<tailnet>:443"].Handlers["/"].Proxy` equals `http://<LAN IP>:<target port>`. `get-config --all` cannot be used: it prints identical JSON for an HTTP and an HTTPS listener. No Jinja `==` (repo rule); the fixture stub models HTTP and HTTPS mode.
- `configure.yml`: only services that differ are touched. A service live in HTTP mode or with another target gets `tailscale serve clear svc:<name>` first (`serve --https` refuses a port already serving "http"), a live service no longer wanted gets `serve clear` (removal edge in S2), then each differing service gets `tailscale serve --service=svc:<name> --https=443 --bg http://<LAN IP>:80` and `tailscale serve advertise svc:<name>`. Wanted and correct services are never cleared, so a second run reports no change. No `reset`, no `set-config`, no rendered config file.
- `verify.yml`: read the status again; fail unless every wanted service is correct (HTTPS mode and target) and no live service outside the declared services is present (declared services outside a `tailscale_services_only` selection are ignored), naming each missing, not-HTTPS, wrongly aimed or extra service. Then (Gate 1 A1) request `<target>/healthz` from `tailscale01` for each configured service with `ansible.builtin.uri` (`status_code: 200`, short timeout, `changed_when: false`), failing with the service name and target. The probe goes through the service's target, the exact hop Serve proxies to, not through the `https://<name>.<tailnet>.ts.net` name: `tailscale01` runs `--accept-dns=false`, and whether a host can reach its own service VIP is unverified. `Host` stays the target IP, which every app vhost already serves, so the probe does not depend on U2. The fixture test points the targets at a throwaway local HTTP server on a high port (`tailscale_services_target_port` override) that answers 200 or 500 per case.

Targets come from the inventory: `http://{{ hostvars[item['host']]['ansible_host'] }}:{{ tailscale_services_target_port }}`, so each IP stays declared once, in `hosts.auto.tfvars`. Alternative: literal IPs in `host_vars/tailscale01` — simpler tests, but a second copy of every address. The pilot override is `tailscale_services_only` (list of names, default `[]` = all), passed with `-e '{"tailscale_services_only": ["arcade"]}'`. It narrows only what is applied and verified: declared services outside the selection are left untouched (never cleared), only live services absent from `tailscale_services_services` are cleared, and a name that is not declared fails the play in preflight, before any `serve` call. So the pilot command stays safe after the rollout.

HTTPS termination with an HTTP backend is `tailscale serve --service=svc:<name> --https=443 --bg http://<ip>:80`; the pilot found that the `set-config` form `"tcp:443": "http://<ip>:80"` makes an HTTP listener instead, so the role uses the CLI form. A change of mechanism that has nothing to do with the target may be fixed and the pilot rerun. If Serve refuses the LAN target itself, the pilot stops at that first refusal (Gate 1 A2, Rue: no): no `--tls-terminated-tcp`, no other endpoint form, no workaround.

### D2: the pilot is the spike (S1), run from the branch with only `arcade`

U1's builder prepares the role, playbook, tests and the runbook's pilot section, then stops. The orchestrator shows Rue the admin-console checklist (Migration Plan), and only on Rue's go runs, from the workstation in the U1 worktree:

```
export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg
scripts/fetch-inventory.sh   # if ansible/inventory/00-terraform.yml is missing or stale
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}' --check --diff   # dry run, evidence only: command tasks are skipped
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}'   # ⚠ live
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}'   # rerun: changed=0
```

Evidence goes into `openspec/changes/tailscale-https/spike.md` (U1 creates it with the headings and commands, the orchestrator fills in the outputs):

| Finding | Command |
|---|---|
| Client version | `ssh tailscale01 tailscale version` (before the run; < 1.86 → stop, ⚠ upgrade via the `tailscale` role first) |
| Plan allows Services | admin console Services page exists; `serve --service`/`advertise` not refused for plan reasons |
| HTTPS to a LAN target | `tailscale serve status --json` on `tailscale01` (`TCP["443"].HTTPS` true); `curl -sv https://arcade.<tailnet>.ts.net/healthz` from a tailnet device: 200, cert issuer Let's Encrypt |
| Headers at nginx | on `rues-arcade01`: `sudo timeout 60 tcpdump -i any -A -s0 'tcp dst port 80 and src host 192.168.0.230'` while the page loads (install `tcpdump` with apt if missing, note it) — record `Host`, `X-Forwarded-Proto`, `X-Forwarded-Host`, `X-Forwarded-For` |
| Form POST | from a tailnet device: `curl -si -X POST -H 'Origin: https://arcade.<tailnet>.ts.net' -H 'Content-Type: application/x-www-form-urlencoded' --data x=1 https://arcade.<tailnet>.ts.net/` — 403 "Cross-site POST form submissions are forbidden" means the origin check fails; any other status means it passes. Same against `http://192.168.0.227/` with `Origin: http://192.168.0.227` as the LAN control |
| Mechanism notes | whether the CLI apply needs `advertise`, the form that produced an HTTPS listener, and which command can tell HTTP from HTTPS mode |

Stop conditions (back to Rue, no merge): plan has no Services; Serve refuses a non-localhost target, stop at the first refusal, record the error text, try no variant (A2). A POST 403 does not stop the pilot: it is S4's input. After the pilot, the orchestrator writes the S4 decision (D3) into `spike.md` before wave 2 is briefed. The pilot leaves `svc:arcade` live; the merge's deploy then applies all 5.

### D3: origin check and server_name (S4) — decided after the pilot

`server_name`: each app host adds its ts.net name to `nginx_server_aliases`. The tailnet name is not in the repo (R8), so the alias is an nginx regex that needs none: `~^arcade\.[a-z0-9-]+\.ts\.net$` (per host, its service name). Alternative: one `tailnet` variable recorded from the pilot and a literal name — exact, but a value to keep in sync; pick it only if the regex causes trouble in the pilot or tests. The IP stays the primary `server_name` (smoke checks send `Host: {{ nginx_server_name }}`), the `*.home.arpa` alias stays.

Origin fix, two options; the U2 brief names both and the orchestrator picks from `spike.md`:
- **A. nginx header rule** (expected): forward the original scheme only for requests from `tailscale01`: a `map`/`geo` on `$remote_addr` = 192.168.0.230 (a new nginx default, e.g. `nginx_trusted_proxy_addresses: [192.168.0.230]`) choosing `$http_x_forwarded_proto` (what Serve sent, expected `https`), else `$scheme`; `proxy_set_header X-Forwarded-Proto` uses the mapped value. LAN clients keep `http` even if they send their own header. If Serve rewrites `Host` to the target IP, add the same trusted pass-through for `X-Forwarded-Host` and set the apps' `HOST_HEADER` — that touches the 5 `env.j2`, so say so at the post-pilot decision.
- **B. per-app `ORIGIN`** in each app's `env.j2`: pins one origin. SvelteKit's adapter-node then rejects form POSTs from `http://<LAN IP>`, which breaks S4's LAN edge and S5, so B only fits if the pilot shows a reason A cannot work, and then needs Rue's call.

### D4: tests and proof wiring

- `scripts/tests/tailnet-services.sh` (U1): style of `scripts/tests/tailscale.sh` — a stub `tailscale` on `PATH` that succeeds by default (repo learning: tests opt into failure) and records its calls; render the role against a fixture inventory built in the Terraform group shape (`ansible.tf`: `lxc_container_proxmox` → `proxmox_guest`) with the IPs parsed from `hosts.auto.tfvars`; `ansible` calls via python `subprocess` with captured stderr (repo learning). Prints `ok: Scenario: <title>`.
- `scripts/tests/deploy-targets.sh` (U1): fixture gains `role tailscale_services` and `play ansible/playbooks/02_SERVICES/tailnet-services.yml tailscale 'tailscale_services'`; the two router scenarios are rewritten per the delta spec; new scenarios added. Unset `GIT_DIR`, `GIT_INDEX_FILE`, `GIT_WORK_TREE` (already done there; keep it).
- `scripts/tests/app-https.sh` (U2): render `reverse_proxy.conf.j2` with each real app host's vars (as `nginx-reload.sh`/the reverted `nginx-tls.sh` did) and assert server_name, the scheme rule, no redirect/HSTS/:443.
- `scripts/proof.sh`: one sensor per new test, path-triggered like the existing fixture sensors (`TAILNET_SERVICES_FIXTURES_FAILED`, `APP_HTTPS_FIXTURES_FAILED`).

## Contracts

| Name | Owner | Used by |
|---|---|---|
| Playbook `ansible/playbooks/02_SERVICES/tailnet-services.yml`: `hosts: tailscale`, `become: true`, `roles: [tailscale_services]` | U1 | deploy-targets fixtures (U1), runbook (U1, U3), router doc (U3), tfvars comment (U3) |
| `tailscale_services_services`: list of `{name: <svc name>, host: <inventory hostname>}` in `host_vars/tailscale01/vars.yml` (the 5 pairs from the spec) | U1 | U2 (service name per app host for its ts.net alias) |
| `tailscale_services_only` (default `[]`), pilot `-e '{"tailscale_services_only": ["arcade"]}'` | U1 | runbook pilot + rerun steps |
| `tailscale_services_min_version: "1.86.0"`, `tailscale_services_target_port: 80`, `tailscale_services_https_port: 443` | U1 | runbook |
| `openspec/changes/tailscale-https/spike.md` with headings: Client version · Plan · LAN target · Headers at nginx · Form POST · Mechanism notes · S4 decision | U1 (template), orchestrator (evidence + S4 decision) | U2, U3 briefs |
| ts.net alias per app host in `nginx_server_aliases`: regex `~^<svc name>\.[a-z0-9-]+\.ts\.net$` (D3) | U2 | runbook (U3) |
| Test output `ok: Scenario: <title>` in `scripts/tests/tailnet-services.sh`, `scripts/tests/app-https.sh` | U1, U2 | verifier |
| `AGENTS.md` `## Specs` line "Before changing app-https, read openspec/specs/app-https/spec.md." (A3) | U3 | — |
| `docs/tailscale-https.md` sections: Admin console · Pilot · Rollout · Clients · Certificates and expiry · Troubleshooting | U1 creates Admin console + Pilot | U3 completes the rest |

## Risks / Trade-offs

- [R1 Plan has no Services] → pilot stops before merge; fallback (`tailscale serve` per LXC) is a new scope for Rue.
- [R2 Client < 1.86] → preflight assert fails cleanly; upgrade is a separate ⚠ operator run of `01_BASE_CONFIGURATION/tailscale.yml` (the `tailscale` role installs from the stable APT repo; an `apt` upgrade restarts tailscaled, so off-LAN access blips).
- [R3 Serve refuses a LAN target] → pilot stop condition at the first refusal, no variants tried (A2); back to Rue.
- [The /healthz probe makes a `tailscale01` deploy fail when one app is down] → intended (A1): the deploy says which backend is down; the services config is already applied by then, so the other services keep serving.
- [R4 POST 403 over HTTPS] → D3, decided from recorded headers.
- [R5 `tailscale01` is a single point for HTTPS] → accepted; LAN HTTP fallback (S5).
- [R6 Deploys now touch the subnet router] → playbook runs only `tailscale_services`; preflight never changes node state; a refused apply fails the play visibly; only services that differ are cleared, never a correct one, and nothing is reset. The deploy key's sudo on `tailscale01` already existed.
- [R7 Service names in CT logs] → accepted by Rue.
- [R8 Tailnet name unknown in the repo] → role needs none; nginx alias is a regex; runbook reads the name from the admin console or `tailscale status`.
- [App IP changes in `hosts.auto.tfvars` don't select `tailnet-services.yml`] → a terraform-only diff deploys nothing today; the runbook says to rerun `tailnet-services.yml` by `workflow_dispatch` (playbook input `tailnet-services`) after an app IP change.
- [`--check` proves almost nothing for command-driven roles] (repo learning) → the fixture stub tests are the proof; live behaviour is proven by the pilot and post-merge checklist.
- [The merge also redeploys the 5 app playbooks (nginx role + host_vars change)] → expected; each ends with its smoke check and rollback.

## Migration Plan

**Before the pilot (Rue, admin console; orchestrator shows this checklist):**
1. DNS → MagicDNS on.
2. DNS → HTTPS Certificates on (names go to public CT logs, accepted).
3. Services → define `svc:arcade` with port 443 (the other four can wait until before the merge). If the Services page is missing, stop: R1.
4. Access controls: `autoApprovers.services` → `"svc:arcade": ["tag:subnet-router"]` (or approve `tailscale01` as host by hand after the pilot's advertise).
5. Access controls: grant `{"src": ["autogroup:member"], "dst": ["svc:arcade"], "ip": ["443"]}`.
6. On the test devices (phone, laptop): Tailscale DNS on ("Use Tailscale DNS" / `tailscale set --accept-dns=true`).
7. `tailscale version` on `tailscale01` ≥ 1.86 (else ⚠ upgrade first via `01_BASE_CONFIGURATION/tailscale.yml`).
8. Workstation inventory fresh: `scripts/fetch-inventory.sh`.

**Pilot (⚠, Rue's go):** D2 commands; evidence into `spike.md`.

**Before the merge (Rue):** define the other four services, extend `autoApprovers.services` and the grant to all 5 (`svc:life-manager`, `svc:cooking-hub`, `svc:creative-archive`, `svc:notes-archive`).

**Post-merge checklist (for verification.md):**
- [ ] ⚠ Merge to `main`: `deploy.yml` selects `tailnet-services.yml` and the 5 app playbooks; all green; `tailnet-services.yml` verify task passed on `tailscale01`.
- [ ] Phone and laptop (Tailscale DNS on): all 5 `https://<name>.<tailnet>.ts.net` open without a certificate warning, issuer Let's Encrypt.
- [ ] A form save works in each of the 5 apps over HTTPS; one over `http://<LAN IP>` too.
- [ ] `http://<LAN IP>` of each app opens from the LAN, no redirect.
- [ ] Rerun `tailnet-services.yml` (workstation or `workflow_dispatch` with playbook `tailnet-services`): `changed=0` for `tailscale01`.
- [ ] Expiry check from a tailnet device per the runbook shows a date ~90 days out.
- [ ] (optional) `tailscale01` stopped: HTTPS names fail, LAN HTTP works; started again.

**Rollback:** remove the entries from `tailscale_services_services` (or set it to `[]`) and merge: the deploy applies an empty Serve config. The nginx alias and scheme rule are inert without the Services. The admin-console definitions can stay.

## Open Questions

- Exact apply form, `advertise` need and how to read the mode — answered by the pilot (D2 "Mechanism notes").
- Which headers Serve sends (`Host` passed through or rewritten, `X-Forwarded-Proto: https`) — answered by the pilot, decides D3.
