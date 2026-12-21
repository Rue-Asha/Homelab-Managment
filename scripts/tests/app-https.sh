#!/usr/bin/env bash
# Tests for the apps' nginx vhost behind a Tailscale Service, run by proof.sh.
# Renders roles/nginx reverse_proxy.conf.j2 with each real app host's vars.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1
export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg

dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

failed=0

# check <scenario> <command...>   passes when the command exits 0
check() {
  local name=$1
  shift
  if "$@" >"$dir/out" 2>&1; then
    echo "ok: Scenario: $name"
  else
    echo "FAIL: Scenario: $name (exit $?)"
    sed 's/^/  /' "$dir/out"
    failed=1
  fi
}

# host <app role> <service name from host_vars/tailscale01>
hosts=(
  "life-manager01 life_manager life-manager"
  "rues-arcade01 rues_arcade arcade"
  "rues-cooking-hub01 rues_cooking_hub cooking-hub"
  "creative-archive01 creative_archive creative-archive"
  "notes-archive01 notes_archive notes-archive"
)

# render <host> <app role> <ip> [dest name] [extra vars as JSON]
render() {
  local h=$1 role=$2 ip=$3 out=${4:-$1} extra=${5:-\{\}}
  ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -e @ansible/roles/nginx/defaults/main.yml \
    -e @"ansible/roles/$role/defaults/main.yml" \
    -e @"ansible/inventory/host_vars/$h/vars.yml" \
    -e "{\"ansible_facts\":{\"default_ipv4\":{\"address\":\"$ip\"}}}" \
    -e "$extra" \
    -a "src=ansible/roles/nginx/templates/reverse_proxy.conf.j2 dest=$dir/$out.conf" >"$dir/render.$out.log" 2>&1 \
    || { cat "$dir/render.$out.log"; return 1; }
}

# the vhost with the role defaults only: no host vars, so the switch is unset
render_defaults() {
  ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -e @ansible/roles/nginx/defaults/main.yml \
    -e @ansible/roles/life_manager/defaults/main.yml \
    -e "{\"ansible_facts\":{\"default_ipv4\":{\"address\":\"192.168.0.250\"}}}" \
    -a "src=ansible/roles/nginx/templates/reverse_proxy.conf.j2 dest=$dir/defaults.conf" >"$dir/render.defaults.log" 2>&1 \
    || { cat "$dir/render.defaults.log"; return 1; }
}

render_all() {
  local e h role svc
  for e in "${hosts[@]}"; do
    read -r h role svc <<<"$e"
    render "$h" "$role" 192.168.0.250 || return 1
  done
}

render_variants() {
  render life-manager01 life_manager 192.168.0.250 list-override '{"nginx_restrict_to_trusted_proxies":true,"nginx_trusted_proxy_addresses":["10.9.8.7"]}' || return 1
  render life-manager01 life_manager 192.168.0.250 list-empty '{"nginx_restrict_to_trusted_proxies":true,"nginx_trusted_proxy_addresses":[]}' || return 1
  render_defaults
}

# ordered allow/deny evaluator, first match wins, nginx ngx_http_access_module semantics
cat >"$dir/acl.py" <<'PY'
import ipaddress, re

def server_level(conf):
    """Lines of the server block outside any location block."""
    depth, out, in_server = 0, [], False
    for line in conf.splitlines():
        st = line.split("#")[0].strip()
        if re.match(r"server\s*\{", st):
            in_server, depth = True, 1
            continue
        if not in_server:
            continue
        if depth == 1:
            out.append(st)
        depth += st.count("{") - st.count("}")
        if depth == 0:
            in_server = False
    return out

def rules(conf):
    r = []
    for st in server_level(conf):
        m = re.fullmatch(r"(allow|deny)\s+(\S+);", st)
        if m:
            r.append(m.groups())
    return r

