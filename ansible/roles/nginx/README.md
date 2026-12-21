nginx
=====

Install and configure nginx, optionally as a **reverse proxy** in front of a
local application backend.

With defaults, the role just installs nginx and leaves its stock default site —
a bare rollout shows the **"Welcome to nginx!"** page, not a `502`. The reverse
proxy is **opt-in**: a consuming service sets `nginx_reverse_proxy_enabled: true`
and supplies the backend details, at which point nginx becomes the front door on
port 80 and forwards all traffic to a single upstream process on
`nginx_backend_host:nginx_backend_port` — a plain HTTP proxy.

The role is **service-agnostic**: its defaults are generic. A concrete
service (e.g. a web app on a host) consumes the role and overrides the backend
port, vhost filename, and `nginx_service_description` in its own
host_vars/group_vars.

Requirements
------------

- Debian (bookworm/trixie) host.
- Run with `gather_facts: true` — the default `nginx_server_name` derives from
  `ansible_facts`.
- A backend listening on `nginx_backend_host:nginx_backend_port` to serve
  content. Until it exists, the proxy returns `502 Bad Gateway` — expected, and
  confirms nginx itself is healthy.

Role Variables
--------------

| Variable | Default | Description |
|---|---|---|
| `nginx_packages` | `[nginx]` | Packages to install. |
| `nginx_service_name` | `nginx` | systemd service name. |
| `nginx_reverse_proxy_enabled` | `false` | Opt-in: deploy + enable the reverse-proxy vhost. Off = stock default site only. |
| `nginx_server_name` | default IPv4 fact | `server_name` for the vhost. |
| `nginx_server_aliases` | `[]` | Extra `server_name` entries next to `nginx_server_name`, which stays the name smoke checks send as `Host`. Entries starting with `~` are nginx regexes: the app hosts use `~^<service>\.[a-z0-9-]+\.ts\.net$` so the Tailscale Service name matches without the tailnet name being in the repo. |
| `nginx_trusted_proxy_addresses` | `[192.168.0.230]` | Peers (tailscale01, which hosts the Tailscale Services) whose `X-Forwarded-Proto` nginx passes on. Every other peer gets the scheme nginx saw (`http`). |
| `nginx_restrict_to_trusted_proxies` | `false` | Opt-in lockdown (set `true` on the 5 app hosts): the vhost emits `allow` for each `nginx_trusted_proxy_addresses` entry plus `127.0.0.1` and `::1`, then `deny all`, so every other peer gets 403, `/healthz` included. Off renders no `allow`/`deny`. |
| `nginx_fastcgi_enabled` | `false` | Opt-in php-fpm mode, see below. Exclusive with `nginx_reverse_proxy_enabled`; the role fails when both are true. |
| `nginx_fastcgi_vhost_filename` | `fastcgi_sites.conf` | Vhost filename for the fastcgi servers. |
| `nginx_fastcgi_sites` | `[]` | One server per item, see below. |
| `nginx_listen_port` | `80` | Port nginx listens on. |
| `nginx_backend_host` | `127.0.0.1` | Backend host to proxy to. |
| `nginx_backend_port` | `8080` | Backend port (override per service). |
| `nginx_proxy_read_timeout` | `60s` | Upstream read timeout. |
| `nginx_vhost_filename` | `reverse_proxy.conf` | Vhost filename under sites-available/enabled. |
| `nginx_service_description` | `the application backend` | Free-text label for the proxied service; used in generated comments + SETUP_INFO. |
| `nginx_worker_processes` | `auto` | nginx worker count. |
| `nginx_client_max_body_size` | `10m` | Max request body size. |
| `nginx_gzip_enabled` | `true` | Toggle gzip. |
| `nginx_remove_default_site` | `false` | Remove the stock default site (services with a proxy vhost set this true). |
| `nginx_tls_enabled` | `false` | TLS scaffolded off (plain HTTP); services enable as needed. |
| `nginx_install_dir` | `/opt/nginx` | Where SETUP_INFO.txt is written. |

> **Firewall:** this role does **not** manage the host firewall. Opening the
> port nginx listens on (e.g. `80/tcp`) is left to a base/host-level layer.

HTTPS behind a Tailscale Service
--------------------------------

tailscale01 terminates TLS and proxies to this vhost over plain HTTP, sending
`Host: <service>.<tailnet>.ts.net` and `X-Forwarded-Proto: https`. The vhost
forwards that header only when `$remote_addr` is in
`nginx_trusted_proxy_addresses`; otherwise it sends `$scheme`. Without this the
app sees `http` and SvelteKit's origin check rejects form POSTs from the https
page, and with it a LAN client cannot claim https by sending its own header.
The vhost has no redirect, no HSTS and no :443 listener. With
`nginx_restrict_to_trusted_proxies` true it answers HTTP only to
`nginx_trusted_proxy_addresses` and loopback and returns 403 to every other peer;
the app hosts also remove the stock default site, so a foreign `Host` header gets
403 too. Break-glass: SSH to the guest, or `http://<LAN IP>` from a tailnet device
with subnet routes (the subnet router makes it arrive from `192.168.0.230`, which is
allowed). Setup and checks: `docs/tailscale-https.md`.

PHP apps through php-fpm
------------------------

With `nginx_fastcgi_enabled: true` the role renders `fastcgi_sites.conf.j2`
instead of the proxy vhost: one `server` per item of `nginx_fastcgi_sites`.
`reverse_proxy.conf.j2` is not touched, so hosts in proxy mode render the same
files as before. Enabling both modes on one host fails the role before it writes
anything, because both templates define the `$forwarded_proto` map.

Each item takes `name`, `listen_port`, `root`, `socket` (the php-fpm socket) and
optionally `server_aliases`, `client_max_body_size`, `basic_auth_user`,
`basic_auth_password` and `auth_exempt_paths` (default `['/health']`). The server
name is the host IP plus the aliases. PHP files go to `unix:<socket>` with
`SCRIPT_FILENAME` built from `$realpath_root`.

Lockdown works as in proxy mode. With `nginx_restrict_to_trusted_proxies` true,
every server carries the same `allow`/`deny` lines at server level:
`nginx_trusted_proxy_addresses`, loopback, then `deny all`. PHP gets `HTTPS=on`
and `HTTP_X_FORWARDED_PROTO=https` only when a trusted proxy forwarded `https`.
`HTTP_X_FORWARDED_HOST` is always nginx's own `$host`, so a client's copies of
those headers never reach PHP.

Basic auth is set per site. When `basic_auth_user` is present, the role writes
`/etc/nginx/htpasswd/<name>` with a sha512 hash and a salt derived from the site
name, so a re-run changes nothing, and the task runs with `no_log`. `auth_basic`
sits at server level; each path in `auth_exempt_paths` gets a `location =` block
with `auth_basic off`, which stays behind the allow/deny lockdown.

Dependencies
------------

None.

Example Playbook
----------------

    - name: Install and configure nginx reverse proxy
      hosts: <service_group>      # the host(s) running the service to front
      become: true
      gather_facts: true
      roles:
        - common
        - nginx

License
-------

MIT
