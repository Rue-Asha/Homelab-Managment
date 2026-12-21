#!/usr/bin/env bash
# Fixture tests for the firefly_importer role, run by proof.sh. Everything is
# offline: the release is a file:// tarball, the smoke check hits a local HTTP
# stub, and the role is a temp copy whose root:root ownership and php-fpm
# restart handler are swapped for the current user and a counter.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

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


cases=0
new_case() {
  cases=$((cases + 1))
  FX=$dir/case-$cases
  mkdir -p "$FX"
  export FX
  bad=0
}

# a <command...>   records a failed assertion without leaving the scenario
a() { "$@" || { echo "assertion failed: $*"; bad=1; }; }
has() { grep -qF -- "$2" "$1"; }
not_has() { ! grep -qF -- "$2" "$1"; }

role=ansible/roles/firefly_importer
me=$(id -un)
mygroup=$(id -gn)
version=v9.9.9
artifact=DataImporter-$version.tar.gz

printf '[defaults]\nroles_path=%s/roles\nlocalhost_warning=False\n' "$dir" >"$dir/ansible.cfg"
printf 'fixture ansible_connection=local ansible_python_interpreter=auto_silent\n' >"$dir/inventory"
export ANSIBLE_CONFIG=$dir/ansible.cfg

mkdir -p "$dir/roles"
command cp -r "$role" "$dir/roles/firefly_importer"
for f in "$dir"/roles/firefly_importer/tasks/*.yml; do
  sed -i -e 's/^\( *\)owner: root$/\1owner: "{{ fx_user }}"/' -e 's/^\( *\)group: root$/\1group: "{{ fx_group }}"/' "$f"
done
cat >"$dir/roles/firefly_importer/handlers/main.yml" <<'YML'
- name: Restart php-fpm for firefly-importer
  ansible.builtin.shell: echo restart >>"{{ fx_restart_log }}"
  changed_when: true
YML

cat >"$dir/flow.yml" <<'YML'
- name: Run the requested firefly_importer task files in order
  hosts: fixture
  gather_facts: true
  gather_subset: [min]
  tasks:
    - name: Include a task file
      ansible.builtin.include_role:
        name: firefly_importer
        tasks_from: "{{ item }}"
      loop: "{{ fx_steps }}"
    - name: Mark the play as finished
      ansible.builtin.debug:
        msg: flow play finished
YML

# stub <port> <status>   an HTTP server answering every GET with <status>
cat >"$dir/stub.py" <<'PY'
import http.server, sys

class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(int(sys.argv[2]))
        self.end_headers()
        self.wfile.write(b"OK")
    def log_message(self, *args):
        pass

http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
stub_pid=
start_stub() {
  port=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  python3 "$dir/stub.py" "$port" "$1" &
  stub_pid=$!
  for _ in $(seq 50); do (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && return 0; sleep 0.1; done
  return 1
}
stop_stub() { [ -z "$stub_pid" ] || kill "$stub_pid" 2>/dev/null; stub_pid=; }
trap 'stop_stub; command rm -rf "$dir"' EXIT

# setup   a fresh case with a release tarball, its matching sha256 and the vars file
setup() {
  new_case
  mkdir -p "$FX/art/tree" "$FX/pool" "$FX/data/config" "$FX/opt/releases"
  : >"$FX/restarts"
  printf '<?php\n' >"$FX/art/tree/artisan"
  mkdir -p "$FX/art/tree/storage/logs" "$FX/art/tree/public/build"
  tar -C "$FX/art/tree" -czf "$FX/art/$artifact" .
  sha=$(sha256sum "$FX/art/$artifact" | cut -d' ' -f1)
  printf '%s *%s\n' "$sha" "$artifact" >"$FX/art/$artifact.sha256"
  cat >"$FX/vars.yml" <<YML
firefly_importer_user: $me
firefly_importer_group: $mygroup
firefly_importer_version: $version
firefly_importer_artifact_url: file://$FX/art/$artifact
firefly_importer_base_dir: $FX/opt
firefly_base_dir: $FX/firefly
firefly_current_link: $FX/firefly/current
firefly_importer_data_dir: $FX/data
firefly_importer_php_fpm_service: fixture-fpm
firefly_importer_php_fpm_pool_dir: $FX/pool
firefly_importer_access_token: token-fixture-1111
firefly_importer_enable_banking_app_id: appid-fixture-2222
firefly_importer_enable_banking_private_key: "-----BEGIN PRIVATE KEY-----\nkeybody-fixture-3333\n-----END PRIVATE KEY-----"
vault_firefly_tailnet_domain: tail-fixture.ts.net
fx_user: $me
fx_group: $mygroup
fx_restart_log: $FX/restarts
YML
}

# play <steps-json> [ansible-playbook args...]   output to a file, never a pipe
play() {
  local steps=$1
  shift
  ansible-playbook -v -i "$dir/inventory" "$dir/flow.yml" -e "@$FX/vars.yml" -e "{\"fx_steps\": $steps}" "$@" >"$FX/play.out" 2>&1
}
show() { [ "$bad" -eq 0 ] || { echo "--- play"; cat "$FX/play.out"; }; }
restarts() { wc -l <"$FX/restarts"; }

# --- preflight ---------------------------------------------------------------

missing_key_fails() {
  setup
  printf 'firefly_importer_enable_banking_private_key: ""\n' >"$FX/empty.yml"
  play '["preflight.yml"]' -e "@$FX/empty.yml"
  a test $? -ne 0
  a has "$FX/play.out" firefly_importer_enable_banking_private_key
  a has "$FX/play.out" host_vars/firefly01/vault.yml
  a not_has "$FX/play.out" "censored"
  a not_has "$FX/play.out" "hidden"
  python3 - "$role/tasks/main.yml" "$role/tasks/preflight.yml" <<'PY' || bad=1
import sys, yaml
main = [t.get("ansible.builtin.import_tasks") for t in yaml.safe_load(open(sys.argv[1]))]
errs = []
if main[0] != "preflight.yml" or main.index("fetch.yml") < 1:
    errs.append("preflight.yml must be the first import, before fetch.yml")
for t in yaml.safe_load(open(sys.argv[2])):
    if "no_log" in t:
        errs.append(f"preflight task {t['name']!r} sets no_log")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PY
  setup
  play '["preflight.yml"]' -e "firefly_importer_enable_banking_app_id=''"
  a test $? -ne 0
  a has "$FX/play.out" firefly_importer_enable_banking_app_id
  setup
  printf 'firefly_importer_access_token: ""\n' >"$FX/empty.yml"
  play '["preflight.yml"]' -e "@$FX/empty.yml"
  a test $? -eq 0
  show
  return "$bad"
}
check "A missing Enable Banking key fails naming the variable" missing_key_fails

# --- env ---------------------------------------------------------------------

env_content() {
  setup
  play '["config.yml"]'
  a test $? -eq 0
  env=$FX/data/config/importer.env
  a has "$env" "FIREFLY_III_URL=http://127.0.0.1"
  a has "$env" "FIREFLY_III_ACCESS_TOKEN=token-fixture-1111"
  a has "$env" "ENABLE_BANKING_APP_ID=appid-fixture-2222"
  a has "$env" "keybody-fixture-3333"
  a has "$env" "VANITY_URL=https://firefly.tail-fixture.ts.net"
  a has "$env" "IMPORT_DIR_ALLOWLIST=$FX/data/import-configs"
  a test "$(stat -c %a "$env")" = 640
  a has "$FX/play.out" "flow play finished"
  python3 - "$role/tasks/config.yml" <<'PY' || bad=1
import sys, yaml
tasks = yaml.safe_load(open(sys.argv[1]))
env = [t for t in tasks if "ansible.builtin.template" in t and t["ansible.builtin.template"].get("src") == "env.j2"]
if len(env) != 1 or env[0].get("no_log") is not True:
    print("the env.j2 template task must exist once and set no_log: true")
    sys.exit(1)
PY
  show
  return "$bad"
}
check "The importer env carries token, Enable Banking keys and the import dir" env_content

defaults_own() {
  python3 - "$role/defaults/main.yml" <<'PY'
import sys, yaml
from jinja2 import Template
d = yaml.safe_load(open(sys.argv[1]))
d.update(php_fpm_service="php8.5-fpm", php_fpm_pool_dir="/etc/php/8.5/fpm/pool.d")
for _ in range(4):
    d = {k: Template(v).render(d) if isinstance(v, str) else v for k, v in d.items()}
want = {
    "firefly_importer_user": "firefly-importer",
    "firefly_importer_releases_dir": "/opt/firefly-importer/releases",
    "firefly_importer_current_link": "/opt/firefly-importer/current",
    "firefly_importer_data_dir": "/var/lib/firefly-importer",
}
errs = [f"{k} is {d.get(k)!r}, want {v!r}" for k, v in want.items() if d.get(k) != v]
if not str(d.get("firefly_importer_version", "")).startswith("v"):
    errs.append("firefly_importer_version missing")
for k, v in d.items():
    if isinstance(v, str) and (v.startswith("/opt/firefly/") or v.startswith("/var/lib/firefly/") or v == "firefly"):
        errs.append(f"{k} shares a path or name with the firefly role: {v}")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PY
}
check "The importer has its own pin, release dir and state dir" defaults_own

# --- fetch -------------------------------------------------------------------

hash_mismatch() {
  setup
  printf '%064d *%s\n' 0 "$artifact" >"$FX/art/$artifact.sha256"
  play '["directories.yml", "fetch.yml"]'
  a test $? -ne 0
  a test -z "$(find "$FX/opt/releases" -mindepth 1)"
  a test -z "$(find "$FX/opt" -name artisan)"
  a not_has "$FX/play.out" "flow play finished"
  setup
  play '["directories.yml", "fetch.yml"]'
  a test $? -eq 0
  a test -f "$(find "$FX/opt/releases" -name artisan | head -n1)"
  a test -d "$(find "$FX/opt/releases" -type d -name build | head -n1)"
  a test -z "$(find "$FX/opt" -maxdepth 1 -name '*.tar.gz')"
  show
  return "$bad"
}
check "An importer tarball whose hash does not match fails before unpack" hash_mismatch

# --- verify and rollback -----------------------------------------------------

# deploy_case <stub-status>   previous release live, new one unpacked, then release + verify
deploy_case() {
  setup
  mkdir -p "$FX/opt/releases/20200101000000" "$FX/opt/releases/20200102000000" "$FX/firefly/releases/old"
  ln -s "$FX/opt/releases/20200101000000" "$FX/opt/current"
  ln -s "$FX/firefly/releases/old" "$FX/firefly/current"
  start_stub "$1" || { echo "stub did not start"; bad=1; return 1; }
  cat >"$FX/deploy.yml" <<YML
firefly_importer_redeploy: true
firefly_importer_release_dir: $FX/opt/releases/20200102000000
firefly_importer_smoke_url: http://127.0.0.1:$port/health
firefly_importer_smoke_retries: 1
firefly_importer_smoke_delay: 1
YML
  play '["release.yml", "verify.yml", "prune.yml"]' -e "@$FX/deploy.yml"
  rc=$?
  stop_stub
  return 0
}

failed_check_rolls_back() {
  deploy_case 500
  a test "$rc" -ne 0
  a test "$(readlink "$FX/opt/current")" = "$FX/opt/releases/20200101000000"
  a test "$(readlink "$FX/firefly/current")" = "$FX/firefly/releases/old"
  a test "$(restarts)" -ge 2
  a has "$FX/play.out" "Rolled back to $FX/opt/releases/20200101000000"
  show
  return "$bad"
}
check "A failed importer check points its own current back" failed_check_rolls_back

healthy_check_goes_live() {
  deploy_case 200
  a test "$rc" -eq 0
  a test "$(readlink "$FX/opt/current")" = "$FX/opt/releases/20200102000000"
  a test "$(readlink "$FX/opt/releases/20200102000000/storage")" = "$FX/data/storage"
  a test "$(readlink "$FX/opt/releases/20200102000000/.env")" = "$FX/data/config/importer.env"
  a test "$(restarts)" -eq 1
  show
  return "$bad"
}
check "A healthy check leaves the new release live with storage and env linked" healthy_check_goes_live

exit "$failed"
