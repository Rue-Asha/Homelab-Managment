#!/usr/bin/env bash
# Tests for the pihole role's dns.hosts records, run by proof.sh.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

fx=scripts/tests/fixtures/pihole-dns-hosts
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

# A scratch inventory (the fixture, with the real pihole01 vars linked in) and a scratch
# roles dir whose pihole role has the real defaults and no tasks, so variable precedence is
# the one a deploy has. Rendered through ansible-playbook run from python, which gives it the
# blocking stdio it insists on.
command cp -r "$fx/inventory" "$dir/inventory"
command rm -rf "$dir/inventory/host_vars/pihole01"
mkdir -p "$dir/inventory/host_vars/pihole01" "$dir/roles/pihole/tasks"
ln -s "$PWD/ansible/inventory/host_vars/pihole01/vars.yml" "$dir/inventory/host_vars/pihole01/vars.yml"
ln -s "$PWD/ansible/roles/pihole/defaults" "$dir/roles/pihole/defaults"
printf -- '---\n- ansible.builtin.meta: noop\n' >"$dir/roles/pihole/tasks/main.yml"
: >"$dir/ansible.cfg"

# render <host> <ftl output file|->  -> $dir/<host>.json: the rendered pihole_settings and,
# per setting key, the configure task's own `when` expression evaluated against that output
render() {
  python3 - "$dir" "$1" "$2" <<'PY'
import json, subprocess, sys, yaml
d, host, ftl = sys.argv[1:4]
stdout = open(ftl).read() if ftl != "-" else ""
block = yaml.safe_load(open("ansible/roles/pihole/tasks/configure.yml"))[0]["block"]
when = next(t["when"] for t in block if t.get("name") == "Set the settings that differ")
play = [{
    "hosts": host, "gather_facts": False, "roles": ["pihole"],
    "tasks": [
        {"ansible.builtin.set_fact": {"needs": {}}},
        {
            "ansible.builtin.set_fact": {"needs": "{{ needs | combine({s['key']: (" + " ".join(when.split()) + ")}) }}"},
            "vars": {"item": {"item": "{{ s }}", "stdout": stdout}},
            "loop": "{{ pihole_settings }}",
            "loop_control": {"loop_var": "s", "label": "{{ s['key'] }}"},
        },
        {"ansible.builtin.copy": {
            "dest": f"{d}/{host}.json",
            "content": "{{ {'settings': pihole_settings, 'hosts': pihole_dns_hosts, 'needs': needs} | to_json }}",
        }},
    ],
}]
yaml.safe_dump(play, open(f"{d}/play.yml", "w"))
env = {"PATH": __import__("os").environ["PATH"], "HOME": __import__("os").environ["HOME"],
       "ANSIBLE_CONFIG": f"{d}/ansible.cfg", "ANSIBLE_ROLES_PATH": f"{d}/roles", "ANSIBLE_LOCALHOST_WARNING": "False"}
r = subprocess.run(["ansible-playbook", "-i", f"{d}/inventory", f"{d}/play.yml", "--limit", host],
                   capture_output=True, text=True, env=env)
if r.returncode:
    sys.exit(r.stdout + r.stderr)
PY
}

# q <host> <jq filter>  -> filter over the rendered json
q() { jq -r "$2" "$dir/$1.json"; }

APP_JSON='["192.168.0.223 life.rue-asha.dedyn.io","192.168.0.227 arcade.rue-asha.dedyn.io","192.168.0.228 cooking.rue-asha.dedyn.io","192.168.0.229 creative.rue-asha.dedyn.io","192.168.0.232 notes.rue-asha.dedyn.io"]'

t_all_five() {
  render pihole01 - || return 1
  local got
  got=$(q pihole01 '.settings[] | select(.key == "dns.hosts") | .value | fromjson | tojson')
  [ "$got" = "$APP_JSON" ] || { echo "dns.hosts value: $got"; return 1; }
  [ "$(q pihole01 '.hosts | length')" = 5 ] || { echo "pihole_dns_hosts is not 5 entries"; return 1; }
  q pihole01 '.hosts[]' | grep -Eq 'tailscale|runner|\.225|\.224|\.230' && { echo "non-app host in list"; return 1; }
  return 0
}

t_converged() {
  render pihole01 "$fx/ftl/converged.txt" || return 1
  [ "$(q pihole01 '.needs["dns.hosts"]')" = false ] || { echo "dns.hosts would be set again"; return 1; }
}

t_changed() {
  render pihole01 "$fx/ftl/changed.txt" || return 1
  [ "$(q pihole01 '.needs["dns.hosts"]')" = true ] || { echo "a changed record is not set"; return 1; }
}

t_default() {
  render bare01 "$fx/ftl/empty.txt" || return 1
  [ "$(q bare01 '.settings[] | select(.key == "dns.hosts") | .value')" = '[]' ] || { echo "dns.hosts value not []"; return 1; }
  [ "$(q bare01 '.settings[] | select(.key == "dns.hosts") | .compare')" = '' ] || { echo "dns.hosts compare not empty"; return 1; }
  [ "$(q bare01 '.needs["dns.hosts"]')" = false ] || { echo "empty list would be set on an empty Pi-hole"; return 1; }
  [ "$(q bare01 '.settings[] | select(.key == "dns.upstreams") | [.value, .compare] | join(" | ")')" = '["8.8.8.8", "1.1.1.1"] | 8.8.8.8,1.1.1.1' ] || { echo "dns.upstreams changed"; return 1; }
  [ "$(q bare01 '.settings[] | select(.key == "dns.interface") | [.value, .compare] | join(" | ")')" = 'eth0 | eth0' ] || { echo "dns.interface changed"; return 1; }
}

t_doc() {
  local f=docs/pihole.md m=0
  for w in 'dns\.hosts' 'pihole_dns_hosts' 'docs/https-certs\.md|\(https-certs\.md\)'; do
    grep -Eq "$w" "$f" || { echo "docs/pihole.md lacks: $w"; m=1; }
  done
  grep -Eqi 'hand-added|added by hand|hand-made' "$f" || { echo "docs/pihole.md lacks the hand-added records replacement note"; m=1; }
  return "$m"
}

check "All 5 app names resolve to their LAN IPs" t_all_five
check "Converged Pi-hole is not touched again" t_converged
check "A changed record is set" t_changed
check "Default invocation keeps dns.hosts empty" t_default
check "pihole doc names the records" t_doc

exit "$failed"
