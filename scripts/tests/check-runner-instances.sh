#!/usr/bin/env bash
# Offline tests for the check_runner role's instance derivation and the
# hardening of its rendered files, run by proof.sh. Runs the role's own task
# files on localhost; nothing leaves the machine.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

export ANSIBLE_CONFIG="$PWD/ansible/ansible.cfg"
role=$PWD/ansible/roles/check_runner
dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

failed=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; failed=1; }

repos='{"check_runner_repos":[
{"repo":"Rue-Asha/Creative-Archive"},{"repo":"Rue-Asha/Homelab-Managment"},
{"repo":"Rue-Asha/Life-Manager"},{"repo":"Rue-Asha/Notes-Archive"},
{"repo":"Rue-Asha/Rues-Arcade"},{"repo":"Rue-Asha/Rues-Cooking-Hub"}]}'

cat >"$dir/derive.yml" <<PLAY
- hosts: localhost
  connection: local
  gather_facts: false
  vars_files: ["$role/defaults/main.yml"]
  tasks:
    - ansible.builtin.import_tasks: $role/tasks/instances.yml
    - ansible.builtin.copy:
        content: "{{ check_runner_instances | to_nice_json }}"
        dest: "$dir/out.json"
        mode: "0644"
PLAY

derive() {
  printf '%s' "$1" >"$dir/vars.json"
  command rm -f "$dir/out.json"
  ansible-playbook -e "@$dir/vars.json" "$dir/derive.yml" >"$dir/run.log" 2>&1
}

name="Scenario: Every repo gets a check and a picker instance"
if derive "$repos" && jq -e '
  length == 12
  and ([.[] | select(.kind == "check")] | length == 6)
  and ([.[] | select(.kind == "picker")] | length == 6)
  and all(.[] | select(.kind == "check"); (.user | startswith("check-runner-")) and .labels == ["homelab-check"] and (.port | type == "number"))
  and all(.[] | select(.kind == "picker"); (.user | startswith("check-picker-")) and (.name | endswith("-picker")) and .labels == ["homelab-picker"] and (has("port") | not) and (.hook | endswith("-picker-job-started.sh")))
  and ([.[].user] | unique | length == 12)
  and ([.[].unit] | unique | length == 12)
  and ([.[].name] | unique | length == 12)
  and ([.[].hook] | unique | length == 12)
  and ([.[] | select(.kind == "check") | .port] | unique | length == 6)
' "$dir/out.json" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi

dupe() {
  local label=$1 body=$2
  if derive "$body"; then
    bad "$label (play succeeded)"
  elif grep -q "share an instance" "$dir/run.log"; then
    ok "$label"
  else
    bad "$label (failed for another reason)"
  fi
}

name="Scenario: Two entries would share an instance"
dupe "$name (case)" '{"check_runner_repos":[{"repo":"Rue-Asha/Life-Manager"},{"repo":"Other/life-manager"}]}'
dupe "$name (check name meets picker name)" '{"check_runner_repos":[{"repo":"Rue-Asha/foo"},{"repo":"Rue-Asha/foo-picker"}]}'

# The assert only keeps the host unchanged if no other task of the real play,
# pre_tasks included, runs before it.
if ansible-playbook --list-tasks ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml >"$dir/tasks.log" 2>&1 \
  && awk '/^      [^ ]/ { sub(/^      /, ""); sub(/\tTAGS:.*/, ""); print }' "$dir/tasks.log" >"$dir/tasks" \
  && n=$(grep -nxF 'check_runner : Assert no two entries share an instance' "$dir/tasks" | head -1 | cut -d: -f1) \
  && [ -n "$n" ] && ! head -n "$n" "$dir/tasks" | grep -vq '^check_runner : \(Derive\|Assert\)'; then
  ok "$name (asserted before any other task of the play)"
else
  bad "$name (asserted before any other task of the play)"
  head -n 15 "$dir/tasks" 2>/dev/null | sed 's/^/    /'
fi

