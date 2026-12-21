#!/usr/bin/env bash
# Fixture tests for the firefly role, run by proof.sh. Everything is offline: the
# release is a file:// tarball with a `<hash> *<file>` checksum, php_bin is a stub
# logging its calls, the health URL is a local HTTP stub, and the role is a temp
# copy whose become, root ownership and systemd calls are swapped for the current
# user and a restart counter.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

dir=$(mktemp -d)
trap 'command rm -rf "$dir"; [ -z "${stub_pid:-}" ] || kill "$stub_pid" 2>/dev/null' EXIT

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

role=ansible/roles/firefly
me=$(id -un)
mygroup=$(id -gn)

printf '[defaults]\nroles_path=%s/roles\nlocalhost_warning=False\n' "$dir" >"$dir/ansible.cfg"
printf 'fixture ansible_connection=local ansible_python_interpreter=auto_silent\n' >"$dir/inventory"
export ANSIBLE_CONFIG=$dir/ansible.cfg

# --- the role under test -----------------------------------------------------

# The copy differs in three ways only: no become (the test is not root), root
# ownership becomes the current user, and systemd restarts count into a log.
mkdir -p "$dir/roles"
if [ -d "$role" ]; then
  command cp -r "$role" "$dir/roles/firefly"
else
  mkdir -p "$dir/roles/firefly"
fi
python3 - "$dir/roles/firefly" <<'PYT'
import glob, sys, yaml

def walk(node):
    if isinstance(node, list):
        return [walk(i) for i in node]
    if not isinstance(node, dict):
        return node
    out = {}
    for k, v in node.items():
        if k in ("become", "become_user"):
            continue
        if k == "ansible.builtin.systemd":
            restart = isinstance(v, dict) and v.get("state") == "restarted"
            out["ansible.builtin.shell" if restart else "ansible.builtin.debug"] = (
                'echo restart >>"{{ fx_restart_log }}"' if restart else {"msg": "systemd stubbed"})
            if restart:
                out["changed_when"] = True
            continue
        if k in ("owner", "group") and v == "root":
            v = "{{ fx_user }}" if k == "owner" else "{{ fx_group }}"
        out[k] = walk(v)
    return out

root = sys.argv[1]
for f in glob.glob(f"{root}/tasks/*.yml") + glob.glob(f"{root}/handlers/*.yml"):
    data = yaml.safe_load(open(f)) or []
    if f.endswith("/user.yml"):
        data = [{"name": "Users are the current user in the fixture", "ansible.builtin.debug": {"msg": "stubbed"}}]
    yaml.safe_dump(walk(data), open(f, "w"), sort_keys=False)
PYT

stub_php() {
  cat >"$FX/php" <<STUB
#!/usr/bin/env bash
echo "\$(id -un) \$PWD db=\$([ -e "$FX/var/firefly/firefly.db" ] && echo yes || echo no) \$*" >>"$FX/php.log"
exit 0
STUB
  chmod +x "$FX/php"
}

# make_release <version>   a flat tarball like upstream's, with its `<hash> *<file>` checksum
make_release() {
  local v=$1 art=FireflyIII-$1.tar.gz
  mkdir -p "$FX/src/storage/app" "$FX/src/bootstrap/cache" "$FX/src/public" "$FX/rel/$v"
  printf '#!/usr/bin/env php\n' >"$FX/src/artisan"
  printf 'APP_KEY=example\n' >"$FX/src/.env.example"
  printf '<?php\n' >"$FX/src/public/index.php"
  : >"$FX/src/storage/app/.gitkeep"
  tar -czf "$FX/rel/$v/$art" -C "$FX/src" .
  printf '%s *%s\n' "$(sha256sum "$FX/rel/$v/$art" | cut -d' ' -f1)" "$art" >"$FX/rel/$v/$art.sha256"
}

# write_vars <version> [port]
write_vars() {
  cat >"$FX/vars.yml" <<YML
firefly_version: $1
firefly_releases_url: file://$FX/rel
firefly_base_dir: $FX/opt/firefly
firefly_data_dir: $FX/var/firefly
firefly_user: $me
firefly_group: $mygroup
firefly_app_key: base64:fixture-app-key
vault_firefly_tailnet_domain: example.ts.net
firefly_smoke_url: http://127.0.0.1:${2:-9}/health
firefly_smoke_retries: 2
firefly_smoke_delay: 0
php_bin: $FX/php
php_fpm_pool_dir: $FX/pool
fx_user: $me
fx_group: $mygroup
fx_restart_log: $FX/restarts
YML
}

