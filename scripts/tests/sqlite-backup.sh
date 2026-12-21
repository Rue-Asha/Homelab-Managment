#!/usr/bin/env bash
# Fixture tests for the node-side sqlite-backup script and its wiring, run by proof.sh.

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

script=$PWD/ansible/roles/sqlite_backup/files/homelab-sqlite-backup
snapdir=/var/backups/sqlite-snapshot
stamp_new=20261011T033012Z

# Stubs. FX points at the current case's fixture dir; a guest's filesystem is
# $FX/guest/<ctid>, and files in $FX switch failure modes per ctid.
mkdir -p "$dir/bin"
cat >"$dir/bin/pct" <<'STUB'
#!/usr/bin/env bash
snap=/var/backups/sqlite-snapshot
case $1 in
  exec)
    ctid=$2 cmd=$4 sub=$5
    g=$FX/guest/$ctid
    [ -e "$FX/fail_exec_$ctid" ] && { echo "container $ctid is not running" >&2; exit 255; }
    mk() {
      mkdir -p "$g$snap/$1"
      f=$g$snap/$1/$2-$3.db
      echo "DB $ctid $2 $1${CORRUPT:+ CORRUPT}" >"$f"
      printf 'timestamp=x\nhost=%s\nservice=%s\nkind=%s\n' "$ctid" "$2" "$1" >"${f%.db}.meta"
      echo "$snap/$1/${f##*/}"
    }
    case $sub in
      pre-restore)
        [ -e "$FX/live_db_gone_$ctid" ] && { echo "skip: /var/lib/app/app.db does not exist" >&2; exit 0; }
        ;&
      daily|pre-restore)
        [ -e "$FX/missing_db_$ctid" ] && { echo "error: database does not exist" >&2; exit 1; }
        [ -e "$FX/corrupt_$ctid" ] && CORRUPT=1
        for stem in $(cat "$FX/stems_$ctid" 2>/dev/null || echo app); do
          mk "$sub" "$stem" "$(cat "$FX/stamp")"
        done ;;
      list)
        for f in "$g$snap/$6"/*.db; do [ -e "$f" ] && echo "${f##*/}"; done
        exit 0 ;;
    esac ;;
  pull)
    echo "$2 $3" >>"$FX/pull.log"
    [ -e "$FX/diskfull_$2" ] && { head -c 4 "$FX/guest/$2$3" >"$4"; echo "no space left on device" >&2; exit 1; }
    cp "$FX/guest/$2$3" "$4" ;;
  push)
    [ -e "$FX/push_ok" ] || exit 2
    echo "$*" >>"$FX/push.log"
    mkdir -p "$(dirname "$4")"
    echo pushed >"$4" ;;
  *) exit 2 ;;
esac
STUB
cat >"$dir/bin/sqlite3" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$FX/sqlite.log"
if grep -q CORRUPT "$1"; then echo "*** in database main ***"; else echo ok; fi
STUB
cat >"$dir/bin/curl" <<'STUB'
#!/usr/bin/env bash
body=
args=("$@")
for i in "${!args[@]}"; do [ "${args[$i]}" = --data-raw ] && body=${args[$((i + 1))]}; done
echo "${args[-1]} | $body" >>"$FX/curl.log"
exit 0
STUB
# age stub: -r <recipient> -o <out> <in> encrypts (base64 behind a header line),
# -d -i <identity> -o <out> <in> decrypts. $FX/age_fail and $FX/age_decrypt_fail
# switch the two directions to failure.
cat >"$dir/bin/age" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$FX/age.log"
decrypt= out= in=
while [ $# -gt 0 ]; do
  case $1 in
    -d) decrypt=1 ;;
    -r|-i) shift ;;
    -o) out=$2; shift ;;
    --version) echo "stub"; exit 0 ;;
    *) in=$1 ;;
  esac
  shift
done
if [ -n "$decrypt" ]; then
  [ -e "$FX/age_decrypt_fail" ] && { echo "age: error: no identity matched any of the recipients" >&2; exit 1; }
  tail -n +2 "$in" | base64 -d >"$out"
else
  [ -e "$FX/age_fail" ] && { echo "age: error: cannot encrypt" >&2; exit 1; }
  { echo "age-encryption.org/v1 stub"; base64 "$in"; } >"$out"
fi
STUB
chmod +x "$dir/bin/pct" "$dir/bin/sqlite3" "$dir/bin/curl" "$dir/bin/age"
export PATH="$dir/bin:$PATH"

cases=0
new_case() {
  cases=$((cases + 1))
  FX=$dir/case-$cases
  mkdir -p "$FX/guest" "$FX/root"
  export FX
  echo "$stamp_new" >"$FX/stamp"
  bad=0
}

# write_conf <"host ctid">...
write_conf() {
  {
    echo "BACKUP_ROOT=$FX/root"
    echo KEEP_DAILY=14
    echo KEEP_PRE_DEPLOY=10
    echo KEEP_PRE_RESTORE=10
    echo "SNAPSHOT_CMD=/usr/local/sbin/sqlite-snapshot"
    echo GUEST_TIMEOUT=30
    echo "TMP_DIR=$FX/tmp"
    local g
    for g in "$@"; do echo "GUEST=$g"; done
  } >"$FX/conf"
}
std_conf() { write_conf "life-manager01 101" "rues-arcade01 102"; }

node() { HOMELAB_SQLITE_BACKUP_CONF=$FX/conf "$script" "$@" >"$FX/stdout" 2>"$FX/stderr"; }

# a <command...>   records a failed assertion without leaving the scenario
a() { "$@" || { echo "assertion failed: $*"; bad=1; }; }
exists() { [ -e "$1" ]; }
absent() { [ ! -e "$1" ]; }
count() { [ "$(find "$1" -maxdepth 1 -type f -name "$2" | wc -l)" -eq "$3" ]; }
has() { grep -qF -- "$2" "$1"; }
not_has() { ! grep -qF -- "$2" "$1"; }
# task_changed <play output> <task>   the task's result line is "changed:"
task_changed() { grep -A1 -F "TASK [sqlite_backup : $2]" "$1" | grep -q '^changed:'; }

# node_snap <host> <kind> <stem> <stamp>   a snapshot already on the node
node_snap() {
  mkdir -p "$FX/root/$1/$2"
  echo "NODE $3 $4" >"$FX/root/$1/$2/$3-$4.db"
  echo "node meta $4" >"$FX/root/$1/$2/$3-$4.meta"
}
# guest_snap <ctid> <kind> <stem> <stamp>   a snapshot already in a guest
guest_snap() {
  mkdir -p "$FX/guest/$1$snapdir/$2"
  echo "GUEST $3 $4" >"$FX/guest/$1$snapdir/$2/$3-$4.db"
  echo "guest meta $4" >"$FX/guest/$1$snapdir/$2/$3-$4.meta"
}
# stamps <from> <to>   20260901T030000Z ... for days from..to
stamps() { local d; for d in $(seq "$1" "$2"); do printf '202609%02dT030000Z\n' "$d"; done; }

# --- 3.1 run: collection ---------------------------------------------------

