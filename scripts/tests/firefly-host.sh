#!/usr/bin/env bash
# Fixture tests for the firefly-host wiring, run by proof.sh. Skeleton: the owning unit adds scenarios.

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

# console needs an initialised backend; a scratch copy without backend.tf keeps
# the real working tree and its state config untouched.
command cp -r terraform "$dir/terraform"
command cp -r ansible/keys "$dir/ansible-keys-tmp" && mkdir -p "$dir/ansible" && command mv "$dir/ansible-keys-tmp" "$dir/ansible/keys"
command rm -f "$dir/terraform/environments/homelab/backend.tf"
tf_dir=$dir/terraform/environments/homelab

console() {
  echo "$1" | terraform -chdir="$tf_dir" console
}

firefly_ip=192.168.0.234

firefly_declared() {
  local out
  out=$(console 'jsonencode(var.lxc_hosts["firefly01"])') || return 1
  jq -e --arg ip "$firefly_ip/24" '
    (fromjson | .start_on_boot == false and .groups == ["firefly"] and .ipv4 == $ip)' <<<"$out"
}

others_start_on_boot() {
  local out
  out=$(console 'jsonencode({for k, h in var.lxc_hosts : k => h.start_on_boot if k != "firefly01"})') || return 1
  jq -e 'fromjson | length > 0 and all(.[]; . == true)' <<<"$out" || return 1
  grep -q 'start_on_boot *= *each.value.start_on_boot' terraform/environments/homelab/containers.tf
}

firefly_unique() {
  local tfvars=terraform/environments/homelab/hosts.auto.tfvars
  python3 scripts/checks/unique-hosts.py "$tfvars" || return 1
  [ "$(grep -cE "ipv4\s*=\s*\"$firefly_ip/" "$tfvars")" = 1 ] || { echo "$firefly_ip is not declared exactly once"; return 1; }
  [ "$(grep -cE '^\s*"firefly01"\s*=\s*\{' "$tfvars")" = 1 ] || { echo "firefly01 is not declared exactly once"; return 1; }
}

terraform -chdir="$tf_dir" init -backend=false -input=false >"$dir/init" 2>&1 || {
  echo "FAIL: terraform init"
  cat "$dir/init"
  exit 1
}

check "firefly01 is declared not to start on boot" firefly_declared
check "Other hosts keep starting on boot" others_start_on_boot
check "firefly01 does not collide with another host" firefly_unique

exit "$failed"