# setup <version>   a fresh case with a release of that version
setup() {
  new_case
  mkdir -p "$FX/pool" "$FX/var/firefly"
  : >"$FX/php.log"
  stub_php
  make_release "$1"
  write_vars "$1"
}

# play <steps> [ansible-playbook args...]   runs the role's task files, in the order given
play() {
  local steps=$1 s
  shift
  {
    printf -- '- name: Run firefly steps\n  hosts: fixture\n  gather_facts: false\n  vars_files:\n    - %s/ansible/roles/php/defaults/main.yml\n  tasks:\n' "$PWD"
    for s in $steps; do
      printf '    - name: Step %s\n      ansible.builtin.include_role:\n        name: firefly\n        tasks_from: %s\n' "$s" "$s"
    done
  } >"$FX/flow.yml"
  ansible-playbook -v -i "$dir/inventory" "$FX/flow.yml" -e "@$FX/vars.yml" "$@" >"$FX/play.out" 2>&1
}

show() { [ "$bad" -eq 0 ] || { echo "--- play"; cat "$FX/play.out"; }; }
restarts() { [ -e "$FX/restarts" ] && wc -l <"$FX/restarts" || echo 0; }
releases() { find "$FX/opt/firefly/releases" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort; }

# --- fetch -------------------------------------------------------------------

checksum_mismatch() {
  setup v9.9.9
  printf '%s *FireflyIII-v9.9.9.tar.gz\n' "$(printf wrong | sha256sum | cut -d' ' -f1)" >"$FX/rel/v9.9.9/FireflyIII-v9.9.9.tar.gz.sha256"
  play "directories fetch"
  a test $? -ne 0
  a test -z "$(releases)"
  a test ! -e "$FX/opt/firefly/FireflyIII-v9.9.9.tar.gz"
  a grep -qiE 'checksum' "$FX/play.out"
  show
  return "$bad"
}
check "A tarball whose hash does not match fails before unpack" checksum_mismatch

matching_unpacked() {
  setup v9.9.9
  play "directories fetch"
  a test $? -eq 0
  a test "$(releases | wc -l)" -eq 1
  rel=$(releases)
  a test -f "$rel/artisan"
  a test -f "$rel/public/index.php"
  a test "$(cat "$rel/.deployed_version")" = v9.9.9
  a test ! -e "$FX/opt/firefly/FireflyIII-v9.9.9.tar.gz"
  show
  return "$bad"
}
check "A matching tarball is unpacked into a timestamped release" matching_unpacked

# --- release, config, pool -----------------------------------------------------

full_steps="directories fetch config release service"

same_version_rerun() {
  setup v9.9.9
  play "$full_steps"
  a test $? -eq 0
  a test "$(restarts)" -eq 1
  calls=$(wc -l <"$FX/php.log")
  a test "$calls" -gt 0
  play "$full_steps"
  a test $? -eq 0
  a test "$(restarts)" -eq 1
  a test "$(wc -l <"$FX/php.log")" -eq "$calls"
  a test "$(releases | wc -l)" -eq 1
  a grep -qE 'changed=0 ' "$FX/play.out"
  show
  return "$bad"
}
check "The same version re-run downloads and restarts nothing" same_version_rerun

first_run_migrates() {
  setup v9.9.9
  play "$full_steps"
  a test $? -eq 0
  a test -f "$FX/var/firefly/firefly.db"
  a test "$(stat -c %U "$FX/var/firefly/firefly.db")" = "$me"
  a test "$(wc -c <"$FX/var/firefly/firefly.db")" -eq 0
  rel=$(releases)
  a test "$(sed -n 1p "$FX/php.log")" = "$me $rel db=yes artisan migrate --seed --force"
  a has "$FX/php.log" "artisan firefly-iii:upgrade-database"
  a has "$FX/php.log" "artisan firefly-iii:laravel-passport-keys"
  a test "$(readlink "$FX/opt/firefly/current")" = "$rel"
  a not_has "$FX/php.log" "db=no"
  python3 - "$role/tasks/release.yml" <<'PYT' || bad=1
import sys, yaml
tasks = yaml.safe_load(open(sys.argv[1]))
cmd = [t for t in tasks if "loop" in t and "ansible.builtin.command" in t]
if len(cmd) != 1 or cmd[0].get("become_user") != "{{ firefly_user }}" or cmd[0].get("become") is not True:
    print(f"expected one artisan loop task run as firefly, got {cmd}")
    sys.exit(1)
PYT
  show
  return "$bad"
}
check "First run creates and migrates an empty database" first_run_migrates