collects_every_guest() {
  new_case
  std_conf
  node run
  a test $? -eq 0
  local h
  for h in life-manager01 rues-arcade01; do
    a exists "$FX/root/$h/daily/app-$stamp_new.db"
    a exists "$FX/root/$h/daily/app-$stamp_new.meta"
  done
  a has "$FX/stderr" "life-manager01: ok"
  a has "$FX/stderr" "rues-arcade01: ok"
  return "$bad"
}
check "Nightly run collects every registered guest" collects_every_guest

pre_deploy_copied_once() {
  new_case
  write_conf "life-manager01 101"
  guest_snap 101 pre-deploy app 20261001T010000Z
  guest_snap 101 pre-deploy app 20261002T010000Z
  guest_snap 101 pre-deploy app 20261003T010000Z
  node_snap life-manager01 pre-deploy app 20261002T010000Z
  node run
  a test $? -eq 0
  local d=$FX/root/life-manager01/pre-deploy
  a count "$d" '*.db' 3
  a count "$d" '*.meta' 3
  a has "$d/app-20261002T010000Z.db" "NODE app"
  a test "$(grep -c 'pre-deploy/.*\.db$' "$FX/pull.log")" -eq 2
  return "$bad"
}
check "New pre-deploy snapshots are copied once" pre_deploy_copied_once

one_guest_fails() {
  new_case
  std_conf
  touch "$FX/fail_exec_101"
  node run
  a test $? -ne 0
  a grep -qE 'life-manager01: FAILED \(.+\)' "$FX/stderr"
  a has "$FX/stderr" "rues-arcade01: ok"
  a exists "$FX/root/rues-arcade01/daily/app-$stamp_new.db"
  a absent "$FX/root/life-manager01/daily/app-$stamp_new.db"
  return "$bad"
}
check "One guest fails, the others still run" one_guest_fails

database_missing() {
  new_case
  std_conf
  touch "$FX/missing_db_101"
  node run
  a test $? -ne 0
  a has "$FX/stderr" "life-manager01: FAILED"
  a exists "$FX/root/rues-arcade01/daily/app-$stamp_new.db"
  return "$bad"
}
check "Registered database missing in the guest" database_missing

disk_full() {
  new_case
  std_conf
  touch "$FX/diskfull_101"
  node run
  a test $? -ne 0
  a has "$FX/stderr" "life-manager01: FAILED"
  a test -z "$(find "$FX/root/life-manager01" -type f 2>/dev/null)"
  a exists "$FX/root/rues-arcade01/daily/app-$stamp_new.db"
  return "$bad"
}
check "Node disk full" disk_full

meta_travels() {
  new_case
  write_conf "life-manager01 101"
  node run
  a test $? -eq 0
  a cmp -s "$FX/guest/101$snapdir/daily/app-$stamp_new.meta" "$FX/root/life-manager01/daily/app-$stamp_new.meta"
  return "$bad"
}
check "Metadata travels with the snapshot to the node" meta_travels

intact_kept() {
  new_case
  write_conf "life-manager01 101"
  node run
  a test $? -eq 0
  a exists "$FX/root/life-manager01/daily/app-$stamp_new.db"
  a exists "$FX/root/life-manager01/daily/app-$stamp_new.meta"
  a has "$FX/sqlite.log" "PRAGMA integrity_check;"
  return "$bad"
}
check "Intact snapshot is kept" intact_kept

corrupt_discarded() {
  new_case
  std_conf
  touch "$FX/corrupt_101"
  node run
  a test $? -ne 0
  a has "$FX/stderr" "life-manager01: FAILED"
  a test -z "$(find "$FX/root/life-manager01" -type f 2>/dev/null)"
  a exists "$FX/root/rues-arcade01/daily/app-$stamp_new.db"
  return "$bad"
}
check "Corrupt snapshot is discarded" corrupt_discarded

# --- 3.2 rotation and reporting -------------------------------------------------

daily_rotation_14() {
  new_case
  write_conf "life-manager01 101"
  local s
  for s in $(stamps 1 14); do node_snap life-manager01 daily app "$s"; done
  node run
  a test $? -eq 0
  local d=$FX/root/life-manager01/daily
  a count "$d" '*.db' 14
  a count "$d" '*.meta' 14
  a absent "$d/app-20260901T030000Z.db"
  a absent "$d/app-20260901T030000Z.meta"
  a exists "$d/app-20260902T030000Z.db"
  a exists "$d/app-$stamp_new.db"
  return "$bad"
}
check "Daily rotation keeps the newest 14" daily_rotation_14

pre_deploy_corrupt_once() {
  new_case
  write_conf "life-manager01 101"
  guest_snap 101 pre-deploy app 20261001T010000Z
  echo "GUEST CORRUPT" >"$FX/guest/101$snapdir/pre-deploy/app-20261001T010000Z.db"
  node run
  a test $? -eq 0
  local d=$FX/root/life-manager01/pre-deploy
  a exists "$d/app-20261001T010000Z-corrupt.db"
  a exists "$d/app-20261001T010000Z-corrupt.meta"
  a absent "$d/app-20261001T010000Z.db"
  a has "$FX/stderr" "warning"
  a has "$FX/stderr" "app-20261001T010000Z-corrupt.db"
  a has "$FX/stderr" "life-manager01: ok"
  a exists "$FX/root/life-manager01/daily/app-$stamp_new.db"
  : >"$FX/pull.log"
  node run
  a test $? -eq 0
  a not_has "$FX/pull.log" "pre-deploy"
  a not_has "$FX/stderr" "warning"
  a has "$FX/stderr" "life-manager01: ok"
  return "$bad"
}
check "Corrupt pre-deploy snapshot is kept marked once" pre_deploy_corrupt_once

rotation_ignores_corrupt() {
  new_case
  write_conf "life-manager01 101"
  local s d=$FX/root/life-manager01/daily
  for s in $(stamps 1 14); do node_snap life-manager01 daily app "$s"; done
  node_snap life-manager01 daily app 20260801T030000Z-corrupt
  node_snap life-manager01 daily app 20260915T030000Z-corrupt
  node run
  a test $? -eq 0
  a count "$d" '*-corrupt.db' 2
  a count "$d" '*-corrupt.meta' 2
  a count "$d" '*.db' 16
  a absent "$d/app-20260901T030000Z.db"
  a exists "$d/app-20260902T030000Z.db"
  a exists "$d/app-$stamp_new.db"
  return "$bad"
}
check "Rotation ignores corrupt-marked snapshots" rotation_ignores_corrupt

pre_deploy_rotation_10() {
  new_case
  write_conf "life-manager01 101"
  local s
  for s in $(stamps 1 12); do guest_snap 101 pre-deploy app "$s"; done
  node run
  a test $? -eq 0
  local d=$FX/root/life-manager01/pre-deploy
  a count "$d" '*.db' 10
  a count "$d" '*.meta' 10
  a absent "$d/app-20260901T030000Z.db"
  a absent "$d/app-20260902T030000Z.meta"
  a exists "$d/app-20260903T030000Z.db"
  a exists "$d/app-20260912T030000Z.db"
  return "$bad"
}
check "Pre-deploy rotation keeps the newest 10" pre_deploy_rotation_10

