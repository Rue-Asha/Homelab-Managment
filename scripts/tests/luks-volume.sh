#!/usr/bin/env bash
# Fixture tests for the node-side LUKS volume script, its role and the two
# firefly01 volume playbooks, run by proof.sh. Every node command is a stub.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1
export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg

dir=$(mktemp -d)
http_pid=
trap '[ -n "$http_pid" ] && kill "$http_pid" 2>/dev/null; command rm -rf "$dir"' EXIT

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

# extra <label> <command...>   like check, for assertions that are not a spec scenario
extra() {
  local name=$1
  shift
  if "$@" >"$dir/out" 2>&1; then
    echo "ok: $name"
  else
    echo "FAIL: $name (exit $?)"
    sed 's/^/  /' "$dir/out"
    failed=1
  fi
}

script=$PWD/ansible/roles/proxmox_luks_volume/files/homelab-luks-volume
PASS='fixture-luks-Pass-7Qx'
NAME=firefly01-data
LV=/dev/pve/$NAME
MAPPER=/dev/mapper/$NAME

# Stubs. Every call appends "<cmd> <argv>" to $FX/calls.log; cryptsetup
# appends what it read on stdin to $FX/stdin.log instead. Volume state lives in
# $S: lv (LV exists), type (blkid TYPE), key (LUKS passphrase), active
# (mapper open), mounted. $FX/ct is the container status (default stopped).
mkdir -p "$dir/bin"
stub() {
  {
    echo '#!/usr/bin/env bash'
    echo 'S=$FX/state'
    echo 'printf "%s\n" "${0##*/} $*" >>"$FX/calls.log"'
    cat
  } >"$dir/bin/$1"
  chmod +x "$dir/bin/$1"
}
stub lvs <<'STUB'
[ -e "$S/lv" ] || { echo "  Failed to find logical volume \"$4\"" >&2; exit 5; }
echo "  ${4##*/}"
STUB
stub lvcreate <<'STUB'
[ -e "$FX/fail_lvcreate" ] && exit 5
touch "$S/lv"
: >"$S/type"
STUB
stub blkid <<'STUB'
t=$(cat "$S/type" 2>/dev/null)
[ -e "$S/lv" ] && [ -n "$t" ] || exit 2
echo "$t"
STUB
stub cryptsetup <<'STUB'
case $1 in
  luksFormat)
    key=$(cat)
    printf 'luksFormat %s\n' "$key" >>"$FX/stdin.log"
    printf '%s' "$key" >"$S/key"
    echo crypto_LUKS >"$S/type" ;;
  open)
    key=$(cat)
    case " $* " in
      *" --test-passphrase "*)
        printf 'test %s\n' "$key" >>"$FX/stdin.log"
        [ "$key" = "$(cat "$S/key" 2>/dev/null)" ] || { echo "No key available with this passphrase." >&2; exit 2; }
        exit 0 ;;
    esac
    printf 'open %s\n' "$key" >>"$FX/stdin.log"
    [ "$key" = "$(cat "$S/key" 2>/dev/null)" ] || { echo "No key available with this passphrase." >&2; exit 2; }
    touch "$S/active" ;;
  status)
    [ -e "$S/active" ] || { echo "/dev/mapper/$2 is inactive."; exit 4; }
    echo "/dev/mapper/$2 is active." ;;
  close)
    command rm -f "$S/active" ;;
esac
STUB
stub mkfs.ext4 <<'STUB'
[ -e "$S/active" ] || exit 1
STUB
stub mount <<'STUB'
touch "$S/mounted"
STUB
stub umount <<'STUB'
[ -e "$FX/busy" ] && { echo "umount: $1: target is busy." >&2; exit 32; }
command rm -f "$S/mounted"
STUB
stub findmnt <<'STUB'
[ -e "$S/mounted" ]
STUB
stub chown <<'STUB'
exit 0
STUB
stub pct <<'STUB'
case $1 in
  status) echo "status: $(cat "$FX/ct" 2>/dev/null || echo stopped)" ;;
  start) echo running >"$FX/ct" ;;
  shutdown) [ -e "$FX/shutdown_fail" ] && exit 1; echo stopped >"$FX/ct" ;;
esac
STUB
export PATH="$dir/bin:$PATH"

