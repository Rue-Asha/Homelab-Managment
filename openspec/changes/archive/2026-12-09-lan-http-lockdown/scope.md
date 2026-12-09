# Scope: lan-http-lockdown

Triage: tweak + live — restrict HTTP on the 5 app guests to tailscale01 and loopback via nginx allow/deny, drop the *.home.arpa aliases; modifies the app-https LAN-fallback requirement. Appetite: one evening.

## Problem
Since tailscale-https (PR #85) the 5 apps are reachable over HTTPS through Tailscale Services on tailscale01, but nginx on each app guest still answers plain HTTP on :80 to every LAN client. Rue wants the apps reachable only through the tailnet.

## Flows
- Tailnet device → `https://<name>.<tailnet>.ts.net` → Service on tailscale01 → `http://<LAN IP>:80` from 192.168.0.230 → allowed → app (unchanged).
- Tailnet device with subnet routes → `http://<LAN IP>` → subnet router SNAT → arrives from 192.168.0.230 → allowed (break-glass over the tailnet).
- LAN client without Tailscale → `http://<LAN IP>` or `http://<app>.home.arpa` → 403.
- Deploy: runner01 → SSH → smoke check `http://127.0.0.1/healthz` on the guest → allowed (loopback).

## In scope
- **S1** nginx on the 5 app vhosts allows only `nginx_trusted_proxy_addresses` (default `[192.168.0.230]`) and loopback (`127.0.0.1`, `::1`) and denies every other client with 403.
  - edges: request from tailscale01 → proxied as today; request from 127.0.0.1 (smoke check, restore play) → 200; request from another LAN address (e.g. 192.168.0.143, runner01 .224) → 403; IPv6 LAN client → 403; the `default_server` block (`server_name _`) must not become a way around it (a LAN request with a foreign Host header → 403 or no app content); `/healthz` gets no exception for LAN clients.
- **S2** The allow list is one variable shared with the trusted-proxy scheme rule (no second list); other nginx users of the role that don't set it are unaffected (default keeps today's behaviour where the role is used outside the 5 apps, if any).
  - edges: a host that sets an empty list → only loopback allowed.
- **S3** The `*.home.arpa` aliases are removed from `nginx_server_aliases` on the 5 app hosts; the ts.net regex alias and the IP `server_name` stay (smoke checks use the IP as Host).
  - edges: none (vars only; Pi-hole has no home.arpa entries — checked).
- **S4** Spec and docs follow: `app-https` requirement "Plain HTTP on the LAN IP stays as fallback" becomes "HTTP on the app guests answers only tailscale01 and loopback" (MODIFIED, with the fallback scenarios replaced, "tailscale01 down leaves the LAN fallback working" replaced by "tailscale01 down: apps unreachable except via SSH"); `docs/tailscale-https.md` drops the fallback wording, runbook steps and troubleshooting updated (break-glass = SSH, or `http://<LAN IP>` from a tailnet device with subnet routes).
  - edges: none (docs/spec).
- **S5** Offline tests in `proof` (`scripts/tests/app-https.sh`) pin S1–S3; post-merge live check from the workstation (LAN, Tailscale off for that request or a non-tailnet path) gets 403, HTTPS via ts.net still 200, deploy green.
  - edges: existing `t_lan` / `t_plain` fixtures that simulate LAN clients are rewritten per the modified spec, not loosened.

## Non-goals
- nftables or Proxmox firewall (packet drop, other ports) — Rue chose nginx allow/deny; nothing but :80 and :22 listens.
- Restricting SSH :22 — deploy needs it from runner01.
- A workstation break-glass exception — Rue: nobody besides tailscale01.
- Pi-hole and Proxmox UIs — not app guests.
- Changing the Tailscale Services or the tailnet policy.

## Codebase touchpoints
- `ansible/roles/nginx/templates/reverse_proxy.conf.j2` — `map $remote_addr` trust rule exists; add allow/deny (explorer).
- `ansible/roles/nginx/defaults/main.yml:12` — `nginx_trusted_proxy_addresses: [192.168.0.230]` (explorer).
- `ansible/inventory/host_vars/{life-manager01,rues-arcade01,rues-cooking-hub01,creative-archive01,notes-archive01}/vars.yml` — `nginx_server_aliases` with `*.home.arpa` (explorer, rg).
- `ansible/roles/<app>/defaults/main.yml:45-48` smoke URL `http://127.0.0.1/healthz`; `ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml:131-133` healthz via loopback (explorer).
- `ansible/roles/tailscale_services/tasks/verify.yml:25-28` — /healthz from tailscale01 → allowed (explorer).
- `scripts/tests/app-https.sh:114, 141-154` — `t_lan`, `t_plain` (explorer).
- `openspec/specs/app-https/spec.md:180-182, 199-202, 209-220`; `docs/tailscale-https.md:6-7, 209, 217-218, 248` (explorer).

## Risks
- R1 A consumer of :80 was missed → resolved: explorer found only loopback checks and tailscale01; deploy is SSH.
- R2 Losing access when tailscale01 is down → accepted by Rue: break-glass is SSH to the guest.
- R3 The nginx `default_server` (`server_name _`) still serves the welcome page to LAN clients → in S1 edges (must not leak app content; deny there too or accept the static page — planner decides, scenario pins it).

## Decisions
- nginx allow/deny, not nftables/Proxmox firewall — Rue (smallest, reuses the trust list; 403 instead of drop).
- Allowed: tailscale01 + loopback only — Rue.
- Remove `*.home.arpa` aliases — Rue.

## Done when
- From the LAN without Tailscale, `http://<LAN IP>` of each app returns 403.
- All 5 `https://<name>.<tailnet>.ts.net` still open and save from a tailnet device.
- Deploy on main is green (smoke checks and tailnet-services verify pass); `proof` green.

## Split off
- none