# Hardening: render the unit, env and hook of both kinds.
name="Scenario: Picker instances get the same hardening"
cat >"$dir/render.yml" <<PLAY
- hosts: localhost
  connection: local
  gather_facts: false
  vars_files: ["$role/defaults/main.yml"]
  tasks:
    - ansible.builtin.import_tasks: $role/tasks/instances.yml
    - ansible.builtin.copy:
        content: "{{ check_runner_instances | to_nice_json }}"
        dest: "$dir/out.json"
        mode: "0644"
    - ansible.builtin.template:
        src: "$role/templates/check-runner.service.j2"
        dest: "$dir/{{ item['user'] }}.service"
        mode: "0644"
      loop: "{{ check_runner_instances }}"
      loop_control: {label: "{{ item['user'] }}"}
    - ansible.builtin.template:
        src: "$role/templates/env.j2"
        dest: "$dir/{{ item['user'] }}.env"
        mode: "0644"
      loop: "{{ check_runner_instances }}"
      loop_control: {label: "{{ item['user'] }}"}
    - ansible.builtin.template:
        src: "$role/templates/job-started.sh.j2"
        dest: "$dir/{{ item['user'] }}.hook"
        mode: "0644"
      loop: "{{ check_runner_instances }}"
      loop_control: {label: "{{ item['user'] }}"}
PLAY
printf '{"check_runner_repos":[{"repo":"Rue-Asha/Life-Manager"}]}' >"$dir/vars.json"
hard=1
if ansible-playbook -e "@$dir/vars.json" "$dir/render.yml" >"$dir/run.log" 2>&1; then
  for u in check-runner-life-manager check-picker-life-manager; do
    grep -qx 'NoNewPrivileges=true' "$dir/$u.service" || { echo "  $u: no NoNewPrivileges"; hard=0; }
    grep -q "^User=$u\$" "$dir/$u.service" || { echo "  $u: wrong User"; hard=0; }
    grep -qx "ACTIONS_RUNNER_HOOK_JOB_STARTED=$(jq -r --arg u "$u" '.[] | select(.user == $u) | .hook' "$dir/out.json")" "$dir/$u.env" || { echo "  $u: env does not name its own hook"; hard=0; }
    grep -q "_work/Life-Manager/Life-Manager" "$dir/$u.hook" || { echo "  $u: hook has no workspace"; hard=0; }
  done
  grep -q '^PORT=' "$dir/check-runner-life-manager.env" || { echo "  check env lacks PORT"; hard=0; }
  ! grep -q '^PORT=' "$dir/check-picker-life-manager.env" || { echo "  picker env has PORT"; hard=0; }
else
  hard=0
fi
# The home, sudoers and hook tasks need root and real users, so their
# arguments are rendered per instance instead of run.
[ -f "$dir/out.json" ] && python3 - "$role" "$dir/out.json" <<'PY' || hard=0
import glob, json, sys, jinja2, yaml
role, out = sys.argv[1], sys.argv[2]
instances = json.load(open(out))
env = jinja2.Environment(undefined=jinja2.StrictUndefined)
failed = []

def tasks(name):
    return yaml.safe_load(open(f"{role}/tasks/{name}"))

def args(task, inst):
    mod = next(k for k in task if k.startswith("ansible.builtin."))
    if task.get("loop") != "{{ check_runner_instances }}" or "when" in task:
        failed.append(f"{task['name']}: does not run for every instance")
    return {k: env.from_string(v).render(item=inst) if isinstance(v, str) else v for k, v in task[mod].items()}

def named(file, name):
    return next(t for t in tasks(file) if t["name"] == name)

for inst in instances:
    u = inst["user"]
    home = args(named("user.yml", "Keep each instance home private"), inst)
    if (home["path"], home["owner"], home["mode"], home["state"]) != (inst["home"], u, "0700", "directory"):
        failed.append(f"{u}: home is {home}")
    sudo = args(named("user.yml", "Ensure the instance users have no sudoers entry"), inst)
    if (sudo["path"], sudo["state"]) != (f"/etc/sudoers.d/{u}", "absent"):
        failed.append(f"{u}: sudoers task is {sudo}")
    hook = args(named("environment.yml", "Install each instance's job-started hook"), inst)
    if (hook["dest"], hook["owner"], hook["group"], hook["mode"]) != (inst["hook"], "root", "root", "0755"):
        failed.append(f"{u}: hook is {hook}")
    if not inst["hook"].startswith("/usr/local/lib/check-runner/"):
        failed.append(f"{u}: hook {inst['hook']} is outside /usr/local/lib/check-runner/")

