#!/usr/bin/env bash
# Fixture tests for the firefly-playbook wiring, run by proof.sh. Skeleton: the owning unit adds scenarios.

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

vars_file=$PWD/ansible/inventory/host_vars/firefly01/vars.yml
playbook=$PWD/ansible/playbooks/02_SERVICES/firefly.yml

# Stub roles with only an entry point: each prints STUB-RAN <role>. gather_facts is switched off in the
# copy and the mount list is injected, so the fixture host needs neither root nor the real volume.
mkdir -p "$dir/play/roles" "$dir/play/inv"
for r in common php nginx sqlite_snapshot firefly firefly_importer; do
  mkdir -p "$dir/play/roles/$r/tasks"
  printf -- '---\n- name: Stub entry point\n  ansible.builtin.debug:\n    msg: "STUB-RAN %s"\n' "$r" >"$dir/play/roles/$r/tasks/main.yml"
done
printf '[firefly]\nfirefly01 ansible_connection=local ansible_python_interpreter=%s\n' "$(command -v python3)" >"$dir/play/inv/hosts"
[ -f "$playbook" ] && sed 's/gather_facts: true/gather_facts: false/' "$playbook" >"$dir/play/firefly.yml"
cat >"$dir/play/wrapper.yml" <<'Y'
---
- name: Inject the mount facts
  hosts: firefly
  gather_facts: false
  tasks:
    - name: Set the mounts
      ansible.builtin.set_fact:
        ansible_facts:
          mounts: "{{ fixture_mounts | map('regex_replace', '^(.*)$', '{\"mount\": \"\\1\"}') | map('from_json') | list }}"
- ansible.builtin.import_playbook: firefly.yml
Y

# run_play <mounts as JSON list> [extra vars JSON]   output in $dir/play.out, returns the play's exit code
run_play() {
  local pw=()
  [ -n "${no_pw:-}" ] || pw=(-e vault_firefly_importer_basic_auth_password=fixture)
  ( cd "$dir/play" && ANSIBLE_ROLES_PATH=$dir/play/roles ansible-playbook -i inv/hosts wrapper.yml \
      -e @"$vars_file" "${pw[@]}" -e ansible_become=false -e "{\"fixture_mounts\":$1}" -e "${2:-\{\}}" ) >"$dir/play.out" 2>&1
}

all_mounts='["/var/lib/firefly","/var/lib/firefly-importer","/var/backups/sqlite-snapshot"]'

t_no_volume() {
  [ -f "$playbook" ] || { echo "missing $playbook"; return 1; }
  run_play '["/","/boot"]' && { echo "the play passed without the volume"; return 1; }
  grep -qE 'firefly_unlock\.yml' "$dir/play.out" || { echo "message does not name firefly_unlock.yml"; cat "$dir/play.out"; return 1; }
  grep -qE 'firefly_volume\.yml' "$dir/play.out" || { echo "message does not name firefly_volume.yml"; return 1; }
  grep -qF '/var/lib/firefly' "$dir/play.out" || { echo "message does not name /var/lib/firefly"; return 1; }
  if grep -qE 'STUB-RAN' "$dir/play.out"; then
    echo "a role ran before the mount assert"
    return 1
  fi
}

t_one_mount_missing() {
  run_play '["/var/lib/firefly","/var/lib/firefly-importer"]' && { echo "the play passed with a mount missing"; return 1; }
  grep -qE '/var/backups/sqlite-snapshot' "$dir/play.out" || { echo "message does not name the missing mount"; return 1; }
  if grep -qE 'STUB-RAN' "$dir/play.out"; then
    echo "a role ran"
    return 1
  fi
}

