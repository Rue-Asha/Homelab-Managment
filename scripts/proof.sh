#!/usr/bin/env bash
# Runs the "Before committing" checks from AGENTS.md against what
# changed. Shared by the git commit gate (.githooks/pre-commit), CI, the
# /proof command, and humans. Never contacts the Proxmox node or a guest.
#
#   scripts/proof.sh [--staged]   files in the git index (default)
#   scripts/proof.sh --branch     files changed since the merge base with origin/main
#                                 (committed, working tree, untracked)
#   scripts/proof.sh --all        every tracked file

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

# Hooks don't run under direnv, so .envrc's export may be missing.
export ANSIBLE_CONFIG="${ANSIBLE_CONFIG:-$PWD/ansible/ansible.cfg}"

TF_DIR=terraform/environments/homelab

mode=staged
case "${1:---staged}" in
  --staged) ;;
  --all) mode=all ;;
  --branch) mode=branch ;;
  *) echo "usage: scripts/proof.sh [--staged|--branch|--all]" >&2; exit 64 ;;
esac

if [ "$mode" = all ]; then
  mapfile -t files < <(git ls-files)
elif [ "$mode" = branch ]; then
  base=$(git merge-base origin/main HEAD) || exit 1
  mapfile -t files < <({
    git diff --name-only --diff-filter=ACMR "$base"
    git ls-files --others --exclude-standard
  } | sort -u)
  if [ "${#files[@]}" -eq 0 ]; then
    echo "proof: nothing to check"
    exit 0
  fi
else
  mapfile -t files < <(git diff --cached --name-only --diff-filter=ACMR)
fi

