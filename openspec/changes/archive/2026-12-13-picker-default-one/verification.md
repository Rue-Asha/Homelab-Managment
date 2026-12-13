verified-at: 85fb9be / bec49bc

Layer 1, tips: ci `flow/picker-default-one` 85fb9be, Homelab `flow/picker-default-one` bec49bc. Tree clean (untracked graphify-out/ ignored).

## Layer 1

ci `bin/proof`: exit 0, 28s, 285 ok lines, 0 failures. Tail:
```
ok   Scenario: Self-check runs on pull requests only (triggers)
ok   Scenario: Self-check runs on pull requests only (branches)
ok   Scenario: Self-check runs on pull requests only (supersede group)
ok   Scenario: One grouped monthly actions entry (one entry, github-actions at /)
ok   Scenario: One grouped monthly actions entry (monthly)
ok   Scenario: One grouped monthly actions entry (one group matching everything)
ok   Scenario: One grouped monthly actions entry (no npm entry)
== actionlint
```
Homelab `scripts/proof.sh --all`: exit 0, 227s. Tail:
```
PASS: ci-workflow fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 39 sensor(s), 0 failed
```
Flake check, ci `bin/proof` two more runs: run 2 exit 0 21s, run 3 exit 0 25s; both 285 ok, the ok lines identical to run 1.

## Layer 2

Delta scenarios (all 22; "ok xN" = number of matching `ok   Scenario: <title> (...)` lines in ci `bin/proof`):

| Scenario | proof | Evidence |
|---|---|---|
| Check jobs wait for the pick | unit (app repos, repin branches) | not in this change's proof; `scripts/tests/ci-workflow.sh` in Homelab names it, ci-workflow fixtures PASS |
| Callers pin v1.4.1 | unit + manual | rollout (repin branches, R-2); manual |
| The pick job grants what the picker requests | unit (Homelab) | `scripts/tests/ci-workflow.sh` names it; ci-workflow fixtures PASS |
| A pick job that fails still runs the checks | unit + manual | `scripts/tests/ci-workflow.sh` names it; ci-workflow fixtures PASS; manual live |
| The baseline stays on hosted | unit + manual | via "Check jobs wait for the pick"; manual |
| The check names stay | unit + manual | app repos; manual |
| A PR shows the picker's decision | manual | rollout |
| A Dependabot PR runs on hosted | manual | rollout |
| The cap is reached | unit | ci `tests/pick-runner.sh` ok x4 |
| One below the cap the own rules decide | unit | ci `tests/pick-runner.sh` ok x2 |
| An earlier over-pick shows the real count | unit | ci `tests/pick-runner.sh` ok x1 |
| At the default the own busy runner or queued job reaches the cap | unit | ci `tests/pick-runner.sh` ok x2 |
| Busy runners and queued jobs in other repos count | unit | ok x3 |
| Offline runners and other labels are not counted | unit | ok x1 |
| A running job is not counted twice | unit | ok x2 |
| Each list call reads one page of 100 | unit | ok x3 |
| Two PRs in different repos at once | manual | R-4 |
| Callers without a limit get 1 | unit | `tests/workflows.sh` (input, passed to the script) ok x2 and `tests/pick-runner.sh` ok x1 |
| A bad limit falls back to 1 with a note | unit | ok x12 (0, abc, 1000, 99999999999999999999 cases) |
| A caller's limit replaces the default | unit | ok x3 |
| The docs name the default 1 | manual | doc review at Gate 2 |

Rows 1 to 6 proof outside ci: the apps' tests and Homelab's `ci-workflow.sh` are part of the unchanged part of the modified requirement, not this change's build; "Callers pin v1.4.1" only goes green on the repin branches.

Gaps: none. Every unit scenario of this change has a passing named test; scenario titles match test names exactly.

