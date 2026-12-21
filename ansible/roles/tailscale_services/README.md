# tailscale_services

Publishes the homelab apps as [Tailscale Services](https://tailscale.com/kb/1552/tailscale-services)
from `tailscale01`: `https://<name>.<tailnet>.ts.net` with a certificate tailscaled
provisions and renews, proxied over HTTP to each app's LAN address. The apps and
their nginx stay as they are. Runbook and admin-console steps: `docs/tailscale-https.md`.

Applied by `ansible/playbooks/02_SERVICES/tailnet-services.yml`, which runs only this
role, so the merge's deploy touches `tailscale01` for the Services and nothing else.
The role never runs `tailscale up`, needs no auth key and handles no certificates of
its own. Joining the tailnet stays with `01_BASE_CONFIGURATION/tailscale.yml`.

## What it does

1. `preflight.yml`: `tailscale status --json` must say `Running` and `tailscale version`
   must be at least `tailscale_services_min_version`. Both run before any `serve` call.
2. `configure.yml`: reads `tailscale serve status --json` and compares it with the wanted
   services (`templates/serve_plan.json.j2`, an in-memory comparison, nothing is written to
   disk). A service is correct when `Services["svc:<name>"].TCP["443"].HTTPS` is true and its
   `Web["<name>.<tailnet>:443"].Handlers["/"].Proxy` is the LAN target. Only services that
   differ are touched: `tailscale serve --service=svc:<name> --https=443 --bg http://<LAN IP>:<port>`,
   then `tailscale serve advertise svc:<name>`. A service that exists in HTTP mode or with
   another target gets `tailscale serve clear svc:<name>` first (`serve --https` refuses a port
   that already serves "http"), and a live service that is not declared in `tailscale_services_services` is cleared. Wanted
   and correct services are never cleared, so a second run changes nothing. The status
   comparison is used instead of `serve get-config --all`, which prints the same JSON for HTTP and
   HTTPS listeners; `serve set-config --all` with `"tcp:443": "http://<ip>:80"` creates a
   plain-HTTP listener. The role uses neither.
3. `verify.yml`: reads the status again and fails naming any service that is missing, not in
   HTTPS mode, aimed at another target or unexpected, then requests `<target><health_path>` (default `/healthz`) from
   `tailscale01` for each service and fails naming the service and its target unless it
   answers 200. The probe goes to the LAN target Serve proxies to, not through the ts.net
   name, because `tailscale01` runs `--accept-dns=false`. A dry run (`--check`) skips it.

A failed health check does not undo the apply: the other services keep serving, and the
deploy says which backend is down.

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `tailscale_services_services` | `[]` | `{name, host}` entries; `host` is an inventory name whose `ansible_host` (from `hosts.auto.tfvars`) is the target. Optional `port` (default `tailscale_services_target_port`) and `health_path` (default `/healthz`) per entry. Set in `host_vars/tailscale01/vars.yml`. |
| `tailscale_services_only` | `[]` | Restrict applying and verifying to these declared service names (the pilot); empty means all. Other declared services are left untouched, an undeclared name fails the play in preflight. |
| `tailscale_services_min_version` | `1.86.0` | Oldest client with Tailscale Services. |
| `tailscale_services_target_port` | `80` | Default port of each app's nginx on the LAN, for entries without `port`. |
| `tailscale_services_https_port` | `443` | Port the Service listens on. |
| `tailscale_services_healthz_timeout` | `5` | Seconds a backend gets to answer its health path. |

Pilot with one service (safe after the rollout too: the other declared services stay live and untouched):

```
ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}'
```

## Tests

`scripts/tests/tailnet-services.sh` runs the real playbook against a stub `tailscale` and a
throwaway local backend, with an inventory built in the Terraform group shape from
`hosts.auto.tfvars`. `--check` proves little here (command tasks are skipped), so live
behaviour is proven by the pilot and the first deploy.