cases=0
# new_case   a fresh fixture dir; the volume exists, is LUKS, open and mounted
new_case() {
  cases=$((cases + 1))
  FX=$dir/case-$cases
  S=$FX/state
  mkdir -p "$S" "$FX/mnt"
  : >"$FX/calls.log"
  : >"$FX/stdin.log"
  echo "$FX/calls.log" >"$dir/current_calls"
  touch "$S/lv" "$S/active" "$S/mounted"
  echo crypto_LUKS >"$S/type"
  printf '%s' "$PASS" >"$S/key"
  export FX
  bad=0
}
closed() { command rm -f "$S/active" "$S/mounted"; }
fresh() { command rm -f "$S/lv" "$S/type" "$S/key" "$S/active" "$S/mounted"; }

# vol <args...>   runs the script with ${PASS_IN-$PASS} and a newline on stdin, as Ansible's stdin does
vol() { printf '%s\n' "${PASS_IN-$PASS}" | "$script" "$@" >"$FX/stdout" 2>"$FX/stderr"; }
create() { vol create "$NAME" pve data 10G "$FX/mnt" 100000:100000 firefly importer snapshots; }

# a <command...>   records a failed assertion without leaving the scenario
a() { "$@" || { echo "assertion failed: $*"; bad=1; }; }
has() { grep -qF -- "$2" "$1"; }
not_has() { ! grep -qF -- "$2" "$1"; }
called() { grep -qE -- "$1" "$FX/calls.log"; }
not_called() { ! grep -qE -- "$1" "$FX/calls.log"; }
# before <regex a> <regex b>   the first call matching a comes before the first matching b
before() {
  local x y
  x=$(grep -nE -- "$1" "$FX/calls.log" | head -1 | cut -d: -f1)
  y=$(grep -nE -- "$2" "$FX/calls.log" | head -1 | cut -d: -f1)
  [ -n "$x" ] && [ -n "$y" ] && [ "$x" -lt "$y" ]
}
one_error_line() { [ "$(grep -c '^error: ' "$FX/stderr")" -eq 1 ]; }

# --- 9.2 script: create ------------------------------------------------------

fresh_volume_created() {
  new_case
  fresh
  create
  a test $? -eq 0
  a called "^lvcreate -V 10G -T pve/data -n $NAME$"
  a called "^cryptsetup luksFormat (.* )?--key-file=- (.* )?$LV$"
  a called "^cryptsetup open (.* )?--key-file=- (.* )?$LV $NAME$"
  a called "^mkfs.ext4 (.* )?$MAPPER$"
  a called "^mount $MAPPER $FX/mnt$"
  a has "$FX/stdin.log" "luksFormat $PASS"
  a has "$FX/stdin.log" "open $PASS"
  local s
  for s in firefly importer snapshots; do
    a test -d "$FX/mnt/$s"
    a test "$(stat -c %a "$FX/mnt/$s")" = 750
    a called "^chown 100000:100000 $FX/mnt/$s$"
  done
  a before '^lvcreate ' '^cryptsetup luksFormat '
  a before '^cryptsetup luksFormat ' '^cryptsetup open '
  a before '^cryptsetup open ' '^mkfs.ext4 '
  a before '^mkfs.ext4 ' '^mount '
  a before '^mount ' '^chown '
  a not_has "$FX/calls.log" "$PASS"
  a has "$FX/stdout" "changed"
  return "$bad"
}
check "A fresh volume is created and formatted once" fresh_volume_created

rerun_changes_nothing() {
  local state
  for state in open closed; do
    new_case
    [ "$state" = closed ] && closed
    create
    a test $? -eq 0
    a called "^blkid "
    a not_called '^lvcreate '
    a not_called '^cryptsetup luksFormat '
    a not_called '^mkfs'
    a test -d "$FX/mnt/snapshots"
  done
  a has "$FX/stdin.log" "open $PASS"
  return "$bad"
}
check "Re-run on an existing LUKS volume changes nothing" rerun_changes_nothing

not_luks_refused() {
  local type
  for type in ext4 ""; do
    new_case
    closed
    printf '%s' "$type" >"$S/type"
    create
    a test $? -ne 0
    a called "^blkid .*$LV$"
    a one_error_line
    a has "$FX/stderr" "pve/$NAME"
    a not_called '^lvcreate '
    a not_called '^cryptsetup (luksFormat|open) '
    a not_called '^mkfs'
    a not_called '^mount '
    a not_called '^chown '
    a test ! -e "$FX/mnt/firefly"
  done
  return "$bad"
}
check "An existing LV that is not LUKS fails with nothing written" not_luks_refused