fewer_than_14() {
  new_case
  write_conf "life-manager01 101"
  local s
  for s in $(stamps 1 5); do node_snap life-manager01 daily app "$s"; done
  node run
  a test $? -eq 0
  a count "$FX/root/life-manager01/daily" '*.db' 6
  a count "$FX/root/life-manager01/daily" '*.meta' 6
  return "$bad"
}
check "Fewer than 14 present" fewer_than_14

failed_run_deletes_nothing() {
  new_case
  write_conf "life-manager01 101"
  local s
  for s in $(stamps 1 20); do node_snap life-manager01 daily app "$s"; done
  touch "$FX/fail_exec_101"
  node run
  a test $? -ne 0
  a count "$FX/root/life-manager01/daily" '*.db' 20
  a count "$FX/root/life-manager01/daily" '*.meta' 20
  return "$bad"
}
check "Failed run deletes nothing" failed_run_deletes_nothing

reports_only_via_log_and_exit() {
  new_case
  std_conf
  node run
  a test $? -eq 0
  a absent "$FX/curl.log"
  a has "$FX/stderr" "life-manager01: ok"
  a has "$FX/stderr" "rues-arcade01: ok"
  touch "$FX/fail_exec_102"
  node run
  a test $? -ne 0
  a absent "$FX/curl.log"
  a has "$FX/stderr" "rues-arcade01: FAILED"
  local r=ansible/roles/sqlite_backup f
  for f in files/homelab-sqlite-backup templates/homelab-sqlite-backup.conf.j2 defaults/main.yml tasks/preflight.yml; do
    a not_has "$r/$f" PING_URL
    a not_has "$r/$f" sqlite_backup_ping_url
  done
  return "$bad"
}
check "The job reports only through its log and exit status" reports_only_via_log_and_exit

# --- 3.3 locate and pre-restore --------------------------------------------

locate_found() {
  new_case
  std_conf
  node_snap rues-arcade01 pre-deploy app 20261003T010000Z
  node locate rues-arcade01 app-20261003T010000Z.db
  a test $? -eq 0
  a test "$(head -1 "$FX/stdout")" = "$FX/root/rues-arcade01/pre-deploy/app-20261003T010000Z.db"
  a test "$(sed -n '2,$p' "$FX/stdout")" = "node meta 20261003T010000Z"
  a python3 - ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml <<'PY'
import sys, yaml

def flat(tasks):
    for t in tasks:
        yield t
        for k in ("block", "rescue", "always"):
            yield from flat(t.get(k, []))

tasks = list(flat(yaml.safe_load(open(sys.argv[1]))[0]["tasks"]))
locate = next((i for i, t in enumerate(tasks) if "locate" in str(t.get("ansible.builtin.command", ""))), None)
stops = [i for i, t in enumerate(tasks) if "ansible.builtin.systemd" in t and t["ansible.builtin.systemd"].get("state") == "stopped"]
if locate is None or not stops or locate > min(stops):
    sys.exit(f"locate task at {locate}, stop tasks at {stops}")
PY
  return "$bad"
}
check "Snapshot metadata is shown first" locate_found

locate_not_found() {
  new_case
  std_conf
  node_snap rues-arcade01 daily app 20261001T030000Z
  node_snap rues-arcade01 pre-restore app 20261002T030000Z
  node locate rues-arcade01 app-20261009T030000Z.db
  a test $? -eq 1
  a has "$FX/stderr" "not found: app-20261009T030000Z.db"
  a has "$FX/stderr" "daily/app-20261001T030000Z.db"
  a has "$FX/stderr" "pre-restore/app-20261002T030000Z.db"
  a test ! -s "$FX/stdout"
  return "$bad"
}
check "Snapshot name not found" locate_not_found

locate_not_found_any_form() {
  local input fails=0
  for input in app-20261001T030000Z daily/app-20261009T030000Z.db a/b/app-20261001T030000Z.db pre-deploy/app-20261001T030000Z.db; do
    new_case
    std_conf
    node_snap rues-arcade01 daily app 20261001T030000Z
    node_snap rues-arcade01 pre-restore app 20261002T030000Z-corrupt
    node locate rues-arcade01 "$input"
    a test $? -eq 1
    a has "$FX/stderr" "not found: $input"
    a has "$FX/stderr" "daily/app-20261001T030000Z.db"
    a has "$FX/stderr" "pre-restore/app-20261002T030000Z-corrupt.db"
    a test ! -s "$FX/stdout"
    [ "$bad" -eq 0 ] || fails=1
  done
  return "$fails"
}
check "Snapshot name not found in any form" locate_not_found_any_form

locate_kind_and_name() {
  new_case
  std_conf
  node_snap rues-arcade01 daily app 20261001T030000Z
  node locate rues-arcade01 daily/app-20261001T030000Z.db
  a test $? -eq 0
  a test "$(head -1 "$FX/stdout")" = "$FX/root/rues-arcade01/daily/app-20261001T030000Z.db"
  a test "$(sed -n '2,$p' "$FX/stdout")" = "node meta 20261001T030000Z"
  node locate rues-arcade01 pre-deploy/app-20261001T030000Z.db
  a test $? -eq 1
  a has "$FX/stderr" "not found: pre-deploy/app-20261001T030000Z.db"
  return "$bad"
}
check "Snapshot given as kind and name" locate_kind_and_name

pre_restore_saves() {
  new_case
  std_conf
  node pre-restore rues-arcade01 102
  a test $? -eq 0
  local d=$FX/root/rues-arcade01/pre-restore
  a exists "$d/app-$stamp_new.db"
  a exists "$d/app-$stamp_new.meta"
  a has "$FX/sqlite.log" "PRAGMA integrity_check;"
  a test "$(tail -1 "$FX/stdout")" = "app-$stamp_new.db"
  a has "$FX/pull.log" "102 "
  a not_has "$FX/pull.log" "101 "
  a absent "$FX/curl.log"
  a absent "$FX/root/life-manager01"
  return "$bad"
}
check "Current database is saved before the restore" pre_restore_saves

pre_restore_needs_ctid() {
  new_case
  std_conf
  node pre-restore rues-arcade01
  a test $? -ne 0
  a absent "$FX/pull.log"
  return "$bad"
}
check "pre-restore without a container ID fails" pre_restore_needs_ctid

pre_restore_snapshot_fails() {
  new_case
  std_conf
  touch "$FX/fail_exec_102"
  node pre-restore rues-arcade01 102
  a test $? -ne 0
  a has "$FX/stderr" "rues-arcade01: FAILED (pre-restore snapshot in guest 102 failed)"
  a absent "$FX/pull.log"
  a absent "$FX/root/rues-arcade01"
  a test ! -s "$FX/stdout"
  return "$bad"
}
check "Failed pre-restore snapshot aborts" pre_restore_snapshot_fails

pre_restore_corrupt_live() {
  new_case
  std_conf
  touch "$FX/corrupt_102"
  node_snap rues-arcade01 pre-restore app 20260901T030000Z
  node pre-restore rues-arcade01 102
  a test $? -eq 0
  local d=$FX/root/rues-arcade01/pre-restore
  a has "$FX/pull.log" "102 "
  a has "$FX/sqlite.log" "PRAGMA integrity_check;"
  a exists "$d/app-$stamp_new-corrupt.db"
  a exists "$d/app-$stamp_new-corrupt.meta"
  a absent "$d/app-$stamp_new.db"
  a has "$d/app-$stamp_new-corrupt.db" CORRUPT
  a has "$FX/stderr" "warning"
  a has "$FX/stderr" "app-$stamp_new-corrupt.db"
  a test ! -s "$FX/stdout"
  a absent "$d/.app-$stamp_new.db.tmp"
  return "$bad"
}
check "Corrupt live database is kept marked at pre-restore" pre_restore_corrupt_live

