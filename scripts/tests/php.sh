#!/usr/bin/env bash
# Fixture tests for the php wiring, run by proof.sh. Skeleton: the owning unit adds scenarios.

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

role=ansible/roles/php

fpm_repo_scenario() {
  python3 - "$role" <<'PY'
import sys, yaml
from jinja2 import Template
r = sys.argv[1]
load = lambda f: yaml.safe_load(open(f"{r}/{f}"))
raw = open(f"{r}/defaults/main.yml").read()
d = load("defaults/main.yml")
for _ in range(3):
    d = {k: [Template(i).render(d) for i in v] if isinstance(v, list) else Template(v).render(d) if isinstance(v, str) else v for k, v in d.items()}
rend = lambda v: Template(v).render(d) if isinstance(v, str) else [Template(i).render(d) for i in v]
repo = load("tasks/repository.yml")
inst = load("tasks/install.yml")
svc = load("tasks/service.yml")
errs = []
deb = [t for t in repo if "ansible.builtin.deb822_repository" in t]
if len(deb) != 1:
    errs.append("expected one deb822_repository task")
else:
    a = deb[0]["ansible.builtin.deb822_repository"]
    if rend(a.get("uris")) != "https://packages.sury.org/php/":
        errs.append("uris")
    if rend(a.get("suites")) != ["trixie"]:
        errs.append("suites")
    if rend(a.get("signed_by")) != "/usr/share/keyrings/debsuryorg-archive-keyring.gpg":
        errs.append("signed_by")
gu = [t for t in repo if "ansible.builtin.get_url" in t]
if not gu or not str(gu[0]["ansible.builtin.get_url"].get("checksum", "")).startswith("sha256:"):
    errs.append("keyring download needs a sha256: checksum")
if not d.get("php_keyring_sha256"):
    errs.append("php_keyring_sha256 missing")
if "rotat" not in raw.lower():
    errs.append("key rotation comment missing")
pk = d.get("php_packages", [])
for e in ["fpm", "cli", "common", "bcmath", "curl", "gd", "intl", "mbstring", "sqlite3", "xml", "zip"]:
    if f"php8.5-{e}" not in pk:
        errs.append(f"php_packages lacks php8.5-{e}")
for k in ["php_version", "php_fpm_service", "php_fpm_pool_dir", "php_bin"]:
    if not d.get(k):
        errs.append(f"{k} missing")
apt = [t for t in inst if "ansible.builtin.apt" in t]
if len(apt) != 1 or "php_packages" not in str(apt[0]["ansible.builtin.apt"].get("name")) or "loop" in apt[0]:
    errs.append("install needs one apt task with php_packages")
sv = [t for t in svc if "ansible.builtin.service" in t or "ansible.builtin.systemd" in t]
if not sv:
    errs.append("service task missing")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PY
}

conventions_scenario() {
  python3 - "$role" <<'PY'
import sys, os, yaml
r = sys.argv[1]
errs = []
for t in yaml.safe_load(open(f"{r}/tasks/main.yml")):
    if "ansible.builtin.import_tasks" not in t and "ansible.builtin.meta" not in t:
        errs.append("tasks/main.yml holds more than import_tasks")
meta_keys = {"name", "when", "notify", "become", "register", "changed_when", "failed_when", "no_log", "tags", "vars", "loop", "retries", "delay", "until", "listen", "environment"}
for dp, _, fs in os.walk(r):
    for f in fs:
        if not f.endswith(".yml"):
            continue
        path = os.path.join(dp, f)
        txt = open(path).read()
        if "lineinfile" in txt:
            errs.append(f"{path}: lineinfile")
        doc = yaml.safe_load(txt)
        if "/tasks/" in path or "/handlers/" in path:
            for t in doc or []:
                mod = [k for k in t if k not in meta_keys][0]
                if mod.count(".") < 2:
                    errs.append(f"{path}: non-FQCN module {mod}")
                if "loop" in t and "apt" in mod:
                    errs.append(f"{path}: apt over loop")
        if "/defaults/" in path:
            errs += [f"{path}: variable {k} lacks php_ prefix" for k in doc if not k.startswith("php_")]
print("\n".join(errs))
sys.exit(1 if errs else 0)
PY
}

check "The role installs FPM and every needed extension from the pinned repo" fpm_repo_scenario
check "The php role follows the repo's role conventions" conventions_scenario

[ "$failed" -eq 0 ] || echo "PHP_FIXTURES_FAILED"

exit "$failed"