wrong_passphrase() {
  local cmd
  for cmd in create open; do
    new_case
    closed
    if [ "$cmd" = create ]; then
      PASS_IN=wrong-pass create
    else
      PASS_IN=wrong-pass vol open "$NAME" pve "$FX/mnt"
    fi
    a test $? -ne 0
    a has "$FX/stdin.log" "open wrong-pass"
    a one_error_line
    a has "$FX/stderr" "proxmox_luks_volume_passphrase"
    a not_called '^cryptsetup luksFormat '
    a not_called '^mkfs'
    a not_called '^mount '
    a not_called '^chown '
  done
  return "$bad"
}
check "A wrong passphrase fails without touching data" wrong_passphrase

wrong_passphrase_when_open() {
  local cmd
  for cmd in create open; do
    new_case
    if [ "$cmd" = create ]; then
      PASS_IN=wrong-pass create
    else
      PASS_IN=wrong-pass vol open "$NAME" pve "$FX/mnt"
    fi
    a test $? -ne 0
    a has "$FX/stdin.log" "test wrong-pass"
    a one_error_line
    a has "$FX/stderr" "proxmox_luks_volume_passphrase"
    a not_called '^cryptsetup luksFormat '
    a not_called '^mkfs'
    a not_called '^chown '
    a test ! -e "$FX/mnt/firefly"
  done
  new_case
  create
  a test $? -eq 0
  a has "$FX/stdin.log" "test $PASS"
  return "$bad"
}
check "A wrong passphrase on an already open volume fails without touching data" wrong_passphrase_when_open

empty_passphrase() {
  new_case
  fresh
  PASS_IN= create
  a test $? -ne 0
  a one_error_line
  a not_called '^lvcreate '
  return "$bad"
}
extra "An empty passphrase fails before anything is created" empty_passphrase

status_reports_state() {
  new_case
  vol status "$NAME" pve "$FX/mnt"
  a test $? -eq 0
  a has "$FX/stdout" "luks=yes"
  a has "$FX/stdout" "open=yes"
  a has "$FX/stdout" "mounted=yes"
  closed
  vol status "$NAME" pve "$FX/mnt"
  a has "$FX/stdout" "open=no"
  a has "$FX/stdout" "mounted=no"
  return "$bad"
}
extra "status reports LUKS, open and mounted" status_reports_state

# --- 9.3 role: mount entries -------------------------------------------------

roles_src=$PWD/ansible/roles
host_vars_file=$PWD/ansible/inventory/host_vars/firefly01/vars.yml
# The Firefly binds from contract C1; the real host vars win once they exist.
FIREFLY_BINDS='[{src: firefly, dest: /var/lib/firefly}, {src: importer, dest: /var/lib/firefly-importer}, {src: snapshots, dest: /var/backups/sqlite-snapshot}]'

# fixture_inv   firefly01 and its node, both local; the node paths point into $FX
fixture_inv() {
  mkdir -p "$FX/inv" "$FX/pve/lxc" "$FX/sbin"
  printf 'arch: amd64\nhostname: firefly01\n' >"$FX/pve/lxc/150.conf"
  cat >"$FX/inv/hosts.yml" <<YML
all:
  vars:
    ansible_connection: local
    ansible_python_interpreter: "{{ ansible_playbook_python }}"
    ansible_become: false
  hosts:
    node1:
    firefly01:
      lxc_ctid: 150
      proxmox_node_ip: node1
      proxmox_luks_volume_passphrase: "$PASS"
      proxmox_luks_volume_name: $NAME
      proxmox_luks_volume_vg: pve
      proxmox_luks_volume_thinpool: data
      proxmox_luks_volume_size: 10G
      proxmox_luks_volume_mountpoint: /mnt/firefly01-data
      proxmox_luks_volume_owner: "100000:100000"
      proxmox_luks_volume_binds: $FIREFLY_BINDS
YML
  # Node paths are extra vars so they also beat the real host vars file.
  node_vars=(-e "proxmox_luks_volume_lxc_conf_dir=$FX/pve/lxc" -e "proxmox_luks_volume_script=$FX/sbin/homelab-luks-volume")
}