pre_restore_db_gone() {
  new_case
  std_conf
  touch "$FX/live_db_gone_102"
  node pre-restore rues-arcade01 102 app-20260901T030000Z.db
  a test $? -eq 0
  a test ! -s "$FX/stdout"
  a absent "$FX/pull.log"
  a absent "$FX/root/rues-arcade01"
  return "$bad"
}
check "Restore when the live database is missing" pre_restore_db_gone

pre_restore_rotation_10() {
  new_case
  std_conf
  local s
  for s in $(stamps 1 10); do node_snap rues-arcade01 pre-restore app "$s"; done
  node pre-restore rues-arcade01 102
  a test $? -eq 0
  local d=$FX/root/rues-arcade01/pre-restore
  a count "$d" '*.db' 10
  a count "$d" '*.meta' 10
  a absent "$d/app-20260901T030000Z.db"
  a absent "$d/app-20260901T030000Z.meta"
  a exists "$d/app-$stamp_new.db"
  return "$bad"
}
check "Pre-restore rotation keeps the newest 10" pre_restore_rotation_10

pre_restore_keeps_chosen() {
  new_case
  std_conf
  local s
  for s in $(stamps 1 10); do node_snap rues-arcade01 pre-restore app "$s"; done
  node pre-restore rues-arcade01 102 app-20260901T030000Z.db
  a test $? -eq 0
  local d=$FX/root/rues-arcade01/pre-restore
  a exists "$d/app-20260901T030000Z.db"
  a exists "$d/app-20260901T030000Z.meta"
  a count "$d" '*.db' 11
  a exists "$d/app-$stamp_new.db"
  return "$bad"
}

# --- 3.4 node playbook preflight -------------------------------------------

playbook=ansible/playbooks/00_OPERATIONAL/sqlite_backup.yml
export ANSIBLE_CONFIG="${ANSIBLE_CONFIG:-$PWD/ansible/ansible.cfg}"

# fixture_inv <extra guest lines...>   inventory of local hosts
fixture_inv() {
  mkdir -p "$FX/inv"
  {
    cat <<YML
all:
  vars:
    ansible_connection: local
    ansible_python_interpreter: "{{ ansible_playbook_python }}"
  children:
    proxmox_node:
      hosts:
        node1:
    proxmox_guest:
      hosts:
YML
    printf '%s\n' "$@"
  } >"$FX/inv/hosts.yml"
}

GUEST_A='        guest_a:
          lxc_ctid: 101
          sqlite_backups: {service: a, unit: a.service, owner: a, group: a, databases: [/var/lib/a/a.db]}'
GUEST_B='        guest_b:
          lxc_ctid: 102'
GUEST_D='        guest_d:
          lxc_ctid: 103
          sqlite_backups: {service: d, unit: d.service, owner: d, group: d, databases: [/var/lib/d/data.sqlite]}'
GUEST_C='        guest_c:
          sqlite_backups: {service: c, unit: c.service, owner: c, group: c, databases: [/var/lib/c/c.db]}'

# play <extra ansible-playbook args...>   output to a file, never a pipe
play() {
  ansible-playbook -i "$FX/inv/hosts.yml" "$playbook" --check "$@" >"$FX/play.out" 2>&1
}

preflight_ignores_unregistered() {
  new_case
  fixture_inv "$GUEST_A" "$GUEST_B"
  play --tags preflight
  a test $? -eq 0
  a has "$FX/play.out" "guest_a 101"
  a not_has "$FX/play.out" "guest_b"
  return "$bad"
}
check "Node playbook ignores a host without a registry entry" preflight_ignores_unregistered

registered_without_ctid() {
  new_case
  fixture_inv "$GUEST_A" "$GUEST_C"
  play
  a test $? -ne 0
  a has "$FX/play.out" "guest_c has sqlite_backups but no lxc_ctid"
  a not_has "$FX/play.out" "sqlite_backup : Ensure"
  a not_has "$FX/play.out" "sqlite_backup : Install"
  return "$bad"
}
check "Registered host without a container ID" registered_without_ctid

registered_without_db_suffix() {
  new_case
  fixture_inv "$GUEST_A" "$GUEST_D"
  play
  a test $? -ne 0
  a has "$FX/play.out" "guest_d registers a database path that does not end in .db"
  a not_has "$FX/play.out" "sqlite_backup : Ensure"
  return "$bad"
}
check "Registered database path without .db suffix" registered_without_db_suffix

restore_refuses_check_mode() {
  new_case
  mkdir -p "$FX/inv"
  cat >"$FX/inv/hosts.yml" <<'YML'
all:
  vars:
    ansible_connection: local
    ansible_python_interpreter: "{{ ansible_playbook_python }}"
    proxmox_node_ip: 127.0.0.1
    ansible_become: false
  children:
    proxmox_guest:
      hosts:
        guest_a:
          lxc_ctid: 101
          sqlite_backups: {service: a, unit: a.service, owner: a, group: a, databases: [/var/lib/a/a.db]}
YML
  ansible-playbook -i "$FX/inv/hosts.yml" ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml --check \
    -e sqlite_restore_snapshot=a-20261001T030000Z.db >"$FX/play.out" 2>&1
  a test $? -ne 0
  a has "$FX/play.out" "has no dry run"
  a not_has "$FX/play.out" "Look up the snapshot"
  return "$bad"
}
check "Restore playbook refuses --check" restore_refuses_check_mode

# restore_inv <db...>   one local guest with a stub node command
restore_inv() {
  mkdir -p "$FX/inv"
  cat >"$FX/node-cmd" <<'STUB'
#!/usr/bin/env bash
case $1 in
  locate)
    echo "locate $*" >>"$FX/locate.log"
    case $3 in
      a-*|b-*|daily/a-*|pre-restore/a-*) echo "$FX/located.db"; echo meta ;;
      *) echo "not found: $3" >&2; echo "daily/a-20261001T030000Z.db" >&2; exit 1 ;;
    esac ;;
  pre-restore) echo "$*" >>"$FX/node.log"; echo "a-20261009T030000Z.db"; echo "b-20261009T030000Z.db" ;;
esac
STUB
  chmod +x "$FX/node-cmd"
  mkdir -p "$FX/sysbin"
  cat >"$FX/sysbin/systemctl" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"$FX/systemctl.log"
case $* in
  stop*) echo inactive >"$FX/unit_state" ;;
  start*) echo active >"$FX/unit_state" ;;
  *show*) printf 'LoadState=loaded\nActiveState=%s\nSubState=running\nUnitFileState=enabled\n' "$(cat "$FX/unit_state" 2>/dev/null || echo active)" ;;
esac
STUB
  chmod +x "$FX/sysbin/systemctl"
  cat >"$FX/inv/hosts.yml" <<YML
