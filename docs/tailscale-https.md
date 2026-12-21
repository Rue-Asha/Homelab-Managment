# Apps over HTTPS (Tailscale Services)

The 7 apps are reachable at `https://<name>.<tailnet>.ts.net` from any device on
the tailnet. `tailscale01` publishes each app as a Tailscale Service and proxies it
over HTTP to the app's LAN address; tailscaled provisions and renews the certificate
(Let's Encrypt), so there is no certificate handling in this repo. nginx on each app
guest answers HTTP only to `tailscale01` and loopback and returns 403 to every other
peer (`nginx_restrict_to_trusted_proxies`, set on the app hosts). Break-glass paths:
SSH to the guest, or `http://<LAN IP>` from a tailnet device with subnet routes (the
subnet router makes the request arrive from `192.168.0.230`, which is allowed). The
tailnet name is not in the repo: read it from the admin console or `tailscale status`.

| Service | Target |
|---|---|
| `svc:life-manager` | `http://192.168.0.223:80` |
| `svc:arcade` | `http://192.168.0.227:80` |
| `svc:cooking-hub` | `http://192.168.0.228:80` |
| `svc:creative-archive` | `http://192.168.0.229:80` |
| `svc:notes-archive` | `http://192.168.0.232:80` |
| `svc:firefly` | `http://192.168.0.234:80` |
| `svc:firefly-importer` | `http://192.168.0.234:8081` |

The list lives in `ansible/inventory/host_vars/tailscale01/vars.yml`
(`tailscale_services_services`); the addresses come from `hosts.auto.tfvars`. It is
applied by `ansible/playbooks/02_SERVICES/tailnet-services.yml` (role
`tailscale_services`, see its README), which the deploy runs when the playbook, the
role or `host_vars/tailscale01` change.

`svc:firefly` and `svc:firefly-importer` both point at `firefly01`; the importer is on
port 8081 and both are checked at `/health`. Their rollout order is in `docs/firefly.md`.
The Rollout section below describes the first five services.

## Admin console

Done by hand, once, in the Tailscale admin console. Nothing here is code. Tick every
line before the pilot; the pilot needs only `svc:arcade`, the merge needs all seven.
The tailnet name has the form `<name>.<tailnet>.ts.net` (the pilot tailnet was
`tailcfa074`); read yours from this console or `tailscale status`.

- [ ] DNS: **MagicDNS** is on.
- [ ] DNS: **HTTPS Certificates** is on. The service names then appear in the public
  certificate-transparency logs (accepted).
- [ ] Services: **Services, Add service**, name `<name>`, endpoint `tcp:443`, for
  `arcade` first and later `life-manager`, `cooking-hub`, `creative-archive`,
  `notes-archive`, `firefly` and `firefly-importer`. If the console has no Services page, stop: the plan does not
  include them.
- [ ] Access controls: **both** of the following, merged into the existing policy.
  The explicit grant is needed because the default `*` grant does not cover
  services; without it clients resolve the name but HTTPS times out. The auto-approver
  goes into the existing `autoApprovers` block next to `routes`, which stays the only
  `autoApprovers` key in the policy.

  ```json
  "grants": [
    {"src": ["autogroup:member"], "dst": ["svc:life-manager"],     "ip": ["443"]},
    {"src": ["autogroup:member"], "dst": ["svc:arcade"],           "ip": ["443"]},
    {"src": ["autogroup:member"], "dst": ["svc:cooking-hub"],      "ip": ["443"]},
    {"src": ["autogroup:member"], "dst": ["svc:creative-archive"],  "ip": ["443"]},
    {"src": ["autogroup:member"], "dst": ["svc:notes-archive"],     "ip": ["443"]},
    {"src": ["autogroup:member"], "dst": ["svc:firefly"],           "ip": ["443"]},
    {"src": ["autogroup:member"], "dst": ["svc:firefly-importer"],  "ip": ["443"]}
  ],
  "tagOwners": {"tag:subnet-router": ["autogroup:admin"]},
  "autoApprovers": {
    "routes": {"192.168.0.0/24": ["tag:subnet-router"]},
    "services": {
      "svc:life-manager":     ["tag:subnet-router"],
      "svc:arcade":           ["tag:subnet-router"],
      "svc:cooking-hub":      ["tag:subnet-router"],
      "svc:creative-archive": ["tag:subnet-router"],
      "svc:notes-archive":    ["tag:subnet-router"],
      "svc:firefly":          ["tag:subnet-router"],
      "svc:firefly-importer": ["tag:subnet-router"]
    }
  }
  ```

  Add the seven grants to the grants you already have (keep the default `*` grant);
  the `tagOwners` line is the existing one from `docs/tailscale-subnet-router.md`.
  For the pilot, only the `svc:arcade` lines are needed.
- [ ] Client devices (phone, laptop): Tailscale DNS is on, see [Clients](#clients).
- [ ] `tailscale01` runs Tailscale 1.86 or newer: `ssh tailscale01 tailscale version`.
  ⚠ Older: upgrade first with `ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/tailscale.yml`
  (an apt upgrade restarts tailscaled, so off-LAN access blips); the services role
  refuses to run on an older client.
- [ ] The workstation inventory is fresh: `scripts/fetch-inventory.sh`.

## Pilot

⚠ Live and not reversible by `git revert`: the run publishes `svc:arcade` on `tailscale01`
and its name enters the public certificate-transparency logs. Run it only after the
Admin console checklist is ticked and Rue has said go. It proves, with `arcade` alone,
that Serve proxies HTTPS to a LAN (non-localhost) target and records what the apps'
nginx sees, before the merge applies all five. The evidence goes into
`openspec/changes/tailscale-https/spike.md`. The pilot was run on 2026-12-08; this
section is how to repeat it.

Prerequisites: the Admin console checklist, `tailscale01` on 1.86 or newer, a fresh
inventory, the branch checked out in a worktree.

From the worktree root:

```
export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg
scripts/fetch-inventory.sh   # only if ansible/inventory/00-terraform.yml is missing or stale

# dry run, evidence only: command tasks are skipped, so it shows the preflight and the plan
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}' --check --diff

# ⚠ live
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}'

# rerun on the converged node: tailscale01 must report changed=0
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}'
```

`tailscale_services_only` narrows only what is applied and verified. Other declared services
stay live and untouched, so the same command is safe after the rollout; only live services
that are not declared at all are cleared, and a name that is not declared fails the play
before any `serve` call.

The role applies each service with the CLI form, not a JSON config file:

```
tailscale serve --service=svc:arcade --https=443 --bg http://192.168.0.227:80
tailscale serve advertise svc:arcade
```

`tailscale serve status` on `tailscale01` must then show
`https://arcade.<tailnet>.ts.net`. If it shows `http://arcade.<tailnet>.ts.net:443`
the listener is in HTTP mode and the control plane will not register the host, see
[Troubleshooting](#troubleshooting). `tailscale serve get-config --all` prints the same
JSON in both modes, so it cannot tell them apart; read `tailscale serve status --json`
(`Services.svc:<name>.TCP.443.HTTPS` is `true`).

Evidence, each into its heading in `spike.md`:

| Finding | Command |
|---|---|
| Client version (before the run) | `ssh tailscale01 tailscale version` |
| Plan allows Services | the admin console Services page exists and the run's `serve --service` / `advertise` is not refused for plan reasons |
| LAN target | on `tailscale01`: `tailscale serve status` and `tailscale serve status --json`; from a tailnet device: `curl -sv https://arcade.<tailnet>.ts.net/healthz` (200, certificate issuer Let's Encrypt) |
| Headers at nginx | `tcpdump` is not installed on the app guests; add a temporary `log_format` in `/etc/nginx/conf.d/zz-hdr.conf` that logs `$host`, `$http_x_forwarded_proto`, `$http_x_forwarded_for`, `$http_x_forwarded_host`, `$http_origin`, `$http_tailscale_user_login`, load the page from a tailnet device, then remove the file and reload nginx |
| Form POST | from a tailnet device: `curl -si -X POST -H 'Origin: https://arcade.<tailnet>.ts.net' -H 'Content-Type: application/x-www-form-urlencoded' --data x=1 https://arcade.<tailnet>.ts.net/`. A 403 "Cross-site POST form submissions are forbidden" means the origin check fails, any other status means it passes. LAN control: the same against `http://192.168.0.227/` with `Origin: http://192.168.0.227` |
| Mechanism notes | the listener mode in `serve status`, whether the host registered on the Services page, whether the rerun reports `changed=0` |

Stop conditions, back to Rue with no merge:

- The plan has no Services (no Services page, or `serve --service` / `advertise` refused for plan reasons).
- The client is older than 1.86: do the ⚠ upgrade run first, then retry.
- Serve refuses the LAN target `http://192.168.0.227:80`: stop at the first refused
  LAN target, record the error text in `spike.md`, and try no `--tls-terminated-tcp` or
  other variants. A fix for something that is not the target (HTTP mode instead of
  HTTPS, `advertise` needed, idempotence reading the wrong command) is a role change,
  made with its tests first, then the pilot reruns.

A 403 on the POST does not stop the pilot: it is the input for the origin-check decision.
The pilot leaves `svc:arcade` live; the merge's deploy then applies all five.

What the pilot found (2026-12-08, details in `spike.md`):

- `tailscale01` ran 1.104.1, the plan allows Services, and Serve accepts the LAN target.
- Applying through a JSON config file (`serve set-config`) created a plain-HTTP
  listener on 443 and the control plane listed no host. The CLI form above gives an
  HTTPS listener; that is why the role uses it.
- The control plane fetched `/vip-services` from the node only on the first advertise.
  After switching modes the host registered only after `systemctl restart tailscaled`
  on `tailscale01`. Whether a fresh HTTPS-mode advertise needs no restart is shown by
  the other four services at rollout.
- The explicit `autogroup:member` grant and `autoApprovers.services` were both needed.

## Origin check (S4)

The apps' SvelteKit origin check builds the origin from `X-Forwarded-Proto` and `Host`.
Serve keeps `Host` as the ts.net name and sends `X-Forwarded-Proto: https`,
`X-Forwarded-For` (the client's tailnet IP), `X-Forwarded-Host` and
`Tailscale-User-Login`. nginx on each app host therefore trusts `X-Forwarded-Proto`
only when the request comes from `192.168.0.230` (`tailscale01`) and otherwise keeps
`$scheme`. A form POST through the Service passes as `https://<name>.<tailnet>.ts.net`,
a POST from loopback as `http://<LAN IP>`; no per-app `ORIGIN` is set. nginx also
lists the ts.net name as a `server_name`. The stock `default_server` site is removed
on the app guests, so the app vhost is the only server on :80 and its `allow`/`deny`
(tailscale01 and loopback allowed, everyone else 403) covers every `Host` header.

## Clients

Each device that uses the names needs Tailscale DNS on (the Tailscale app's "Use
Tailscale DNS", on Linux `tailscale set --accept-dns=true`). Without it the
`*.ts.net` names do not resolve. `tailscale01` itself keeps `--accept-dns=false`; this
only concerns the client devices. If a Linux workstation's system resolver does not
use MagicDNS, check the name directly: `dig @100.100.100.100 arcade.<tailnet>.ts.net`.

## Certificates and expiry

The certificate is issued by Let's Encrypt through tailscaled, lasts 90 days and is
renewed by tailscaled; this repo has no timer or ACME code. To read the expiry from a
tailnet device:

```
echo | openssl s_client -connect <name>.<tailnet>.ts.net:443 -servername <name>.<tailnet>.ts.net 2>/dev/null | openssl x509 -noout -enddate
```

Right after the first rollout the date is about 90 days out.

## Rollout (after merge)

Live steps are marked ⚠. Each names the `app-https` scenario it answers.

1. Before merging, tick the whole Admin console checklist for all five services
   (definitions, `autoApprovers.services`, grants).
2. ⚠ **Merge to `main`.** `deploy.yml` on the LAN runner `runner01` (not in the
   tailnet) runs `tailnet-services.yml` on `tailscale01` with all five services and the
   five app playbooks; its verify task must pass. *The merge's deploy run is green on
   tailscale01*.
3. If the Services page says "no Service hosts set up" for a service although
   `tailscale01` advertises it, see Troubleshooting (restart tailscaled).
4. Phone and laptop with Tailscale DNS on: open the five
   `https://<name>.<tailnet>.ts.net` URLs, no certificate warning, issuer Let's Encrypt.
   *All five apps open over HTTPS without a warning*; *A device without Tailscale DNS
   does not resolve the names*.
5. Save a form in each app over HTTPS. *Saving a form works over HTTPS in every
   app*; *Other peers cannot set the scheme*.
6. From the LAN, without Tailscale for that request, `curl -sS -o /dev/null -w
   '%{http_code}' http://<LAN IP>/` and `/healthz` of each app, and once with `-H
   'Host: other.example'`: all 403. *The LAN URLs answer 403*.
7. Rerun `tailnet-services.yml` (workstation, or `workflow_dispatch` with playbook
   `tailnet-services`): `changed=0` for `tailscale01`. *A second deploy run reports no
   change*.
8. Check the certificate expiry from a tailnet device (above). *No certificate
   handling of our own*.
9. Optional, ⚠ briefly cuts off access: stop `tailscale01`; the HTTPS names fail,
   `http://<LAN IP>` answers 403 from the LAN, SSH to a guest works; start it again.
   *tailscale01 down leaves the apps unreachable except via SSH*.

After an app's LAN IP changes, update `hosts.auto.tfvars`, merge, and the deploy
reapplies the services; to reapply without a code change, run `tailnet-services.yml`
via `workflow_dispatch` (playbook `tailnet-services`).

## Troubleshooting

- **The name does not resolve**: the device has no Tailscale DNS, see [Clients](#clients).
  Check with `dig @100.100.100.100 <name>.<tailnet>.ts.net`.
- **The Services page says "no Service hosts set up" although `tailscale01`
  advertises**: the control plane did not re-fetch the node's services (it asks via
  `c2n: GET /vip-services` only on the first advertise). Fix: `systemctl restart tailscaled`
  on `tailscale01`. The subnet router drops for a few seconds, so ask Rue first. The
  service is then approved by `autoApprovers.services` without a click; a service that
  still waits for approval means the auto-approver entry is missing.
- **The name resolves but HTTPS times out, and `ip route get <VIP>` on the client goes
  via the LAN gateway**: the client has no grant for the service. Add the
  `autogroup:member` grant for `svc:<name>` on 443; the default `*` grant does not
  cover services.
- **`tailscale serve status` shows `http://<name>…:443`**: the listener is in HTTP mode.
  On `tailscale01` run `tailscale serve clear svc:<name>`, then the CLI form
  (`tailscale serve --service=svc:<name> --https=443 --bg http://<LAN IP>:80`,
  `tailscale serve advertise svc:<name>`), or rerun the playbook.
- **A ts.net request returns 404 or 405 from nginx**: the app's nginx has no
  `server_name` for the ts.net name. Check `nginx_server_aliases` in the app's
  host_vars and rerun the app playbook.
- **403 from nginx on `http://<LAN IP>`**: expected for every peer except
  `tailscale01` and loopback. If a ts.net request returns 403 from nginx, check that
  `192.168.0.230` is in `nginx_trusted_proxy_addresses`.
- **403 "Cross-site POST form submissions are forbidden"**: the app saw `http` or a
  different host. Check that the request comes from `192.168.0.230` and carries
  `X-Forwarded-Proto: https`, see [Origin check](#origin-check-s4).
- **`tailscale01` is down**: the HTTPS names stop answering and `http://<LAN IP>` stays
  403 from the LAN. Break-glass is SSH to the guest. Off-LAN access also needs
  `tailscale01`.

## Rollback

Remove the entries from `tailscale_services_services` in
`ansible/inventory/host_vars/tailscale01/vars.yml` (or set it to `[]`) and merge: the
deploy removes the services from the Serve config. The nginx alias and scheme rule stay
and are inert without the Services. The HTTP lockdown stays too: to reopen plain HTTP
on the LAN, set `nginx_restrict_to_trusted_proxies: false` in the app's host_vars and
rerun its playbook. The admin-console definitions, grants and auto-approvers can stay.
