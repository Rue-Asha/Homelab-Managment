# Spike: Tailscale Services on tailscale01 (pilot with arcade)

Evidence from the pilot in `docs/tailscale-https.md` ("Pilot"), run from the branch with
`-e '{"tailscale_services_only": ["arcade"]}'`. The builder wrote the commands, the
orchestrator fills in the results. Tailnet name: `tailcfa074`. Pilot run 2026-12-08 by the orchestrator on Rue's go.

## Client version

Command: `ssh tailscale01 tailscale version` (before the run; below 1.86 stops the pilot)

Result: `1.104.1` on tailscale01 (≥ 1.86, no upgrade needed). Workstation client 1.104.7.

## Plan

Command: admin console Services page exists; the run's `tailscale serve set-config --all` and `advertise` are not refused for plan reasons

Result: allowed. The admin console has a Services page; Rue defined `svc:arcade` (endpoint `tcp:443`, IPv4 `100.74.180.96`, IPv6 `fd7a:115c:a1e0::2a33:b461`). No plan refusal from `set-config`, `advertise` or `serve --service`.

## LAN target

Command: on `tailscale01`: `tailscale serve status --json` and `tailscale serve get-config --all`; from a tailnet device: `curl -sv https://arcade.<tailnet>.ts.net/healthz`

Result: works. `http://192.168.0.227:80` was accepted as target, no refusal (A2 stop condition not hit). After the fixes below: `curl -sv https://arcade.tailcfa074.ts.net/healthz` → TLS verified, `subject: CN=arcade.tailcfa074.ts.net`, `issuer: C=US; O=Let's Encrypt; CN=YE2`, `expire date: Mar  8 19:49:16 2027 GMT`, HTTP/2. Status 404, because nginx on rues-arcade01 has no `server_name` for the ts.net name yet and the `default_server` answers (U2). `/healthz` straight on the LAN IP: 200, also from tailscale01.

## Headers at nginx

Command: on `rues-arcade01`: `sudo timeout 60 tcpdump -i any -A -s0 'tcp dst port 80 and src host 192.168.0.230'` while the page loads from a tailnet device (`Host`, `X-Forwarded-Proto`, `X-Forwarded-Host`, `X-Forwarded-For`)

Result: tcpdump is not installed on rues-arcade01; a temporary `log_format` in `/etc/nginx/conf.d/zz-hdr.conf` (removed and reloaded right after) logged, for requests via the service from 192.168.0.230:

```
GET /healthz host=arcade.tailcfa074.ts.net xfp=https xff=fd7a:115c:a1e0::9733:ae78 xfh=arcade.tailcfa074.ts.net fwd=- origin=- tsuser=Rue-Asha@github
POST /       host=arcade.tailcfa074.ts.net xfp=https xff=fd7a:115c:a1e0::9733:ae78 xfh=arcade.tailcfa074.ts.net fwd=- origin=https://arcade.tailcfa074.ts.net tsuser=Rue-Asha@github
GET /healthz host=192.168.0.227 xfp=- xff=- xfh=- (LAN control)
```

Serve keeps `Host` as the ts.net name and sends `X-Forwarded-Proto: https`, `X-Forwarded-For` (client tailnet IP), `X-Forwarded-Host` and `Tailscale-User-Login`.

## Form POST

Command: `curl -si -X POST -H 'Origin: https://arcade.<tailnet>.ts.net' -H 'Content-Type: application/x-www-form-urlencoded' --data x=1 https://arcade.<tailnet>.ts.net/`; LAN control: `curl -si -X POST -H 'Origin: http://192.168.0.227' -H 'Content-Type: application/x-www-form-urlencoded' --data x=1 http://192.168.0.227/`

Result: not yet testable against the app: the POST reaches nginx with `Origin: https://arcade.tailcfa074.ts.net` and `X-Forwarded-Proto: https`, but lands in the `default_server` (405) until U2 adds the ts.net `server_name`. The app-level POST check moves to U2's scenario and the post-merge checklist.

LAN control (2026-12-08, after the pilot): `POST http://192.168.0.227/` with `Origin: http://192.168.0.227` → **405** (origin check passed; `/` has no form action), with `Origin: https://evil.example` → **403** (SvelteKit's cross-site check). So the origin check is live on the LAN and same-origin LAN POSTs pass. The HTTPS POST against the app needs U2's `server_name` alias deployed; it is on the post-merge checklist (form save in each app).

## Mechanism notes

Command: the pilot runs themselves (`ansible-playbook ansible/playbooks/02_SERVICES/tailnet-services.yml -e '{"tailscale_services_only": ["arcade"]}'`, live run and rerun with `changed=0`): whether `set-config` needed `advertise`, the endpoint spelling that worked, whether `get-config --all` round-trips the rendered JSON

Result:
- **Bug in the role (needs a fixer before U2/U3 merge):** `set-config --all` with `"tcp:443": "http://192.168.0.227:80"` creates a plain-HTTP listener on 443 (`serve status`: `http://arcade.tailcfa074.ts.net:443`, JSON `TCP.443.HTTP: true`). The control plane listed no Service host in that state. `tailscale serve --service=svc:arcade --https=443 --bg http://192.168.0.227:80` (after `tailscale serve clear svc:arcade`) gives `TCP.443.HTTPS: true` and `https://arcade.tailcfa074.ts.net`. `get-config --all` prints the identical JSON in both modes, so it cannot detect the mode: idempotence must compare `serve status --json` (`Services.svc:<n>.TCP.443.HTTPS` and the `Web` proxy target), and apply must use the `serve --service … --https=443` CLI (switching an existing HTTP listener needs `serve clear svc:<n>` first; `serve --https` refuses with `port 443 is already serving "http"`).
- `advertise` was needed and is persisted in prefs (`AdvertiseServices: [svc:arcade]`).
- The control plane fetched `c2n: GET /vip-services` only on the first advertise; after switching to HTTPS it registered the host only after `systemctl restart tailscaled` on tailscale01 (Rue's go). Then `autoApprovers.services` approved it without a click, and the VIP route reached clients within seconds. Whether a fresh HTTPS-mode advertise registers without a restart is unknown; the remaining four services will show it at rollout.
- Pilot playbook runs: dry run clean (only `svc:arcade`), live run ok=16 changed=4, rerun changed=0 (before the CLI fix-up).
- Admin-console prerequisites that mattered: service defined, policy grant `autogroup:member → svc:arcade:443` (the `*` grant does not cover services), `autoApprovers.services`.

## S4 decision

Command: none; the orchestrator reads the sections above and picks design D3 option A (nginx header rule) or B (per-app `ORIGIN`, needs Rue's call)

Result: **Option A** (nginx header rule): nginx trusts `$http_x_forwarded_proto` only when `$remote_addr` is 192.168.0.230 and otherwise keeps `$scheme`. Serve already sends `Host: arcade.tailcfa074.ts.net` and `X-Forwarded-Proto: https`, so the SvelteKit origin (`PROTOCOL_HEADER=x-forwarded-proto` + `Host`) becomes `https://arcade.tailcfa074.ts.net`, matching the browser's `Origin`. No `X-Forwarded-Host`/`HOST_HEADER` needed (Host is preserved). No per-app `ORIGIN` (B), so LAN HTTP POSTs keep working.
