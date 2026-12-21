#!/usr/bin/env bash
# Fixture tests for the tailscale_services role and its playbook, run by
# proof.sh. A stub `tailscale` on PATH stands in for the CLI and a throwaway
# HTTP server on loopback stands in for the app backends; nothing here contacts
# a tailnet, the Proxmox node or a guest. The real playbook runs against an
# inventory built in the Terraform group shape from hosts.auto.tfvars.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

dir=$(mktemp -d)
server_pid=
cleanup() {
  [ -z "$server_pid" ] || kill "$server_pid" 2>/dev/null
  command rm -rf "$dir"
}
trap cleanup EXIT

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

cases=0
new_case() {
  cases=$((cases + 1))
  FX=$dir/case-$cases
  mkdir -p "$FX"
  export FX
  bad=0
  : >"$FX/calls.log"
  printf '{\n\t"Version": "1.90.6",\n\t"BackendState": "Running"\n}\n' >"$FX/status.json"
  printf '1.90.6\n  tailscale commit: fixture\n  go version: go1.25\n' >"$FX/version"
  printf '{}\n' >"$FX/state.json"
  : >"$FX/rules"
  echo '{}' >"$FX/vars.json"
  python3 - "$FX/loop_vars.json" "$port" <<'PY'
import json, sys, yaml

svcs = yaml.safe_load(open("ansible/inventory/host_vars/tailscale01/vars.yml"))["tailscale_services_services"]
for s in svcs:
    if "port" in s:
        s["port"] = int(sys.argv[2])
json.dump({"tailscale_services_services": svcs}, open(sys.argv[1], "w"))
PY
}

# a <command...>   records a failed assertion without leaving the scenario
a() { "$@" || { echo "assertion failed: $*"; bad=1; }; }
task_has() { grep -A"$1" -F -- "TASK [tailscale_services : $2" "$FX/play.out" | grep -q -- "$3"; }
has() { grep -qF -- "$2" "$1"; }
not_has() { ! grep -qF -- "$2" "$1"; }

# --- fixture inventory ---------------------------------------------------------
# real: the tfvars addresses; loop: 127.0.0.<last octet>, so the health probes
# reach the throwaway server and it can tell the targets apart.
python3 - "$dir" <<'PY'
import json, os, re, sys

dir_ = sys.argv[1]
hosts = {}
name = None
for line in open("terraform/environments/homelab/hosts.auto.tfvars"):
    if line.lstrip().startswith("#"):
        continue
    m = re.match(r'\s*"([a-z0-9-]+)"\s*=\s*\{', line)
    if m:
        name = m.group(1)
        hosts[name] = {}
        continue
    m = re.match(r'\s*ipv4\s*=\s*"([0-9.]+)/\d+"', line)
    if m and name:
        hosts[name]["ip"] = m.group(1)
    m = re.match(r'\s*groups\s*=\s*\[(.*)\]', line)
    if m and name:
        hosts[name]["groups"] = re.findall(r'"([^"]+)"', m.group(1))

json.dump({n: h["ip"] for n, h in hosts.items()}, open(f"{dir_}/ips.json", "w"))

for flavour in ("real", "loop"):
    groups = {}
    for n, h in hosts.items():
        ip = h["ip"] if flavour == "real" else "127.0.0." + h["ip"].split(".")[-1]
        for g in h["groups"]:
            groups.setdefault(g, {"hosts": {}})["hosts"][n] = {
                "ansible_host": ip, "ansible_user": "ansible", "lxc_ctid": 100,
            }
    inv = {"all": {"children": {"proxmox_guest": {"children": {"lxc_container_proxmox": {"children": groups}}}}}}
    d = f"{dir_}/inv-{flavour}"
    os.makedirs(f"{d}/host_vars")
    json.dump(inv, open(f"{d}/00-terraform.yml", "w"))
    os.symlink(os.path.abspath("ansible/inventory/host_vars/tailscale01"), f"{d}/host_vars/tailscale01")
PY
a test -s "$dir/ips.json"

printf '[defaults]\nroles_path=%s/ansible/roles\nlocalhost_warning=False\n' "$PWD" >"$dir/ansible.cfg"
export ANSIBLE_CONFIG=$dir/ansible.cfg

