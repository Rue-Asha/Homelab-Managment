#!/usr/bin/env bash
# Fixture tests for the nginx fastcgi mode, run by proof.sh. Renders the role's templates offline.
# GOLDEN=1 rewrites scripts/tests/fixtures/nginx/ from the current templates (only for a deliberate change
# to the proxy mode; the goldens were captured from main's templates before the fastcgi mode existed).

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

golden=scripts/tests/fixtures/nginx
hosts=(
  "life-manager01 life_manager"
  "rues-arcade01 rues_arcade"
  "rues-cooking-hub01 rues_cooking_hub"
  "creative-archive01 creative_archive"
  "notes-archive01 notes_archive"
)

# render <template> <dest> <host> <app role> [extra vars as JSON]
render() {
  local tpl=$1 dest=$2 h=$3 role=$4 extra=${5:-\{\}}
  ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -e @ansible/roles/nginx/defaults/main.yml \
    -e @"ansible/roles/$role/defaults/main.yml" \
    -e @"ansible/inventory/host_vars/$h/vars.yml" \
    -e '{"ansible_facts":{"default_ipv4":{"address":"192.168.0.250"}},"ansible_managed":"Ansible managed"}' \
    -e "$extra" \
    -a "src=ansible/roles/nginx/templates/$tpl dest=$dest" >"$dir/render.log" 2>&1 \
    || { cat "$dir/render.log"; return 1; }
}

# render the role's own defaults plus extra vars, no host vars
render_site() {
  local tpl=$1 dest=$2 extra=$3
  ansible localhost -i localhost, -c local -m ansible.builtin.template \
    -e @ansible/roles/nginx/defaults/main.yml \
    -e '{"ansible_facts":{"default_ipv4":{"address":"192.168.0.250"}},"ansible_managed":"Ansible managed"}' \
    -e "$extra" \
    -a "src=ansible/roles/nginx/templates/$tpl dest=$dest" >"$dir/render.log" 2>&1 \
    || { cat "$dir/render.log"; return 1; }
}

if [ "${GOLDEN:-0}" = 1 ]; then
  mkdir -p "$golden"
  for e in "${hosts[@]}"; do
    read -r h role <<<"$e"
    render reverse_proxy.conf.j2 "$golden/$h.reverse_proxy.conf" "$h" "$role" || exit 1
    render nginx.conf.j2 "$golden/$h.nginx.conf" "$h" "$role" || exit 1
  done
  exit 0
fi

t_golden() {
  local e h role
  for e in "${hosts[@]}"; do
    read -r h role <<<"$e"
    render reverse_proxy.conf.j2 "$dir/$h.reverse_proxy.conf" "$h" "$role" || return 1
    render nginx.conf.j2 "$dir/$h.nginx.conf" "$h" "$role" || return 1
    cmp "$golden/$h.reverse_proxy.conf" "$dir/$h.reverse_proxy.conf" || { echo "$h: vhost differs"; return 1; }
    cmp "$golden/$h.nginx.conf" "$dir/$h.nginx.conf" || { echo "$h: nginx.conf differs"; return 1; }
    grep -qE 'fastcgi' "$dir/$h.reverse_proxy.conf" "$dir/$h.nginx.conf" && { echo "$h: fastcgi in a proxy render"; return 1; }
  done
  return 0
}

site_vars='{"nginx_fastcgi_enabled":true,"nginx_restrict_to_trusted_proxies":true,"nginx_trusted_proxy_addresses":["192.168.0.230"],"nginx_fastcgi_sites":[{"name":"app","listen_port":8081,"root":"/opt/app/current/public","socket":"/run/php/app.sock","server_aliases":["~^app\\.[a-z0-9-]+\\.ts\\.net$"]}]}'
auth_vars='{"nginx_fastcgi_enabled":true,"nginx_restrict_to_trusted_proxies":true,"nginx_fastcgi_sites":[{"name":"imp","listen_port":8081,"root":"/opt/imp/current/public","socket":"/run/php/imp.sock","basic_auth_user":"rue","basic_auth_password":"s3cret","auth_exempt_paths":["/health"]},{"name":"ff","listen_port":80,"root":"/opt/ff/current/public","socket":"/run/php/ff.sock"}]}'

