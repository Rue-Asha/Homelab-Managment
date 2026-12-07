#!/usr/bin/env bash
# Tests for the acme_cert role (certbot + deSEC), run by proof.sh.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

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

# Shared by the python checks: the role's tasks in run order (import_tasks followed), the
# defaults resolved the way ansible would, and the certbot argv rendered with jinja.
cat >"$dir/lib.py" <<'PY'
import base64, os, re, sys, yaml
import jinja2

ROLE = os.environ.get("ACME_ROLE_DIR", "ansible/roles/acme_cert")

def flat(name="main.yml"):
    for t in yaml.safe_load(open(f"{ROLE}/tasks/{name}")) or []:
        if "ansible.builtin.import_tasks" in t:
            yield from flat(t["ansible.builtin.import_tasks"])
        else:
            yield t

def tasks():
    return list(flat())

def module(t):
    return next(k for k in t if k.startswith("ansible.builtin."))

def env():
    e = jinja2.Environment(undefined=jinja2.StrictUndefined)
    e.filters["bool"] = lambda v: str(v).lower() in ("true", "yes", "1")
    e.filters["regex_findall"] = lambda s, p: re.findall(p, s)
    return e

def resolve(extra):
    d = yaml.safe_load(open(f"{ROLE}/defaults/main.yml")) or {}
    d.update(extra)
    e = env()
    for _ in range(5):
        d = {k: (e.from_string(v).render(**d) if isinstance(v, str) else v) for k, v in d.items()}
    return d

def certbot_task():
    c = [t for t in tasks() if "certbot" in str(t.get("ansible.builtin.command", ""))
         and "certonly" in str(t.get("ansible.builtin.command", ""))]
    if len(c) != 1:
        sys.exit(f"expected exactly one certbot certonly task, found {len(c)}")
    return c[0]

def argv(extra, current_server=""):
    t = certbot_task()
    cmd = t["ansible.builtin.command"]["argv"]
    ctx = resolve(extra)
    ctx["acme_cert_current_server"] = current_server
    if isinstance(cmd, str):
        return env().from_string(cmd).render(**ctx), ctx
    out = []
    for a in cmd:
        r = env().from_string(a).render(**ctx) if isinstance(a, str) else a
        out.append(r)
    return out, ctx

def detect_server(conf):
    ts = [t for t in tasks() if "acme_cert_current_server" in t.get("ansible.builtin.set_fact", {})]
    if len(ts) != 1:
        sys.exit(f"expected one set_fact for acme_cert_current_server, found {len(ts)}")
    expr = ts[0]["ansible.builtin.set_fact"]["acme_cert_current_server"]
    ctx = {
        "acme_cert_renewal_conf": {"stat": {"exists": conf is not None}},
        "acme_cert_renewal_slurp": {"content": base64.b64encode((conf or "").encode()).decode()},
    }
    e = env()
    e.filters["b64decode"] = lambda v: base64.b64decode(v).decode()
    e.filters["first"] = lambda v: v[0] if len(v) else jinja2.Undefined()
    e.filters["default"] = lambda v, d="": d if isinstance(v, jinja2.Undefined) else v
    return e.from_string(expr).render(**ctx).strip()

def joined(extra, current_server=""):
    a, ctx = argv(extra, current_server)
    if isinstance(a, str):
        a = yaml.safe_load(a) if a.startswith("[") else a.split()
    return a if isinstance(a, list) else yaml.safe_load(a)
PY

t_apt_only() (
  PYTHONPATH="$dir" python3 - <<'PY'
import os, sys, yaml
from lib import *
apt = [t for t in tasks() if "ansible.builtin.apt" in t]
if len(apt) != 1:
    sys.exit(f"expected exactly one apt task, found {len(apt)}")
names = apt[0]["ansible.builtin.apt"]["name"]
if sorted(names) != ["certbot", "python3-certbot-dns-desec"]:
    sys.exit(f"apt package list is {names}")
bad = ("get_url", "uri", "git", "pip", "unarchive")
for f in os.listdir(f"{ROLE}/tasks"):
    for t in yaml.safe_load(open(f"{ROLE}/tasks/{f}")) or []:
        for k in t:
            if k.split(".")[-1] in bad:
                sys.exit(f"{f}: task uses {k}")
PY
)