t_paths_below_binds() {
  python3 - <<'PY'
import sys, yaml, jinja2
def load(path):
    return yaml.safe_load(open(path))
v = load("ansible/inventory/host_vars/firefly01/vars.yml")
ctx = {}
for role in ("firefly", "firefly_importer", "sqlite_snapshot"):
    ctx.update(load(f"ansible/roles/{role}/defaults/main.yml"))
ctx.update(v)
env = jinja2.Environment()
def resolve(name):
    val = ctx[name]
    for _ in range(10):
        if "{{" not in val:
            return val
        val = env.from_string(val).render(ctx)
    sys.exit(f"{name} does not resolve: {val}")
dests = [b["dest"].rstrip("/") for b in v["proxmox_luks_volume_binds"]]
paths = {"sqlite_backups.databases": v["sqlite_backups"]["databases"]}
for name in ("firefly_data_dir", "firefly_config_dir", "firefly_storage_dir", "firefly_db_path", "firefly_env_file",
             "firefly_importer_data_dir", "firefly_importer_config_dir", "firefly_importer_env_file",
             "firefly_importer_storage_dir", "firefly_importer_import_configs_dir", "sqlite_snapshot_dir"):
    paths[name] = [resolve(name)]
for name, ps in paths.items():
    for p in ps:
        if "{{" in p:
            sys.exit(f"{name} is templated: {p}")
        if not any(p == t or p.startswith(t + "/") for t in dests):
            sys.exit(f"{name} {p} is not below a bind target {dests}")
PY
}

t_token_missing() {
  run_play "$all_mounts" || { cat "$dir/play.out"; return 1; }
  grep -qE 'firefly_importer_access_token' "$dir/play.out" || { echo "no notice naming the variable"; return 1; }
  grep -qE 'host_vars/firefly01/vault\.yml' "$dir/play.out" || { echo "no notice naming the vault file"; return 1; }
  grep -qE 'STUB-RAN firefly"' "$dir/play.out" || { echo "firefly role did not run"; return 1; }
  if grep -qE 'STUB-RAN firefly_importer' "$dir/play.out"; then
    echo "the importer ran without a token"
    return 1
  fi
}

t_token_empty() {
  run_play "$all_mounts" '{"firefly_importer_access_token":""}' || { cat "$dir/play.out"; return 1; }
  grep -qE 'firefly_importer_access_token' "$dir/play.out" || return 1
  if grep -qE 'STUB-RAN firefly_importer' "$dir/play.out"; then
    echo "the importer ran with an empty token"
    return 1
  fi
}

t_token_present() {
  run_play "$all_mounts" '{"firefly_importer_access_token":"fixture-token"}' || { cat "$dir/play.out"; return 1; }
  grep -qE 'STUB-RAN firefly_importer' "$dir/play.out" || { echo "the importer did not run"; return 1; }
  grep -qE 'STUB-RAN firefly"' "$dir/play.out" || { echo "firefly role did not run"; return 1; }
  if grep -qE 'host_vars/firefly01/vault\.yml' "$dir/play.out"; then
    echo "the skip notice printed with a token"
    return 1
  fi
}

t_no_importer_password() {
  no_pw=1 run_play "$all_mounts" && { echo "the play passed without the importer password"; return 1; }
  grep -qE 'vault_firefly_importer_basic_auth_password' "$dir/play.out" || { echo "message does not name the variable"; cat "$dir/play.out"; return 1; }
  grep -qE 'host_vars/firefly01/vault\.yml' "$dir/play.out" || { echo "message does not name the vault file"; return 1; }
  if grep -qiE 'censored' "$dir/play.out"; then
    echo "the message is censored"
    return 1
  fi
  if grep -qE 'STUB-RAN' "$dir/play.out"; then
    echo "a role ran"
    return 1
  fi
}

check "A deploy without the volume fails before any role" t_no_volume
check "A deploy with one mount missing fails naming it" t_one_mount_missing
check "Every data path is below a bind target" t_paths_below_binds
check "A missing token skips the importer with a notice" t_token_missing
check "An empty token skips the importer with a notice" t_token_empty
check "The next run with a vaulted token deploys the importer" t_token_present
check "A missing importer password fails before any role" t_no_importer_password

exit "$failed"
