#!/usr/bin/env bash
# GitHub repo settings as code: the desired state lives in
# ci/github-settings/<repo>.json (see the github-repo-settings spec).
#
#   scripts/github-settings.sh check [FACET...] [repo...]   GET only, exit 1 on drift
#   scripts/github-settings.sh apply [FACET...] [repo...]   write what differs
#
# FACET is --rulesets, --security or --fork-approval (default: all three).
# Without repos, every ci/github-settings/*.json is used. `apply` talks to the
# real GitHub; the offline tests put a fake `gh` on PATH.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

owner=Rue-Asha
settings_dir=${GH_SETTINGS_DIR:-ci/github-settings}

usage() {
  echo "usage: scripts/github-settings.sh check|apply [--rulesets] [--security] [--fork-approval] [repo...]" >&2
  exit 64
}

[ $# -ge 1 ] || usage
cmd=$1
shift
case "$cmd" in check | apply) ;; *) usage ;; esac

facets=()
repos=()
for a in "$@"; do
  case "$a" in
    --rulesets | --security | --fork-approval) facets+=("${a#--}") ;;
    -*) usage ;;
    *) repos+=("$a") ;;
  esac
done
[ "${#facets[@]}" -gt 0 ] || facets=(rulesets security fork-approval)
if [ "${#repos[@]}" -eq 0 ]; then
  shopt -s dotglob nullglob
  for f in "$settings_dir"/*.json; do
    b=${f##*/}
    repos+=("${b%.json}")
  done
  shopt -u dotglob nullglob
  [ "${#repos[@]}" -gt 0 ] || { echo "ERROR: no settings files in $settings_dir" >&2; exit 1; }
fi

want() { printf '%s\n' "${facets[@]}" | grep -qx "$1"; }

failed=0
fail() { echo "ERROR: $*" >&2; failed=1; }

cfg() { echo "$settings_dir/$1.json"; }

# --- rulesets ---------------------------------------------------------------

# main_rulesets <repo>: ids of the repo's rulesets that target the default branch
main_rulesets() {
  local repo=$1 ids id detail
  ids=$(gh api "repos/$owner/$repo/rulesets" | jq -r '.[].id') || return 1
  for id in $ids; do
    detail=$(gh api "repos/$owner/$repo/rulesets/$id") || return 1
    if jq -e '.target == "branch" and ((.conditions.ref_name.include // []) | any(. == "~DEFAULT_BRANCH" or . == "refs/heads/main"))' <<<"$detail" >/dev/null; then
      echo "$id"
    fi
  done
}

