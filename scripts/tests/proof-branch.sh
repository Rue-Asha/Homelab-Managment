#!/usr/bin/env bash
# Fixture tests for `scripts/proof.sh --branch`, run by proof.sh. Each scenario
# runs the real proof.sh in a throwaway clone of a bare origin; the tools and
# fixture scripts it would call are stubs that log their name.

set -uo pipefail

# Under the pre-commit hook git exports GIT_DIR and GIT_INDEX_FILE; the fixture must not inherit them.
while IFS= read -r v; do unset "$v"; done < <(git rev-parse --local-env-vars)

root=$(git rev-parse --show-toplevel) || exit 1
cd "$root" || exit 1

dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

failed=0
check() {
  if [ "$2" = 0 ]; then echo "ok - $1"; else echo "FAIL: $1"; failed=1; fi
}

stubs=$dir/stubs
mkdir -p "$stubs"
for t in terraform tflint checkov ansible-lint ansible-playbook; do
  printf '#!/bin/sh\necho "%s $*" >>"$STUB_LOG"\n' "$t" >"$stubs/$t"
  chmod +x "$stubs/$t"
done

git init -q --bare "$dir/origin.git"
git clone -q "$dir/origin.git" "$dir/work" 2>/dev/null
cd "$dir/work" || exit 1
case "$PWD" in "$dir"/*) ;; *) exit 1 ;; esac
git config user.email t@example.invalid
git config user.name t
git checkout -q -b main

mkdir -p scripts/checks scripts/tests tests/hooks docs terraform/environments/homelab
command cp "$root/scripts/proof.sh" scripts/proof.sh
printf 'raise SystemExit(0)\n' >scripts/checks/unique-hosts.py
printf '#!/bin/sh\necho "iac-gate" >>"$STUB_LOG"\n' >tests/hooks/iac-apply-gate.sh
for t in deploy-targets unique-hosts sqlite-backup; do
  printf '#!/bin/sh\necho "fixtures-%s" >>"$STUB_LOG"\n' "$t" >"scripts/tests/$t.sh"
done
printf '#!/bin/sh\nexit 0\n' >scripts/deploy-targets.sh
chmod +x scripts/proof.sh scripts/tests/*.sh tests/hooks/iac-apply-gate.sh
echo base >docs/x.md
git add -A
git commit -q -m base
git push -q origin main 2>/dev/null
git fetch -q origin
git checkout -q -b topic

stub_path=$stubs:$PATH

# run_branch <args...>: sets out, rc, calls
run_branch() {
  : >"$dir/calls"
  out=$(STUB_LOG=$dir/calls PATH=$stub_path scripts/proof.sh "$@" 2>&1)
  rc=$?
  calls=$(cat "$dir/calls")
  [ -z "${PROOF_DEBUG:-}" ] || { echo "--- rc=$rc"; echo "$out"; echo "$calls"; }
}

# Scenario: Branch mode with no diff has nothing to check
run_branch --branch
ok=0
[ "$rc" = 0 ] || ok=1
case "$out" in *"nothing to check"*) ;; *) ok=1 ;; esac
check "Scenario: Branch mode with no diff has nothing to check" "$ok"

# Scenario: Branch mode checks only what the branch changed
echo changed >docs/x.md
git commit -q -am docs
run_branch --branch
ok=0
[ "$rc" = 0 ] || ok=1
case "$out" in *"PASS: iac-apply-gate goldens"*) ;; *) ok=1 ;; esac
case "$calls" in *terraform*|*ansible-lint*|*fixtures-*) ok=1 ;; esac
check "Scenario: Branch mode checks only what the branch changed" "$ok"

# Scenario: Branch mode includes committed, working-tree and untracked changes
echo '# c' >>scripts/deploy-targets.sh
git commit -q -am script
echo '# w' >>scripts/tests/sqlite-backup.sh
mkdir -p ansible/playbooks
printf -- '- hosts: all\n' >ansible/playbooks/untracked.yml
run_branch --branch
ok=0
[ "$rc" = 0 ] || ok=1
case "$calls" in *fixtures-deploy-targets*) ;; *) ok=1 ;; esac
case "$calls" in *fixtures-sqlite-backup*) ;; *) ok=1 ;; esac
case "$calls" in *"ansible-playbook --syntax-check ansible/playbooks/untracked.yml"*) ;; *) ok=1 ;; esac
check "Scenario: Branch mode includes committed, working-tree and untracked changes" "$ok"

# Scenario: An unknown proof.sh argument still exits 64
out=$(PATH=$stub_path STUB_LOG=$dir/calls scripts/proof.sh --bogus 2>&1)
rc=$?
ok=0
[ "$rc" = 64 ] || ok=1
case "$out" in *"--staged|--branch|--all"*) ;; *) ok=1 ;; esac
check "Scenario: An unknown proof.sh argument still exits 64" "$ok"

cd "$root" || exit 1

# Scenario: Pre-commit and CI keep their modes
ok=0
grep -q 'scripts/proof\.sh --staged' .githooks/pre-commit || ok=1
grep -q 'run: scripts/proof\.sh --all' .github/workflows/ci.yml || ok=1
check "Scenario: Pre-commit and CI keep their modes" "$ok"

# Scenario: Homelab Harness maps proof to branch and proof-full to all
ok=0
grep -qxF -- '- proof: `scripts/proof.sh --branch`' AGENTS.md || ok=1
grep -qxF -- '- proof-full: `scripts/proof.sh --all`' AGENTS.md || ok=1
check "Scenario: Homelab Harness maps proof to branch and proof-full to all" "$ok"

# Scenario: Homelab Harness declares proof-full-skip
ok=0
line=$(grep -E '^- proof-full-skip: ' AGENTS.md | head -n1)
[ -n "$line" ] || ok=1
globs=${line#- proof-full-skip: }
globs=${globs//\`/}
IFS=',' read -ra glob_list <<<"$globs"
while IFS= read -r path; do
  for g in "${glob_list[@]}"; do
    g=${g# }
    [ -n "$g" ] || continue
    # shellcheck disable=SC2053
    [[ $path == $g ]] && ok=1
  done
done < <({ git ls-files -- terraform ansible scripts; echo terraform/x.tf; echo ansible/roles/r/README.md; echo scripts/proof.sh; } | sort -u)
check "Scenario: Homelab Harness declares proof-full-skip" "$ok"

exit "$failed"