t_default_invocation() (
  PYTHONPATH="$dir" python3 - <<'PY'
import sys
from lib import *
a = joined({"nginx_server_name": "life.rue-asha.dedyn.io", "acme_cert_desec_token": "FIXTURE"})
def val(flag):
    return a[a.index(flag) + 1]
exp = {
    "--server": "https://acme-v02.api.letsencrypt.org/directory",
    "--authenticator": "dns-desec",
    "--cert-name": "life.rue-asha.dedyn.io",
    "-d": "life.rue-asha.dedyn.io",
}
for k, v in exp.items():
    if k not in a or val(k) != v:
        sys.exit(f"{k} is {val(k) if k in a else 'missing'}, want {v}: {a}")
for f in ("--keep-until-expiring", "--dns-desec-propagation-seconds", "--dns-desec-credentials"):
    if f not in a:
        sys.exit(f"{f} missing: {a}")
if "--force-renewal" in a:
    sys.exit("--force-renewal on a default first run")
if val("--dns-desec-credentials") != "/etc/letsencrypt/desec.ini":
    sys.exit("credentials path is not /etc/letsencrypt/desec.ini")
t = [t for t in tasks() if "ansible.builtin.systemd" in t and t["ansible.builtin.systemd"].get("name") == "certbot.timer"]
if not t or t[0]["ansible.builtin.systemd"].get("enabled") is not True:
    sys.exit("certbot.timer is not enabled by the role")
PY
)

t_token_log() (
  PYTHONPATH="$dir" python3 - <<'PY'
import os, sys, yaml
from lib import *
asserts = 0
touched = 0
for f in os.listdir(f"{ROLE}/tasks"):
    for t in yaml.safe_load(open(f"{ROLE}/tasks/{f}")) or []:
        s = yaml.dump(t)
        if "ansible.builtin.assert" in t:
            asserts += 1
            for key in ("that", "fail_msg"):
                if "{{" in yaml.dump(t["ansible.builtin.assert"].get(key)):
                    sys.exit(f"{f}: assert {key} templates a value")
            if "no_log" in t:
                sys.exit(f"{f}: the assert must not set no_log (it censors fail_msg)")
            continue
        if "acme_cert_desec_token" in s:
            touched += 1
            if t.get("no_log") is not True:
                sys.exit(f"{f}: task {t.get('name')} references the token without no_log: true")
if not asserts:
    sys.exit("no assert task")
# the tasks that must carry the token even when the template hides the reference
for t in tasks():
    m = t.get("ansible.builtin.template", {})
    if str(m.get("src", "")).startswith("desec.ini"):
        touched += 1
        if m.get("mode") not in ("0600", "600") or t.get("no_log") is not True:
            sys.exit("credentials task needs mode 0600 and no_log: true")
cb = certbot_task()
if cb.get("no_log") is not True:
    sys.exit("certbot task needs no_log: true")
tpl = open(f"{ROLE}/templates/desec.ini.j2").read()
if "dns_desec_token" not in tpl or "acme_cert_desec_token" not in tpl:
    sys.exit("desec.ini.j2 does not write dns_desec_token from the vaulted variable")
PY
)