cat >"$dir/acl.py" <<'PY'
import ipaddress, re

def servers(conf):
    """List of (listen port, server-level lines) for each server block."""
    out, depth, cur = [], 0, None
    for line in conf.splitlines():
        st = line.split("#")[0].strip()
        if re.match(r"server\s*\{", st):
            cur, depth = [], 1
            continue
        if cur is None:
            continue
        if depth == 1:
            cur.append(st)
        depth += st.count("{") - st.count("}")
        if depth == 0:
            out.append(cur)
            cur = None
    return out

def allowed(lines, peer):
    p = ipaddress.ip_address(peer)
    for st in lines:
        m = re.fullmatch(r"(allow|deny)\s+(\S+);", st)
        if not m:
            continue
        v, who = m.groups()
        if who == "all":
            return v == "allow"
        n = ipaddress.ip_network(who, strict=False)
        if p.version == n.version and p in n:
            return v == "allow"
    return True
PY

t_render() {
  render_site fastcgi_sites.conf.j2 "$dir/site.conf" "$site_vars" || return 1
  python3 - "$dir/site.conf" <<'PY'
import re, sys
c = open(sys.argv[1]).read()
for pat, what in [
    (r"^\s*listen\s+8081;", "listen 8081"),
    (r"fastcgi_pass\s+unix:/run/php/app\.sock;", "fastcgi_pass to the socket"),
    (r"fastcgi_param\s+SCRIPT_FILENAME\s+\$realpath_root\$fastcgi_script_name;", "SCRIPT_FILENAME from $realpath_root"),
    (r"^\s*root\s+/opt/app/current/public;", "document root"),
    (r"^\s*server_name\s+192\.168\.0\.250\s+~\^app", "server_name IP plus alias"),
]:
    if not re.search(pat, c, re.M):
        sys.exit(f"missing {what}")
PY
  PYTHONPATH=$dir python3 - "$dir/site.conf" <<'PY'
import sys
from acl import servers, allowed
c = open(sys.argv[1]).read()
(srv,) = servers(c)
for peer in ("192.168.0.230", "127.0.0.1", "::1"):
    if not allowed(srv, peer):
        sys.exit(f"{peer} is denied at server level")
for peer in ("192.168.0.50", "192.168.0.143", "2001:db8::1"):
    if allowed(srv, peer):
        sys.exit(f"{peer} is allowed at server level")
PY
}

t_https() {
  render_site fastcgi_sites.conf.j2 "$dir/site.conf" "$site_vars" || return 1
  python3 - "$dir/site.conf" <<'PY'
import re, sys
c = open(sys.argv[1]).read()
maps = {dst: (src, body) for src, dst, body in re.findall(r"map\s+\$(\w+)\s+\$(\w+)\s*\{(.*?)\}", c, re.S)}
def table(body):
    return dict(re.findall(r"^\s*(\S+)\s+(\S+);", body, re.M))
src, body = maps["forwarded_proto"]
if src != "remote_addr":
    sys.exit("forwarded_proto is not keyed on $remote_addr")
t1 = table(body)
src2, body2 = maps["fastcgi_https"]
if src2 != "forwarded_proto":
    sys.exit("fastcgi_https is not keyed on $forwarded_proto")
t2 = table(body2)
params = dict(re.findall(r"fastcgi_param\s+(\w+)\s+(\S+?)(?:\s+if_not_empty)?;", c))
def proto(peer, hdr, scheme="http"):
    v = t1.get(peer, t1["default"])
    return {"$http_x_forwarded_proto": hdr, "$scheme": scheme}[v]
def https(peer, hdr):
    return t2.get(proto(peer, hdr), t2.get("default", ""))
def fwd_proto_param(peer, hdr):
    assert params["HTTP_X_FORWARDED_PROTO"] == "$forwarded_proto", params["HTTP_X_FORWARDED_PROTO"]
    return proto(peer, hdr)
if https("192.168.0.230", "https") != "on" or fwd_proto_param("192.168.0.230", "https") != "https":
    sys.exit("the trusted proxy does not make PHP see https")
for peer in ("192.168.0.50", "127.0.0.1"):
    if https(peer, "https") == "on" or fwd_proto_param(peer, "https") != "http":
        sys.exit(f"{peer} can make PHP see https")
if params.get("HTTPS") != "$fastcgi_https":
    sys.exit(f"HTTPS param is {params.get('HTTPS')}")
if params.get("HTTP_X_FORWARDED_HOST") != "$host":
    sys.exit("HTTP_X_FORWARDED_HOST is not $host")
if "$http_x_forwarded_proto" in c.replace(body, ""):
    sys.exit("$http_x_forwarded_proto is used outside the trusted map")
if "$http_x_forwarded_host" in c:
    sys.exit("a client's X-Forwarded-Host reaches PHP")
PY
}

