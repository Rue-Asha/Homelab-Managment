#!/usr/bin/env bash
# Tests for the nginx role's TLS vhost, redirect and expiry verify, run by proof.sh.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

root=$PWD
role=${NGINX_ROLE_DIR:-ansible/roles/nginx}
fix=scripts/tests/fixtures/nginx-tls
dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT
export ANSIBLE_CONFIG=$root/ansible/ansible.cfg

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

# render <vars file> <out file> [extra ansible -e args...]
render() {
  local vars=$1 out=$2
  shift 2
  ansible localhost -c local -m ansible.builtin.template \
    -a "src=$root/$role/templates/reverse_proxy.conf.j2 dest=$out" \
    -e "@$root/$fix/$vars" "$@" >"$dir/render.log" 2>&1 || { cat "$dir/render.log"; return 1; }
}

# Python helper: the role's tasks in run order (import_tasks followed).
cat >"$dir/flat.py" <<'PY'
import os, sys, yaml
role = os.environ["ROLE"] + "/tasks/"
def flat(name):
    for t in yaml.safe_load(open(role + name)):
        if "ansible.builtin.import_tasks" in t:
            yield from flat(t["ansible.builtin.import_tasks"])
        else:
            yield t
tasks = list(flat("main.yml"))
PY

t_http_only() {
  render vars-http-only.yml "$dir/http-only.conf" || return 1
  diff -u "$fix/http-only.conf" "$dir/http-only.conf"
}

t_tls_render() {
  render vars-tls.yml "$dir/tls.conf" || return 1
  diff -u "$fix/tls.conf" "$dir/tls.conf" || return 1
  grep -q 'listen 443 ssl default_server;' "$dir/tls.conf" &&
    grep -q 'ssl_certificate /etc/letsencrypt/live/life.rue-asha.dedyn.io/fullchain.pem;' "$dir/tls.conf" &&
    grep -q 'ssl_protocols TLSv1.2 TLSv1.3;' "$dir/tls.conf" &&
    grep -q 'proxy_set_header X-Forwarded-Proto \$scheme;' "$dir/tls.conf"
}

# The live cert paths must come from the role defaults, not from the fixture.
t_tls_default_paths() {
  grep -v '^nginx_tls_certificate' "$root/$fix/vars-tls.yml" >"$dir/vars-tls-nopaths.yml"
  ! grep -q nginx_tls_certificate "$dir/vars-tls-nopaths.yml" || return 1
  ansible localhost -c local -m ansible.builtin.template \
    -a "src=$root/$role/templates/reverse_proxy.conf.j2 dest=$dir/tls-defaults.conf" \
    -e "@$root/$role/defaults/main.yml" -e "@$dir/vars-tls-nopaths.yml" >"$dir/render.log" 2>&1 || { cat "$dir/render.log"; return 1; }
  diff -u "$fix/tls.conf" "$dir/tls-defaults.conf" || return 1
  grep -q '^ *ssl_certificate /etc/letsencrypt/live/life.rue-asha.dedyn.io/fullchain.pem;' "$dir/tls-defaults.conf" &&
    grep -q '^ *ssl_certificate_key /etc/letsencrypt/live/life.rue-asha.dedyn.io/privkey.pem;' "$dir/tls-defaults.conf"
}

# The rendered conf as server blocks: [(listen lines, location dict)]
cat >"$dir/blocks.py" <<'PY'
import re, sys
text = open(sys.argv[1]).read()
servers = []
for m in re.finditer(r"^server \{\n(.*?)^\}", text, re.S | re.M):
    body = m.group(1)
    locs = {}
    for lm in re.finditer(r"^    location (.*?) \{\n(.*?)^    \}", body, re.S | re.M):
        locs[lm.group(1)] = lm.group(2)
    servers.append((re.findall(r"^    listen (.*?);", body, re.M), locs))
PY