# play <playbook> <extra ansible-playbook args...>   output to $FX/play.out, never a pipe
play() {
  local pb=$1
  shift
  ANSIBLE_ROLES_PATH=$FX/roles ansible-playbook -i "$FX/inv/hosts.yml" "$pb" "${node_vars[@]}" "$@" >"$FX/play.out" 2>&1
}

# fixture_roles   a copy of the role without its apt task (apt needs python3-apt,
# even for --check) and without root ownership of the script (no become here)
fixture_roles() {
  mkdir -p "$FX/roles"
  command cp -r "$roles_src/proxmox_luks_volume" "$FX/roles/"
  printf -- '---\n' >"$FX/roles/proxmox_luks_volume/tasks/install.yml"
  sed -i '/^    owner: root$/d; /^    group: root$/d' "$FX/roles/proxmox_luks_volume/tasks/configure.yml"
}

mount_entries_play() {
  fixture_roles
  cat >"$FX/entries.yml" <<'YML'
- name: Render the mount entries
  hosts: firefly01
  gather_facts: false
  tasks:
    - name: Write the mount-entry block
      ansible.builtin.import_role:
        name: proxmox_luks_volume
        tasks_from: mount_entries.yml
YML
  local hv=()
  [ -f "$host_vars_file" ] && hv=(-e "@$host_vars_file")
  play "$FX/entries.yml" "${hv[@]}"
}

mount_entries_rendered() {
  new_case
  fixture_inv
  mount_entries_play
  a test $? -eq 0
  local conf=$FX/pve/lxc/150.conf block
  a has "$conf" "hostname: firefly01"
  a has "$conf" "# BEGIN ANSIBLE MANAGED - firefly01 data volume"
  a has "$conf" "# END ANSIBLE MANAGED - firefly01 data volume"
  block=$(sed -n '/# BEGIN ANSIBLE MANAGED - firefly01 data volume/,/# END ANSIBLE MANAGED - firefly01 data volume/p' "$conf")
  a test "$(grep -c '^lxc.mount.entry' "$conf")" -eq 3
  a test "$(grep -c '^lxc.mount.entry' <<<"$block")" -eq 3
  a grep -qxF "lxc.mount.entry: /mnt/firefly01-data/firefly var/lib/firefly none bind,create=dir 0 0" <<<"$block"
  a grep -qxF "lxc.mount.entry: /mnt/firefly01-data/importer var/lib/firefly-importer none bind,create=dir 0 0" <<<"$block"
  a grep -qxF "lxc.mount.entry: /mnt/firefly01-data/snapshots var/backups/sqlite-snapshot none bind,create=dir 0 0" <<<"$block"
  a not_has "$conf" "optional"
  return "$bad"
}
check "The mount entries bind the three dirs without optional" mount_entries_rendered

mount_entries_restart() {
  new_case
  fixture_inv
  mount_entries_play
  a test $? -eq 0
  a called '^pct status 150$'
  a not_called '^pct reboot'
  : >"$FX/calls.log"
  echo running >"$FX/ct"
  mount_entries_play
  a test $? -eq 0
  a not_called '^pct'
  sed -i 's/importer var/importer2 var/' "$FX/pve/lxc/150.conf"
  mount_entries_play
  a test $? -eq 0
  a called '^pct reboot 150'
  return "$bad"
}
extra "Changed mount entries restart a running container only" mount_entries_restart

# --- 9.4 playbooks -----------------------------------------------------------

volume_pb=ansible/playbooks/00_OPERATIONAL/firefly_volume.yml
unlock_pb=ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml

# Firefly's /health, answered by a local server that appends "GET <path>" to
# the current case's calls.log, so its order against the stubs is visible.
start_health_server() {
  [ -n "$http_pid" ] && return 0
  python3 -c 'import http.server, sys
ptr, portfile = sys.argv[1], sys.argv[2]
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        with open(open(ptr).read().strip(), "a") as f:
            f.write("GET %s\n" % self.path)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"OK")
    def log_message(self, *args):
        pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(portfile, "w").write(str(s.server_port))
s.serve_forever()' "$dir/current_calls" "$dir/port" >/dev/null 2>&1 &
  http_pid=$!
  local i
  for i in $(seq 1 100); do [ -s "$dir/port" ] && break; sleep 0.1; done
}

# node_ready   fixture inventory and roles, the script installed on the fixture node
node_ready() {
  fixture_inv
  fixture_roles
  command cp -f "$script" "$FX/sbin/homelab-luks-volume"
  node_vars+=(-e "proxmox_luks_volume_mountpoint=$FX/mnt")
}