t_auth() {
  render_site fastcgi_sites.conf.j2 "$dir/auth.conf" "$auth_vars" || return 1
  python3 - "$dir/auth.conf" <<'PY'
import re, sys
c = open(sys.argv[1]).read()
blocks = re.split(r"(?m)^server\s*\{", c)[1:]
imp = next(b for b in blocks if "listen 8081;" in b)
ff = next(b for b in blocks if "listen 80;" in b)
top = []
depth = 0
for line in imp.splitlines():
    st = line.split("#")[0].strip()
    if depth == 0:
        top.append(st)
    depth += st.count("{") - st.count("}")
if "auth_basic \"Restricted\";" not in top and not any(re.fullmatch(r'auth_basic\s+"[^"]*";', t) for t in top):
    sys.exit("no server-level auth_basic")
if "auth_basic_user_file /etc/nginx/htpasswd/imp;" not in top:
    sys.exit("no server-level auth_basic_user_file")
m = re.search(r"location\s+=\s+/health\s*\{(.*?)\}", imp, re.S)
if not m or "auth_basic off;" not in m.group(1):
    sys.exit("/health does not turn auth off")
if re.search(r"\ballow\b", m.group(1)):
    sys.exit("/health adds an allow")
if "auth_basic" in ff:
    sys.exit("the site without credentials has auth_basic")
PY
  local t=ansible/roles/nginx/tasks/configure.yml
  python3 - "$t" <<'PY'
import sys, yaml
tasks = yaml.safe_load(open(sys.argv[1]))
h = [t for t in tasks if "htpasswd" in str(t.get("ansible.builtin.copy", "")) + str(t.get("ansible.builtin.template", ""))]
if not h:
    sys.exit("no htpasswd task")
for t in h:
    if t.get("no_log") is not True:
        sys.exit(f"{t['name']}: no_log is not true")
    if "password_hash('sha512'" not in str(t):
        sys.exit(f"{t['name']}: no sha512 password_hash")
    if "salt" not in str(t) and "password_hash('sha512'," not in str(t):
        sys.exit("no salt")
PY
}

t_php_params() {
  render_site fastcgi_sites.conf.j2 "$dir/auth.conf" "$auth_vars" || return 1
  python3 - "$dir/auth.conf" <<'PY'
import re, sys
c = open(sys.argv[1]).read()
need = ["QUERY_STRING", "REQUEST_METHOD", "CONTENT_TYPE", "CONTENT_LENGTH", "SCRIPT_NAME", "REQUEST_URI",
        "DOCUMENT_URI", "DOCUMENT_ROOT", "SERVER_PROTOCOL", "REDIRECT_STATUS", "SCRIPT_FILENAME", "HTTPS",
        "HTTP_X_FORWARDED_PROTO", "HTTP_X_FORWARDED_HOST"]
seen = 0
# nginx drops server-level fastcgi_param in a location that sets any of its own, so check each location alone
for m in re.finditer(r"^\s*location\s+([^{]+?)\s*\{(.*?)^\s*\}", c, re.S | re.M):
    name, body = m.groups()
    if "fastcgi_param" not in body and "fastcgi_pass" not in body:
        continue
    seen += 1
    if re.search(r"include\s+\S*fastcgi_params;", body):
        continue
    have = set(re.findall(r"fastcgi_param\s+(\w+)\s", body))
    missing = [n for n in need if n not in have]
    if missing:
        sys.exit(f"location {name} is missing {', '.join(missing)}")
if seen < 3:
    sys.exit(f"only {seen} PHP locations found")
PY
}