t_healthz() {
  render vars-tls.yml "$dir/tls.conf" || return 1
  python3 - "$dir/tls.conf" <<PY
$(cat "$dir/blocks.py")
s80 = next(s for s in servers if any(l.startswith("80") for l in s[0]))
loc = s80[1].get("= /healthz")
if loc is None: sys.exit(":80 has no location = /healthz")
if "proxy_pass http://127.0.0.1:3000;" not in loc: sys.exit("/healthz does not proxy to the backend")
if "return 301" in loc: sys.exit("/healthz is redirected")
if "return 301 https://life.rue-asha.dedyn.io\$request_uri;" not in s80[1].get("/", ""): sys.exit("location / does not redirect to the https name")
PY
}

t_unknown_host() {
  render vars-tls.yml "$dir/tls.conf" || return 1
  grep -q 'return 301 https://life.rue-asha.dedyn.io$request_uri;' "$dir/tls.conf" || return 1
  ! grep -q 'return 301 .*\$host' "$dir/tls.conf" || { echo "redirect uses \$host"; return 1; }
  [ "$(grep -c 'listen 80 default_server;' "$dir/tls.conf")" = 1 ] || { echo ":80 is not default_server"; return 1; }
  ! grep -q 'listen 80;' "$dir/tls.conf"
}

t_ip_only() {
  render vars-tls.yml "$dir/tls.conf" || return 1
  python3 - "$dir/tls.conf" <<PY
$(cat "$dir/blocks.py")
s80 = [s for s in servers if any(l.split()[0] == "80" for l in s[0])]
if len(s80) != 1: sys.exit("expected exactly one :80 server, got %d" % len(s80))
if "80 default_server" not in s80[0][0]: sys.exit(":80 server is not default_server, Host 192.168.0.223 would not match it")
if "return 301 https://life.rue-asha.dedyn.io\$request_uri;" not in s80[0][1].get("/", ""): sys.exit("IP-only request is not redirected to the https name")
PY
}

t_no_hsts() {
  render vars-tls.yml "$dir/tls.conf" || return 1
  ! grep -qi 'Strict-Transport-Security' "$dir/tls.conf"
}

t_default_site() {
  render vars-tls.yml "$dir/tls.conf" || return 1
  [ "$(grep -c 'listen 80 default_server;' "$dir/tls.conf")" = 1 ] &&
    [ "$(grep -c 'listen 443 ssl default_server;' "$dir/tls.conf")" = 1 ] || { echo "not exactly one default_server per port"; return 1; }
  ROLE=$role python3 - <<PY
$(cat "$dir/flat.py")
import jinja2
env = jinja2.Environment()
env.filters["bool"] = lambda v: str(v).lower() in ("true", "yes", "1")
defaults = yaml.safe_load(open(os.environ["ROLE"] + "/defaults/main.yml"))
rm = [i for i, t in enumerate(tasks)
      if "ansible.builtin.file" in t and t["ansible.builtin.file"].get("path") == "/etc/nginx/sites-enabled/default"
      and t["ansible.builtin.file"].get("state") == "absent"]
if not rm: sys.exit("no task removes /etc/nginx/sites-enabled/default")
t = tasks[rm[0]]
def runs(tls, remove):
    cond = t.get("when", True)
    if isinstance(cond, list): cond = " and ".join("(%s)" % c for c in cond)
    if isinstance(cond, bool): return cond
    return env.from_string("{{ %s }}" % cond).render(nginx_tls_enabled=tls, nginx_remove_default_site=remove) == "True"
if defaults["nginx_remove_default_site"] is not False: sys.exit("nginx_remove_default_site default changed")
if not runs(True, False): sys.exit("TLS on with nginx_remove_default_site false does not remove the default site")
if runs(False, False): sys.exit("TLS off and remove false removes the default site")
if not runs(False, True): sys.exit("nginx_remove_default_site true no longer removes the default site")
val = [i for i, x in enumerate(tasks) if "ansible.builtin.command" in x and x["ansible.builtin.command"] == "nginx -t"]
if not val or rm[0] > val[0]: sys.exit("default site removal does not come before nginx -t")
PY
}

