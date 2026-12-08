## Why

Rue's 5 homelab apps run on plain HTTP via LAN IPs. The deSEC/Let's Encrypt plan (#83) was reverted in #84 because dedyn.io registration is closed, so there is still no HTTPS and no renewal. Tailscale Services on the existing subnet router `tailscale01` give every app a `https://<name>.<tailnet>.ts.net` name with a Let's Encrypt certificate that tailscaled issues and renews, without touching the app LXCs' TLS setup or needing an external DNS account.

## What Changes

- New role `tailscale_services` and playbook `ansible/playbooks/02_SERVICES/tailnet-services.yml` (group `tailscale`, only this role): declares the 5 Tailscale Services `svc:life-manager`, `svc:arcade`, `svc:cooking-hub`, `svc:creative-archive`, `svc:notes-archive`, each terminating HTTPS on :443 and proxying to its app's LAN IP on :80 (nginx). Applied declaratively and idempotently, checks tailscaled is running first, never runs `tailscale up` and never needs an auth key, and verifies after applying that every configured service is present and its backend answers `/healthz` through the service's target.
- Deploy: a merge that changes the new playbook, its role or `tailscale01`'s vars now runs `tailnet-services.yml` on `tailscale01` (services only). A `common` or `tailscale` role change still deploys nothing there.
- Pilot first: before merge, the operator runs the playbook against `tailscale01` with only `arcade` enabled (⚠, Rue's go) and records the spike evidence (client version, plan, LAN target, headers, form POST). A refused LAN target stops the pilot at the first refusal; no workaround is tried.
- nginx on the 5 app hosts also answers to the app's ts.net name, and requests arriving through the Service pass SvelteKit's origin check; the mechanism (nginx header rule vs per-app `ORIGIN`) is chosen from the pilot's recorded headers. `http://<LAN IP>` stays unchanged as fallback: no redirect, no HSTS.
- Docs and specs: runbook `docs/tailscale-https.md` (admin console steps, pilot, rollout, expiry check), amended `docs/tailscale-subnet-router.md` and `tailscale-subnet-router` spec (deploys now touch `tailscale01` for services only; not IP-only any more), updated `hosts.auto.tfvars` comment, and the `app-https` line in `AGENTS.md` `## Specs`.
- Offline tests in `proof`: rendered services config, deploy-targets selection, nginx server_name and origin handling.

## Non-Goals

- HTTPS on LAN devices without Tailscale — Rue: every device that uses the apps has Tailscale.
- HTTPS for Pi-hole and Proxmox UIs — not app traffic, separate change if wanted.
- ACL/policy as code — stays pasted by hand in the admin console, as today.
- Automated cert-expiry monitoring from the runner — runner is not in the tailnet; tailscaled renews, runbook has the manual check.
- HSTS or redirecting HTTP to HTTPS — HTTP on the LAN IP stays as fallback.
- Updating the app repos' "plain HTTP / no TLS" README lines — cross-repo docs, separate chore.
- Re-landing anything from the deSEC change (`acme_cert`, `dns.hosts`, dedyn.io names).
- Cleaning up the old `flow/https-certs` and `flow/revert-https-certs` branches/worktrees — separate housekeeping.

## Done criteria

- [ ] From a tailnet device (phone + laptop), all 5 `https://<name>.<tailnet>.ts.net` URLs open without a certificate warning, and saving a form works in each app.
- [ ] `http://<LAN IP>` of each app still works.
- [ ] The deploy run on main after merge is green and a rerun of the services playbook reports `changed=0`.
- [ ] `docs/tailscale-https.md` describes the admin-console steps and the expiry check; `scripts/proof.sh --all` is green.

## Appetite

One to two evenings.

## Capabilities

### New Capabilities
- `app-https`: the 5 apps over HTTPS via Tailscale Services on `tailscale01` — services config as code, deploy and verify on `tailscale01`, pilot spike, nginx names and origin handling on the app hosts, LAN HTTP fallback, runbook.

### Modified Capabilities
- `tailscale-subnet-router`: CD now configures the router's Tailscale Services (only those, via `02_SERVICES/tailnet-services.yml`); off-LAN access is no longer IP-only; the docs drop the "no 02_SERVICES playbook" warning for `tailscale01`.

## Impact

- New: `ansible/roles/tailscale_services/`, `ansible/playbooks/02_SERVICES/tailnet-services.yml`, `scripts/tests/tailnet-services.sh`, `scripts/tests/app-https.sh`, `docs/tailscale-https.md`, `openspec/changes/tailscale-https/spike.md`.
- Changed: `ansible/inventory/host_vars/tailscale01/vars.yml`, `ansible/roles/nginx/` (template/defaults/README), the 5 app host_vars, possibly the 5 app roles' `env.j2` (only if S4 picks `ORIGIN`), `scripts/tests/deploy-targets.sh`, `scripts/proof.sh`, `docs/tailscale-subnet-router.md`, `terraform/environments/homelab/hosts.auto.tfvars` (comment only, no plan change).
- External, by hand in the Tailscale admin console: MagicDNS, HTTPS certificates, 5 service definitions, service approval for `tag:subnet-router`, grant `autogroup:member` → services. Service names appear in public CT logs (accepted).
- Live: the pilot runs against `tailscale01` before merge (⚠). Merging deploys `tailnet-services.yml` on `tailscale01` and the 5 app playbooks (nginx change). `tailscale01` becomes a single point for HTTPS; LAN HTTP remains the fallback.