t_stable() {
  python3 - "$dir/stable.yml" <<'PY'
import sys, yaml
tasks = yaml.safe_load(open("ansible/roles/nginx/tasks/configure.yml"))
t = next(t for t in tasks if "htpasswd" in t.get("name", "").lower() and "ansible.builtin.copy" in t)
play = [{"hosts": "localhost", "gather_facts": False, "vars": {"item": {"name": "imp", "basic_auth_user": "rue", "basic_auth_password": "s3cret"}},
         "tasks": [{"ansible.builtin.debug": {"msg": t["ansible.builtin.copy"]["content"]}}]}]
yaml.safe_dump(play, open(sys.argv[1], "w"))
PY
  local i
  for i in 1 2; do
    ansible-playbook -i localhost, -c local "$dir/stable.yml" >"$dir/stable.$i" 2>&1 || { cat "$dir/stable.$i"; return 1; }
  done
  cmp "$dir/stable.1" "$dir/stable.2" || { echo "the htpasswd hash changes between runs"; return 1; }
  grep -qE 'rue:\$6\$' "$dir/stable.1" || { cat "$dir/stable.1"; return 1; }
}

t_both() {
  ansible localhost -i localhost, -c local -m ansible.builtin.include_role \
    -a 'name=nginx tasks_from=configure' \
    -e '{"nginx_reverse_proxy_enabled":true,"nginx_fastcgi_enabled":true}' >"$dir/both.log" 2>&1
  local rc=$?
  [ "$rc" -ne 0 ] || { echo "the role did not fail"; return 1; }
  grep -qE 'nginx_reverse_proxy_enabled' "$dir/both.log" && grep -qE 'nginx_fastcgi_enabled' "$dir/both.log" \
    || { echo "message does not name both variables"; cat "$dir/both.log"; return 1; }
  grep -qE 'Deploy global nginx configuration|permission denied|/etc/nginx' "$dir/both.log" \
    && { echo "the role wrote before it failed"; cat "$dir/both.log"; return 1; }
  return 0
}

t_golden_skip() {
  local e h role cond out
  cond=$(python3 - <<'PY'
import yaml
tasks = yaml.safe_load(open("ansible/roles/nginx/tasks/configure.yml"))
for t in tasks:
    if t.get("name") in ("Deploy fastcgi vhost", "Enable fastcgi vhost"):
        w = t.get("when")
        if not w:
            raise SystemExit(f"{t['name']} has no when")
        print(" and ".join(f"({c})" for c in ([w] if isinstance(w, str) else w)))
PY
  ) || { echo "$cond"; return 1; }
  [ "$(wc -l <<<"$cond")" -eq 2 ] || { echo "fastcgi vhost tasks not found"; return 1; }
  for e in "${hosts[@]}"; do
    read -r h role <<<"$e"
    while read -r c; do
      out=$(ansible localhost -i localhost, -c local -m ansible.builtin.debug -a "msg={{ ($c) | bool }}" \
        -e @ansible/roles/nginx/defaults/main.yml \
        -e @"ansible/roles/$role/defaults/main.yml" \
        -e @"ansible/inventory/host_vars/$h/vars.yml" 2>&1) || { echo "$out"; return 1; }
      grep -qE '"msg": false' <<<"$out" || { echo "$h: a fastcgi vhost task would run: $c"; return 1; }
    done <<<"$cond"
  done
}

check "Existing proxy hosts render byte-identical" t_golden
check "Existing proxy hosts skip the fastcgi vhost tasks" t_golden_skip
check "A fastcgi site renders with lockdown and php-fpm" t_render
check "Only the trusted proxy can make PHP see https" t_https
check "Basic auth covers every path but the exempt ones" t_auth
check "Every PHP location passes the full FastCGI parameter set" t_php_params
check "Basic auth hash is stable across runs" t_stable
check "Both modes on one host fail" t_both

exit "$failed"