def allowed(conf, peer):
    p = ipaddress.ip_address(peer)
    for verdict, who in rules(conf):
        if who == "all":
            return verdict == "allow"
        n = ipaddress.ip_network(who, strict=False)
        if p.version == n.version and p in n:
            return verdict == "allow"
    return True
PY

if ! render_all || ! render_variants; then
  echo "FAIL: render the vhosts for the five app hosts"
  failed=1
  exit 1
fi

t_alias() {
  python3 - "$dir" "${hosts[@]}" <<'PY'
import re, sys, yaml
d = sys.argv[1]
svcs = {h.split()[0]: h.split()[2] for h in sys.argv[2:]}
for h, svc in svcs.items():
    conf = open(f"{d}/{h}.conf").read()
    m = re.search(r"^\s*server_name\s+(.+);", conf, re.M)
    names = m.group(1).split()
    if names[0] != "192.168.0.250":
        sys.exit(f"{h}: the IP is not the first server_name: {names}")
    if any(n.endswith(".home.arpa") for n in names):
        sys.exit(f"{h}: a home.arpa name is still a server_name: {names}")
    rx = [n for n in names if n.startswith("~")]
    if len(rx) != 1:
        sys.exit(f"{h}: expected one regex alias, got {names}")
    r = re.compile(rx[0][1:])
    if not r.search(f"{svc}.tailcfa074.ts.net"):
        sys.exit(f"{h}: {rx[0]} does not match {svc}.tailcfa074.ts.net")
    for o in svcs.values():
        if o != svc and r.search(f"{o}.tailcfa074.ts.net"):
            sys.exit(f"{h}: {rx[0]} also matches {o}")
    if r.search(f"{svc}.example.com"):
        sys.exit(f"{h}: {rx[0]} matches a non-ts.net name")
    # smoke checks send Host: <IP>, which must still hit the first name
    sm = [k for k in yaml.safe_load(open(f"ansible/inventory/host_vars/{h}/vars.yml")) if k.endswith("_smoke_headers")]
    if not sm:
        sys.exit(f"{h}: no smoke headers")
PY
}

