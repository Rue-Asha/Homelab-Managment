#!/usr/bin/env bash
# Offline tests for scripts/github-settings.sh, run by proof.sh. `gh` is a fake
# CLI on PATH that serves fixture files and records every call; nothing leaves
# the machine.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

script=$PWD/scripts/github-settings.sh
dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

mkdir -p "$dir/bin"
cat >"$dir/bin/gh" <<'STUB'
#!/usr/bin/env bash
# Fake gh: `gh api [-X METHOD] [--input -] <endpoint>`. Reads are served from
# $GH_FX/<endpoint without query, non-alnum as _>.json (a missing file is a
# 404); writes always succeed and are recorded in $GH_LOG with their body.
method=GET endpoint=
shift
while [ $# -gt 0 ]; do
  case "$1" in
    -X) method=$2; shift ;;
    --input) shift ;;
    -*) ;;
    *) endpoint=$1 ;;
  esac
  shift
done
if [ "$method" != GET ]; then
  body=$(cat)
  echo "$method $endpoint" >>"$GH_LOG"
  [ -z "$body" ] || echo "BODY $(printf '%s' "$body" | jq -c . 2>/dev/null || printf '%s' "$body")" >>"$GH_LOG"
  echo '{}'
  exit 0
fi
echo "GET $endpoint" >>"$GH_LOG"
key=$(printf '%s' "${endpoint%%\?*}" | tr -c 'A-Za-z0-9\n' _)
if [ -f "$GH_FX/$key.json" ]; then
  cat "$GH_FX/$key.json"
else
  echo "gh: Not Found (HTTP 404)" >&2
  exit 1
fi
STUB
chmod +x "$dir/bin/gh"

export PATH="$dir/bin:$PATH"
export GH_FX="$dir/fx" GH_LOG="$dir/log" GH_SETTINGS_DIR="$dir/settings"

failed=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; failed=1; }

fx_put() { # fx_put <endpoint> <content>
  local key
  key=$(printf '%s' "$1" | tr -c 'A-Za-z0-9\n' _)
  printf '%s' "$2" >"$GH_FX/$key.json"
}

# mkset <repo> <private> <ruleset_id|null> <context...>
mkset() {
  local repo=$1 priv=$2 id=$3 ctx
  shift 3
  ctx=$(printf '%s\n' "$@" | jq -R 'select(length > 0) | {context: ., integration_id: 15368}' | jq -sc .)
  jq -n --arg repo "$repo" --argjson priv "$priv" --argjson id "$id" --argjson ctx "$ctx" '{
    repo: $repo, private: $priv, ruleset_id: $id,
    ruleset: {name: "main", target: "branch", enforcement: "active",
      conditions: {ref_name: {include: ["~DEFAULT_BRANCH"], exclude: []}},
      bypass_actors: [],
      rules: ([{type: "deletion"}, {type: "non_fast_forward"},
        {type: "pull_request", parameters: {required_approving_review_count: 0}}]
        + (if ($ctx | length) > 0 then [{type: "required_status_checks", parameters: {
            strict_required_status_checks_policy: true, do_not_enforce_on_create: false,
            required_status_checks: $ctx}}] else [] end))}
  }' >"$GH_SETTINGS_DIR/$repo.json"
}

# healthy_fx <repo> <context...>: a repo whose live state needs no write
healthy_fx() {
  local repo=$1 names
  shift
  names=$(printf '%s\n' "$@" | jq -R 'select(length > 0) | {name: ., app: {id: 15368}}' | jq -sc '{check_runs: .}')
  fx_put "repos/Rue-Asha/$repo/rulesets" '[]'
  fx_put "repos/Rue-Asha/$repo/pulls" '[{"number":7,"head":{"sha":"abc123"}}]'
  fx_put "repos/Rue-Asha/$repo/commits/abc123/check-runs" "$names"
}

reset() {
  command rm -rf "$GH_FX" "$GH_SETTINGS_DIR"
  mkdir -p "$GH_FX" "$GH_SETTINGS_DIR"
  : >"$GH_LOG"
}

ruleset_live() { # ruleset_live <repo> <id> [include]
  fx_put "repos/Rue-Asha/$1/rulesets/$2" "$(jq -nc --argjson id "$2" --arg inc "${3:-~DEFAULT_BRANCH}" \
    '{id: $id, name: "main", target: "branch", enforcement: "active", conditions: {ref_name: {include: [$inc], exclude: []}}, bypass_actors: [], rules: [{type: "deletion"}]}')"
}

writes() { grep -vE '^(GET|BODY) ' "$GH_LOG"; }