all:
  vars:
    ansible_connection: local
    ansible_python_interpreter: "{{ ansible_playbook_python }}"
    proxmox_node_ip: 127.0.0.1
    ansible_become: false
  children:
    proxmox_guest:
      hosts:
        guest_a:
          lxc_ctid: 101
          sqlite_backups: {service: a, unit: homelab-fixture-none.service, owner: a, group: a, databases: [$(printf '%s,' "$@" | sed 's/,$//')]}
YML
}
# restore_play <snapshot>
restore_play() {
  PATH=$FX/sysbin:$PATH ansible-playbook -i "$FX/inv/hosts.yml" ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml \
    -e "sqlite_restore_node_cmd=$FX/node-cmd" -e "sqlite_restore_snapshot=$1" >"$FX/play.out" 2>&1
}

restore_passes_chosen_snapshot() {
  new_case
  restore_inv /var/lib/x/a.db
  restore_play a-20261001T030000Z.db
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db"
  return "$bad"
}

restore_oldest_pre_restore() {
  pre_restore_keeps_chosen || return 1
  restore_passes_chosen_snapshot
}
check "Restore of the oldest pre-restore snapshot" restore_oldest_pre_restore

restore_accepts_listed_name() {
  new_case
  restore_inv /var/lib/x/a.db
  restore_play pre-restore/a-20261001T030000Z.db
  a not_has "$FX/play.out" "must be"
  a has "$FX/locate.log" "locate guest_a pre-restore/a-20261001T030000Z.db"
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db"
  a not_has "$FX/node.log" "101 pre-restore/"
  restore_play daily/a-20261001T030000Z.db
  a not_has "$FX/play.out" "must be"
  a has "$FX/locate.log" "locate guest_a daily/a-20261001T030000Z.db"
  restore_play daily/a-20261001T030000Z-corrupt.db
  a test $? -ne 0
  a not_has "$FX/play.out" "Save the current database"
  return "$bad"
}

restore_listed_oldest_pre_restore() {
  pre_restore_keeps_chosen || return 1
  restore_accepts_listed_name
}
check "Restore accepts the name as printed by the listing" restore_listed_oldest_pre_restore

restore_rejects_other_prefix() {
  new_case
  restore_inv /var/lib/x/a.db
  local n
  for n in weekly/a-20261001T030000Z.db daily/pre-restore/a-20261001T030000Z.db /a-20261001T030000Z.db; do
    restore_play "$n"
    a test $? -ne 0
    a has "$FX/play.out" "daily, pre-deploy or pre-restore"
    a not_has "$FX/play.out" "Save the current database"
  done
  return "$bad"
}
extra "Restore rejects a kind prefix other than daily, pre-deploy or pre-restore" restore_rejects_other_prefix

restore_unknown_snapshot_lists() {
  new_case
  restore_inv /var/lib/x/a.db
  restore_play zzz-20261001T030000Z.db
  a test $? -ne 0
  a has "$FX/play.out" "daily/a-20261001T030000Z.db"
  a not_has "$FX/play.out" "Save the current database"
  return "$bad"
}
extra "Restore with an unknown snapshot name lists the available snapshots" restore_unknown_snapshot_lists

restore_live_db_missing() {
  new_case
  local db=$FX/live/a.db
  restore_inv "$db"
  touch "$FX/push_ok"
  sed -i 's/^  pre-restore) .*/  pre-restore) echo "$*" >>"$FX\/node.log" ;;/' "$FX/node-cmd"
  sed -i "s/owner: a, group: a,/owner: $(id -un), group: $(id -gn), healthz_url: 'http:\/\/127.0.0.1:9\/healthz',/" "$FX/inv/hosts.yml"
  # the fixture's health check must fail; a zero delay keeps the 10 retries instant
  sed 's/delay: 3/delay: 0/' ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml >"$FX/restore.yml"
  PATH=$FX/sysbin:$PATH ansible-playbook -i "$FX/inv/hosts.yml" "$FX/restore.yml" \
    -e "sqlite_restore_node_cmd=$FX/node-cmd" -e sqlite_restore_snapshot=a-20261001T030000Z.db >"$FX/play.out" 2>&1
  a test $? -ne 0
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db"
  a grep -q "stop homelab-fixture-none.service" "$FX/systemctl.log"
  a has "$FX/push.log" "push 101 $FX/located.db $db"
  a has "$FX/play.out" "Wait for /healthz through nginx"
  a has "$FX/play.out" "There is no pre-restore snapshot"
  return "$bad"
}
check "Restore proceeds when the live database is gone" restore_live_db_missing

restore_pre_restore_fails() {
  new_case
  restore_inv /var/lib/x/a.db
  sed -i 's/^  pre-restore) .*/  pre-restore) echo "$*" >>"$FX\/node.log"; echo "a: FAILED (pre-restore snapshot in guest 101 failed)" >\&2; exit 1 ;;/' "$FX/node-cmd"
  restore_play a-20261001T030000Z.db
  a test $? -ne 0
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db"
  a has "$FX/play.out" "Save the current database as a pre-restore snapshot"
  a not_has "$FX/play.out" "Stop the service"
  a not_has "$FX/systemctl.log" "stop "
  return "$bad"
}
extra "Failed pre-restore snapshot aborts the restore before the stop" restore_pre_restore_fails

restore_live_db_corrupt() {
  new_case
  local db=$FX/live/a.db
  restore_inv "$db"
  touch "$FX/push_ok"
  sed -i 's/^  pre-restore) .*/  pre-restore) echo "$*" >>"$FX\/node.log"; echo "warning: live database is corrupt, kept as a-20261009T030000Z-corrupt.db" >\&2 ;;/' "$FX/node-cmd"
  sed -i "s/owner: a, group: a,/owner: $(id -un), group: $(id -gn), healthz_url: 'http:\/\/127.0.0.1:9\/healthz',/" "$FX/inv/hosts.yml"
  sed 's/delay: 3/delay: 0/' ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml >"$FX/restore.yml"
  PATH=$FX/sysbin:$PATH ansible-playbook -i "$FX/inv/hosts.yml" "$FX/restore.yml" \
    -e "sqlite_restore_node_cmd=$FX/node-cmd" -e sqlite_restore_snapshot=a-20261001T030000Z.db >"$FX/play.out" 2>&1
  a test $? -ne 0
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db"
  a has "$FX/play.out" "a-20261009T030000Z-corrupt.db"
  a grep -q "stop homelab-fixture-none.service" "$FX/systemctl.log"
  a has "$FX/push.log" "push 101 $FX/located.db $db"
  a has "$FX/play.out" "Wait for /healthz through nginx"
  a has "$FX/play.out" "There is no pre-restore snapshot"
  return "$bad"
}
check "Restore proceeds when the live database is corrupt" restore_live_db_corrupt

restore_refuses_corrupt_marked() {
  new_case
  restore_inv /var/lib/x/a.db
  restore_play a-20261001T030000Z-corrupt.db
  a test $? -ne 0
  a has "$FX/play.out" "Check the snapshot belongs to a registered database"
  a not_has "$FX/play.out" "Save the current database"
  a absent "$FX/node.log"
  a not_has "$FX/systemctl.log" "stop "
  return "$bad"
}
check "Restore refuses a corrupt-marked snapshot" restore_refuses_corrupt_marked

