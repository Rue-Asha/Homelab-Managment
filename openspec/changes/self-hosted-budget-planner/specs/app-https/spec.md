## MODIFIED Requirements

### Requirement: The 5 services are declared as code on tailscale01

`ansible/inventory/host_vars/tailscale01/vars.yml` SHALL declare `tailscale_services_services` as a list of `{name, host}` entries, each optionally with `port` and `health_path`: `life-manager` → `life-manager01`, `arcade` → `rues-arcade01`, `cooking-hub` → `rues-cooking-hub01`, `creative-archive` → `creative-archive01`, `notes-archive` → `notes-archive01`, `firefly` → `firefly01` (health path `/health`), `firefly-importer` → `firefly01` (port 8081, health path `/health`). The role `tailscale_services` SHALL render one Serve config with one service `svc:<name>` per entry, terminating HTTPS on port 443 and proxying to `http://<hostvars[host].ansible_host>:<port>`, where `port` defaults to `tailscale_services_target_port` (80), so each LAN IP is declared only in `hosts.auto.tfvars`. `tailscale_services_only` (default empty = all) SHALL restrict the rendered set to the listed names. The role SHALL follow the repo's role conventions (import-only `tasks/main.yml`, FQCN, `tailscale_services_`-prefixed variables, no `lineinfile`).

#### Scenario: The seven services render with their LAN targets
- **WHEN** the role's config is rendered for `tailscale01` against an inventory built in the Terraform group shape from `hosts.auto.tfvars`
- **THEN** it holds exactly `svc:life-manager`, `svc:arcade`, `svc:cooking-hub`, `svc:creative-archive`, `svc:notes-archive`, `svc:firefly` and `svc:firefly-importer`, each with an HTTPS endpoint on 443 proxying to `http://<that host's tfvars IPv4>:80`, except `svc:firefly-importer`, which proxies to `:8081`
- **proof:** unit ("Scenario: The seven services render with their LAN targets" in `scripts/tests/tailnet-services.sh`)