name="Scenario: Existing rulesets are updated, not duplicated"
reset
ctx=("checks / build-and-test" "security-baseline / secret-scan")
mkset Life-Manager false 24460686 "${ctx[@]}"
healthy_fx Life-Manager "${ctx[@]}"
fx_put repos/Rue-Asha/Life-Manager/rulesets '[{"id":24460686,"name":"main","target":"branch"}]'
ruleset_live Life-Manager 24460686
out=$("$script" apply --rulesets Life-Manager 2>&1)
rc=$?
if [ "$rc" -eq 0 ] \
  && [ "$(writes)" = "PUT repos/Rue-Asha/Life-Manager/rulesets/24460686" ] \
  && grep -q '^BODY .*"name":"main"' "$GH_LOG" \
  && printf '%s' "$out" | grep -q '"id":24460686'; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

name="Scenario: A repo without a ruleset gets one"
reset
ctx=("checks / build-and-test" "security-baseline / secret-scan")
mkset Creative-Archive false null "${ctx[@]}"
healthy_fx Creative-Archive "${ctx[@]}"
out=$("$script" apply --rulesets Creative-Archive 2>&1)
rc=$?
want=$(jq -c .ruleset "$GH_SETTINGS_DIR/Creative-Archive.json")
if [ "$rc" -eq 0 ] \
  && [ "$(writes)" = "POST repos/Rue-Asha/Creative-Archive/rulesets" ] \
  && [ "$(grep '^BODY ' "$GH_LOG")" = "BODY $want" ]; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

name="Scenario: Two rulesets on main refuse the apply"
reset
ctx=("checks / build-and-test")
mkset Life-Manager false 24460686 "${ctx[@]}"
healthy_fx Life-Manager "${ctx[@]}"
fx_put repos/Rue-Asha/Life-Manager/rulesets '[{"id":24460686,"name":"main","target":"branch"},{"id":999,"name":"extra","target":"branch"}]'
ruleset_live Life-Manager 24460686
ruleset_live Life-Manager 999 refs/heads/main
out=$("$script" apply --rulesets Life-Manager 2>&1)
rc=$?
if [ "$rc" -ne 0 ] && [ -z "$(writes)" ] \
  && printf '%s' "$out" | grep -q '24460686' && printf '%s' "$out" | grep -q '999'; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

name="Scenario: A context no PR reports blocks the apply"
reset
mkset Life-Manager false 24460686 "checks / build-and-test" "security-baseline / secret-scan"
healthy_fx Life-Manager "checks / build-and-test"
fx_put repos/Rue-Asha/Life-Manager/rulesets '[{"id":24460686,"name":"main","target":"branch"}]'
ruleset_live Life-Manager 24460686
out=$("$script" apply --rulesets Life-Manager 2>&1)
rc=$?
if [ "$rc" -ne 0 ] && [ -z "$(writes)" ] \
  && printf '%s' "$out" | grep -q 'security-baseline / secret-scan' && printf '%s' "$out" | grep -q '#7'; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

reset
mkset Life-Manager false 24460686 "checks / build-and-test"
healthy_fx Life-Manager "checks / build-and-test"
command rm -f "$GH_FX/repos_Rue_Asha_Life_Manager_commits_abc123_check_runs.json"
fx_put repos/Rue-Asha/Life-Manager/rulesets '[{"id":24460686,"name":"main","target":"branch"}]'
ruleset_live Life-Manager 24460686
out=$("$script" apply --rulesets Life-Manager 2>&1)
rc=$?
if [ "$rc" -ne 0 ] && [ -z "$(writes)" ] \
  && printf '%s' "$out" | grep -q 'check-runs of the latest PR (#7)'; then
  ok "$name (check-runs call fails)"
else
  bad "$name (check-runs call fails) (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

name="Scenario: ci and .github are raised from first-time contributors"
reset
for r in ci .github; do
  mkset "$r" false null
  fx_put "repos/Rue-Asha/$r/actions/permissions/fork-pr-contributor-approval" '{"approval_policy":"first_time_contributors"}'