restore_failure_recovers() {
  new_case
  restore_inv /var/lib/x/a.db /var/lib/x/b.db
  restore_play a-20261001T030000Z.db
  a test $? -ne 0
  a has "$FX/play.out" "saved as a-20261009T030000Z.db"
  a not_has "$FX/play.out" "saved as b-20261009T030000Z.db"
  a grep -q "stop homelab-fixture-none.service" "$FX/systemctl.log"
  a test "$(grep -v show "$FX/systemctl.log" | tail -1)" = "start homelab-fixture-none.service"
  return "$bad"
}
check "Failed restore brings the unit back" restore_failure_recovers

check_mode_node_play() {
  new_case
  fixture_inv "$GUEST_A"
  mkdir -p "$FX/roles"
  command cp -r ansible/roles/sqlite_backup "$FX/roles/sqlite_backup"
  # apt needs python3-apt even for --check, which a workstation lacks
  printf -- '---\n' >"$FX/roles/sqlite_backup/tasks/install.yml"
  ANSIBLE_ROLES_PATH=$FX/roles play
  a test $? -eq 0
  local t
  for t in "Ensure the backup root exists" "Install the backup script" "Write the backup config" \
    "Install the backup service unit" "Install the backup timer unit"; do
    a task_changed "$FX/play.out" "$t"
  done
  return "$bad"
}
check "Check-mode run on proxmox1" check_mode_node_play

deploy_never_runs_node_playbook() {
  a test -f "$playbook"
  a python3 - "$playbook" <<'PY'
import sys, yaml
plays = yaml.safe_load(open(sys.argv[1]))
if [p["hosts"] for p in plays] != ["proxmox_node"]:
    sys.exit(f"node playbook targets {[p['hosts'] for p in plays]}")
PY
  unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE
  local r=$FX/repo
  mkdir -p "$r/scripts"
  command cp -f scripts/deploy-targets.sh "$r/scripts/"
  command cp -r ansible "$r/ansible"
  command rm -f "$r/ansible/inventory/00-terraform.yml"
  command git -C "$r" init -q
  command git -C "$r" add -A
  command git -C "$r" -c user.name=fixture -c user.email=fixture@localhost -c core.hooksPath=/dev/null commit -qm base
  local before
  before=$(command git -C "$r" rev-parse HEAD)
  printf '\n# touched\n' | tee -a "$r/$playbook" "$r/ansible/roles/sqlite_backup/tasks/main.yml" >/dev/null
  command git -C "$r" -c user.name=fixture -c user.email=fixture@localhost -c core.hooksPath=/dev/null commit -qam change
  local out
  out=$(cd "$r" && ANSIBLE_CONFIG="$r/ansible/ansible.cfg" scripts/deploy-targets.sh "$before" HEAD 2>&1)
  a test $? -eq 0
  ! grep -q sqlite_backup <<<"$out" || { echo "diff selected: $out"; bad=1; }
  out=$(cd "$r" && ANSIBLE_CONFIG="$r/ansible/ansible.cfg" scripts/deploy-targets.sh --all 2>&1)
  ! grep -q sqlite_backup <<<"$out" || { echo "--all selected: $out"; bad=1; }
  ! grep -qv '^ansible/playbooks/02_SERVICES/' <<<"$out" || { echo "--all left 02_SERVICES: $out"; bad=1; }
  (cd "$r" && scripts/deploy-targets.sh sqlite_backup) >/dev/null 2>&1
  a test $? -eq 64
  return "$bad"
}
check "The deploy never runs the node playbook" deploy_never_runs_node_playbook

# --- encrypted backups -------------------------------------------------------

ENC_CONF="firefly01 103 encrypt=age1fixture"
# node_snap_enc <host> <kind> <stem> <stamp>   an encrypted snapshot already on the node
node_snap_enc() {
  mkdir -p "$FX/root/$1/$2"
  echo "ciphertext $4" >"$FX/root/$1/$2/$3-$4.db.age"
  echo "node meta $4" >"$FX/root/$1/$2/$3-$4.meta"
}
# no_plaintext   no .db and no temp file under the encrypted guest's dirs, nothing left in the tmpfs dir
no_plaintext() {
  [ -z "$(find "$FX/root/firefly01" \( -name '*.db' -o -name '*.tmp' -o -name '.*' \) -type f 2>/dev/null)" ] &&
    [ -z "$(find "$FX/tmp" -type f 2>/dev/null)" ]
}

encrypted_daily() {
  new_case
  write_conf "$ENC_CONF"
  node run
  a test $? -eq 0
  local d=$FX/root/firefly01/daily
  a exists "$d/app-$stamp_new.db.age"
  a exists "$d/app-$stamp_new.meta"
  a not_has "$d/app-$stamp_new.db.age" "DB 103"
  a has "$FX/age.log" "-r age1fixture"
  a no_plaintext
  a has "$FX/stderr" "firefly01: ok"
  return "$bad"
}
check "An encrypted daily snapshot is stored as ciphertext only" encrypted_daily

encryption_fails() {
  new_case
  write_conf "$ENC_CONF" "rues-arcade01 102"
  touch "$FX/age_fail"
  node run
  a test $? -ne 0
  a has "$FX/age.log" "-r age1fixture"
  a test -z "$(find "$FX/root/firefly01" -type f 2>/dev/null)"
  a no_plaintext
  a grep -qE 'firefly01: FAILED \(.*age.*\)' "$FX/stderr"
  a exists "$FX/root/rues-arcade01/daily/app-$stamp_new.db"
  return "$bad"
}
check "A failed encryption discards the snapshot" encryption_fails

mixed_registry() {
  new_case
  write_conf "$ENC_CONF" "rues-arcade01 102"
  node run
  a test $? -eq 0
  a count "$FX/root/firefly01/daily" '*.db.age' 1
  a count "$FX/root/firefly01/daily" '*.meta' 1
  a count "$FX/root/firefly01/daily" '*.db' 0
  a count "$FX/root/rues-arcade01/daily" '*.db' 1
  a count "$FX/root/rues-arcade01/daily" '*.db.age' 0
  a has "$FX/stderr" "firefly01: ok"
  a has "$FX/stderr" "rues-arcade01: ok"
  return "$bad"
}
check "A mixed registry handles each guest by its flag" mixed_registry

missing_recipient() {
  new_case
  write_conf "firefly01 103 encrypt=" "rues-arcade01 102"
  node run
  a test $? -ne 0
  a has "$FX/stderr" "firefly01: FAILED (no age recipient)"
  a absent "$FX/guest/103$snapdir"
  a absent "$FX/age.log"
  a exists "$FX/root/rues-arcade01/daily/app-$stamp_new.db"
  a has "$FX/stderr" "rues-arcade01: ok"
  return "$bad"
}
check "A missing recipient fails only that guest" missing_recipient

encrypted_pre_deploy_once() {
  new_case
  write_conf "$ENC_CONF"
  guest_snap 103 pre-deploy app 20261001T010000Z
  guest_snap 103 pre-deploy app 20261002T010000Z
  guest_snap 103 pre-deploy app 20261003T010000Z
  node_snap_enc firefly01 pre-deploy app 20261001T010000Z
  node_snap_enc firefly01 pre-deploy app 20261002T010000Z-corrupt
  node run
  a test $? -eq 0
  local d=$FX/root/firefly01/pre-deploy
  a exists "$d/app-20261003T010000Z.db.age"
  a exists "$d/app-20261003T010000Z.meta"
  a has "$d/app-20261001T010000Z.db.age" "ciphertext"
  a test "$(grep -c 'pre-deploy/.*\.db$' "$FX/pull.log")" -eq 1
  a no_plaintext
  return "$bad"
}
check "Encrypted pre-deploy snapshots are copied once" encrypted_pre_deploy_once