t_not_reissued() (
  PYTHONPATH="$dir" python3 - <<'PY'
import sys
from lib import *
base = {"nginx_server_name": "life.rue-asha.dedyn.io", "acme_cert_desec_token": "FIXTURE"}
a = joined(base, current_server="https://acme-v02.api.letsencrypt.org/directory")
if "--keep-until-expiring" not in a or "--force-renewal" in a:
    sys.exit(f"same directory: {a}")
cb = certbot_task()
cw = cb.get("changed_when")
if not cw:
    sys.exit("certbot task has no changed_when")
cw = cw if isinstance(cw, str) else " and ".join(f"({x})" for x in cw)
e = env()
reg = cb.get("register")
if not reg:
    sys.exit("certbot task does not register its result")
def ev(stdout):
    return e.compile_expression(cw)(**{reg: {"stdout": stdout, "stderr": ""}})
if ev("Certificate not yet due for renewal; no action taken.") is not False:
    sys.exit("not-yet-due output reports changed")
if ev("Successfully received certificate.\nCertificate is saved at: /etc/letsencrypt/live/x/fullchain.pem") is not True:
    sys.exit("issued output does not report changed")
PY
)

t_propagation() (
  PYTHONPATH="$dir" python3 - <<'PY'
import sys
from lib import *
base = {"nginx_server_name": "life.rue-asha.dedyn.io", "acme_cert_desec_token": "FIXTURE"}
a = joined(base)
if a[a.index("--dns-desec-propagation-seconds") + 1] != "60":
    sys.exit(f"default propagation is not 60: {a}")
a = joined({**base, "acme_cert_propagation_seconds": 90})
if a[a.index("--dns-desec-propagation-seconds") + 1] != "90":
    sys.exit("acme_cert_propagation_seconds does not reach certbot")
PY
)

# The role half of "fails clearly": the assert is the very first task of the role, and the
# role really stops there with a message naming the variable and the vault file.
t_missing_token() (
  PYTHONPATH="$dir" python3 - <<'PY'
import sys
from lib import *
t = tasks()[0]
if "ansible.builtin.assert" not in t:
    sys.exit(f"first task is {module(t)}, not the assert")
if "when" in t or "ignore_errors" in t or "failed_when" in t:
    sys.exit("first task can be skipped or swallowed")
msg = t["ansible.builtin.assert"]["fail_msg"]
for needle in ("acme_cert_desec_token", "group_vars/proxmox_guest/vault.yml"):
    if needle not in msg:
        sys.exit(f"fail_msg does not name {needle}")
PY
  cat >"$dir/pb.yml" <<YML
- hosts: localhost
  connection: local
  gather_facts: false
  vars:
    nginx_server_name: life.rue-asha.dedyn.io
  roles:
    - role: $PWD/ansible/roles/acme_cert
YML
  for extra in "" "-e acme_cert_desec_token="; do
    out=$(ansible-playbook --check -i localhost, "$dir/pb.yml" $extra 2>&1) && {
      echo "play passed without a token ($extra)"
      exit 1
    }
    echo "$out" | grep -Eq "acme_cert_desec_token" || { echo "$out"; echo "failure does not name the variable"; exit 1; }
    echo "$out" | grep -Eq "TASK \[acme_cert : (Install|Write|Obtain|Enable)" && { echo "$out"; echo "a task after the assert ran"; exit 1; }
  done
  python3 - <<'PY'
import glob, sys, yaml
pbs = sorted(glob.glob("ansible/playbooks/**/*.yml", recursive=True))
n = 0
for f in pbs:
    for play in yaml.safe_load(open(f)) or []:
        names = [r if isinstance(r, str) else r["role"] for r in play.get("roles", [])]
        if "acme_cert" in names:
            n += 1
            if "nginx" not in names or names.index("acme_cert") > names.index("nginx"):
                sys.exit(f"{f}: acme_cert does not run before nginx")
if not n:
    sys.exit("no playbook runs acme_cert")
PY
)