t_https() {
  local f
  for f in "$dir"/*01.conf; do
    python3 - "$f" <<'PY' || return 1
import re, sys
c = open(sys.argv[1]).read()
m = re.search(r"map\s+\$remote_addr\s+(\$\w+)\s*\{(.*?)\}", c, re.S)
if not m:
    sys.exit("no map on $remote_addr choosing the forwarded scheme")
var, body = m.groups()
if not re.search(r"^\s*192\.168\.0\.230\s+\$http_x_forwarded_proto;", body, re.M):
    sys.exit("192.168.0.230 does not map to $http_x_forwarded_proto")
if not re.search(r"proxy_set_header\s+X-Forwarded-Proto\s+" + re.escape(var) + ";", c):
    sys.exit(f"X-Forwarded-Proto is not set from {var}")
# evaluate the map the way nginx does: exact peer first, else default
rules = dict(re.findall(r"^\s*(\S+)\s+(\$\w+);", body, re.M))
def proto(peer):
    return rules.get(peer, rules.get("default"))
if proto("192.168.0.230") != "$http_x_forwarded_proto":
    sys.exit("a request from tailscale01 does not forward the Service's X-Forwarded-Proto")
if proto("192.168.0.50") != "$scheme":
    sys.exit("a LAN request does not use $scheme")
# the app sees the ts.net name: Host must be the request's Host header, not server_name (the IP)
hosts = re.findall(r"proxy_set_header\s+Host\s+(\S+);", c)
if hosts != ["$host"]:
    sys.exit(f"proxy_set_header Host is {hosts}, expected exactly ['$host']")
PY
  done
}

t_lan() {
  local f
  for f in "$dir"/*01.conf; do
    python3 - "$f" <<'PY' || return 1
import re, sys
c = open(sys.argv[1]).read()
m = re.search(r"map\s+\$remote_addr\s+(\$\w+)\s*\{(.*?)\}", c, re.S)
body = m.group(2)
if not re.search(r"^\s*default\s+\$scheme;", body, re.M):
    sys.exit("untrusted peers do not fall back to $scheme")
if "$http_x_forwarded_proto" in c.replace(body, ""):
    sys.exit("$http_x_forwarded_proto is used outside the trusted map")
if len(re.findall(r"^\s*(?!default)\S+\s+\$http_x_forwarded_proto;", body, re.M)) != 1:
    sys.exit("more than the one trusted proxy address maps to the forwarded header")
PY
  done
}

t_plain() {
  local f
  for f in "$dir"/*01.conf; do
    if grep -nEi 'strict-transport|return\s+30[0-9]|rewrite\s|ssl|listen\s+.*443' "$f"; then
      echo "$f"
      return 1
    fi
  done
}

t_allowed() {
  local f
  for f in "$dir"/*01.conf; do
    PYTHONPATH=$dir python3 - "$f" <<'PY' || return 1
import sys
from acl import allowed
c = open(sys.argv[1]).read()
for peer in ("192.168.0.230", "127.0.0.1", "::1"):
    if not allowed(c, peer):
        sys.exit(f"{sys.argv[1]}: {peer} is denied")
PY
  done
}

t_denied() {
  local f
  for f in "$dir"/*01.conf; do
    PYTHONPATH=$dir python3 - "$f" <<'PY' || return 1
import re, sys
from acl import allowed, rules
c = open(sys.argv[1]).read()
for peer in ("192.168.0.143", "192.168.0.224", "192.168.0.50", "2001:db8::1"):
    if allowed(c, peer):
        sys.exit(f"{sys.argv[1]}: {peer} is allowed")
total = len(re.findall(r"^\s*(?:allow|deny)\s", c, re.M))
if total != len(rules(c)):
    sys.exit(f"{sys.argv[1]}: allow/deny lines outside the server level")
if re.search(r"location\s+\S*healthz", c):
    sys.exit(f"{sys.argv[1]}: a /healthz location exists")
PY
  done
}

t_foreign_host() {
  local e h role svc f
  for e in "${hosts[@]}"; do
    read -r h role svc <<<"$e"
    f=$dir/$h.conf
    python3 - "$h" "$f" <<'PY' || return 1
import re, sys, yaml
h, f = sys.argv[1:]
v = yaml.safe_load(open(f"ansible/inventory/host_vars/{h}/vars.yml"))
if v.get("nginx_remove_default_site") is not True:
    sys.exit(f"{h}: nginx_remove_default_site is not true")
c = open(f).read()
n = len(re.findall(r"^\s*server\s*\{", c, re.M))
if n != 1:
    sys.exit(f"{h}: {n} server blocks, expected 1")
if re.search(r"default_server|server_name\s+_\s*;", c):
    sys.exit(f"{h}: a default_server or server_name _ exists")
PY
  done
}

t_list_is_acl() {
  PYTHONPATH=$dir python3 - "$dir" <<'PY'
import re, sys
from acl import allowed, rules
d = sys.argv[1]
c = open(f"{d}/list-override.conf").read()
if not allowed(c, "10.9.8.7"):
    sys.exit("10.9.8.7 is denied")
if allowed(c, "192.168.0.230"):
    sys.exit("192.168.0.230 is still allowed")
m = re.search(r"map\s+\$remote_addr\s+\$\w+\s*\{(.*?)\}", c, re.S)
trusted = re.findall(r"^\s*(?!default)(\S+)\s+\$http_x_forwarded_proto;", m.group(1), re.M)
if trusted != ["10.9.8.7"]:
    sys.exit(f"the scheme map trusts {trusted}")
extra = {w for v, w in rules(c) if v == "allow"} - {"10.9.8.7", "127.0.0.1", "::1"}
if extra:
    sys.exit(f"allow rules outside the list and loopback: {extra}")
PY
}

t_empty_list() {
  PYTHONPATH=$dir python3 - "$dir" <<'PY'
import sys
from acl import allowed
c = open(f"{sys.argv[1]}/list-empty.conf").read()
for peer in ("127.0.0.1", "::1"):
    if not allowed(c, peer):
        sys.exit(f"{peer} is denied")
for peer in ("192.168.0.230", "192.168.0.143", "2001:db8::1"):
    if allowed(c, peer):
        sys.exit(f"{peer} is allowed")
PY
}

t_open_default() {
  local out
  out=$(grep -nE '^\s*(allow|deny)\b' "$dir/defaults.conf")
  if [ -n "$out" ]; then
    echo "$out"
    return 1
  fi
}

check "The vhost answers to the ts.net name" t_alias
check "Requests via the Service reach the app as https" t_https
check "Other peers cannot set the scheme" t_lan
check "The LAN vhost has no redirect and no HSTS" t_plain
check "Tailscale01 and loopback are allowed" t_allowed
check "Other LAN peers get 403" t_denied
check "A foreign Host header does not bypass the deny" t_foreign_host
check "The allow list is the trusted-proxy list" t_list_is_acl
check "An empty list allows only loopback" t_empty_list
check "A host without the switch renders an open vhost" t_open_default

# --- firefly01: fastcgi vhosts, two servers (:80 Firefly, :8081 importer) ---
render_firefly() {
  ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -e @ansible/roles/nginx/defaults/main.yml \
    -e @ansible/roles/firefly_importer/defaults/main.yml \
    -e @ansible/inventory/host_vars/firefly01/vars.yml \
    -e "{\"ansible_facts\":{\"default_ipv4\":{\"address\":\"192.168.0.234\"}},\"vault_firefly_importer_basic_auth_password\":\"fixture\"}" \
    -a "src=ansible/roles/nginx/templates/fastcgi_sites.conf.j2 dest=$dir/firefly-fastcgi.conf" >"$dir/render.firefly.log" 2>&1 \
    || { cat "$dir/render.firefly.log"; return 1; }
}

cat >"$dir/servers.py" <<'PY'
import re

def servers(conf):
    """{listen port: server block text}"""
    parts = re.split(r"^server\s*\{", conf, flags=re.M)[1:]
    out = {}
    for p in parts:
        out[int(re.search(r"^\s*listen\s+(\d+);", p, re.M).group(1))] = "server {" + p
    return out
PY

t_firefly_lan() {
  render_firefly || return 1
  PYTHONPATH=$dir python3 - "$dir/firefly-fastcgi.conf" <<'PY'
import re, sys
from acl import allowed
from servers import servers
s = servers(open(sys.argv[1]).read())
if sorted(s) != [80, 8081]:
    sys.exit(f"servers on ports {sorted(s)}, expected [80, 8081]")
for port, blk in s.items():
    for peer in ("192.168.0.143", "192.168.0.50"):
        if allowed(blk, peer):
            sys.exit(f":{port}: {peer} is allowed")
    for peer in ("192.168.0.230", "127.0.0.1", "::1"):
        if not allowed(blk, peer):
            sys.exit(f":{port}: {peer} is denied")
    locs = re.findall(r"location\s+([^{]+?)\s*\{([^}]*)\}", blk)
    if not any(n.strip() == "= /health" for n, _ in locs):
        sys.exit(f":{port}: no /health location to check")
    for name, body in locs:
        if re.search(r"^\s*allow\b", body, re.M):
            sys.exit(f":{port}: location {name} re-opens access with allow")
PY
}

t_firefly_auth() {
  PYTHONPATH=$dir python3 - "$dir/firefly-fastcgi.conf" <<'PY'
import re, sys
from acl import server_level
from servers import servers
s = servers(open(sys.argv[1]).read())
imp, ff = s[8081], s[80]
lvl = server_level(imp)
if not any(l.startswith("auth_basic ") and not l.startswith("auth_basic off") for l in lvl):
    sys.exit("importer: no auth_basic at server level")
if not any(l.startswith("auth_basic_user_file ") for l in lvl):
    sys.exit("importer: no auth_basic_user_file at server level")
offs = re.findall(r"location\s+(\S+\s+)?(\S+)\s*\{[^}]*?auth_basic\s+off;", imp)
if [o[1] for o in offs] != ["/health"]:
    sys.exit(f"importer: auth_basic off in {offs}, expected only /health")
if any(l.startswith("auth_basic_user_file") or (l.startswith("auth_basic ") and l != "auth_basic off;") for l in server_level(ff)):
    sys.exit("firefly: auth_basic at server level")
if "auth_basic_user_file" in ff:
    sys.exit("firefly: auth_basic_user_file present")
PY
}

t_firefly_names() {
  PYTHONPATH=$dir python3 - "$dir/firefly-fastcgi.conf" <<'PY'
import re, sys
from servers import servers
s = servers(open(sys.argv[1]).read())
tn = "tailcfa074.ts.net"
want = {80: ("firefly", "firefly-importer"), 8081: ("firefly-importer", "firefly")}
for port, (own, other) in want.items():
    names = re.search(r"^\s*server_name\s+(.+);", s[port], re.M).group(1).split()
    if names[0] != "192.168.0.234":
        sys.exit(f":{port}: IP is not the first server_name: {names}")
    rx = [n for n in names if n.startswith("~")]
    if len(rx) != 1 or len(names) != 2:
        sys.exit(f":{port}: expected the IP and one regex, got {names}")
    r = re.compile(rx[0][1:])
    if not r.search(f"{own}.{tn}"):
        sys.exit(f":{port}: {rx[0]} does not match {own}.{tn}")
    if r.search(f"{other}.{tn}"):
        sys.exit(f":{port}: {rx[0]} also matches {other}.{tn}")
    if r.search(f"{own}.example.com"):
        sys.exit(f":{port}: {rx[0]} matches a non-ts.net name")
if re.search(r"default_server|server_name\s+_\s*;", open(sys.argv[1]).read()):
    sys.exit("a default_server or server_name _ exists")
PY
}

t_firefly_forwarded_proto() {
  python3 - "$dir/firefly-fastcgi.conf" <<'PY'
import re, sys
c = open(sys.argv[1]).read()
m = re.search(r"map\s+\$remote_addr\s+\$forwarded_proto\s*\{(.*?)\}", c, re.S)
if not m or not re.search(r"^\s*192\.168\.0\.230\s+\$http_x_forwarded_proto;", m.group(1), re.M):
    sys.exit("192.168.0.230 does not map to $http_x_forwarded_proto")
if not re.search(r"fastcgi_param\s+HTTPS\s+\$fastcgi_https", c):
    sys.exit("HTTPS is not passed to php-fpm")
PY
}

t_firefly_timeout() {
  render_firefly || return 1
  PYTHONPATH=$dir python3 - "$dir/firefly-fastcgi.conf" <<'PY'
import re, sys, yaml
from servers import servers
s = servers(open(sys.argv[1]).read())
pool = yaml.safe_load(open("ansible/roles/firefly_importer/defaults/main.yml"))["firefly_importer_request_timeout"]
got = {p: re.search(r"^\s*fastcgi_read_timeout\s+(\S+);", b, re.M).group(1) for p, b in s.items()}
if got[8081] != pool:
    sys.exit(f"importer vhost waits {got[8081]}, its pool allows {pool}")
if got[80] != "60s":
    sys.exit(f"firefly vhost waits {got[80]}, expected 60s")
PY
}

check "A LAN client gets 403 on both ports" t_firefly_lan
check "The importer without credentials gets 401" t_firefly_auth
check "Each vhost answers to its own ts.net name only" t_firefly_names
check "The importer's https callback scheme comes from the trusted proxy" t_firefly_forwarded_proto
check "The importer vhost waits as long as its pool allows" t_firefly_timeout

exit "$failed"