# unlock_play <extra args...>   Firefly counts as deployed when $FX/current exists
unlock_play() {
  start_health_server
  play "$unlock_pb" -v -e "firefly_unlock_health_url=http://127.0.0.1:$(cat "$dir/port")/health" \
    -e "firefly_unlock_release_link=$FX/current" -e firefly_unlock_health_delay=1 "$@"
}
task_result() { grep -A3 -F "TASK [$1]" "$FX/play.out" | grep -m1 -E '^(ok|changed|skipping|fatal|failed):'; }

unlock_opens_and_starts() {
  new_case
  closed
  vol open "$NAME" pve "$FX/mnt"
  a test $? -eq 0
  a called "^cryptsetup open (.* )?--key-file=- (.* )?$LV $NAME$"
  a called "^mount $MAPPER $FX/mnt$"
  a has "$FX/stdout" "changed"
  new_case
  closed
  node_ready
  touch "$FX/current"
  unlock_play
  a test $? -eq 0
  a has "$FX/stdin.log" "open $PASS"
  a before '^cryptsetup open ' '^pct start 150$'
  a before '^mount ' '^pct start 150$'
  a before '^pct start 150$' '^GET /health$'
  a not_has "$FX/play.out" "$PASS"
  return "$bad"
}
check "Unlock opens, mounts and starts" unlock_opens_and_starts

already_unlocked_starts() {
  new_case
  node_ready
  touch "$FX/current"
  unlock_play
  a test $? -eq 0
  a called '^cryptsetup status '
  a not_called "^cryptsetup open (.* )?--key-file=- (.* )?$LV $NAME$"
  a called '^cryptsetup open --test-passphrase '
  a not_called '^mount '
  a grep -q '^ok: \[firefly01' <<<"$(task_result "Open and mount the data volume")"
  a called '^pct start 150$'
  a before '^pct start 150$' '^GET /health$'
  return "$bad"
}
check "Already unlocked is a no-op that still starts the container" already_unlocked_starts

wrong_passphrase_stays_stopped() {
  new_case
  closed
  node_ready
  touch "$FX/current"
  unlock_play -e proxmox_luks_volume_passphrase=wrong-pass-9
  a test $? -ne 0
  a has "$FX/stdin.log" "open wrong-pass-9"
  a called '^cryptsetup open '
  a not_called '^pct start'
  a test ! -e "$FX/ct"
  a has "$FX/play.out" "error: cryptsetup open of pve/$NAME failed"
  a not_has "$FX/play.out" "wrong-pass-9"
  return "$bad"
}
check "A wrong passphrase leaves the container stopped" wrong_passphrase_stays_stopped

lock_stops_and_closes() {
  new_case
  node_ready
  echo running >"$FX/ct"
  unlock_play -e firefly_unlock_action=lock
  a test $? -eq 0
  a called '^pct shutdown 150 (.* )?--timeout [0-9]+'
  a not_called 'forceStop'
  a called "^umount $FX/mnt$"
  a called "^cryptsetup close $NAME$"
  a before '^pct shutdown ' '^umount '
  a before '^umount ' '^cryptsetup close '
  a not_called '^cryptsetup open '
  a not_called '^GET '
  return "$bad"
}
check "Lock stops gracefully, unmounts and closes" lock_stops_and_closes

lock_shutdown_fails_keeps_open() {
  new_case
  node_ready
  echo running >"$FX/ct"
  touch "$FX/shutdown_fail"
  unlock_play -e firefly_unlock_action=lock
  a test $? -ne 0
  a called '^pct shutdown 150'
  a not_called '^umount '
  a not_called '^cryptsetup close '
  return "$bad"
}
extra "A failed shutdown leaves the volume open" lock_shutdown_fails_keeps_open

unlock_before_first_deploy() {
  new_case
  closed
  node_ready
  unlock_play
  a test $? -eq 0
  a called '^pct start 150$'
  a not_called '^GET '
  a has "$FX/play.out" "Firefly is not deployed yet"
  return "$bad"
}
extra "Unlock before the first deploy starts the container and skips the health wait" unlock_before_first_deploy