encrypted_pre_deploy_corrupt() {
  new_case
  write_conf "$ENC_CONF"
  guest_snap 103 pre-deploy app 20261001T010000Z
  echo "GUEST CORRUPT" >"$FX/guest/103$snapdir/pre-deploy/app-20261001T010000Z.db"
  node run
  a test $? -eq 0
  local d=$FX/root/firefly01/pre-deploy
  a exists "$d/app-20261001T010000Z-corrupt.db.age"
  a exists "$d/app-20261001T010000Z-corrupt.meta"
  a absent "$d/app-20261001T010000Z.db.age"
  a has "$FX/stderr" "warning"
  a has "$FX/stderr" "app-20261001T010000Z-corrupt.db.age"
  a no_plaintext
  return "$bad"
}
check "A corrupt encrypted pre-deploy snapshot is kept marked" encrypted_pre_deploy_corrupt

encrypted_rotation() {
  new_case
  write_conf "$ENC_CONF"
  local s d=$FX/root/firefly01/daily
  for s in $(stamps 1 14); do node_snap_enc firefly01 daily app "$s"; done
  node_snap_enc firefly01 daily app 20260801T030000Z-corrupt
  node_snap_enc firefly01 daily app 20260915T030000Z-corrupt
  node run
  a test $? -eq 0
  a count "$d" '*-corrupt.db.age' 2
  a count "$d" '*.db.age' 16
  a absent "$d/app-20260901T030000Z.db.age"
  a absent "$d/app-20260901T030000Z.meta"
  a exists "$d/app-20260902T030000Z.db.age"
  a exists "$d/app-$stamp_new.db.age"
  a exists "$d/app-20260801T030000Z-corrupt.meta"
  return "$bad"
}
check "Rotation counts encrypted snapshots" encrypted_rotation

encrypted_locate() {
  new_case
  write_conf "$ENC_CONF"
  node_snap_enc firefly01 pre-deploy app 20261003T010000Z
  local f=$FX/root/firefly01/pre-deploy/app-20261003T010000Z.db.age
  node locate firefly01 app-20261003T010000Z.db.age
  a test $? -eq 0
  a test "$(head -1 "$FX/stdout")" = "$f"
  a test "$(sed -n '2,$p' "$FX/stdout")" = "node meta 20261003T010000Z"
  node locate firefly01 pre-deploy/app-20261003T010000Z.db.age
  a test $? -eq 0
  a test "$(head -1 "$FX/stdout")" = "$f"
  node locate firefly01 app-20261003T010000Z.db
  a test $? -ne 0
  a has "$FX/stderr" "not found"
  a has "$FX/stderr" "pre-deploy/app-20261003T010000Z.db.age"
  return "$bad"
}
check "Locate finds and lists encrypted snapshots" encrypted_locate

encrypted_pre_restore() {
  new_case
  write_conf "$ENC_CONF"
  node pre-restore firefly01 103
  a test $? -eq 0
  a test "$(cat "$FX/stdout")" = "app-$stamp_new.db.age"
  a exists "$FX/root/firefly01/pre-restore/app-$stamp_new.db.age"
  a exists "$FX/root/firefly01/pre-restore/app-$stamp_new.meta"
  a no_plaintext
  return "$bad"
}
check "An encrypted pre-restore snapshot is stored as ciphertext" encrypted_pre_restore

# --- encrypted backups: node playbook preflight ---------------------------------

GUEST_E='        guest_e:
          lxc_ctid: 104
          sqlite_backups: {service: e, unit: e.service, owner: e, group: e, databases: [/var/lib/e/e.db], encrypt: true, age_recipient: age1fixture}'
GUEST_E_NOKEY='        guest_n:
          lxc_ctid: 105
          sqlite_backups: {service: n, unit: n.service, owner: n, group: n, databases: [/var/lib/n/n.db], encrypt: true}'

encrypted_reaches_config() {
  new_case
  fixture_inv "$GUEST_A" "$GUEST_E"
  mkdir -p "$FX/roles"
  command cp -r ansible/roles/sqlite_backup "$FX/roles/sqlite_backup"
  printf -- '---\n' >"$FX/roles/sqlite_backup/tasks/install.yml"
  ANSIBLE_ROLES_PATH=$FX/roles play
  a test $? -eq 0
  a has "$FX/play.out" '"guest_e 104 encrypt=age1fixture"'
  a has "$FX/play.out" '"guest_a 101"'
  # the config task is no_log, so render the template over the guest list the preflight printed
  local guests
  guests=$(sed -n 's/^ *"\(guest_[a-z] [0-9]*\( encrypt=[^"]*\)\?\)",\?$/\1/p' "$FX/play.out")
  a python3 - ansible/roles/sqlite_backup/templates/homelab-sqlite-backup.conf.j2 "$guests" <<'PY'
import sys, jinja2
t = jinja2.Template(open(sys.argv[1]).read())
out = t.render(ansible_managed="x", sqlite_backup_guests=sys.argv[2].splitlines(), sqlite_backup_root="/r",
               sqlite_backup_keep_daily=1, sqlite_backup_keep_pre_deploy=1, sqlite_backup_keep_pre_restore=1,
               sqlite_backup_snapshot_cmd="/s", sqlite_backup_guest_timeout=1, sqlite_backup_tmp_dir="/t").splitlines()
for want in ("GUEST=guest_e 104 encrypt=age1fixture", "GUEST=guest_a 101"):
    if want not in out:
        sys.exit(f"{want!r} not in {out}")
PY
  a python3 - ansible/roles/sqlite_backup/tasks/install.yml <<'PY'
import sys, yaml
names = [n for t in yaml.safe_load(open(sys.argv[1])) for n in t.get("ansible.builtin.apt", {}).get("name", [])]
if "age" not in names:
    sys.exit(f"age missing from {names}")
PY
  return "$bad"
}
check "Encrypted entries reach the node config with their recipient" encrypted_reaches_config

encrypted_without_recipient_preflight() {
  new_case
  fixture_inv "$GUEST_A" "$GUEST_E_NOKEY"
  play
  a test $? -ne 0
  a has "$FX/play.out" "guest_n registers sqlite_backups with encrypt: true but no"
  a not_has "$FX/play.out" "sqlite_backup : Ensure"
  return "$bad"
}
extra "Encrypted host without a recipient fails the preflight naming the host" encrypted_without_recipient_preflight

# --- encrypted backups: restore --------------------------------------------------