t_nginx_t_stops_reload() {
  ROLE=$role python3 - <<PY
$(cat "$dir/flat.py")
vhost = [i for i, t in enumerate(tasks) if "ansible.builtin.template" in t and t["ansible.builtin.template"].get("src") == "reverse_proxy.conf.j2"]
val = [i for i, t in enumerate(tasks) if "ansible.builtin.command" in t and t["ansible.builtin.command"] == "nginx -t"]
rel = [i for i, t in enumerate(tasks) if "ansible.builtin.systemd" in t and t["ansible.builtin.systemd"].get("state") == "reloaded"]
if not (vhost and val and rel): sys.exit("vhost template, nginx -t or reload task missing")
if not (vhost[0] < val[-1] < rel[-1]): sys.exit("order is not vhost template, nginx -t, reload")
for k in ("ignore_errors", "failed_when"):
    if k in tasks[val[-1]]: sys.exit("nginx -t has " + k)
PY
}

t_expiry_task() {
  ROLE=$role python3 - <<PY
$(cat "$dir/flat.py")
t = tasks[-1]
cmd = t.get("ansible.builtin.command")
if isinstance(cmd, dict): cmd = cmd.get("cmd")
if cmd != "openssl x509 -checkend {{ nginx_tls_min_validity_seconds }} -noout -in {{ nginx_tls_certificate }}":
    sys.exit("last task is not the openssl -checkend verify: %r" % (cmd,))
if "nginx_tls_enabled" not in str(t.get("when", "")): sys.exit("verify is not gated on nginx_tls_enabled")
for k in ("ignore_errors", "failed_when"):
    if k in t: sys.exit("verify has " + k)
d = yaml.safe_load(open(os.environ["ROLE"] + "/defaults/main.yml"))
if d.get("nginx_tls_min_validity_seconds") != 1209600: sys.exit("default min validity is not 1209600")
PY
}

t_expiry_run() {
  openssl req -x509 -newkey rsa:2048 -nodes -days 7 -subj /CN=seven -keyout "$dir/k7" -out "$dir/c7.pem" 2>/dev/null || return 1
  openssl req -x509 -newkey rsa:2048 -nodes -days 60 -subj /CN=sixty -keyout "$dir/k60" -out "$dir/c60.pem" 2>/dev/null || return 1
  ROLE=$role python3 - "$dir" <<PY
$(cat "$dir/flat.py")
import subprocess
d = yaml.safe_load(open(os.environ["ROLE"] + "/defaults/main.yml"))
cmd = tasks[-1]["ansible.builtin.command"]
if isinstance(cmd, dict): cmd = cmd["cmd"]
def run(path):
    c = cmd.replace("{{ nginx_tls_min_validity_seconds }}", str(d["nginx_tls_min_validity_seconds"])).replace("{{ nginx_tls_certificate }}", path)
    return subprocess.run(c.split(), capture_output=True).returncode
dr = sys.argv[1]
if run(dr + "/c7.pem") == 0: sys.exit("7-day cert passed")
if run(dr + "/c60.pem") != 0: sys.exit("60-day cert failed")
if run(dr + "/missing.pem") == 0: sys.exit("missing cert passed")
PY
}

check "TLS off renders today's config" t_http_only
check "TLS vhost renders with the cert and modern protocols" t_tls_render
check "TLS vhost renders with the cert and modern protocols (live paths from role defaults)" t_tls_default_paths
check "/healthz on :80 is not redirected" t_healthz
check "Unknown Host on :80 redirects to the host's name" t_unknown_host
check "IP-only access redirects to the https name" t_ip_only
check "No HSTS" t_no_hsts
check "Stock default site removed with TLS on" t_default_site
check "nginx -t failure stops the reload" t_nginx_t_stops_reload
check "Expiry check runs with 14 days" t_expiry_task
check "Cert expiring soon or missing fails the check" t_expiry_run

exit "$failed"