data_and_secrets_outside_release() {
  setup v9.9.9
  play "$full_steps"
  a test $? -eq 0
  rel=$(releases)
  a test "$(readlink "$rel/storage")" = "$FX/var/firefly/storage"
  a test "$(readlink "$rel/.env")" = "$FX/var/firefly/config/firefly.env"
  env=$FX/var/firefly/config/firefly.env
  a has "$env" "DB_CONNECTION=sqlite"
  a has "$env" "DB_DATABASE=$FX/var/firefly/firefly.db"
  a has "$env" "APP_KEY=base64:fixture-app-key"
  a has "$env" "APP_URL=https://firefly.example.ts.net"
  a test "$(stat -c %a "$env")" = 640
  a test -d "$FX/var/firefly/storage/framework/sessions"
  python3 - "$role" <<'PYT' || bad=1
import re, sys, yaml
r = sys.argv[1]
d = open(f"{r}/defaults/main.yml").read()
errs = []
if not re.search(r"^firefly_data_dir: /var/lib/firefly$", d, re.M):
    errs.append("firefly_data_dir must default to /var/lib/firefly")
if not re.search(r'^firefly_db_path: "\{\{ firefly_data_dir \}\}/firefly.db"$', d, re.M):
    errs.append("firefly_db_path must sit in firefly_data_dir")
if not re.search(r'^firefly_env_file: "\{\{ firefly_config_dir \}\}/', d, re.M):
    errs.append("firefly_env_file must sit in the config dir under the data dir")
def walk(ts):
    for t in ts:
        yield t
        for k in ("block", "rescue", "always"):
            if k in t:
                yield from walk(t[k])
for f in ("config.yml", "release.yml"):
    for t in walk(yaml.safe_load(open(f"{r}/tasks/{f}"))):
        text = str(t)
        if "ansible.builtin.assert" in t:
            if t.get("no_log"):
                errs.append(f"{f}: assert '{t['name']}' must not set no_log")
        elif ("env.j2" in text or "firefly_app_key" in text or "vault_firefly" in text) and t.get("no_log") is not True:
            errs.append(f"{f}: '{t['name']}' renders a secret without no_log: true")
if errs:
    print("\n".join(errs))
    sys.exit(1)
PYT
  show
  return "$bad"
}
check "Data and secrets live outside the release" data_and_secrets_outside_release

own_pool() {
  new_case
  cat >"$FX/pool.yml" <<YML
- name: Render the pool template with the php role defaults
  hosts: fixture
  gather_facts: false
  vars_files:
    - $PWD/ansible/roles/php/defaults/main.yml
    - $PWD/$role/defaults/main.yml
  tasks:
    - name: Render the pool file
      ansible.builtin.template:
        src: $PWD/$role/templates/pool.conf.j2
        dest: "$FX/{{ php_fpm_pool_dir | basename }}-firefly.conf"
        mode: "0644"
YML
  ansible-playbook -i "$dir/inventory" "$FX/pool.yml" >"$FX/play.out" 2>&1
  a test $? -eq 0
  pool=$FX/pool.d-firefly.conf
  a has "$pool" "[firefly]"
  a has "$pool" "user = firefly"
  a has "$pool" "group = firefly"
  a has "$pool" "listen = /run/php/firefly.sock"
  a has "$pool" "listen.owner = www-data"
  python3 - "$role" <<'PYT' || bad=1
import sys, yaml
r = sys.argv[1]
tasks = yaml.safe_load(open(f"{r}/tasks/config.yml"))
pool = [t for t in tasks if "ansible.builtin.template" in t and t["ansible.builtin.template"].get("src") == "pool.conf.j2"]
handlers = yaml.safe_load(open(f"{r}/handlers/main.yml"))
errs = []
if len(pool) != 1:
    errs.append("expected one pool.conf.j2 task in config.yml")
else:
    dest = pool[0]["ansible.builtin.template"]["dest"]
    if dest != "{{ php_fpm_pool_dir }}/firefly.conf":
        errs.append(f"pool dest is {dest}")
    if pool[0].get("notify") != "Restart php-fpm for firefly":
        errs.append("pool task must notify 'Restart php-fpm for firefly'")
h = [x for x in handlers if x["name"] == "Restart php-fpm for firefly"]
if len(h) != 1 or h[0]["ansible.builtin.systemd"]["name"] != "{{ php_fpm_service }}":
    errs.append("handler 'Restart php-fpm for firefly' must restart php_fpm_service")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PYT
  show
  return "$bad"
}
check "Firefly runs in its own php-fpm pool" own_pool