# Only the removal above and the legacy cleanup may touch sudoers.
for f in glob.glob(f"{role}/tasks/*.yml") + glob.glob(f"{role}/templates/*"):
    rel = f[len(role) + 1:]
    text = open(f).read()
    if "NOPASSWD" in text or ("sudoers" in text and rel not in ("tasks/user.yml", "tasks/legacy.yml")):
        failed.append(f"{rel}: touches sudoers")
sudo_tasks = [t["name"] for t in tasks("user.yml") if "sudoers" in yaml.safe_dump(t)]
if sudo_tasks != ["Ensure the instance users have no sudoers entry"]:
    failed.append(f"user.yml: sudoers tasks {sudo_tasks}")

for f in failed:
    print("  " + f)
sys.exit(1 if failed else 0)
PY
if [ "$hard" = 1 ]; then ok "$name"; else bad "$name"; fi

name="The role reads Terraform and tflint pins from ci/toolchain.env"
cat >"$dir/pins.yml" <<PLAY
- hosts: localhost
  connection: local
  gather_facts: false
  vars:
    role_path: "$role"
  vars_files: ["$role/defaults/main.yml"]
  tasks:
    - ansible.builtin.copy:
        content: "{{ {'tv': check_runner_terraform_version, 'ts': check_runner_terraform_sha256, 'lv': check_runner_tflint_version, 'ls': check_runner_tflint_sha256} | to_json }}"
        dest: "$dir/pins.json"
        mode: "0644"
PLAY
pin() { sed -n "s/^$1=//p" ci/toolchain.env; }
if ansible-playbook "$dir/pins.yml" >"$dir/run.log" 2>&1 \
  && [ "$(jq -r .tv "$dir/pins.json")" = "$(pin TERRAFORM_VERSION)" ] && [ -n "$(pin TERRAFORM_VERSION)" ] \
  && [ "$(jq -r .ts "$dir/pins.json")" = "$(pin TERRAFORM_SHA256)" ] \
  && [ "$(jq -r .lv "$dir/pins.json")" = "$(pin TFLINT_VERSION)" ] \
  && [ "$(jq -r .ls "$dir/pins.json")" = "$(pin TFLINT_SHA256)" ] \
  && ! grep -qE '^check_runner_(terraform|tflint)_(version|sha256): *[0-9a-f.]+$' "$role/defaults/main.yml"; then
  ok "$name"
else
  bad "$name"
fi

# Rue-Asha/ci's tests/pick-runner.sh runs the script with only these on PATH,
# under the same scenario name. bash and timeout (coreutils) are Debian
# Essential; the rest must come from the role's host-wide package list.
name="Scenario: The picker needs only tools check01 has"
if python3 - "$role" <<'PY'
import sys, yaml
role = sys.argv[1]
packages = yaml.safe_load(open(f"{role}/defaults/main.yml"))["check_runner_packages"]
needs = {"bash": "essential", "timeout": "essential", "curl": "curl", "jq": "jq"}
missing = [b for b, p in needs.items() if p != "essential" and p not in packages]
apt = [t for t in yaml.safe_load(open(f"{role}/tasks/toolchain.yml")) if "ansible.builtin.apt" in t]
host_wide = any("check_runner_packages" in str(t["ansible.builtin.apt"]["name"]) and "loop" not in t for t in apt)
if missing or not host_wide:
    print(f"  missing: {missing}, installed host-wide: {host_wide}")
    sys.exit(1)
PY
then ok "$name"; else bad "$name"; fi

# In check mode the users of a first run do not exist, and unarchive as such a
# user fails (chmod A+user:...), so it must be skipped until they exist.
name="Scenario: Check mode skips the unpack while instance users are still to be created"
if python3 - "$role" <<'PY'
import sys, yaml
role = sys.argv[1]
users = yaml.safe_load(open(f"{role}/tasks/user.yml"))
reg = next(t for t in users if t["name"] == "Ensure the instance users exist")["register"]
unpack = next(t for t in yaml.safe_load(open(f"{role}/tasks/install.yml")) if "ansible.builtin.unarchive" in t)
w = unpack["when"]
if not ("ansible_check_mode" in w and f"{reg}['changed']" in w):
    print(f"  unpack when: {w}")
    sys.exit(1)
PY
then ok "$name"; else bad "$name"; fi

exit "$failed"
