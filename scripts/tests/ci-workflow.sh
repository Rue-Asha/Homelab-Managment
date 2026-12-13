#!/usr/bin/env bash
# Structural tests for .github/workflows/ci.yml, .github/dependabot.yml and
# scripts/ci/install-toolchain.sh, run by proof.sh. Each scenario is a name from
# the ci-pipeline and ci-fleet specs.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT

failed=0

# check <scenario> <python snippet using wf, deploy, dep, toolchain, role, hosted>; exit 0 = pass
check() {
  local name=$1 code=$2 out
  if out=$(python3 - <<PY 2>&1
import re, sys, yaml
def load(p):
    with open(p) as f:
        return yaml.safe_load(f)
def on(w):
    return w.get("on", w.get(True))
wf = load(".github/workflows/ci.yml")
deploy = load(".github/workflows/deploy.yml")
dep = load(".github/dependabot.yml")
ci_text = open(".github/workflows/ci.yml").read()
install = open("scripts/ci/install-toolchain.sh").read() if __import__("os").path.exists("scripts/ci/install-toolchain.sh") else ""
role = open("ansible/roles/check_runner/defaults/main.yml").read()
jobs = wf["jobs"]
PICKED = "\${{ fromJSON(needs.pick.outputs.runner || '\"ubuntu-24.04\"') }}"
$code
PY
  ); then
    echo "ok: $name"
  else
    echo "FAIL: $name"
    printf '%s\n' "$out" | sed 's/^/    /'
    failed=1
  fi
}

check "Scenario: CI triggers on pull requests only" '
t = on(wf)
assert list(t) == ["pull_request"], t
assert t["pull_request"]["branches"] == ["main"]
assert "push" not in t
assert "push" in on(deploy)
assert wf["concurrency"]["group"] == "ci-${{ github.event.pull_request.number }}"
assert wf["concurrency"]["cancel-in-progress"] is True
'

check "Scenario: Check jobs wait for the pick" '
pick = jobs["pick"]
assert re.fullmatch(r"Rue-Asha/ci/\.github/workflows/picker\.yml@[0-9a-f]{40}", pick["uses"]), pick["uses"]
assert re.search(r"picker\.yml@[0-9a-f]{40} # v1\.4\.0$", ci_text, re.M)
proof = jobs["proof"]
assert proof["needs"] == "pick" or proof["needs"] == ["pick"]
assert proof["runs-on"] == PICKED, proof["runs-on"]
sb = jobs["security-baseline"]
assert "needs" not in sb
assert "runner" not in (sb.get("with") or {}), sb.get("with")
assert "needs.pick" not in yaml.safe_dump(sb), sb
assert re.fullmatch(r"Rue-Asha/ci/\.github/workflows/security-baseline\.yml@[0-9a-f]{40}", sb["uses"])
assert sb["uses"].split("@")[1] == pick["uses"].split("@")[1], "one repo pins one ci release"
'

check "Scenario: The pick job grants what the picker requests" '
assert jobs["pick"].get("permissions") == {"contents": "read", "actions": "read"}, jobs["pick"].get("permissions")
'

check "Scenario: A pick job that fails still runs the checks" '
assert str(jobs["proof"]["if"]).replace(" ", "") == "${{!cancelled()}}", jobs["proof"].get("if")
assert "\"ubuntu-24.04\"" in jobs["proof"]["runs-on"] and "||" in jobs["proof"]["runs-on"]
'

check "Scenario: only the pick job reads secrets" '
for job_id, job in jobs.items():
    refs = set(re.findall(r"secrets\.([A-Za-z0-9_]+)", yaml.safe_dump(job)))
    refs.discard("GITHUB_TOKEN")
    if job_id == "pick":
        assert refs == {"RUNNER_PICKER_APP_ID", "RUNNER_PICKER_APP_KEY"}, refs
    else:
        assert not refs, (job_id, refs)
assert "secrets: inherit" not in ci_text
'

check "Scenario: role and hosted proof read the same pins" '
assert "ci/toolchain.env" in install and "ci/requirements.txt" in install
assert not re.search(r"\d+\.\d+\.\d+", install), "install script hard-codes a version"
assert not re.search(r"\b[0-9a-f]{64}\b", install)
for key in ("TERRAFORM_VERSION", "TERRAFORM_SHA256", "TFLINT_VERSION", "TFLINT_SHA256"):
    assert key in install, key
    assert re.search(r"lookup\(.ansible\.builtin\.ini., .%s type=properties file=. ~ check_runner_toolchain_file" % key, role), key
assert "ci/toolchain.env" in role or "toolchain.env" in role
hosted = [s for s in jobs["proof"]["steps"] if s.get("if") == "runner.environment == \x27github-hosted\x27"]
assert any("scripts/ci/install-toolchain.sh" in s.get("run", "") for s in hosted), "no hosted install step"
assert not re.search(r"terraform_version|tflint_version|1\.15\.9|0\.64\.0", ci_text), "ci.yml hard-codes a pin"
other = [s for s in jobs["proof"]["steps"] if s not in hosted]
assert not any("install-toolchain" in s.get("run", "") for s in other)
'

check "Scenario: One grouped monthly actions entry" '
ups = dep["updates"]
assert len(ups) == 1, ups
u = ups[0]
assert u["package-ecosystem"] == "github-actions"
assert u["schedule"]["interval"] == "monthly"
assert len(u["groups"]) == 1
g = next(iter(u["groups"].values()))
assert g["patterns"] == ["*"], g
'

# The script refuses a download whose checksum does not match.
mkdir -p "$dir/bin" "$dir/tmp"
cat >"$dir/bin/curl" <<'STUB'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do
  [ "$1" = -o ] && { printf 'not the real archive' >"$2"; exit 0; }
  shift
done
exit 1
STUB
chmod +x "$dir/bin/curl"
if out=$(PATH="$dir/bin:$PATH" RUNNER_TEMP="$dir/tmp" GITHUB_PATH="$dir/path" scripts/ci/install-toolchain.sh 2>&1); then
  echo "FAIL: install-toolchain refuses a checksum mismatch (exited 0)"
  failed=1
elif ! grep -qi 'checksum\|FAILED' <<<"$out"; then
  echo "FAIL: install-toolchain refuses a checksum mismatch (no checksum error)"
  printf '%s\n' "$out" | sed 's/^/    /'
  failed=1
else
  echo "ok: install-toolchain refuses a checksum mismatch"
fi

[ "$failed" -eq 0 ]
