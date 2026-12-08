# Scope: tailscale-https

Triage: feature + live — HTTPS for the 5 apps via Tailscale Services on tailscale01, replaces the reverted deSEC plan. Appetite: one to two evenings.

## Problem
Rue's 5 homelab apps run on plain HTTP via LAN IPs. The deSEC/Let's Encrypt plan (#83) was reverted in #84 because dedyn.io registration is closed, so there is still no HTTPS and no renewal.

## Flows
- Use an app: tailnet device with MagicDNS → `https://<name>.<tailnet>.ts.net` → Tailscale Service on tailscale01 (TLS, auto cert) → `http://<app LAN IP>:80` (nginx) → app.
- Fallback: LAN device → `http://<app LAN IP>` → nginx → app (unchanged).
- Change services: edit host_vars/role → PR → merge → deploy workflow runs the new 02_SERVICES playbook on tailscale01 → services config applied.
- Pilot: operator runs the new playbook against tailscale01 with only `arcade` before merge (⚠, Rue's go), checks it, then the merge rolls out all 5.

## In scope
- **S1** spike (wave 1, ⚠ live, pilot `arcade`): tailscale01 publishes `svc:arcade` → `https://arcade.<tailnet>.ts.net` proxying to `http://192.168.0.227:80`, a tailnet browser opens it without a cert warning. The spike records: tailscale01 client version (≥ 1.86 needed), whether the plan allows Services, whether HTTPS to a LAN target works, which `Host` / `X-Forwarded-*` headers reach nginx, and whether a form POST succeeds.
  - edges: client < 1.86 → upgrade is its own ⚠ step via the existing tailscale role; plan has no Services → stop, back to Rue (fallback: `tailscale serve` per LXC); Serve refuses the LAN target → stop at the first refusal and go back to Rue, no `--tls-terminated-tcp`/set-config variants (Gate 1 addition A2, Rue: no); POST 403 → S4 decides the fix from the recorded headers.
- **S2** Services config as code: a role (e.g. `tailscale_services`) and a playbook in `ansible/playbooks/02_SERVICES/` targeting group `tailscale`, which apply the 5 services (`life-manager`, `arcade`, `cooking-hub`, `creative-archive`, `notes-archive` → their LAN IP :80) declaratively on tailscale01. `deploy-targets.sh` picks it up when the playbook, role or tailscale01/tailscale vars change.
  - edges: second run → changed=0; a service removed from vars → removed from the live config; tailscaled down or config rejected → play fails loudly, other services untouched; the playbook never runs `tailscale up`, never needs an auth key, and runs only this role (so a `common` change does not deploy tailscale01).
- **S3** Each of the 5 apps answers at `https://<name>.<tailnet>.ts.net` from any tailnet device with MagicDNS, with a valid Let's Encrypt cert issued and renewed by tailscaled (no timer of our own).
  - edges: device without Tailscale DNS → name doesn't resolve (runbook note); tailscale01 down → HTTPS down, LAN fallback still works.
- **S4** Form POSTs and logins work over HTTPS on every app (SvelteKit origin check passes); nginx accepts the ts.net name as `server_name` next to the IP and `*.home.arpa` aliases.
  - edges: requests via HTTP on the LAN IP keep passing the origin check; fix mechanism (nginx header rule vs per-app `ORIGIN`) chosen from S1's recorded headers.
- **S5** `http://<LAN IP>` keeps working unchanged as fallback: no redirect, no HSTS.
  - edges: none (no change to the :80 server beyond the extra server_name).
- **S6** Deploy verify for tailscale01: after applying, the play checks that all configured services are present and serving (e.g. via `tailscale serve status --json` on tailscale01), since the LAN runner is not in the tailnet.
  - edges: a service missing after apply → play fails; a configured service whose backend `/healthz` doesn't answer through the service → play fails (Gate 1 addition A1, Rue: yes).
- **S7** Docs and specs: runbook `docs/tailscale-https.md` (admin console: MagicDNS on, HTTPS certs on, service definitions, approval/auto-approval for tag:subnet-router, ACL grant `autogroup:member` → services; pilot steps; how to check expiry from a tailnet device), new spec `app-https`, amended `tailscale-subnet-router` spec (no longer IP-only; deploys now touch tailscale01 for services only), updated hosts.auto.tfvars comment ("never by a deploy"), and the `app-https` line in AGENTS.md `## Specs` added during the build, not at archive (Gate 1 addition A3, Rue: yes).
  - edges: none (docs).
- **S8** Repo tests in `proof`: rendered services config for the 5 apps (names, targets), deploy-targets selecting the new playbook for its paths and not for unrelated ones, nginx server_name containing the ts.net name.
  - edges: none (offline tests).

## Non-goals
- HTTPS on LAN devices without Tailscale — Rue: every device that uses the apps has Tailscale.
- HTTPS for Pi-hole and Proxmox UIs — not app traffic, separate change if wanted.
- ACL/policy as code — stays pasted by hand in the admin console, as today.
- Automated cert-expiry monitoring from the runner — runner is not in the tailnet; tailscaled renews, runbook has the manual check.
- HSTS or redirecting HTTP to HTTPS — HTTP on the LAN IP stays as fallback.
- Updating the app repos' "plain HTTP / no TLS" README lines — cross-repo docs, separate chore.
- Re-landing anything from the deSEC change (`acme_cert`, `dns.hosts`, dedyn.io names).
- Cleaning up the old `flow/https-certs` and `flow/revert-https-certs` branches/worktrees — separate housekeeping.

## Codebase touchpoints
- `ansible/roles/tailscale/` — existing role on tailscale01 (install, `tailscale up` with prompted key, `tailscale_accept_dns: false`, tag:subnet-router); untouched except possibly a version upgrade (explorer: Tailscale today).
- `ansible/playbooks/01_BASE_CONFIGURATION/tailscale.yml` — operator-only; stays (explorer).
- `ansible/playbooks/02_SERVICES/` — new playbook for group `tailscale`; `scripts/deploy-targets.sh:20` scans only this dir, selection logic at :182–190 (explorer: deploy targeting).
- `terraform/environments/homelab/hosts.auto.tfvars:113–124` — comment "never by a deploy" for tailscale01 changes; arcade LAN IP :67 = 192.168.0.227 (explorer).
- tailscale01 is in `proxmox_guest` and the runner's deploy key reaches it (`guest_bootstrap` default) (explorer).
- `ansible/roles/nginx/templates/reverse_proxy.conf.j2`, `ansible/inventory/host_vars/<app>/vars.yml` (`nginx_server_name`, `nginx_server_aliases`), `<app>_smoke_headers` — server_name gains the ts.net name (explorer: app LXCs).
- `ansible/roles/<app>/templates/env.j2` — `PROTOCOL_HEADER=x-forwarded-proto`, no ORIGIN; nginx sends `X-Forwarded-Proto $scheme` (= http behind Serve) (explorer).
- `openspec/specs/tailscale-subnet-router/spec.md` — "IP-only" scope amended; `app-https` spec is new (the reverted one at c3dca7d is reference only).
- `scripts/proof.sh`, `scripts/tests/` — new test scripts hook in here.

## Risks
- R1 Tailnet plan doesn't include Tailscale Services → spike S1; fallback per-LXC `tailscale serve` goes back to Rue.
- R2 tailscale01 client older than 1.86 → spike S1; upgrade as ⚠ step.
- R3 Serve with HTTPS to a LAN (non-localhost) target unconfirmed → spike S1.
- R4 Origin check: Serve → nginx over http makes `X-Forwarded-Proto` http → POST 403 → S4, fix chosen from S1 evidence.
- R5 tailscale01 is a single point for HTTPS → accepted: LAN HTTP fallback (S5).
- R6 Deploys now touch tailscale01 (subnet router) → accepted: playbook runs only the services role, never `tailscale up`; S2 edges.
- R7 Service names appear in public CT logs → accepted by Rue (full app names).
- R8 Tailnet name unknown in the repo → resolved: services are named `svc:<name>`, the role needs no tailnet name; runbook and verify use the name from the admin console / `tailscale status`.

## Decisions
- Tailscale Services on tailscale01 (way A), not tailscale in each LXC or `tailscale cert` + nginx TLS — smallest change, apps untouched, automatic renewal (Rue).
- dedyn.io/deSEC dropped — registration closed (Rue tried several names).
- LAN devices without Tailscale stay on HTTP — Rue.
- HTTP on LAN IP stays as fallback — Rue.
- Service names = full app names: life-manager, arcade, cooking-hub, creative-archive, notes-archive — Rue.
- Services config is applied by the deploy workflow via a 02_SERVICES playbook, not operator-only — Rue.
- Pilot with `arcade` (smallest, low stakes, 192.168.0.227) before rolling out all 5 — Rue chose pilot-first; arcade picked by orchestrator.
- Access: grant for all tailnet members (`autogroup:member`) — Rue.

## Done when
- From a tailnet device (phone + laptop), all 5 `https://<name>.<tailnet>.ts.net` URLs open without a certificate warning, and saving a form works in each app.
- `http://<LAN IP>` of each app still works.
- The deploy run on main after merge is green and a rerun of the services playbook reports changed=0.
- `docs/tailscale-https.md` describes the admin-console steps and the expiry check; `proof` is green.

## Split off
- none