t_staging_switch() (
  PYTHONPATH="$dir" python3 - <<'PY'
import sys
from lib import *
stg = "https://acme-staging-v02.api.letsencrypt.org/directory"
prod = "https://acme-v02.api.letsencrypt.org/directory"
base = {"nginx_server_name": "life.rue-asha.dedyn.io", "acme_cert_desec_token": "FIXTURE"}
a = joined({**base, "acme_cert_directory": stg})
if a[a.index("--server") + 1] != stg or "--force-renewal" in a:
    sys.exit(f"staging first run: {a}")
conf = f"# renew_before_expiry = 30 days\n[renewalparams]\nauthenticator = dns-desec\nserver = {stg}\n"
cur = detect_server(conf)
if cur != stg:
    sys.exit(f"parsed server from the staging renewal conf is {cur!r}")
if cur == prod:
    sys.exit("staging lineage reads as prod")
a = joined(base, current_server=cur)
if a[a.index("--server") + 1] != prod or a.count("--force-renewal") != 1:
    sys.exit(f"switch to prod does not force once: {a}")
if "--force-renewal" in joined({**base, "acme_cert_directory": stg}, current_server=cur):
    sys.exit("staging rerun forces")
if detect_server(f"[renewalparams]\nserver = {prod}\n") != prod:
    sys.exit("prod lineage not parsed")
if "--force-renewal" in joined(base, current_server=detect_server(f"[renewalparams]\nserver = {prod}\n")):
    sys.exit("prod rerun forces")
nolineage = detect_server(None)
if nolineage != "":
    sys.exit(f"no lineage gives {nolineage!r}")
if "--force-renewal" in joined(base, current_server=nolineage):
    sys.exit("first issue forces")
ts = [t for t in tasks() if "renewal/" in yaml.dump(t)]
if not ts:
    sys.exit("no task reads /etc/letsencrypt/renewal/<domain>.conf")
if not any("acme_cert_current_server" in yaml.dump(t.get("ansible.builtin.set_fact", {})) for t in tasks()):
    sys.exit("acme_cert_current_server is never set")
PY
)

t_renewal() (
  PYTHONPATH="$dir" python3 - <<'PY'
import os, sys, yaml
from lib import *
ts = tasks()
tm = [t for t in ts if "ansible.builtin.systemd" in t and t["ansible.builtin.systemd"].get("name") == "certbot.timer"]
if not tm:
    sys.exit("no certbot.timer task")
s = tm[0]["ansible.builtin.systemd"]
if s.get("enabled") is not True or s.get("state") != "started":
    sys.exit(f"timer not enabled+started: {s}")
hook = [t for t in ts if str(t.get("ansible.builtin.template", {}).get("dest", "")).endswith("reload-nginx")]
if len(hook) != 1:
    sys.exit("no single reload-nginx hook task")
h = hook[0]["ansible.builtin.template"]
if not h["dest"].startswith("/etc/letsencrypt/renewal-hooks/deploy/"):
    sys.exit(f"hook is not in renewal-hooks/deploy: {h['dest']}")
if h.get("mode") not in ("0755", "755"):
    sys.exit("hook mode is not 0755")
if "systemctl reload nginx" not in open(f"{ROLE}/templates/reload-nginx.sh.j2").read():
    sys.exit("hook does not run systemctl reload nginx")
for f in os.listdir(f"{ROLE}/tasks"):
    if "renew_before_expiry" in open(f"{ROLE}/tasks/{f}").read():
        sys.exit(f"{f} sets renew_before_expiry")
for sub in ("defaults", "templates"):
    for f in os.listdir(f"{ROLE}/{sub}"):
        if "renew_before_expiry" in open(f"{ROLE}/{sub}/{f}").read():
            sys.exit(f"{sub}/{f} sets renew_before_expiry")
for d in ("pre", "post"):
    if f"renewal-hooks/{d}" in str(ts):
        sys.exit(f"a hook is installed in {d}/")
PY
)

check "Client comes from apt only" t_apt_only
check "Default invocation issues against production" t_default_invocation
check "Token never reaches the log" t_token_log
check "Valid cert is not re-issued" t_not_reissued
check "Propagation delay is waited out" t_propagation
check "Missing token fails clearly and leaves nginx on HTTP" t_missing_token
check "Staging directory for a trial, switch re-issues" t_staging_switch
check "Timer enabled and nginx reloaded only on success" t_renewal

exit "$failed"