# missing_contexts <repo>: prints "<pr>" then the required contexts the latest
# PR's head commit did not report; returns 1 when there is nothing to compare
# or the check-runs cannot be read.
missing_contexts() {
  local repo=$1 want pr sha reported
  want=$(jq -r '[.ruleset.rules[] | select(.type == "required_status_checks") | .parameters.required_status_checks[].context] | .[]' "$(cfg "$repo")")
  [ -n "$want" ] || return 0
  pr=$(gh api "repos/$owner/$repo/pulls?state=all&per_page=1" 2>/dev/null | jq -r '.[0] | "\(.number) \(.head.sha)"')
  if [ -z "$pr" ] || [ "$pr" = "null null" ]; then
    echo "none"
    return 1
  fi
  sha=${pr#* }
  echo "${pr% *}"
  reported=$(gh api "repos/$owner/$repo/commits/$sha/check-runs?per_page=100" | jq -r '.check_runs[].name') || return 1
  while IFS= read -r c; do
    printf '%s\n' "$reported" | grep -Fxq -- "$c" || echo "$c"
  done <<<"$want"
}

# rulesets_preflight <repo>: reads only; sets $ruleset_target to the id to PUT or "".
rulesets_preflight() {
  local repo=$1 ids n id want_id out rc pr
  ruleset_target=
  ids=$(main_rulesets "$repo") || { fail "$repo: could not list rulesets"; return 1; }
  n=$(printf '%s' "$ids" | grep -c .)
  if [ "$n" -gt 1 ]; then
    fail "$repo: $n rulesets target main ($(printf '%s' "$ids" | tr "\n" " " | sed 's/ $//; s/ /, /g')), refusing"
    return 1
  fi
  id=$ids
  want_id=$(jq -r '.ruleset_id // empty' "$(cfg "$repo")")
  if [ -n "$want_id" ] && [ "$want_id" != "$id" ]; then
    fail "$repo: ruleset $want_id from the settings file is not the live main ruleset (${id:-none})"
    return 1
  fi
  ruleset_target=$id
  out=$(missing_contexts "$repo")
  rc=$?
  pr=$(printf '%s\n' "$out" | head -1)
  if [ "$pr" = none ]; then
    fail "$repo: no PR to read the reported check names from"
    return 1
  fi
  if [ "$rc" -ne 0 ]; then
    fail "$repo: could not read the check-runs of the latest PR (#$pr)"
    return 1
  fi
  out=$(printf '%s\n' "$out" | tail -n +2)
  if [ -n "$out" ]; then
    while IFS= read -r c; do
      fail "$repo: required context '$c' is not reported by the latest PR (#$pr)"
    done <<<"$out"
    return 1
  fi
}

rulesets_apply() {
  local repo=$1 id=$ruleset_target
  if [ -n "$id" ]; then
    echo "$repo: previous ruleset $id (restore source):"
    gh api "repos/$owner/$repo/rulesets/$id" | jq -c 'del(._links)'
    jq -c .ruleset "$(cfg "$repo")" | gh api -X PUT "repos/$owner/$repo/rulesets/$id" --input - >/dev/null || { fail "$repo: PUT ruleset $id failed"; return; }
    echo "$repo: ruleset $id updated"
  else
    jq -c .ruleset "$(cfg "$repo")" | gh api -X POST "repos/$owner/$repo/rulesets" --input - >/dev/null || { fail "$repo: POST ruleset failed"; return; }
    echo "$repo: ruleset created"
  fi
}

# --- fork-PR approval ---------------------------------------------------------

fork_endpoint() { echo "repos/$owner/$1/actions/permissions/fork-pr-contributor-approval"; }

fork_policy() { gh api "$(fork_endpoint "$1")" 2>/dev/null | jq -r '.approval_policy // empty'; }

fork_apply() {
  local repo=$1
  if [ "$(jq -r .private "$(cfg "$repo")")" = true ]; then
    echo "$repo: private, fork-PR approval does not apply"
    return
  fi
  if [ "$(fork_policy "$repo")" = all_external_contributors ]; then
    echo "$repo: fork-PR approval unchanged"
    return
  fi
  echo '{"approval_policy":"all_external_contributors"}' | gh api -X PUT "$(fork_endpoint "$repo")" --input - >/dev/null \
    || { fail "$repo: PUT fork-PR approval failed"; return; }
  echo "$repo: fork-PR approval set to all_external_contributors"
}

fork_check() {
  local repo=$1 p
  if [ "$(jq -r .private "$(cfg "$repo")")" = true ]; then
    echo "$repo: private, fork-PR approval does not apply"
    return
  fi
  p=$(fork_policy "$repo")
  if [ "$p" = all_external_contributors ]; then
    echo "$repo: fork-PR approval ok"
  else
    echo "$repo: DRIFT fork-PR approval is '${p:-unknown}'"
    failed=1
  fi
}

# --- security: Dependabot alerts and automated fixes ---------------------------

alerts_on() { gh api "repos/$owner/$1/vulnerability-alerts" >/dev/null 2>&1; }

fixes_on() { [ "$(gh api "repos/$owner/$1/automated-security-fixes" 2>/dev/null | jq -r '.enabled // false')" = true ]; }

security_apply() {
  local repo=$1 changed=0
  if ! alerts_on "$repo"; then
    gh api -X PUT "repos/$owner/$repo/vulnerability-alerts" </dev/null >/dev/null || { fail "$repo: enabling alerts failed"; return; }
    echo "$repo: vulnerability alerts enabled"
    changed=1
  fi
  if [ "$changed" -eq 1 ] || ! fixes_on "$repo"; then
    gh api -X PUT "repos/$owner/$repo/automated-security-fixes" </dev/null >/dev/null || { fail "$repo: enabling automated security fixes failed"; return; }
    echo "$repo: automated security fixes enabled"
    changed=1
  fi
  [ "$changed" -eq 1 ] || echo "$repo: security settings unchanged"
}

security_check() {
  local repo=$1 bad=0
  alerts_on "$repo" || { echo "$repo: DRIFT vulnerability alerts off"; bad=1; }
  fixes_on "$repo" || { echo "$repo: DRIFT automated security fixes off"; bad=1; }
  [ "$bad" -eq 0 ] && echo "$repo: security ok"
  [ "$bad" -eq 0 ] || failed=1
}

# normalised ruleset for comparing live against desired
norm='{enforcement, bypass_actors, include: (.conditions.ref_name.include // []),
  rules: ([.rules[] | del(.id, .ruleset_id, .ruleset_source, .ruleset_source_type)
    | if .type == "required_status_checks" then .parameters.required_status_checks |= sort_by(.context) else . end] | sort_by(.type))}'

rulesets_check() {
  local repo=$1 id=$ruleset_target live
  if [ -z "$id" ]; then
    echo "$repo: DRIFT ruleset missing"
    failed=1
    return
  fi
  live=$(gh api "repos/$owner/$repo/rulesets/$id" | jq -S "$norm")
  if [ "$live" = "$(jq -S ".ruleset | $norm" "$(cfg "$repo")")" ]; then
    echo "$repo: ruleset $id ok"
  else
    echo "$repo: DRIFT ruleset $id differs from $(cfg "$repo")"
    failed=1
  fi
}

# --- main -------------------------------------------------------------------

for repo in "${repos[@]}"; do
  [ -f "$(cfg "$repo")" ] || fail "$repo: no $(cfg "$repo")"
done
[ "$failed" -eq 0 ] || exit 1

if [ "$cmd" = check ]; then
  for repo in "${repos[@]}"; do
    if want rulesets; then
      rulesets_preflight "$repo" && rulesets_check "$repo"
    fi
    if want security; then security_check "$repo"; fi
    if want fork-approval; then fork_check "$repo"; fi
  done
  exit "$failed"
fi

if [ "$cmd" = apply ]; then
  # Nothing is written until every selected repo has passed its read-only checks.
  declare -A targets=()
  if want rulesets; then
    for repo in "${repos[@]}"; do
      rulesets_preflight "$repo" && targets[$repo]=$ruleset_target
    done
    [ "$failed" -eq 0 ] || exit 1
  fi
  for repo in "${repos[@]}"; do
    if want rulesets; then
      ruleset_target=${targets[$repo]}
      rulesets_apply "$repo"
    fi
    if want security; then security_apply "$repo"; fi
    if want fork-approval; then fork_apply "$repo"; fi
  done
fi

exit "$failed"