Main-spec scenarios the delta did not modify (25): the unit ones still have passing tests (A busy runner, An idle homelab runner is picked, An offline runner, A queued job, A re-check below/that reaches the cap, A failed re-check, A failed call in another repo, An unparsable answer, An API error or timeout, Every call uses the App token, The token covers exactly the six repos, The token stays off every command line, No App credentials, The picker needs only tools check01 has, The picker never checks out PR code, The pick stays inside its time budget, The App lacks Actions read, The documented default invocation picks with the defaults). Manual in the main spec, no test expected: Two PRs at once, The App has nothing but runner and Actions read access, The call budget is documented, The key never lands on check01, The six repos hold the picker secrets. No test silently renamed or dropped. The delta renames "Callers without a limit get 2" and "A bad limit falls back to 2 with a note" to the "... 1" titles (intended) and keeps "Two PRs in different repos at once" (the line-59 "Two PRs at once" is a separate, unmodified scenario).

## Manual checklist (docs/ci-rollout.md "picker-default-one rollout")

- [ ] R-1 tag `v1.4.1` (annotated) on the ci PR merge commit, push only the tag, read back the SHA
- [ ] R-2 repin each repo to the v1.4.1 SHA with `# v1.4.1`, one at a time, wait for CI between repos (Creative-Archive #23, Life-Manager new PR, Notes-Archive #18, Rues-Arcade #66, Rues-Cooking-Hub #19, Homelab #105, Design-System #14)
- [ ] R-3 Rue merges each PR when green
- [ ] R-4 open two PRs in two repos at once, check01 idle: one job on check01, other summary `homelab cap reached: 1/1 busy`
- [ ] Gate 2 doc review: ci README `## picker`, `docs/check-runner.md`, `docs/ci-rollout.md` name default 1 and `# v1.4.1`
- [ ] Live: a failed/cancelled pick still runs checks; first Dependabot PR on hosted; check names `checks / build-and-test`, baseline x3, `pick / pick`

## Diffstat (origin/main..HEAD)

ci:
```
 .github/workflows/picker.yml |  6 +++---
 README.md                    | 16 ++++++++++-----
 scripts/pick-runner.sh       |  6 +++---
 tests/pick-runner.sh         | 47 ++++++++++++++++++++++++++------------------
 tests/workflows.sh           |  6 +++---
 5 files changed, 48 insertions(+), 33 deletions(-)
```

Homelab-Managment (before this commit):
```
 docs/check-runner.md                               |  17 ++-
 docs/ci-rollout.md                                 |  61 ++++++++++-
 openspec/changes/picker-default-one/.openspec.yaml |   2 +
 openspec/changes/picker-default-one/design.md      |   8 ++
 openspec/changes/picker-default-one/flow.yaml      |   5 +
 openspec/changes/picker-default-one/proposal.md    |  74 +++++++++++++
 openspec/changes/picker-default-one/scope.md       |  44 ++++++++
 .../picker-default-one/specs/runner-picker/spec.md | 118 +++++++++++++++++++++
 openspec/changes/picker-default-one/tasks.md       |  18 ++++
 9 files changed, 339 insertions(+), 8 deletions(-)
```

## Review

One fresh-context review round (opus, no session context) on ci 85fb9be / Homelab bec49bc, one fixer round. Verified at 85fb9be / bec49bc; the fixer commits (ci a5f83be, Homelab fac46a0 and a4b6472) were proven green by the fixer (ci `bin/proof`, Homelab `proof.sh --all`) and not re-verified by a separate round.

No blocking findings. No test weakened: the eight tests that gained `MAX_HOMELAB=2` on their run line keep fixtures and assertions, and each has a default-1 counterpart.

- Weak test: "Callers without a limit get 1 (input)" compared `str(default)` with `1`, so `default: 1` as a number would pass → fixed (compares the type too; red on a scratch copy with `default: 1`).
- Wording: R-2 said the cap of 1 "lets one" CI run use check01, which reads as a hard bound → fixed ("normally lets only one"; same text in tasks.md 1.6).
- Stale proof pointer: the main spec scenario "Two PRs at once" pointed at a test that only passes with `MAX_HOMELAB=2` → fixed (requirement carried into the delta as MODIFIED, only that scenario changed: second pick goes hosted with `homelab cap reached: 1/1 busy`; diffed against origin/main).

Not changed: README pin examples outside `## picker` (lines 25 and 76) stay `# v1.4.0` (Rue declined).
