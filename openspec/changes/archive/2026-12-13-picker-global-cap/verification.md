verified-at: 6401ad2 / a220165

Round 3 (after the fixer round). Both repos clean at the verified tips (untracked graphify-out/ ignored). Flake check: ci `bin/proof` ran 3 times, all exit 0, 282 `ok` lines each.

## Layer 1

ci `bin/proof` (run 1, exit 0, wall 13 s, tail):

```
ok   Scenario: No App credentials send the job to hosted (no secrets, no mint)
ok   Scenario: No App credentials send the job to hosted (one secret, no mint)
ok   Scenario: No App credentials send the job to hosted (both secrets, mint)
ok   Scenario: No App credentials send the job to hosted (the script gets the minted token and its outcome)
ok   Scenario: The token covers exactly the six repos (owner)
ok   Scenario: The token covers exactly the six repos (repositories)
ok   Scenario: The token covers exactly the six repos (only the two read permissions)
ok   Scenario: The token covers exactly the six repos (the pick step reads the same six)
ok   Scenario: The token covers exactly the six repos (no GH_TOKEN in the pick step)
ok   Scenario: The token covers exactly the six repos (pick job permissions)
ok   Scenario: Callers without a limit get 2 (input)
ok   Scenario: Callers without a limit get 2 (passed to the script)
ok   Scenario: Self-check runs on pull requests only (triggers)
ok   Scenario: Self-check runs on pull requests only (branches)
ok   Scenario: Self-check runs on pull requests only (supersede group)
ok   Scenario: One grouped monthly actions entry (one entry, github-actions at /)
ok   Scenario: One grouped monthly actions entry (monthly)
ok   Scenario: One grouped monthly actions entry (one group matching everything)
ok   Scenario: One grouped monthly actions entry (no npm entry)
== actionlint
```

Homelab `scripts/proof.sh --all` (exit 0, wall 218 s, 39 sensors, 0 failed, tail):

```
PASS: github-settings fixtures
PASS: ci-workflow fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 39 sensor(s), 0 failed
exit 0 wall 218
```

Flake check, ci `bin/proof`: run 1 13 s, run 2 18 s, run 3 14 s; all exit 0, 282 ok, no failures.

## Layer 2

Evidence names: ci lines are `ok   Scenario: <title> (...)` in the ci run. Homelab's proof prints one `PASS:` line per fixture group, not per test name; the named tests exist in the files and run inside the PASS group.

| Scenario | proof | Evidence |
|---|---|---|
| The App has nothing but runner and Actions read access | manual | checklist |
| The six repos hold the picker secrets | manual | checklist |
| The key never lands on check01 | manual | checklist |
| An idle homelab runner is picked | unit + manual | ci `ok Scenario: An idle homelab runner is picked` (output, summary, exit 0) |
| A busy runner sends the job to hosted | unit | ci ok (3 lines) |
| A queued job for the label sends the job to hosted | unit | ci ok (4 lines) |
| An offline runner sends the job to hosted | unit | ci ok (3 lines) |
| No App credentials send the job to hosted | unit + manual | ci ok in pick-runner.sh and workflows.sh (4 lines) |
| An API error or timeout sends the job to hosted | unit | ci ok (10 lines) |
| Two PRs at once | manual | checklist |
| The picker never checks out PR code | unit | ci ok (4 lines) |
| The picker needs only tools check01 has | unit | ci ok (3 lines); Homelab `scripts/tests/check-runner-instances.sh:210` inside `PASS: check-runner-instances fixtures` (name not printed) |
| Check jobs wait for the pick | unit | Homelab `scripts/tests/ci-workflow.sh:54` inside `PASS: ci-workflow fixtures` (name not printed); apps' workflows.test.ts is outside both proofs |
| The pick job grants what the picker requests | unit | Homelab `ci-workflow.sh:69` inside `PASS: ci-workflow fixtures` (name not printed); apps outside both proofs |
| A pick job that fails still runs the checks | unit + manual | Homelab `ci-workflow.sh:73` inside `PASS: ci-workflow fixtures` (name not printed); apps outside both proofs |
| The baseline stays on hosted | unit + manual | via "Check jobs wait for the pick" (as above) |
| The check names stay | unit + manual | apps' workflows.test.ts, outside both proofs; manual checklist |
| A PR shows the picker's decision | manual | checklist |
| A Dependabot PR runs on hosted | manual | checklist |
| The cap is reached | unit | ci ok (4 lines) |
| One below the cap the own rules decide | unit | ci ok (2 lines) |
| An earlier over-pick shows the real count | unit | ci ok (1 line) |
| Busy runners and queued jobs in other repos count | unit | ci ok (3 lines) |
| Offline runners and other labels are not counted | unit | ci ok (1 line) |
| A running job is not counted twice | unit | ci ok (2 lines) |
| Each list call reads one page of 100 | unit | ci ok (3 lines) |
| Two PRs in different repos at once | manual | checklist (R-4) |
| Callers without a limit get 2 | unit | ci ok (3 lines: input, passed to script, script cap) |
| A bad limit falls back to 2 with a note | unit | ci ok (12 lines) |
| A caller's limit replaces the default | unit | ci ok (2 lines) |
| The token covers exactly the six repos | unit | ci ok (6 lines) |
| Every call uses the App token | unit | ci ok (3 lines) |
| A failed call in another repo sends the job to hosted | unit | ci ok (4 lines) |
| The App lacks Actions read | unit + manual | ci `ok Scenario: The App lacks Actions read (mint refused)` |
| An unparsable answer sends the job to hosted | unit | ci ok (4 lines) |
| The token stays off every command line | unit | ci ok (3 lines) |
| A re-check that reaches the cap sends the job to hosted | unit | ci ok (output, summary) |
| A re-check below the cap keeps the homelab pick | unit | ci ok (3 lines) |
| A failed re-check sends the job to hosted | unit | ci ok |
| The documented default invocation picks with the defaults | unit | ci ok (4 lines) |
| The pick stays inside its time budget | unit | ci ok (4 lines) |
| The call budget is documented | manual | checklist (README `## picker`, doc review at Gate 2) |
| The runner is inspected (check-runner) | manual | checklist |
| The role is searched for deploy credentials | unit | Homelab `PASS: check runner role has no deploy credentials` |