#### Scenario: An entry without a port keeps the default target port
- **WHEN** the role's config is rendered with an entry that has no `port`
- **THEN** its target uses `tailscale_services_target_port`, and the targets of the five existing services are unchanged from before this change
- **proof:** unit ("Scenario: An entry without a port keeps the default target port" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The role follows the repo's role conventions
- **WHEN** `ansible/roles/tailscale_services/` is read
- **THEN** `tasks/main.yml` contains only `ansible.builtin.import_tasks`, every module is FQCN, every role variable starts with `tailscale_services_`, and no task uses `lineinfile`
- **proof:** unit ("Scenario: The role follows the repo's role conventions" in `scripts/tests/tailnet-services.sh`)

### Requirement: The deploy verifies the services on tailscale01

After applying, the role SHALL read `tailscale serve status --json` again on `tailscale01` (the LAN runner is not in the tailnet, so the check runs on the box) and fail the play unless every service in the rendered set is present in HTTPS mode with its target and no live service outside the declared services is present; declared services outside a `tailscale_services_only` selection are ignored by the check. It SHALL then request each configured service's health path (`health_path`, default `/healthz`) from `tailscale01` through that service's target, the same `http://<LAN IP>:<port>` hop Serve proxies to, and fail the play naming the service unless each answers 200.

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
- **WHEN** the post-apply config is complete and each configured target answers its health path with 200
- **THEN** the health-check task passes for every configured service and reports no change
- **proof:** unit ("Scenario: Every service's backend answers its health check" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A service with its own health path is probed there
- **WHEN** the verify step runs with `svc:firefly-importer` declared with port 8081 and `health_path: /health`
- **THEN** it requests `http://<firefly01 IP>:8081/health`, not `/healthz`, and the other services are still probed at `/healthz`
- **proof:** unit ("Scenario: A service with its own health path is probed there" in `scripts/tests/tailnet-services.sh`)

#### Scenario: A backend that does not answer /healthz fails the play
- **WHEN** one configured service's target answers its health path with a non-200 status or not at all
- **THEN** the play fails and the message names that service and its target
- **proof:** unit ("Scenario: A backend that does not answer /healthz fails the play" in `scripts/tests/tailnet-services.sh`)

#### Scenario: The merge's deploy run is green on tailscale01
- **WHEN** the merge to `main` runs `deploy.yml` and it selects `tailnet-services.yml`, after `firefly01` has been unlocked and deployed
- **THEN** the run applies all 7 services on `tailscale01`, the verify task passes, and the job is green
- **proof:** manual (post-merge; needs the live runner and node, Done criterion)

## ADDED Requirements

### Requirement: nginx can serve a PHP app through php-fpm with the same lockdown

The `nginx` role SHALL offer a fastcgi vhost mode (`nginx_fastcgi_enabled`, default `false`) next to the `proxy_pass` mode, rendering one server per entry of `nginx_fastcgi_sites` from a separate template: own listen port, document root, php-fpm socket, `server_name` of the host IP plus the entry's aliases, and optional HTTP basic auth at server level with exempt paths. With `nginx_restrict_to_trusted_proxies` true, each server SHALL carry the same server-level allow/deny from `nginx_trusted_proxy_addresses` plus loopback as the proxy mode. PHP SHALL see `HTTPS=on` and the forwarded scheme only for requests from a trusted proxy that forwarded `https`; a client's own `X-Forwarded-Proto`/`X-Forwarded-Host` SHALL NOT reach PHP. `SCRIPT_FILENAME` SHALL use `$realpath_root`. The role SHALL fail when a host enables both modes. Hosts that do not enable the fastcgi mode SHALL render exactly the same configuration as before this change.

#### Scenario: Existing proxy hosts render byte-identical
- **WHEN** `reverse_proxy.conf.j2` and `nginx.conf.j2` are rendered with each of the five existing app hosts' vars and compared with golden renders committed under `scripts/tests/fixtures/nginx/`, captured from `main`'s templates before the role was edited
- **THEN** each rendered file is byte-identical to its golden render, and no fastcgi file is rendered for them
- **proof:** unit ("Scenario: Existing proxy hosts render byte-identical" in `scripts/tests/nginx-fastcgi.sh`)

#### Scenario: A fastcgi site renders with lockdown and php-fpm
- **WHEN** the fastcgi template is rendered with a fixture site (port 8081, socket `/run/php/app.sock`, root `/opt/app/current/public`) and the switch on
- **THEN** the server listens on 8081, passes `.php` to `unix:/run/php/app.sock` with `SCRIPT_FILENAME $realpath_root$fastcgi_script_name`, and the allow/deny lines sit at server level allowing only the trusted proxies and loopback
- **proof:** unit ("Scenario: A fastcgi site renders with lockdown and php-fpm" in `scripts/tests/nginx-fastcgi.sh`)

#### Scenario: Only the trusted proxy can make PHP see https
- **WHEN** the rendered fastcgi config is evaluated for a request from `192.168.0.230` with `X-Forwarded-Proto: https` and from `192.168.0.50` and `127.0.0.1` with the same header
- **THEN** only the first maps to `HTTPS=on` and `HTTP_X_FORWARDED_PROTO=https`; the others keep `http`, and `HTTP_X_FORWARDED_HOST` is always nginx's `$host`
- **proof:** unit ("Scenario: Only the trusted proxy can make PHP see https" in `scripts/tests/nginx-fastcgi.sh`)

#### Scenario: Basic auth covers every path but the exempt ones
- **WHEN** a fixture site with `basic_auth_user`, `basic_auth_password` and `auth_exempt_paths: ['/health']` is rendered
- **THEN** `auth_basic` and `auth_basic_user_file /etc/nginx/htpasswd/<name>` sit at server level, `location = /health` sets `auth_basic off` and adds no `allow`, and the htpasswd task sets `no_log: true` and renders a stable hash so a re-run reports no change
- **proof:** unit ("Scenario: Basic auth covers every path but the exempt ones" in `scripts/tests/nginx-fastcgi.sh`)

#### Scenario: Both modes on one host fail
- **WHEN** the role runs with `nginx_reverse_proxy_enabled` and `nginx_fastcgi_enabled` both true
- **THEN** it fails before writing any vhost with a message naming both variables
- **proof:** unit ("Scenario: Both modes on one host fail" in `scripts/tests/nginx-fastcgi.sh`)

### Requirement: Firefly and the importer answer over HTTPS

Firefly and the Data Importer SHALL answer at `https://firefly.<tailnet>.ts.net` and `https://firefly-importer.<tailnet>.ts.net` from any tailnet device with MagicDNS, with certificates issued and renewed by tailscaled, and the importer SHALL ask for basic-auth credentials.

#### Scenario: Both names open over HTTPS without a warning
- **WHEN** the laptop and the phone, both with Tailscale DNS on, open the two URLs after `firefly01` is unlocked and deployed
- **THEN** Firefly shows its login page and the importer asks for credentials, both with a valid Let's Encrypt certificate for that exact name
- **proof:** manual (post-merge; real devices and browsers)