# --- stubs ---------------------------------------------------------------------
# The stub logs every call and models the Serve state in $FX/state.json
# ({"svc:<name>": {"mode": "http"|"https", "target": "<url>"}}). `serve status
# --json` renders it the way the real CLI does: TCP.443.HTTP or .HTTPS, and a
# Web entry with the proxy target. `serve --service=... --https=443 --bg <url>`
# refuses a port that already serves http, like the real one; `serve clear
# svc:<name>` removes a service. set-config and get-config are not modelled on
# purpose: the role must not call them (the stub exits 2). A case opts into
# failure with $FX/status_fail or $FX/set_fail (content = error text) or into
# no-op apply and clear with $FX/ignore_set, or to an apply that succeeds but
# leaves the service in HTTP mode with $FX/apply_http.
mkdir -p "$dir/bin"
cat >"$dir/bin/tailscale" <<'STUB'
#!/usr/bin/env python3
import json, os, sys

fx = os.environ["FX"]
args = sys.argv[1:]
with open(f"{fx}/calls.log", "a") as f:
    f.write(" ".join(args) + "\n")


def fail(msg, rc=1):
    print(msg, file=sys.stderr)
    sys.exit(rc)


def state():
    return json.load(open(f"{fx}/state.json"))


def save(s):
    json.dump(s, open(f"{fx}/state.json", "w"))


noop = os.path.exists(f"{fx}/ignore_set")
apply_http = os.path.exists(f"{fx}/apply_http")
cmd = args[:1]
if cmd == ["status"]:
    if os.path.exists(f"{fx}/status_fail"):
        fail(open(f"{fx}/status_fail").read().strip())
    sys.stdout.write(open(f"{fx}/status.json").read())
elif cmd == ["version"]:
    sys.stdout.write(open(f"{fx}/version").read())
elif cmd == ["serve"] and args[1:] == ["status", "--json"]:
    out = {}
    for svc, v in state().items():
        name = svc.split(":", 1)[1]
        out.setdefault("Services", {})[svc] = {
            "TCP": {"443": {"HTTPS" if v["mode"] == "https" else "HTTP": True}},
            "Web": {f"{name}.fixture.ts.net:443": {"Handlers": {"/": {"Proxy": v["target"]}}}},
        }
    print(json.dumps(out, indent="\t"))
elif cmd == ["serve"] and args[1:2] == ["clear"]:
    if not noop:
        s = state()
        s.pop(args[2], None)
        save(s)
elif cmd == ["serve"] and args[1:2] == ["advertise"]:
    pass
elif cmd == ["serve"] and any(a.startswith("--service=") for a in args):
    if os.path.exists(f"{fx}/set_fail"):
        fail(open(f"{fx}/set_fail").read().strip())
    svc = [a for a in args if a.startswith("--service=")][0].split("=", 1)[1]
    if "--https=443" not in args or "--bg" not in args:
        fail("stub: serve needs --https=443 --bg", 2)
    s = state()
    if s.get(svc, {}).get("mode") == "http":
        fail('error: port 443 is already serving "http"')
    if apply_http:
        s[svc] = {"mode": "http", "target": args[-1]}
        save(s)
    elif not noop:
        s[svc] = {"mode": "https", "target": args[-1]}
        save(s)
else:
    fail("stub: unexpected tailscale " + " ".join(args), 2)
STUB
chmod +x "$dir/bin/tailscale"

# Backend stand-in: answers 200 on /healthz unless $FX/rules says `500 <ip>` or
# `drop <ip>` for the loopback address the request came in on.
cat >"$dir/server.py" <<'PY'
import http.server, os, sys

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        ip = self.request.getsockname()[0]
        with open(os.environ["HEALTH_LOG"], "a") as f:
            f.write(f"{ip} {self.path}\n")
        rules = dict(l.split()[::-1] for l in open(os.environ["HEALTH_RULES"]).read().splitlines() if l.strip())
        if rules.get(ip) == "drop":
            self.close_connection = True
            self.connection.close()
            return
        self.send_response(500 if rules.get(ip) == "500" else 200)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def log_message(self, *args):
        pass