Gaps: none in the strict sense (no scenario lacks a test or manual line). Observations: (a) Homelab's proof does not print per-scenario names, so the three ci-workflow.sh scenarios and the check-runner-instances.sh scenario are wired only through their group PASS line; (b) the apps' `scripts/workflows.test.ts` evidence named in four scenario proof lines lives in other repos and is covered by neither proof here (rollout repin PRs).

## Manual checklist (docs/ci-rollout.md "picker-global-cap rollout")

Run order R-1 to R-4, each step asks Rue first:
- [ ] R-1 Grant Actions: read to the picker App, accept the request, read back permissions (`actions`, `administration` read plus `metadata`).
- [ ] R-2 After the ci PR merges, tag v1.4.0 on origin/main, push only the tag, note the SHA.
- [ ] R-3 Repin one repo at a time (five apps, Homelab in its own PR, Design-System baseline only), wait for CI and merge before the next; release.yml pins untouched.
- [ ] R-4 With check01 idle, open PRs in two repos at once: at most 2 check jobs on check01 (jitter window can exceed), rejected picks read `homelab cap reached: ...`.
- [ ] After rollout checks (docs/ci-rollout.md "After the rollout: manual checks"): App permissions and secrets, key not on check01, idle-fleet pick summary, two PRs in one repo, baseline on hosted, check names, Dependabot hosted, failed pick still runs checks, Homelab CI on a PR, check01 runner inspection.
- [ ] Doc review: ci README `## picker` states the call budget (6 runner, 12 run-list, jobs per run, two counts, 10 s timeout, 90 s budget).

## Diffstat

Homelab `git diff --stat main...HEAD` (before this file's update): 11 files, 722 insertions, 27 deletions (docs/check-runner.md, docs/ci-rollout.md, change dir).

ci `git diff --stat origin/main...HEAD`: 5 files, 512 insertions, 73 deletions (picker.yml, README.md, scripts/pick-runner.sh, tests/pick-runner.sh, tests/workflows.sh).

## Review

Fresh-context reviews, three rounds (opus, no session context). Verified at ci 6401ad2 / Homelab a220165; the last fix round (ci ef2b30c, Homelab faeec09) was proven green by the fixer (ci `bin/proof` 2x, Homelab `proof.sh --all`) and not re-verified by a separate round.

Round 1
- Docs/spec/test said a missing Actions: read gives 403 on run lists; GitHub refuses the mint instead (`App token mint failed`) → fixed (spec scenario, test, docs).
- Budget test flaky on bash 5.2 (`SECONDS` granularity) → fixed (DEBUG trap pins SECONDS).
- Jitter test could skip the wait → fixed (seeded non-zero wait).
- Empty/unparsable 2xx body counted as 0 → fixed (hosted, 4 tests, new scenario).

Round 2
- The jitter + re-check does not close the cross-repo race: a pick's check job only gets the label after the pick job ends, so concurrent picks never see each other → Rue chose "widen jitter + document honestly": default jitter 0–15 s, every "soft by one job" claim removed.
- Jitter test measured `$SECONDS` boundaries → fixed (`$EPOCHREALTIME`).
- In-progress run-list failure untested → fixed (stub targets status, new test).
- Default-invocation test ran through the sourcing harness → fixed (plain `bash scripts/pick-runner.sh`, 20 s real-time bound).
- `max_homelab` above 2^63-1 errored → fixed (1–999, else default 2 + note).

Round 3
- Time budget holds: last call starts by ~81 s, ends by ~91 s, plus 10–20 s setup and ~2 s post steps stays under the 120 s job timeout (7–18 s spare). No change.
- Leftover hard-bound claims in docs, proposal, scope; stale design.md contract table (jitter 3, old regex) → fixed.
- Default runners fixture had lost the online busy `homelab-picker` runner (offline test weaker) → fixed; with the label filter broken in a scratch copy the offline test and 9 other scenarios go red.

Not changed: the summary note for an out-of-range limit reads "is not a whole number of at least 1; using 2" and does not name the upper bound 999 (spec and docs do). tasks.md keeps the original 0–3 s wording as a historical record.