done
out=$("$script" apply --fork-approval ci .github 2>&1)
rc=$?
if [ "$rc" -eq 0 ] \
  && [ "$(writes)" = "PUT repos/Rue-Asha/ci/actions/permissions/fork-pr-contributor-approval
PUT repos/Rue-Asha/.github/actions/permissions/fork-pr-contributor-approval" ] \
  && [ "$(grep -c '^BODY {"approval_policy":"all_external_contributors"}$' "$GH_LOG")" = 2 ]; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

name="Scenario: The private repo is skipped"
reset
mkset Design-System true null
out=$("$script" apply --fork-approval Design-System 2>&1)
rc=$?
if [ "$rc" -eq 0 ] && [ -z "$(writes)" ] && ! grep -q fork-pr-contributor-approval "$GH_LOG" \
  && printf '%s' "$out" | grep -qx 'Design-System: private, fork-PR approval does not apply'; then
  ok "$name"
else
  bad "$name (rc=$rc, out: $out)"
fi

name="Scenario: Alerts and fixes are switched on"
reset
mkset Notes-Archive false null
fx_put repos/Rue-Asha/Notes-Archive/automated-security-fixes '{"enabled":false,"paused":false}'
out=$("$script" apply --security Notes-Archive 2>&1)
rc=$?
if [ "$rc" -eq 0 ] \
  && [ "$(writes)" = "PUT repos/Rue-Asha/Notes-Archive/vulnerability-alerts
PUT repos/Rue-Asha/Notes-Archive/automated-security-fixes" ]; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '))"
fi

name="Scenario: Already enabled is a reported no-op"
reset
mkset Notes-Archive false null
fx_put repos/Rue-Asha/Notes-Archive/vulnerability-alerts ''
fx_put repos/Rue-Asha/Notes-Archive/automated-security-fixes '{"enabled":true,"paused":false}'
out=$("$script" apply --security Notes-Archive 2>&1)
rc=$?
if [ "$rc" -eq 0 ] && [ -z "$(writes)" ] \
  && printf '%s' "$out" | grep -qx 'Notes-Archive: security settings unchanged'; then
  ok "$name"
else
  bad "$name (rc=$rc, writes: $(writes | tr '\n' ' '), out: $out)"
fi

name="Desired-state files are complete and pinned to GitHub Actions"
real=$PWD/ci/github-settings
base='security-baseline / workflow-lint|security-baseline / secret-scan'
expect() { # expect <repo> <private> <ruleset_id> <contexts joined by |>
  jq -e --arg repo "$1" --argjson priv "$2" --argjson id "$3" --arg ctx "$4" '
    .repo == $repo and .private == $priv and .ruleset_id == $id
    and .ruleset.name == "main" and .ruleset.target == "branch" and .ruleset.enforcement == "active"
    and .ruleset.conditions.ref_name.include == ["~DEFAULT_BRANCH"] and .ruleset.bypass_actors == []
    and ([.ruleset.rules[].type] | contains(["deletion", "non_fast_forward", "pull_request"]))
    and (.ruleset.rules[] | select(.type == "pull_request") | .parameters.required_approving_review_count) == 0
    and ([.ruleset.rules[] | select(.type == "required_status_checks")] as $r
      | if $ctx == "" then $r == []
        else ($r | length) == 1
          and ($r[0].parameters.strict_required_status_checks_policy == true)
          and ($r[0].parameters.required_status_checks | all(.integration_id == 15368))
          and ([$r[0].parameters.required_status_checks[].context] | sort) == ($ctx | split("|") | sort) end)
  ' "$real/$1.json" >/dev/null
}
app='checks / build-and-test|'"$base"'|security-baseline / dependency-review'
n=$(find "$real" -maxdepth 1 -name '*.json' | wc -l)
if [ "$n" -eq 9 ] \
  && expect Creative-Archive false null "$app" \
  && expect Life-Manager false 24460686 "$app" \
  && expect Notes-Archive false null "$app" \
  && expect Rues-Arcade false 24514889 "$app" \
  && expect Rues-Cooking-Hub false 25563035 "$app" \
  && expect Homelab-Managment false 24459531 "proof|$base|security-baseline / dependency-review" \
  && expect Design-System true null "test|$base" \
  && expect ci false null "$base|security-baseline / dependency-review" \
  && expect .github false null ""; then
  ok "$name"
else
  bad "$name ($n files)"
fi

name="Scenario: A repo without required checks is still checked"
reset
mkset ci false null "security-baseline / secret-scan"
mkset .github false null
for r in ci .github; do
  fx_put "repos/Rue-Asha/$r/rulesets" '[]'
  fx_put "repos/Rue-Asha/$r/pulls" '[{"number":7,"head":{"sha":"abc123"}}]'
  fx_put "repos/Rue-Asha/$r/commits/abc123/check-runs" '{"check_runs":[{"name":"security-baseline / secret-scan"}]}'
  fx_put "repos/Rue-Asha/$r/actions/permissions/fork-pr-contributor-approval" '{"approval_policy":"all_external_contributors"}'
done
out=$("$script" check 2>&1)
rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q '^\.github: .*ruleset' \
  && printf '%s' "$out" | grep -q '^\.github: .*security' \
  && printf '%s' "$out" | grep -q '^\.github: .*fork-PR'; then
  ok "$name"
else
  bad "$name (rc=$rc, out: $out)"
fi

[ "$failed" -eq 0 ]
