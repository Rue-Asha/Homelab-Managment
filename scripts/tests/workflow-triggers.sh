#!/usr/bin/env bash
# Fixture tests for scripts/checks/workflow-triggers.py, run by proof.sh. One
# synthetic workflow per scenario from the ci-pipeline spec.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

failed=0

# expect <scenario> <pass|fail> <trigger> <runs-on yaml>
expect() {
  local name=$1 want=$2 trigger=$3 runs_on=$4 status got
  printf 'on: %s\njobs:\n  j:\n    runs-on: %s\n    steps: []\n' "$trigger" "$runs_on" >"$dir/w.yml"
  python3 scripts/checks/workflow-triggers.py "$dir/w.yml" >/dev/null 2>&1
  status=$?
  got=pass
  [ "$status" -eq 0 ] || got=fail
  if [ "$got" = "$want" ]; then
    echo "ok: $name"
  else
    echo "FAIL: $name (want $want, got $got)"
    failed=1
  fi
}

# expect_picker <scenario> <pass|fail> <pick uses> <needs yaml> <runs-on>
expect_picker() {
  local name=$1 want=$2 uses=$3 needs=$4 runs_on=$5 status got
  cat >"$dir/w.yml" <<YML
on: pull_request
jobs:
  pick:
    uses: $uses
  j:
    needs: $needs
    runs-on: $runs_on
    steps: []
YML
  python3 scripts/checks/workflow-triggers.py "$dir/w.yml" >/dev/null 2>&1
  status=$?
  got=pass
  [ "$status" -eq 0 ] || got=fail
  if [ "$got" = "$want" ]; then
    echo "ok: $name"
  else
    echo "FAIL: $name (want $want, got $got)"
    failed=1
  fi
}

sha=0123456789abcdef0123456789abcdef01234567
picker=Rue-Asha/ci/.github/workflows/picker.yml
expr="'\${{ fromJSON(needs.pick.outputs.runner || ''\"ubuntu-24.04\"'') }}'"

expect "Scenario: deploy label under a PR trigger" fail pull_request '[self-hosted, homelab-deploy]'
expect "Scenario: check label under a PR trigger" pass pull_request '[self-hosted, homelab-check]'
expect "Scenario: mixed labels under a PR trigger" fail pull_request '[self-hosted, homelab-check, homelab-deploy]'
expect "Scenario: expression under a PR trigger" fail pull_request '${{ vars.RUNNER }}'
expect "bare deploy label under a PR trigger" fail pull_request 'homelab-deploy'
expect "bare check label under a PR trigger" fail pull_request 'homelab-check'
expect "other self-hosted label under a PR trigger" fail pull_request '[self-hosted, linux]'
expect "hosted runner under a PR trigger" pass pull_request 'ubuntu-24.04'
expect "check label under another untrusted trigger" pass issue_comment '[self-hosted, homelab-check]'
expect "deploy label under a list of triggers with a PR" fail '[push, pull_request]' '[self-hosted, homelab-deploy]'
expect "deploy label under trusted triggers" pass '[push, workflow_dispatch]' '[self-hosted, homelab-deploy]'

expect_picker "Scenario: picker expression under a PR trigger" pass "$picker@$sha" pick "$expr"
expect_picker "Scenario: picker expression without a pinned picker" fail "$picker@v1.3.0" pick "$expr"
expect_picker "picker expression with a branch-pinned picker" fail "$picker@main" pick "$expr"
expect_picker "picker expression with a picker from another repo" fail "Other/ci/.github/workflows/picker.yml@$sha" pick "$expr"
expect_picker "picker expression without needs pick" fail "$picker@$sha" "[]" "$expr"
expect_picker "picker expression with needs listing pick" pass "$picker@$sha" "[pick, other]" "$expr"
expect_picker "picker expression without the fallback" fail "$picker@$sha" pick "'\${{ fromJSON(needs.pick.outputs.runner) }}'"
expect "picker expression with no pick job at all" fail pull_request "$expr"
expect "Scenario: picker label under a PR trigger" fail pull_request '[self-hosted, homelab-picker]'
expect "bare picker label under a PR trigger" fail pull_request 'homelab-picker'

[ "$failed" -eq 0 ]