# enc_restore_inv   a restore fixture whose host is registered encrypted, with a
# fetched ciphertext at $FX/located.db (the stub age decrypts it to "plain data")
enc_restore_inv() {
  restore_inv "$FX/live/a.db"
  sed -i "s/owner: a, group: a,/owner: $(id -un), group: $(id -gn), encrypt: true, age_recipient: age1fixture, healthz_url: 'http:\/\/127.0.0.1:9\/healthz',/" "$FX/inv/hosts.yml"
  { echo "age-encryption.org/v1 stub"; echo "plain data" | base64; } >"$FX/located.db"
  mkdir -p "$FX/localtmp" "$FX/live"
}
# enc_restore_play <identity or empty> [extra args]
enc_restore_play() {
  local id=$1
  shift
  local -a idarg=()
  [ -n "$id" ] && idarg=(-e "sqlite_restore_age_identity=$id")
  sed 's/delay: 3/delay: 0/' ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml >"$FX/restore.yml"
  PATH=$FX/sysbin:$PATH ansible-playbook -i "$FX/inv/hosts.yml" "$FX/restore.yml" \
    -e "sqlite_restore_node_cmd=$FX/node-cmd" -e "sqlite_restore_local_tmp=$FX/localtmp" \
    -e sqlite_restore_snapshot=a-20261001T030000Z.db.age "${idarg[@]}" "$@" >"$FX/play.out" 2>&1
}

restore_missing_key() {
  new_case
  enc_restore_inv
  enc_restore_play ""
  a test $? -ne 0
  a has "$FX/play.out" "sqlite_restore_age_identity"
  a has "$FX/play.out" "host_vars/guest_a/vault.yml"
  a not_has "$FX/play.out" "Save the current database"
  a not_has "$FX/play.out" "Stop the service"
  a absent "$FX/node.log"
  a absent "$FX/age.log"
  a test -z "$(find "$FX/localtmp" -mindepth 1 2>/dev/null)"
  return "$bad"
}
check "Missing key fails before the unit stops" restore_missing_key

restore_wrong_key() {
  new_case
  enc_restore_inv
  touch "$FX/age_decrypt_fail"
  enc_restore_play "AGE-SECRET-KEY-FIXTURE"
  a test $? -ne 0
  a has "$FX/age.log" "-d"
  a not_has "$FX/play.out" "Save the current database"
  a not_has "$FX/play.out" "Stop the service"
  a absent "$FX/node.log"
  a not_has "$FX/systemctl.log" "stop "
  a test -z "$(find "$FX/localtmp" -mindepth 1 2>/dev/null)"
  a not_has "$FX/play.out" "AGE-SECRET-KEY-FIXTURE"
  a has "$FX/play.out" "no identity matched any of the recipients"
  return "$bad"
}
check "Wrong key fails before the unit stops" restore_wrong_key

restore_no_age() {
  new_case
  enc_restore_inv
  sed 's/delay: 3/delay: 0/; s/\[age, --version\]/[age-not-installed-here, --version]/' ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml >"$FX/restore.yml"
  PATH=$FX/sysbin:$PATH ansible-playbook -i "$FX/inv/hosts.yml" "$FX/restore.yml" \
    -e "sqlite_restore_node_cmd=$FX/node-cmd" -e sqlite_restore_age_identity=x \
    -e sqlite_restore_snapshot=a-20261001T030000Z.db.age >"$FX/play.out" 2>&1
  a test $? -ne 0
  a has "$FX/play.out" '`age` is not installed'
  a not_has "$FX/play.out" "Stop the service"
  a absent "$FX/node.log"
  return "$bad"
}
extra "Missing age on the workstation fails before the unit stops" restore_no_age

# health_stub   serves /healthz on a free port; sets $health_pid and $health_port
health_stub() {
  local www=$FX/www i
  mkdir -p "$www"
  echo ok >"$www/healthz"
  (cd "$www" && exec python3 -c 'import http.server, sys
s = http.server.HTTPServer(("127.0.0.1", 0), http.server.SimpleHTTPRequestHandler)
open(sys.argv[1], "w").write(str(s.server_port))
s.serve_forever()' "$FX/port" >/dev/null 2>&1) &
  health_pid=$!
  for i in $(seq 1 100); do [ -s "$FX/port" ] && break; sleep 0.1; done
  health_port=$(cat "$FX/port")
}

restore_decrypted_to_guest() {
  new_case
  enc_restore_inv
  # a registry group other than the primary one and a mode other than the default 0640, so a task that
  # drops owner/group/mode leaves the file visibly different
  local grp
  grp=$(id -Gn | tr ' ' '\n' | grep -vx "$(id -gn)" | head -n1)
  grp=${grp:-$(id -gn)}
  sed -i "s/group: $(id -gn),/group: $grp, mode: '0600',/" "$FX/inv/hosts.yml"
  health_stub
  sed -i "s/127.0.0.1:9/127.0.0.1:$health_port/" "$FX/inv/hosts.yml"
  touch "$FX/push_ok"
  enc_restore_play "AGE-SECRET-KEY-FIXTURE"
  local rc=$?
  kill "$health_pid" 2>/dev/null
  a test "$rc" -eq 0
  a absent "$FX/push.log"
  a has "$FX/live/a.db" "plain data"
  a test "$(stat -c %U "$FX/live/a.db")" = "$(id -un)"
  a test "$(stat -c %G "$FX/live/a.db")" = "$grp"
  a test "$(stat -c %a "$FX/live/a.db")" = "600"
  a has "$FX/age.log" "-d"
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db.age"
  a grep -q "stop homelab-fixture-none.service" "$FX/systemctl.log"
  a test "$(grep -v show "$FX/systemctl.log" | tail -1)" = "start homelab-fixture-none.service"
  a has "$FX/play.out" "Wait for /healthz through nginx"
  a test -z "$(find "$FX/localtmp" -mindepth 1 2>/dev/null)"
  return "$bad"
}
check "Decrypted snapshot goes to the guest, not through the node" restore_decrypted_to_guest

restore_plain_unchanged() {
  new_case
  local db=$FX/live/a.db
  restore_inv "$db"
  mkdir -p "$FX/live"
  sed -i "s/owner: a, group: a,/owner: $(id -un), group: $(id -gn), healthz_url: 'http:\/\/127.0.0.1:9\/healthz',/" "$FX/inv/hosts.yml"
  health_stub
  sed -i "s/127.0.0.1:9/127.0.0.1:$health_port/" "$FX/inv/hosts.yml"
  touch "$FX/push_ok"
  sed 's/delay: 3/delay: 0/' ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml >"$FX/restore.yml"
  PATH=$FX/sysbin:$PATH ansible-playbook -i "$FX/inv/hosts.yml" "$FX/restore.yml" \
    -e "sqlite_restore_node_cmd=$FX/node-cmd" -e sqlite_restore_snapshot=a-20261001T030000Z.db >"$FX/play.out" 2>&1
  local rc=$?
  kill "$health_pid" 2>/dev/null
  a test "$rc" -eq 0
  a absent "$FX/age.log"
  a has "$FX/push.log" "push 101 $FX/located.db $db"
  a has "$db" "pushed"
  a has "$FX/node.log" "pre-restore guest_a 101 a-20261001T030000Z.db"
  a grep -q "stop homelab-fixture-none.service" "$FX/systemctl.log"
  a test "$(grep -v show "$FX/systemctl.log" | tail -1)" = "start homelab-fixture-none.service"
  a has "$FX/play.out" "Wait for /healthz through nginx"
  return "$bad"
}
check "Plain restores are unchanged" restore_plain_unchanged

exit "$failed"
