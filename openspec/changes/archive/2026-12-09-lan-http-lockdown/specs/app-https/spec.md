## RENAMED Requirements

- FROM: `### Requirement: Plain HTTP on the LAN IP stays as fallback`
- TO: `### Requirement: HTTP on the app guests answers only tailscale01 and loopback`

## MODIFIED Requirements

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

## ADDED Requirements

### Requirement: The runbook documents the HTTP lockdown and its break-glass paths

`docs/tailscale-https.md` and `ansible/roles/nginx/README.md` SHALL describe that the app guests answer HTTP only to `tailscale01` and loopback, name the variable `nginx_restrict_to_trusted_proxies` and its default, and give the two break-glass paths: SSH to the guest, and `http://<LAN IP>` from a tailnet device with subnet routes (the subnet router makes it arrive from `192.168.0.230`). The docs SHALL NOT call plain LAN HTTP a fallback and SHALL NOT mention `*.home.arpa`; the rollout steps and troubleshooting SHALL expect 403 from the LAN.

#### Scenario: The docs describe the lockdown and break-glass
- **WHEN** `docs/tailscale-https.md` and the nginx README are read
- **THEN** neither contains "fallback" for LAN HTTP or `home.arpa`, both name the allow rule and the switch, the rollout checks expect 403 from the LAN, and the break-glass paths (SSH, subnet-route HTTP) are listed
- **proof:** manual (doc review at Gate 2; prose)