srv = http.server.ThreadingHTTPServer(("0.0.0.0", 0), H)
open(sys.argv[1], "w").write(str(srv.server_address[1]))
srv.serve_forever()
PY
export HEALTH_RULES=$dir/health.rules HEALTH_LOG=$dir/health.log
: >"$HEALTH_RULES"
: >"$HEALTH_LOG"
python3 "$dir/server.py" "$dir/port" >/dev/null 2>&1 &
server_pid=$!
for _ in $(seq 50); do [ -s "$dir/port" ] && break; sleep 0.1; done
port=$(cat "$dir/port" 2>/dev/null)
a test -n "$port"

playbook=ansible/playbooks/02_SERVICES/tailnet-services.yml
role=ansible/roles/tailscale_services

# run_play   the real playbook against the loop inventory; extra vars from $FX/vars.json
run_play() {
  : >"$HEALTH_LOG"
  printf '%s\n' "$(cat "$FX/rules")" >"$HEALTH_RULES"
  PATH=$dir/bin:$PATH ansible-playbook -i "$dir/inv-loop" "$playbook" \
    -e ansible_connection=local -e ansible_become=false -e ansible_python_interpreter=auto_silent \
    -e "tailscale_services_target_port=$port" \
    -e "@$FX/loop_vars.json" -e "@$FX/vars.json" >"$FX/play.out" 2>&1
}

# run_play_real   the playbook against the real-address inventory with the role's
# default target port. The health probes would reach the LAN, so they go through a
# proxy that is the throwaway server: it answers 200 and logs the absolute URL.
run_play_real() {
  : >"$HEALTH_LOG"
  printf '%s\n' "$(cat "$FX/rules")" >"$HEALTH_RULES"
  http_proxy=http://127.0.0.1:$port HTTP_PROXY=http://127.0.0.1:$port no_proxy= NO_PROXY= \
    PATH=$dir/bin:$PATH ansible-playbook -i "$dir/inv-real" "$playbook" \
    -e ansible_connection=local -e ansible_become=false -e ansible_python_interpreter=auto_silent \
    -e "@$FX/vars.json" >"$FX/play.out" 2>&1
}

# real_target <host>   http://<its tfvars address>:80
real_target() { echo "http://$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$dir/ips.json" "$1"):80"; }

calls() { grep -c "^$1\( \|=\|$\)" "$FX/calls.log"; }
recap_changed() { grep -qE "^tailscale01 +: .*changed=$1 " "$FX/play.out"; }
show() {
  [ "$bad" -eq 0 ] || {
    echo "--- calls"; cat "$FX/calls.log"
    echo "--- play"; cat "$FX/play.out" 2>/dev/null
    echo "--- render"; cat "$FX/render.out" 2>/dev/null
  }
}

# target <host>   the loop-inventory target of a host: 127.0.0.<last octet of its tfvars address>
target() { echo "http://127.0.0.$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]].split(".")[-1])' "$dir/ips.json" "$1"):$port"; }

# seed <service> <http|https> <target>   puts a service into the stub's Serve state
seed() {
  python3 - "$FX/state.json" "svc:$1" "$2" "$3" <<'PY'
import json, sys
p, svc, mode, target = sys.argv[1:]
s = json.load(open(p))
s[svc] = {"mode": mode, "target": target}
json.dump(s, open(p, "w"))
PY
}

# seed_all   the seven wanted services, correct and in HTTPS mode
seed_all() {
  seed life-manager https "$(target life-manager01)"
  seed arcade https "$(target rues-arcade01)"
  seed cooking-hub https "$(target rues-cooking-hub01)"
  seed creative-archive https "$(target creative-archive01)"
  seed notes-archive https "$(target notes-archive01)"
  seed firefly https "$(target firefly01)"
  seed firefly-importer https "$(target firefly01)"
}

# state_has <service> <mode> <target>   the stub's final state holds exactly that
state_has() {
  python3 - "$FX/state.json" "svc:$1" "$2" "$3" <<'PY'
import json, sys
p, svc, mode, target = sys.argv[1:]
sys.exit(0 if json.load(open(p)).get(svc) == {"mode": mode, "target": target} else 1)
PY
}