tf_changed=0
tfstate=()
ansible_yml=()
playbooks=()
workflows=()
collection_reqs=()
deploy_targets=0
plan_protected=0
workflow_triggers=0
iac_gate=0
unique_hosts=0
sqlite_snapshot=0
sqlite_backup=0
tailscale=0
tailnet_services=0
life_manager_proton=0
nginx_reload=0
app_https=0
check_runner_instances=0
github_settings=0
ci_workflow=0
proof_branch=0
php=0
nginx_fastcgi=0
firefly=0
firefly_importer=0
luks_volume=0
firefly_host=0
firefly_playbook=0
firefly_import_timer=0
firefly_seed=0
for f in "${files[@]}"; do
  case "$f" in
    *.tfstate|*.tfstate.*) tfstate+=("$f") ;;
  esac
  case "$f" in
    scripts/deploy-targets.sh) deploy_targets=1; sqlite_backup=1 ;;
    scripts/tests/deploy-targets.sh) deploy_targets=1 ;;
    scripts/checks/plan-protected.sh|scripts/tests/plan-protected.sh) plan_protected=1 ;;
    scripts/checks/unique-hosts.py|scripts/tests/unique-hosts.sh) unique_hosts=1 ;;
    .claude/hooks/*|.claude/settings.json|.agents/hooks/*|tests/hooks/*) iac_gate=1 ;;
    scripts/checks/workflow-triggers.py|scripts/tests/workflow-triggers.sh) workflow_triggers=1 ;;
    ansible/roles/sqlite_snapshot/*|ansible/playbooks/02_SERVICES/*|ansible/inventory/host_vars/*|scripts/tests/sqlite-snapshot.sh) sqlite_snapshot=1 ;;
    ansible/roles/sqlite_backup/*|ansible/playbooks/00_OPERATIONAL/sqlite_backup.yml|ansible/playbooks/00_OPERATIONAL/sqlite_restore.yml|scripts/tests/sqlite-backup.sh) sqlite_backup=1 ;;
  esac
  case "$f" in
    ansible/roles/tailscale/*|ansible/playbooks/01_BASE_CONFIGURATION/tailscale.yml|ansible/inventory/host_vars/tailscale01/*|scripts/tests/tailscale.sh) tailscale=1 ;;
  esac
  case "$f" in
    ansible/roles/tailscale_services/*|ansible/playbooks/02_SERVICES/tailnet-services.yml|ansible/inventory/host_vars/tailscale01/*|terraform/environments/homelab/hosts.auto.tfvars|scripts/tests/tailnet-services.sh) tailnet_services=1 ;;
  esac
  case "$f" in
    ansible/roles/life_manager/*|ansible/inventory/host_vars/life-manager01/*|scripts/tests/life-manager-proton.sh) life_manager_proton=1 ;;
  esac
  case "$f" in
    ansible/roles/nginx/*|scripts/tests/nginx-reload.sh) nginx_reload=1 ;;
  esac
  case "$f" in
    ansible/roles/nginx/*|ansible/inventory/host_vars/firefly01/*|ansible/roles/firefly/templates/*|ansible/roles/firefly_importer/templates/*|ansible/roles/life_manager/templates/env.j2|ansible/roles/rues_arcade/templates/env.j2|ansible/roles/rues_cooking_hub/templates/env.j2|ansible/roles/creative_archive/templates/env.j2|ansible/roles/notes_archive/templates/env.j2|ansible/inventory/host_vars/life-manager01/*|ansible/inventory/host_vars/rues-arcade01/*|ansible/inventory/host_vars/rues-cooking-hub01/*|ansible/inventory/host_vars/creative-archive01/*|ansible/inventory/host_vars/notes-archive01/*|scripts/tests/app-https.sh) app_https=1 ;;
  esac
  case "$f" in
    ansible/roles/check_runner/*|ansible/inventory/group_vars/check_runner/*|scripts/tests/check-runner-instances.sh) check_runner_instances=1 ;;
  esac
  case "$f" in
    scripts/github-settings.sh|scripts/tests/github-settings.sh|ci/github-settings/*) github_settings=1 ;;
  esac
  case "$f" in
    .github/*|scripts/ci/*|ci/toolchain.env|ci/requirements.txt|scripts/tests/ci-workflow.sh) ci_workflow=1 ;;
  esac
  case "$f" in
    scripts/proof.sh|scripts/tests/proof-branch.sh) proof_branch=1 ;;
  esac
  case "$f" in
    ansible/roles/php/*|scripts/tests/php.sh) php=1 ;;
  esac
  case "$f" in
    ansible/roles/nginx/*|scripts/tests/nginx-fastcgi.sh) nginx_fastcgi=1 ;;
  esac
  case "$f" in
    ansible/roles/firefly/*|scripts/tests/firefly.sh) firefly=1 ;;
  esac
  case "$f" in
    ansible/roles/firefly_importer/*|scripts/tests/firefly-importer.sh) firefly_importer=1 ;;
  esac
  case "$f" in
    ansible/roles/proxmox_luks_volume/*|ansible/playbooks/00_OPERATIONAL/firefly_volume.yml|ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml|ansible/inventory/host_vars/firefly01/vars.yml|scripts/tests/luks-volume.sh) luks_volume=1 ;;
  esac
  case "$f" in
    terraform/environments/homelab/*|terraform/modules/proxmox_lxc/*|scripts/tests/firefly-host.sh) firefly_host=1 ;;
  esac
  case "$f" in
    ansible/playbooks/02_SERVICES/firefly.yml|ansible/inventory/host_vars/firefly01/*|ansible/roles/firefly*/defaults/*|ansible/roles/sqlite_snapshot/defaults/*|scripts/tests/firefly-playbook.sh) firefly_playbook=1 ;;
  esac
  case "$f" in
    ansible/roles/firefly_import_timer/*|ansible/roles/firefly_cron/*|scripts/tests/firefly-import-timer.sh) firefly_import_timer=1 ;;
  esac
  case "$f" in
    ansible/roles/firefly_seed/*|ansible/playbooks/00_OPERATIONAL/firefly_seed.yml|scripts/tests/firefly-seed.sh) firefly_seed=1 ;;
  esac
  case "$f" in
    terraform/*) tf_changed=1 ;;
    .github/workflows/*.yml|.github/workflows/*.yaml) workflows+=("$f") ;;
    ansible/collections/requirements.yml) collection_reqs+=("$f"); ansible_yml+=("$f") ;;
    ansible/playbooks/*.yml) ansible_yml+=("$f"); playbooks+=("$f") ;;
    # Excluded in .ansible-lint, but explicit file arguments bypass exclude_paths.
    ansible/inventory/00-terraform.yml) ;;
    ansible/*.yml) ansible_yml+=("$f") ;;
  esac
done

if [ "$mode" = all ]; then
  php=1
  nginx_fastcgi=1
  firefly=1
  firefly_importer=1
  luks_volume=1
  firefly_host=1
  firefly_playbook=1
  firefly_import_timer=1
  firefly_seed=1
fi

log=$(mktemp)
trap 'command rm -f "$log"' EXIT

ran=0
failed=0

# sensor <name> <VIOLATION_CODE> <command...>
sensor() {
  local name=$1 code=$2
  shift 2
  ran=$((ran + 1))
  if ! command -v "$1" >/dev/null; then
    echo "INVARIANT_VIOLATION: SENSOR_UNAVAILABLE ($1)"
    failed=$((failed + 1))
    return
  fi
  if "$@" >"$log" 2>&1; then
    echo "PASS: $name"
  else
    echo "INVARIANT_VIOLATION: $code"
    cat "$log"
    echo
    failed=$((failed + 1))
  fi
}

if [ "${#tfstate[@]}" -gt 0 ]; then
  ran=$((ran + 1))
  failed=$((failed + 1))
  echo "INVARIANT_VIOLATION: TFSTATE_STAGED"
  printf '  %s\n' "${tfstate[@]}"
  echo "Unstage with: git restore --staged <file>"
  echo
fi

if [ "$tf_changed" -eq 1 ]; then
  sensor "terraform fmt" TERRAFORM_FMT_FAILED terraform fmt -check -recursive terraform/
  if [ ! -d "$TF_DIR/.terraform" ]; then
    sensor "terraform init" TERRAFORM_INIT_FAILED terraform -chdir="$TF_DIR" init -backend=false -input=false
  fi
  sensor "terraform validate" TERRAFORM_VALIDATE_FAILED terraform -chdir="$TF_DIR" validate -no-color
  sensor "tflint" TFLINT_FAILED tflint --chdir="$TF_DIR" --no-color
  sensor "checkov" CHECKOV_FAILED checkov -d "$TF_DIR" --framework terraform --compact --quiet
fi

if [ "$mode" = all ]; then
  sensor "ansible-lint" ANSIBLE_LINT_FAILED ansible-lint --nocolor
elif [ "${#ansible_yml[@]}" -gt 0 ]; then
  sensor "ansible-lint" ANSIBLE_LINT_FAILED ansible-lint --nocolor "${ansible_yml[@]}"
fi

for pb in "${playbooks[@]}"; do
  sensor "syntax-check $pb" "ANSIBLE_SYNTAX_CHECK_FAILED ($pb)" ansible-playbook --syntax-check "$pb"
done

if [ "${#collection_reqs[@]}" -gt 0 ]; then
  sensor "collection pins" COLLECTION_NOT_PINNED python3 scripts/checks/collection-pins.py "${collection_reqs[@]}"
fi

if [ "${#workflows[@]}" -gt 0 ]; then
  sensor "workflow triggers" SELF_HOSTED_ON_UNTRUSTED_TRIGGER python3 scripts/checks/workflow-triggers.py "${workflows[@]}"
fi

if [ "$deploy_targets" -eq 1 ]; then
  sensor "deploy-targets fixtures" DEPLOY_TARGETS_FAILED scripts/tests/deploy-targets.sh
fi

if [ "$plan_protected" -eq 1 ]; then
  sensor "plan-protected fixtures" PLAN_PROTECTED_FAILED scripts/tests/plan-protected.sh
fi

if [ "$workflow_triggers" -eq 1 ]; then
  sensor "workflow-triggers fixtures" WORKFLOW_TRIGGERS_FAILED scripts/tests/workflow-triggers.sh
fi

sensor "Regression: arcade shares IP with check container" DUPLICATE_HOST_ADDRESS python3 scripts/checks/unique-hosts.py

if [ "$unique_hosts" -eq 1 ]; then
  sensor "unique-hosts fixtures" UNIQUE_HOSTS_FAILED scripts/tests/unique-hosts.sh
fi

if [ "$sqlite_snapshot" -eq 1 ]; then
  sensor "sqlite-snapshot fixtures" SQLITE_SNAPSHOT_FIXTURES_FAILED scripts/tests/sqlite-snapshot.sh
fi

if [ "$sqlite_backup" -eq 1 ]; then
  sensor "sqlite-backup fixtures" SQLITE_BACKUP_FIXTURES_FAILED scripts/tests/sqlite-backup.sh
fi

if [ "$tailscale" -eq 1 ]; then
  sensor "tailscale fixtures" TAILSCALE_FIXTURES_FAILED scripts/tests/tailscale.sh
fi

if [ "$tailnet_services" -eq 1 ]; then
  sensor "tailnet-services fixtures" TAILNET_SERVICES_FIXTURES_FAILED scripts/tests/tailnet-services.sh
fi

if [ "$life_manager_proton" -eq 1 ]; then
  sensor "life-manager-proton fixtures" LIFE_MANAGER_PROTON_FIXTURES_FAILED scripts/tests/life-manager-proton.sh
fi

if [ "$nginx_reload" -eq 1 ]; then
  sensor "nginx-reload fixtures" NGINX_RELOAD_FIXTURES_FAILED scripts/tests/nginx-reload.sh
fi

if [ "$app_https" -eq 1 ]; then
  sensor "app-https fixtures" APP_HTTPS_FIXTURES_FAILED scripts/tests/app-https.sh
fi

if [ "$check_runner_instances" -eq 1 ]; then
  sensor "check-runner-instances fixtures" CHECK_RUNNER_INSTANCES_FAILED scripts/tests/check-runner-instances.sh
fi

if [ "$github_settings" -eq 1 ]; then
  sensor "github-settings fixtures" GITHUB_SETTINGS_FIXTURES_FAILED scripts/tests/github-settings.sh
fi

if [ "$ci_workflow" -eq 1 ]; then
  sensor "ci-workflow fixtures" CI_WORKFLOW_FIXTURES_FAILED scripts/tests/ci-workflow.sh
fi

if [ "$proof_branch" -eq 1 ]; then
  sensor "proof-branch fixtures" PROOF_BRANCH_FIXTURES_FAILED scripts/tests/proof-branch.sh
fi

if [ "$php" -eq 1 ]; then
  sensor "php fixtures" PHP_FIXTURES_FAILED scripts/tests/php.sh
fi

if [ "$nginx_fastcgi" -eq 1 ]; then
  sensor "nginx-fastcgi fixtures" NGINX_FASTCGI_FIXTURES_FAILED scripts/tests/nginx-fastcgi.sh
fi

if [ "$firefly" -eq 1 ]; then
  sensor "firefly fixtures" FIREFLY_FIXTURES_FAILED scripts/tests/firefly.sh
fi

if [ "$firefly_importer" -eq 1 ]; then
  sensor "firefly-importer fixtures" FIREFLY_IMPORTER_FIXTURES_FAILED scripts/tests/firefly-importer.sh
fi

if [ "$luks_volume" -eq 1 ]; then
  sensor "luks-volume fixtures" LUKS_VOLUME_FIXTURES_FAILED scripts/tests/luks-volume.sh
fi

if [ "$firefly_host" -eq 1 ]; then
  sensor "firefly-host fixtures" FIREFLY_HOST_FIXTURES_FAILED scripts/tests/firefly-host.sh
fi

if [ "$firefly_playbook" -eq 1 ]; then
  sensor "firefly-playbook fixtures" FIREFLY_PLAYBOOK_FIXTURES_FAILED scripts/tests/firefly-playbook.sh
fi

if [ "$firefly_import_timer" -eq 1 ]; then
  sensor "firefly-import-timer fixtures" FIREFLY_IMPORT_TIMER_FIXTURES_FAILED scripts/tests/firefly-import-timer.sh
fi

if [ "$firefly_seed" -eq 1 ]; then
  sensor "firefly-seed fixtures" FIREFLY_SEED_FIXTURES_FAILED scripts/tests/firefly-seed.sh
fi

sensor "iac-apply-gate goldens" IAC_APPLY_GATE_GOLDENS_FAILED tests/hooks/iac-apply-gate.sh

# The check runner runs PR code, so no deploy credential may be wired into it.
sensor "check runner role has no deploy credentials" CHECK_RUNNER_HAS_CREDENTIALS sh -c '! git grep -nE "deploy_ed25519|vault_pass|terraform\.env|github_runner_|RUNNER_PICKER_APP" -- ansible/roles/check_runner ansible/inventory/group_vars/check_runner'

# The pre-auth key is prompted, never stored. A real key has a body after its
# id; the docs' `tskey-auth-…` and the fixture's `tskey-auth-fixture` have none.
sensor "no Tailscale auth key in the repo" TAILSCALE_KEY_COMMITTED sh -c '! git grep -nE "tskey-(auth|client)-[A-Za-z0-9]+-[A-Za-z0-9]{8,}"'

# The retired all-purpose key must not come back; see credential-separation.
sensor "retired key path" RETIRED_KEY_REFERENCED sh -c '! git grep -n "ssh/Proxmox" -- . ":!openspec" ":!scripts/proof.sh"'

if [ "$ran" -eq 0 ]; then
  echo "proof: nothing to check"
else
  echo "proof: $ran sensor(s), $failed failed"
fi

[ "$failed" -eq 0 ]
