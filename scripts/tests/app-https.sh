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

render() {
  local h=$1 role=$2 ip=$3
  ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -e @ansible/roles/nginx/defaults/main.yml \
    -e @"ansible/roles/$role/defaults/main.yml" \
    -e @"ansible/inventory/host_vars/$h/vars.yml" \
    -e "{\"ansible_facts\":{\"default_ipv4\":{\"address\":\"$ip\"}}}" \
    -a "src=ansible/roles/nginx/templates/reverse_proxy.conf.j2 dest=$dir/$h.conf" >"$dir/render.$h.log" 2>&1 \
    || { cat "$dir/render.$h.log"; return 1; }
}

render_all() {
  local e h role svc
  for e in "${hosts[@]}"; do
    read -r h role svc <<<"$e"
    render "$h" "$role" 192.168.0.250 || return 1
  done
}

if ! render_all; then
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
    if not any(n.endswith(".home.arpa") for n in names):
        sys.exit(f"{h}: the home.arpa alias is gone: {names}")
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
  for f in "$dir"/*.conf; do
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
  for f in "$dir"/*.conf; do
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
  for f in "$dir"/*.conf; do
    if rg -n -i 'strict-transport|return\s+30[0-9]|rewrite\s|ssl|listen\s+.*443' "$f"; then
      echo "$f"
      return 1
    fi
  done
}

check "The vhost answers to the ts.net name" t_alias
check "Requests via the Service reach the app as https" t_https
check "LAN HTTP requests keep their http origin" t_lan
check "The LAN vhost has no redirect and no HSTS" t_plain

exit "$failed"