five="life-manager=life-manager01 arcade=rues-arcade01 cooking-hub=rues-cooking-hub01 creative-archive=creative-archive01 notes-archive=notes-archive01"

# --- rendering -------------------------------------------------------------------

seven_render() {
  new_case
  run_play_real
  a test $? -eq 0
  a test "$(calls 'serve --service')" -eq 7
  for pair in $five firefly=firefly01; do
    a has "$FX/calls.log" "serve --service=svc:${pair%%=*} --https=443 --bg $(real_target "${pair##*=}")"
  done
  a has "$FX/calls.log" "serve --service=svc:firefly-importer --https=443 --bg http://192.168.0.234:8081"
  a has "$FX/calls.log" "serve --service=svc:arcade --https=443 --bg http://192.168.0.227:80"
  a test "$(calls 'serve clear')" -eq 0
  a test "$(grep -c ' http://192\.168\.0\.[0-9]*:80/healthz$' "$HEALTH_LOG")" -eq 5
  show
  return "$bad"
}
check "The seven services render with their LAN targets" seven_render

default_port() {
  new_case
  cat >"$FX/vars.json" <<'JSON'
{"tailscale_services_target_port": 8123,
 "tailscale_services_services": [
   {"name": "arcade", "host": "rues-arcade01"},
   {"name": "firefly-importer", "host": "firefly01", "port": 8081, "health_path": "/health"}]}
JSON
  run_play_real
  a test $? -eq 0
  a has "$FX/calls.log" "serve --service=svc:arcade --https=443 --bg http://192.168.0.227:8123"
  a has "$FX/calls.log" "serve --service=svc:firefly-importer --https=443 --bg http://192.168.0.234:8081"
  a has "$HEALTH_LOG" "http://192.168.0.227:8123/healthz"
  show
  return "$bad"
}
check "An entry without a port keeps the default target port" default_port

pilot_override() {
  new_case
  echo '{"tailscale_services_only": ["arcade"]}' >"$FX/vars.json"
  run_play_real
  a test $? -eq 0
  a test "$(calls 'serve --service')" -eq 1
  a test "$(grep -c '^serve --service' "$FX/calls.log")" -eq 1
  a has "$FX/calls.log" "serve --service=svc:arcade --https=443 --bg http://192.168.0.227:80"
  a test "$(grep -c '' "$HEALTH_LOG")" -eq 1
  show
  return "$bad"
}
check "The pilot override applies only arcade" pilot_override

pilot_leaves_others() {
  new_case
  echo '{"tailscale_services_only": ["arcade"]}' >"$FX/vars.json"
  seed_all
  seed arcade http "$(target rues-arcade01)"
  seed old-app https "http://127.0.0.99:$port"
  run_play
  a test $? -eq 0
  a test "$(calls 'serve clear')" -eq 2
  a has "$FX/calls.log" "serve clear svc:arcade"
  a has "$FX/calls.log" "serve clear svc:old-app"
  a test "$(calls 'serve --service')" -eq 1
  a state_has arcade https "$(target rues-arcade01)"
  for pair in life-manager=life-manager01 cooking-hub=rues-cooking-hub01 creative-archive=creative-archive01 notes-archive=notes-archive01; do
    a state_has "${pair%%=*}" https "$(target "${pair##*=}")"
  done
  a test "$(grep -c ' /healthz$' "$HEALTH_LOG")" -eq 1
  show
  return "$bad"
}
check "The pilot override leaves other declared services untouched" pilot_leaves_others

pilot_unknown_name() {
  new_case
  echo '{"tailscale_services_only": ["arcde"]}' >"$FX/vars.json"
  seed_all
  run_play
  a test $? -ne 0
  a test "$(calls serve)" -eq 0
  a has "$FX/play.out" "arcde"
  a test "$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$FX/state.json")" -eq 7
  show
  return "$bad"
}
check "An unknown name in the override fails the play" pilot_unknown_name

# --- static checks on the role and the playbook ----------------------------------

role_conventions() {
  python3 - "$role" <<'PY'
import glob, os, re, sys, yaml

role = sys.argv[1]
bad = []
KEYWORDS = {"name", "when", "register", "changed_when", "failed_when", "check_mode", "vars", "loop",
            "loop_control", "until", "retries", "delay", "no_log", "block", "rescue", "always", "tags",
            "become", "delegate_to", "run_once", "ignore_errors", "environment", "notify", "args"}

main = yaml.safe_load(open(f"{role}/tasks/main.yml"))
for t in main or []:
    mods = set(t) - KEYWORDS
    if mods != {"ansible.builtin.import_tasks"}:
        bad.append(f"tasks/main.yml holds {sorted(mods)}, only ansible.builtin.import_tasks allowed")

def walk(tasks, path):
    for t in tasks or []:
        for m in set(t) - KEYWORDS:
            if "." not in m:
                bad.append(f"{path}: module {m} is not a FQCN")
            if m.endswith("lineinfile"):
                bad.append(f"{path}: lineinfile used")
        names = list(t.get("vars") or {})
        if t.get("register"):
            names.append(t["register"])
        if "ansible.builtin.set_fact" in t:
            names += [k for k in t["ansible.builtin.set_fact"] if k != "cacheable"]
        names += [(t.get("loop_control") or {}).get("loop_var")] if (t.get("loop_control") or {}).get("loop_var") else []
        bad.extend(f"{path}: variable {n} lacks the tailscale_services_ prefix" for n in names if not n.startswith("tailscale_services_"))
        for key in ("block", "rescue", "always"):
            walk(t.get(key), path)

for f in sorted(glob.glob(f"{role}/tasks/*.yml")):
    walk(yaml.safe_load(open(f)), f)
for k in yaml.safe_load(open(f"{role}/defaults/main.yml")) or {}:
    if not k.startswith("tailscale_services_"):
        bad.append(f"defaults: {k} lacks the tailscale_services_ prefix")
for f in glob.glob(f"{role}/**/*", recursive=True):
    if os.path.isfile(f) and f.endswith((".yml", ".j2")) and "lineinfile" in open(f).read():
        bad.append(f"{f}: mentions lineinfile")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
}
check "The role follows the repo's role conventions" role_conventions

playbook_shape() {
  python3 - "$playbook" <<'PY'
import sys, yaml

plays = yaml.safe_load(open(sys.argv[1]))
bad = []
if len(plays) != 1:
    bad.append(f"expected one play, got {len(plays)}")
else:
    p = plays[0]
    if p.get("hosts") != "tailscale":
        bad.append(f"hosts is {p.get('hosts')!r}")
    if p.get("become") is not True:
        bad.append("become is not true")
    if p.get("roles") != ["tailscale_services"]:
        bad.append(f"roles is {p.get('roles')!r}")
    if p.get("vars_prompt"):
        bad.append("vars_prompt present")
print("\n".join(bad))
sys.exit(1 if bad else 0)
PY
}
check "The services playbook runs only the services role" playbook_shape

# stripped <files...>   file contents without comment lines
stripped() { sed -E '/^[[:space:]]*#/d' "$@"; }

never_joins() {
  local files
  files=$(fd -t f -e yml -e j2 . "$role"; echo "$playbook")
  # shellcheck disable=SC2086
  stripped $files >"$dir/body"
  [ -s "$dir/body" ] || return 1
  ! grep -nE 'tailscale_authkey|tskey-|(^|[^[:alnum:]_-])tailscale[[:space:]]+(up|login|set|down)([^[:alnum:]_-]|$)' "$dir/body"
}
check "The services role never joins or re-authenticates" never_joins

no_certs() {
  local files
  files=$(fd -t f -e yml -e j2 . "$role"; echo "$playbook")
  # shellcheck disable=SC2086
  stripped $files >"$dir/body"
  [ -s "$dir/body" ] || return 1
  ! grep -niE 'tailscale[[:space:]]+cert|certbot|acme|\bcron\b|\btimer\b|systemd' "$dir/body"
}
check "No certificate handling of our own" no_certs

# --- preflight ---------------------------------------------------------------------

old_client() {
  new_case
  printf '1.85.2\n  tailscale commit: fixture\n' >"$FX/version"
  run_play
  a test $? -ne 0
  a test "$(calls serve)" -eq 0
  a has "$FX/play.out" "1.85.2"
  a has "$FX/play.out" "01_BASE_CONFIGURATION/tailscale.yml"
  a has "$FX/calls.log" "version"
  show
  return "$bad"
}
check "An old client fails before any change" old_client

tailscaled_down() {
  local all=0
  new_case
  echo "failed to connect to local tailscaled" >"$FX/status_fail"
  run_play
  a test $? -ne 0
  a test "$(calls serve)" -eq 0
  a grep -qiE 'tailscaled' "$FX/play.out"
  show
  all=$((all | bad))
  new_case
  printf '{"Version": "1.90.6", "BackendState": "Stopped"}\n' >"$FX/status.json"
  run_play
  a test $? -ne 0
  a test "$(calls serve)" -eq 0
  a grep -qiE 'tailscaled' "$FX/play.out"
  a has "$FX/play.out" "Stopped"
  show
  return $((all | bad))
}
check "tailscaled down fails before any change" tailscaled_down

# --- apply ----------------------------------------------------------------------------

converged() {
  new_case
  seed_all
  run_play
  a test $? -eq 0
  a test "$(calls 'serve --service')" -eq 0
  a test "$(calls 'serve clear')" -eq 0
  a test "$(calls 'serve advertise')" -eq 0
  a recap_changed 0
  a grep -qE '^tailscale01 +: .*failed=0 ' "$FX/play.out"
  show
  return "$bad"
}
check "A converged node is not changed" converged

differing() {
  new_case
  run_play
  a test $? -eq 0
  a test "$(calls 'serve --service')" -eq 7
  a test "$(calls 'serve advertise')" -eq 7
  a test "$(calls 'serve clear')" -eq 0
  a grep -qE 'changed: \[tailscale01\]' "$FX/play.out"
  a task_has 5 'Apply the services' 'changed:'
  a state_has arcade https "$(target rues-arcade01)"
  a state_has notes-archive https "$(target notes-archive01)"
  show
  return "$bad"
}
check "A differing live config is replaced" differing

http_switched() {
  new_case
  seed_all
  seed arcade http "$(target rues-arcade01)"
  run_play
  a test $? -eq 0
  a test "$(calls 'serve clear')" -eq 1
  a has "$FX/calls.log" "serve clear svc:arcade"
  a test "$(calls 'serve --service')" -eq 1
  a has "$FX/calls.log" "serve --service=svc:arcade --https=443 --bg $(target rues-arcade01)"
  a test "$(calls 'serve advertise')" -eq 1
  a test "$(grep -n '' "$FX/calls.log" | grep -m1 'serve clear' | cut -d: -f1)" -lt "$(grep -n '' "$FX/calls.log" | grep -m1 'serve --service' | cut -d: -f1)"
  a state_has arcade https "$(target rues-arcade01)"
  a state_has life-manager https "$(target life-manager01)"
  show
  return "$bad"
}
check "A service in HTTP mode is switched to HTTPS" http_switched

wrong_target() {
  new_case
  seed_all
  seed arcade https "http://127.0.0.99:$port"
  run_play
  a test $? -eq 0
  a test "$(calls 'serve clear')" -eq 1
  a has "$FX/calls.log" "serve clear svc:arcade"
  a test "$(calls 'serve --service')" -eq 1
  a state_has arcade https "$(target rues-arcade01)"
  show
  return "$bad"
}
check "A service with a wrong target is re-applied" wrong_target

removed_from_vars() {
  local all=0
  new_case
  echo '{"tailscale_services_services": [{"name": "arcade", "host": "rues-arcade01"}]}' >"$FX/vars.json"
  seed arcade https "$(target rues-arcade01)"
  seed old-app https "http://127.0.0.99:$port"
  run_play
  a test $? -eq 0
  a test "$(calls 'serve clear')" -eq 1
  a has "$FX/calls.log" "serve clear svc:old-app"
  a test "$(calls 'serve --service')" -eq 0
  a not_has "$FX/state.json" "svc:old-app"
  a state_has arcade https "$(target rues-arcade01)"
  show
  all=$((all | bad))
  new_case
  echo '{"tailscale_services_services": [{"name": "arcade", "host": "rues-arcade01"}]}' >"$FX/vars.json"
  seed arcade https "$(target rues-arcade01)"
  seed old-app https "http://127.0.0.99:$port"
  touch "$FX/ignore_set"
  run_play
  a test $? -ne 0
  a test "$(calls 'serve clear')" -eq 1
  a grep -qE 'svc:old-app' "$FX/play.out"
  show
  return $((all | bad))
}
check "A service removed from vars is removed live" removed_from_vars

rejected_config() {
  new_case
  echo "serve config invalid: endpoint refused by fixture" >"$FX/set_fail"
  run_play
  a test $? -ne 0
  a test "$(calls 'serve --service')" -ge 1
  a has "$FX/play.out" "serve config invalid: endpoint refused by fixture"
  a test "$(calls 'serve clear')" -eq 0
  a test "$(calls 'serve reset')" -eq 0
  a test "$(calls reset)" -eq 0
  a test "$(calls 'serve advertise')" -eq 0
  show
  return "$bad"
}
check "A rejected config fails the play visibly" rejected_config

# --- verify ----------------------------------------------------------------------------

all_present() {
  new_case
  run_play
  a test $? -eq 0
  a task_has 3 'Verify the live config' 'ok:'
  a test "$(calls 'serve status')" -eq 2
  show
  return "$bad"
}
check "All configured services present passes the check" all_present

missing_after_apply() {
  new_case
  seed_all
  python3 - "$FX/state.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
del s["svc:notes-archive"]
json.dump(s, open(sys.argv[1], "w"))
PY
  touch "$FX/ignore_set"
  run_play
  a test $? -ne 0
  a test "$(calls 'serve --service')" -eq 1
  a grep -qE 'missing.*svc:notes-archive' "$FX/play.out"
  show
  return "$bad"
}
check "A service missing after apply fails the play" missing_after_apply

not_https_after_apply() {
  new_case
  seed_all
  python3 - "$FX/state.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
del s["svc:arcade"]
json.dump(s, open(sys.argv[1], "w"))
PY
  touch "$FX/apply_http"
  run_play
  a test $? -ne 0
  a test "$(calls 'serve --service')" -eq 1
  a grep -qE 'failed=1 ' "$FX/play.out"
  a task_has 12 'Verify the live config' 'fatal:'
  a grep -qE 'not in HTTPS mode: svc:arcade' "$FX/play.out"
  show
  return "$bad"
}
check "Verify fails when a service is not in HTTPS mode" not_https_after_apply

healthz_passes() {
  new_case
  run_play
  a test $? -eq 0
  a test "$(grep -c ' /healthz$' "$HEALTH_LOG")" -eq 5
  a grep -qE '^127\.0\.0\.227 /healthz$' "$HEALTH_LOG"
  a task_has 8 'Check the backend health' 'ok:'
  show
  return "$bad"
}
check "Every service's backend answers its health check" healthz_passes

own_health_path() {
  new_case
  run_play_real
  a test $? -eq 0
  a has "$HEALTH_LOG" " http://192.168.0.234:8081/health"
  a not_has "$HEALTH_LOG" ":8081/healthz"
  a has "$HEALTH_LOG" " http://192.168.0.234:80/health"
  a test "$(grep -c '/healthz$' "$HEALTH_LOG")" -eq 5
  show
  return "$bad"
}
check "A service with its own health path is probed there" own_health_path

healthz_fails() {
  local all=0
  new_case
  echo "500 127.0.0.228" >"$FX/rules"
  run_play
  a test $? -ne 0
  a test "$(calls 'serve --service')" -eq 7
  a grep -qE 'cooking-hub.*http://127\.0\.0\.228:'"$port" "$FX/play.out"
  show
  all=$((all | bad))
  new_case
  echo "drop 127.0.0.229" >"$FX/rules"
  run_play
  a test $? -ne 0
  a grep -qE 'creative-archive.*http://127\.0\.0\.229:'"$port" "$FX/play.out"
  show
  return $((all | bad))
}
check "A backend that does not answer /healthz fails the play" healthz_fails

exit "$failed"
