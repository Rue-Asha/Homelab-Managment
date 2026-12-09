## Why

Since tailscale-https the 5 apps answer over HTTPS through Tailscale Services on `tailscale01`, but nginx on each app guest still answers plain HTTP on :80 to every LAN client. Rue wants the apps reachable only through the tailnet. The Services reach the guests from `192.168.0.230` (tailscale01), so nginx can allow that peer plus loopback (deploy smoke checks, restore play) and deny everyone else.

## What Changes

- `roles/nginx` reverse-proxy vhost gets an opt-in switch `nginx_restrict_to_trusted_proxies` (default `false`). When true, the server block emits `allow` for each `nginx_trusted_proxy_addresses` entry plus `127.0.0.1` and `::1`, then `deny all` (403). The allow list is the existing trusted-proxy list, not a second one.
- The 5 app hosts (`life-manager01`, `rues-arcade01`, `rues-cooking-hub01`, `creative-archive01`, `notes-archive01`) set the switch to `true` and `nginx_remove_default_site: true`, and lose their `*.home.arpa` entry in `nginx_server_aliases` (ts.net regex alias and IP `server_name` stay).
- Default-server decision (scope R3): the stock Debian `default_server` site is removed on the 5 hosts. Our vhost is then the only server on :80 and so answers every Host header, and its deny covers a LAN request with a foreign Host. No second `default_server` block, no exception.
- The nginx role is used only by the 5 app playbooks (`life-manager`, `rues-arcade`, `rues-cooking-hub`, `creative-archive`, `notes-archive`); `pihole` has no nginx and `tailscale01` does not use the role. The switch defaults to `false`, so any other host that enables the vhost renders exactly what it renders today.
- `app-https` spec: requirement "Plain HTTP on the LAN IP stays as fallback" is renamed and modified; the ts.net-name, origin-check and "5 apps answer" requirements are modified where they mention the `home.arpa` alias or the LAN fallback; one runbook requirement is added.
- `docs/tailscale-https.md` and `roles/nginx/README.md` drop the fallback wording; break-glass is SSH to the guest, or `http://<LAN IP>` from a tailnet device with subnet routes (arrives from `192.168.0.230`, allowed).
- Tests: `scripts/tests/app-https.sh` `t_alias` and `t_lan` change meaning and are rewritten per the modified spec, not loosened; `t_plain` keeps its assertions (still true) under the renamed requirement.

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `app-https`: the LAN-fallback requirement becomes an allow/deny requirement (tailscale01 and loopback only); the vhost no longer answers to `*.home.arpa`; the "tailscale01 down" and LAN-form-POST scenarios change; the runbook gains the break-glass paths.

## Non-Goals

- nftables or Proxmox firewall (packet drop, other ports); Rue chose nginx allow/deny, nothing but :80 and :22 listens.
- Restricting SSH :22; deploy needs it from runner01.
- A workstation break-glass exception; nobody besides tailscale01 (and loopback).
- Pi-hole and Proxmox UIs; they are not app guests.
- Changing the Tailscale Services or the tailnet policy.

## Done criteria

- [ ] `scripts/proof.sh --all` is green and its output names the new and rewritten "Scenario: ..." tests.
- [ ] From the LAN without Tailscale, `http://<LAN IP>` of each app returns 403.
- [ ] All 5 `https://<name>.<tailnet>.ts.net` still open and save a form from a tailnet device.
- [ ] The deploy on main is green (smoke checks and the tailnet-services verify pass).
- [ ] No `home.arpa` remains in the app host_vars, the docs or the app-https spec.

## Appetite

One evening. Exceeding it means renegotiating scope.

## Post-merge checklist

For `verification.md`; these are live checks, not tasks. The merge's deploy is the live step and needs Rue's go via the ship policy (`pr`).

1. The deploy run on main is green: five app playbooks (loopback smoke checks pass) and `tailnet-services.yml` (verify from tailscale01 passes).
2. From the workstation on the LAN, Tailscale not used for that request: `curl -sS -o /dev/null -w '%{http_code}' http://<LAN IP>/` and `/healthz` return 403 for each of the 5 apps; `curl -H 'Host: other.example' http://<LAN IP>/` returns 403 too.
3. From a phone or laptop with Tailscale DNS on: the 5 `https://<name>.<tailnet>.ts.net` URLs load, and a form saves in each app.
4. From a tailnet device with subnet routes: `http://<LAN IP>` answers (break-glass over the tailnet).
5. Optional, briefly cuts off access: stop `tailscale01`; HTTPS names and LAN HTTP both fail, SSH to a guest works; start it again.
6. Rerun `tailnet-services.yml`: `changed=0`.

## Additions

- none