unknown_action_refused() {
  new_case
  node_ready
  unlock_play -e firefly_unlock_action=open
  a test $? -ne 0
  a has "$FX/play.out" "firefly_unlock_action"
  a not_called '^pct '
  a not_called '^cryptsetup '
  return "$bad"
}
extra "An unknown unlock action fails before the node is touched" unknown_action_refused

volume_playbook_run() {
  new_case
  fresh
  node_ready
  command rm -f "$FX/sbin/homelab-luks-volume"
  play "$volume_pb" -v
  a test $? -eq 0
  a test -x "$FX/sbin/homelab-luks-volume"
  a called "^lvcreate -V 10G -T pve/data -n $NAME$"
  a has "$FX/stdin.log" "luksFormat $PASS"
  a test "$(grep -c "^lxc.mount.entry: $FX/mnt/" "$FX/pve/lxc/150.conf")" -eq 3
  a not_has "$FX/play.out" "$PASS"
  : >"$FX/calls.log"
  play "$volume_pb" -v
  a test $? -eq 0
  a not_called '^lvcreate '
  a not_called '^cryptsetup luksFormat '
  a grep -qE 'firefly01 +: ok=[0-9]+ +changed=0 ' "$FX/play.out"
  return "$bad"
}
extra "Volume playbook creates the volume on a fixture node and a re-run changes nothing" volume_playbook_run

passphrase_never_logged() {
  a test -f "$volume_pb"
  a test -f "$unlock_pb"
  a python3 - "$roles_src" "$volume_pb" "$unlock_pb" <<'PY'
import os, sys, yaml

roles, playbooks = sys.argv[1], sys.argv[2:]
VAR = "proxmox_luks_volume_passphrase"
ASSERT = ("ansible.builtin.assert", "assert")
ROLE = ("ansible.builtin.import_role", "ansible.builtin.include_role", "import_role", "include_role")
TASKS = ("ansible.builtin.import_tasks", "ansible.builtin.include_tasks", "import_tasks", "include_tasks")
problems = []

def load(path):
    return (yaml.safe_load(open(path)) or []) if os.path.exists(path) else []

def role_tasks(name, tasks_from="main.yml"):
    base = os.path.join(roles, name)
    yield from walk(load(os.path.join(base, "tasks", tasks_from)), os.path.join(base, "tasks"))
    yield from walk(load(os.path.join(base, "handlers", "main.yml")), None)

def walk(tasks, ctx):
    for t in tasks or []:
        if not isinstance(t, dict):
            continue
        yield t
        for k in ("block", "rescue", "always"):
            yield from walk(t.get(k), ctx)
        for k in ROLE:
            if k in t:
                f = t[k].get("tasks_from", "main.yml")
                yield from role_tasks(t[k]["name"], f if f.endswith(".yml") else f + ".yml")
        for k in TASKS:
            if k in t and ctx:
                yield from walk(load(os.path.join(ctx, t[k])), ctx)

for pb in playbooks:
    passers = 0
    for play in yaml.safe_load(open(pb)):
        found = []
        for key in ("pre_tasks", "tasks", "post_tasks", "handlers"):
            found += walk(play.get(key), None)
        for r in play.get("roles", []):
            found += role_tasks(r if isinstance(r, str) else r["role"])
        for t in found:
            name = t.get("name", "?")
            if "block" in t:
                continue
            if any(k in t for k in ASSERT):
                if t.get("no_log"):
                    problems.append(f"{pb}: assert '{name}' sets no_log")
                continue
            if VAR not in yaml.safe_dump(t):
                continue
            mod = next((v for v in t.values() if isinstance(v, dict) and "stdin" in v), None)
            if mod is None or VAR not in str(mod["stdin"]):
                problems.append(f"{pb}: '{name}' passes the passphrase outside stdin")
                continue
            rest = dict(t)
            rest = {k: ({kk: vv for kk, vv in v.items() if kk != "stdin"} if v is mod else v) for k, v in rest.items()}
            if VAR in yaml.safe_dump(rest):
                problems.append(f"{pb}: '{name}' names the passphrase outside stdin")
            if t.get("no_log") is not True:
                problems.append(f"{pb}: '{name}' passes the passphrase without no_log: true")
            passers += 1
    if passers < 1:
        problems.append(f"{pb}: no task passes the passphrase")
if problems:
    sys.exit("\n".join(problems))
PY
  return "$bad"
}
check "The passphrase never reaches a log" passphrase_never_logged

exit "$failed"