# --- verify, prune, wiring -----------------------------------------------------

# serve <status>   answers every request with that status on a free port; sets FX_PORT
serve() {
  FX_PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  python3 - "$FX_PORT" "$1" <<'PYT' &
import http.server, sys
status = int(sys.argv[2])
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(status)
        self.end_headers()
        self.wfile.write(b"OK" if status == 200 else b"broken")
    def log_message(self, *args):
        pass
http.server.ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PYT
  stub_pid=$!
  local i
  for i in $(seq 1 50); do
    (exec 3<>"/dev/tcp/127.0.0.1/$FX_PORT") 2>/dev/null && return 0
    sleep 0.1
  done
  echo "HTTP stub did not come up on $FX_PORT"
  return 1
}
unserve() { kill "$stub_pid" 2>/dev/null; stub_pid=; }

# previous_release <name>   a release dir that `current` points at before the run
previous_release() {
  mkdir -p "$FX/opt/firefly/releases/$1"
  printf 'v8.8.8\n' >"$FX/opt/firefly/releases/$1/.deployed_version"
  ln -s "$FX/opt/firefly/releases/$1" "$FX/opt/firefly/current"
}

all_steps="directories fetch config release service verify prune"

failed_check_rolls_back() {
  setup v9.9.9
  previous_release 20200101000000
  serve 500 || return 1
  write_vars v9.9.9 "$FX_PORT"
  play "$all_steps"
  rc=$?
  unserve
  a test "$rc" -ne 0
  new=$(releases | tail -1)
  a test "$new" != "$FX/opt/firefly/releases/20200101000000"
  a test "$(readlink "$FX/opt/firefly/current")" = "$FX/opt/firefly/releases/20200101000000"
  a test "$(restarts)" -ge 2
  a has "$FX/play.out" "$(basename "$new")"
  a has "$FX/play.out" "Rolled back to $FX/opt/firefly/releases/20200101000000"
  show
  return "$bad"
}
check "A failed Firefly check points current back" failed_check_rolls_back

first_deploy_fails_without_rollback() {
  setup v9.9.9
  serve 500 || return 1
  write_vars v9.9.9 "$FX_PORT"
  play "$all_steps"
  rc=$?
  unserve
  a test "$rc" -ne 0
  new=$(releases | tail -1)
  a test "$(readlink "$FX/opt/firefly/current")" = "$new"
  a test "$(restarts)" -eq 1
  a has "$FX/play.out" "Nothing was rolled back"
  show
  return "$bad"
}
check "First deploy without a previous release fails without rollback" first_deploy_fails_without_rollback

healthy_check_prunes() {
  setup v9.9.9
  previous_release 20200101000000
  mkdir -p "$FX/opt/firefly/releases/20190101000000" "$FX/opt/firefly/releases/20180101000000"
  serve 200 || return 1
  write_vars v9.9.9 "$FX_PORT"
  printf 'firefly_keep_releases: 1\n' >>"$FX/vars.yml"
  play "$all_steps"
  rc=$?
  unserve
  a test "$rc" -eq 0
  new=$(releases)
  a test "$(echo "$new" | wc -l)" -eq 1
  a test "$(readlink "$FX/opt/firefly/current")" = "$new"
  a test "$(cat "$new/.deployed_version")" = v9.9.9
  show
  return "$bad"
}
check "A healthy check keeps the new release and prunes the old ones" healthy_check_prunes

wiring_follows_split() {
  python3 - "$role" <<'PYT'
import sys, yaml
r = sys.argv[1]
main = yaml.safe_load(open(f"{r}/tasks/main.yml"))
files = [t.get("ansible.builtin.import_tasks") for t in main]
want = ["user.yml", "directories.yml", "fetch.yml", "config.yml", "release.yml", "service.yml", "verify.yml", "prune.yml"]
errs = []
if files != want:
    errs.append(f"main.yml imports {files}, want {want}")
for t in main:
    if set(t) - {"name", "ansible.builtin.import_tasks", "tags"}:
        errs.append(f"main.yml must only import: {t}")
handlers = [h["name"] for h in yaml.safe_load(open(f"{r}/handlers/main.yml"))]
if handlers != ["Restart php-fpm for firefly"]:
    errs.append(f"handlers {handlers}")
print("\n".join(errs))
sys.exit(1 if errs else 0)
PYT
}
check "The role follows the per-function file split" wiring_follows_split

exit "$failed"
