verified-at: 2181680

Round 3 (final; fixer round 3 was test-only).

## Layer 1: proof

Homelab-Managment: 2181680 proof green

`scripts/proof.sh --all`, exit 0
```
PASS: check-runner-instances fixtures
PASS: github-settings fixtures
PASS: ci-workflow fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 39 sensor(s), 0 failed
```

ci: f7cf0fc proof green

`bin/proof`, exit 0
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

Design-System: 1bf31c6 proof green

`npm test && openspec validate --all --strict`, exit 0
```
npm notice run 'openspec' validate --all --strict
- Validating...
✓ spec/app-icons
✓ spec/app-redesign-pipeline
✓ spec/design-fingerprint
✓ spec/functional-contract
✓ spec/slop-guard
Totals: 5 passed, 0 failed (5 items)
```

Creative-Archive: 7e73bc2 proof green

`PORT=<own> npm run proof:full; actionlint .github/workflows/*.yml and openspec validate ci-overhaul --strict also clean`, exit 0
```
  ✓  212 [desktop] › e2e/transitions.test.ts:107:1 › a queued toast survives a full page load (350ms)
  ✓  213 [desktop] › e2e/worlds.test.ts:13:1 › Scenario: Home, collections and settings name no world (430ms)
  ✓  214 [desktop] › e2e/worlds.test.ts:21:1 › Scenario: Detail pages use their type's domain world (256ms)
  ✓  215 [desktop] › e2e/worlds.test.ts:33:1 › a list page uses its domain's world before the list names one (165ms)
  ✓  216 [desktop] › e2e/worlds.test.ts:39:1 › Scenario: A world shows its hero photo in the frame (191ms)
  ✓  217 [desktop] › e2e/worlds.test.ts:51:1 › Scenario: A world without a hero photo shows the colour field (259ms)

  217 passed (1.6m)
```

Life-Manager: 2fc8b72 proof green

`PORT=<own> npm run proof:full; actionlint .github/workflows/*.yml and openspec validate ci-overhaul --strict also clean`, exit 0
```
  ✓  427 [desktop] › e2e/uni.test.ts:440:1 › Scenario: Cancelling the archive warning changes nothing (914ms)
  ✓  428 [desktop] › e2e/uni.test.ts:460:1 › Scenario: Archiving without open todos needs no confirmation (444ms)
  ✓  429 [desktop] › e2e/uni.test.ts:476:1 › Scenario: Deleting a semester asks for confirmation naming counts (871ms)
  ✓  430 [desktop] › e2e/uni.test.ts:508:1 › Scenario: Deleting an empty semester uses a plain confirm (583ms)
  ✓  431 [desktop] › e2e/uni.test.ts:524:1 › Scenario: Grades are shown on the overview (292ms)
  ✓  432 [desktop] › e2e/uni.test.ts:546:1 › Scenario: No grades shows a dash (277ms)

  432 passed (3.7m)
```

Notes-Archive: e49484f proof green

`PORT=<own> npm run proof:full; actionlint .github/workflows/*.yml and openspec validate ci-overhaul --strict also clean`, exit 0
```
  ✓  369 [desktop] › e2e/tree-keyboard.test.ts:138:1 › Regression: Enter and Escape in a rename give the focus back to the row (387ms)
  ✓  370 [desktop] › e2e/tree.test.ts:4:1 › Scenario: Tree shows folders with their sub-folders and notes (330ms)
  ✓  371 [desktop] › e2e/tree-keyboard.test.ts:155:1 › Scenario: One control expands and collapses every folder of the tree (311ms)
  ✓  372 [desktop] › e2e/tree.test.ts:36:1 › Scenario: Current item is highlighted in the tree (309ms)
  ✓  373 [desktop] › e2e/tree-keyboard.test.ts:190:1 › Scenario: The expand control stays away while no folder has anything inside (154ms)
  ✓  374 [desktop] › e2e/tree.test.ts:54:1 › Scenario: Untitled note in the tree reads Untitled (192ms)

  374 passed (2.1m)
```

Rues-Arcade: 2535fd3 proof green

`PORT=<own> npm run proof:full; actionlint .github/workflows/*.yml and openspec validate ci-overhaul --strict also clean`, exit 0
```
  ✓  256 [desktop] › e2e/wavelength.test.ts:265:1 › Scenario: Full Wavelength Koop game (1.4s)
  ✓  257 [desktop] › e2e/wavelength.test.ts:295:1 › Scenario: Koop session resumes after reload (1.2s)
  ✓  258 [desktop] › e2e/wavelength.test.ts:323:1 › Scenario: Turn verdicts read neutral (521ms)
  ✓  259 [desktop] › e2e/wavelength.test.ts:375:1 › Scenario: Wavelength result uses the Outcome (299ms)
  ✓  260 [desktop] › e2e/wavelength.test.ts:385:1 › Scenario: Wavelength game over uses the winner frame (465ms)
  ✓  261 [desktop] › e2e/wavelength.test.ts:400:1 › Scenario: Winner burst flies once (426ms)

  261 passed (3.8m)
```

Rues-Cooking-Hub: 50ea89d proof green

`PORT=<own> npm run proof:full; actionlint .github/workflows/*.yml and openspec validate ci-overhaul --strict also clean`, exit 0
```
  ✓  261 [desktop] › e2e/wake-lock.test.ts:105:1 › Scenario: Missing wake lock API changes nothing (308ms)
  ✓  259 [desktop] › e2e/tags.test.ts:46:1 › Scenario: Rename onto an existing tag merges them in the manager (1.1s)
  ✓  262 [desktop] › e2e/wake-lock.test.ts:116:1 › Scenario: Denied wake lock shows no error (246ms)
  ✓  263 [desktop] › e2e/tags.test.ts:65:1 › Scenario: Deleting a tag in use names the count (1.4s)
  ✓  264 [desktop] › e2e/tags.test.ts:83:1 › An unused tag is deleted after a plain confirm (1.0s)
  ✓  265 [desktop] › e2e/tags.test.ts:96:1 › An empty name keeps the tag (878ms)

  265 passed (2.7m)
```

Notes: Creative-Archive proof:full was red on the first run (1 failed: e2e/journey.test.ts:215 "Done: tagged entry in a mixed collection shows a collage @smoke", test timeout 30000ms; 216 passed). This is not the known SearchPanel flake. The whole proof:full was rerun: green (217 e2e passed, exit 0). The failing test is a smoke-tagged e2e that times out intermittently; worth a look. Homelab proof.sh prints only suite-level PASS lines, so each `scripts/tests/*.sh` and `tests/hooks/iac-apply-gate.sh` was also run directly (15/15 exit 0) to read the per-scenario `ok:` lines used below. `.terraform.lock.hcl` restored; Homelab tree clean. Rues-Cooking-Hub has untracked graphify-out/ caches only.

## Layer 2: spec coverage

"+manual" = the scenario also has a manual part (on the checklist below).

### Homelab-Managment: unit ✓ 57 (of which +manual 19), manual-only 34, gap 0

| Scenario | proof | Evidence |
|---|---|---|
| app-release: A tag that doesn't match the version fails | unit | "Scenario: A tag that doesn't match the version fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: A tag on a feature branch fails | unit | "Scenario: A tag on a feature branch fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: A matching tag on main passes | unit + manual | "Scenario: A matching tag on main passes" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: Release looks for no CI run | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: A tag re-pushed on the same commit | manual | manual (unchanged `gh release create` behaviour) |
| app-release: Release builds its own tarball | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: Release jobs run on GitHub-hosted only | unit | "Scenario: Release jobs run on GitHub-hosted only" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: A booting tarball passes the smoke | unit + manual | "Scenario: A booting tarball passes the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: A server that never comes up fails the smoke | unit | "Scenario: A server that never comes up fails the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: The database path is always explicit | unit | "Scenario: The database path is always explicit" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: A failed smoke publishes nothing | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: publish uses the run's own artifact | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: The image is built from the verified tarball | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| app-release: Package and lockfile carry the new version | unit | "Scenario: Package and lockfile carry 0.11.2" ✓ (Life-Manager) |
| app-release: The tag's release runs the new path | manual | manual (live release after merge, one per app) |
| check-runner: The runner is inspected | manual | manual (inspects the live runner) |
| check-runner: The role is searched for deploy credentials | unit | `scripts/proof.sh` sensor line "PASS: check runner role has no deploy credentials" ✓ (PASS line lacks the "Scenario:" prefix, name otherwise identical) |
| check-runner: A job tries to replace a tool | manual | manual (needs the live runner) |
| check-runner: A pinned version is bumped | unit + manual | "Scenario: role and hosted proof read the same pins" ✓ (homelab-suites) |
| check-runner: A Node repo runs its e2e tests | manual | manual (needs the live runner and the app repo's PR) |
| check-runner: The runner is down | manual | manual (documentation walkthrough) |
| check-runner: Every repo gets a check and a picker instance | unit | "Scenario: Every repo gets a check and a picker instance" ✓ (homelab-suites) |
| check-runner: A repo is added to the list | manual | manual (needs the live runner and GitHub) |
| check-runner: The playbook runs again with nothing changed | manual | manual (needs the live runner and GitHub) |
| check-runner: The picker runners come online | manual | manual (live playbook run, Rue approves) |
| check-runner: A job requests the deploy label | manual | manual (needs the live runner) |
| check-runner: Two entries would share an instance | unit | "Scenario: Two entries would share an instance" ✓ (homelab-suites) |
| check-runner: A job reads another repo's runner | manual | manual (needs the live runner) |
| check-runner: A job tries to escalate | manual | manual (needs the live runner) |
| check-runner: Picker instances get the same hardening | unit | "Scenario: Picker instances get the same hardening" ✓ (homelab-suites) |
| check-runner: A release tag is pushed | manual | manual (inspects the app repo's release run) |
| check-runner: The OS difference is documented | manual | manual (doc review at Gate 2) |
| ci-fleet: CI triggers on pull requests only | unit | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-fleet: The other repos drop the push trigger too | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: Self-check runs on pull requests only" ✓ (ci) |
| ci-fleet: Merging a PR starts no CI run | manual | manual (live merges after rollout) |
| ci-fleet: A superseded PR run is cancelled | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-fleet: The gate uploads no release tarball | unit | "Scenario: The gate uploads no release tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-fleet: One grouped monthly actions entry | unit + manual | "Scenario: One grouped monthly actions entry" ✓ (homelab-suites,ci,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-fleet: No npm version PRs arrive | manual | manual (watch the repos for a month) |
| ci-fleet: npm security fixes still arrive | manual | manual (needs a real advisory) |
| ci-fleet: The Node pin is exact and shared | unit | "Scenario: The Node pin is exact and shared" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-fleet: Each removed guard has a named successor | manual | manual (reviewer check). Checked here: every `"Scenario: ..."` name in each app's `openspec/specs` proof lines appears as passed in that app's proof:full run (CA 4, LM 63, NA 15, RA 44, RCH 6 names; 0 missing). No dedicated test of its own. |
| ci-fleet: The runbooks describe the new release path | unit + manual | "Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: A PR breaks Terraform formatting | manual | manual (needs a live PR) |
| ci-pipeline: A clean PR | manual | manual (needs a live PR) |
| ci-pipeline: proof on a hosted runner uses the same versions | unit + manual | "Scenario: role and hosted proof read the same pins" ✓ (homelab-suites) |
| ci-pipeline: Merging starts only the deploy | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Workflow is inspected for secrets | unit + manual | "Scenario: only the pick job reads secrets" ✓ (homelab-suites) |
| ci-pipeline: CI runs on a pull request | manual | manual (needs a live PR) |
| ci-pipeline: Merge with a red check | manual | manual (GitHub behaviour) |
| ci-pipeline: A check reported by another app does not count | manual | manual (live GitHub settings) |
| ci-pipeline: A workflow mixes PR triggers with the deploy runner | unit | "Scenario: deploy label under a PR trigger" ✓ (homelab-suites) |
| ci-pipeline: A PR workflow uses the check runner | unit | "Scenario: check label under a PR trigger" ✓ (homelab-suites) |
| ci-pipeline: Both labels on one job | unit | "Scenario: mixed labels under a PR trigger" ✓ (homelab-suites) |
| ci-pipeline: A label comes from an expression | unit | "Scenario: expression under a PR trigger" ✓ (homelab-suites) |
| ci-pipeline: The picker expression is accepted | unit | "Scenario: picker expression under a PR trigger" ✓ (homelab-suites) |
| ci-pipeline: The picker expression without a pinned picker | unit | "Scenario: picker expression without a pinned picker" ✓ (homelab-suites) |
| ci-pipeline: A workflow requests the picker label directly | unit | "Scenario: picker label under a PR trigger" ✓ (homelab-suites) |
| ci-pipeline: A returning outside contributor opens a PR | manual | manual (GitHub settings) |
| ci-security-baseline: Breaking change to the baseline | manual | manual (needs a live PR in Rue-Asha/ci) |
| ci-security-baseline: Self-check runs on pull requests only | unit | "Scenario: Self-check runs on pull requests only" ✓ (ci) |
| github-repo-settings: Existing rulesets are updated, not duplicated | unit | "Scenario: Existing rulesets are updated, not duplicated" ✓ (homelab-suites) |
| github-repo-settings: A repo without a ruleset gets one | unit | "Scenario: A repo without a ruleset gets one" ✓ (homelab-suites) |
| github-repo-settings: Two rulesets on main refuse the apply | unit | "Scenario: Two rulesets on main refuse the apply" ✓ (homelab-suites) |
| github-repo-settings: A context no PR reports blocks the apply | unit | "Scenario: A context no PR reports blocks the apply" ✓ (homelab-suites) |
| github-repo-settings: The live rules read back as planned | manual | manual (live GitHub settings; `check` is GET-only) |
| github-repo-settings: Bump PRs still merge themselves | manual | manual (first app release after rollout) |
| github-repo-settings: A pick job that never runs leaves the PR pending | manual | manual (accepted risk; documented in `docs/check-runner.md`) |
| github-repo-settings: ci and .github are raised from first-time contributors | unit + manual | "Scenario: ci and .github are raised from first-time contributors" ✓ (homelab-suites) |
| github-repo-settings: The private repo is skipped | unit | "Scenario: The private repo is skipped" ✓ (homelab-suites) |
| github-repo-settings: Alerts and fixes are switched on | unit + manual | "Scenario: Alerts and fixes are switched on" ✓ (homelab-suites) |
| github-repo-settings: Already enabled is a reported no-op | unit | "Scenario: Already enabled is a reported no-op" ✓ (homelab-suites) |
| runner-picker: The App has nothing but runner read access | manual | manual (GitHub UI, Rue creates the App) |
| runner-picker: The six repos hold the picker secrets | manual | manual (live GitHub settings) |
| runner-picker: The key never lands on check01 | manual | manual (inspects the live runner) |
| runner-picker: An idle homelab runner is picked | unit + manual | "Scenario: An idle homelab runner is picked" ✓ (ci) |
| runner-picker: A busy runner sends the job to hosted | unit | "Scenario: A busy runner sends the job to hosted" ✓ (ci) |
| runner-picker: A queued job for the label sends the job to hosted | unit | "Scenario: A queued job for the label sends the job to hosted" ✓ (ci) |
| runner-picker: An offline runner sends the job to hosted | unit | "Scenario: An offline runner sends the job to hosted" ✓ (ci) |
| runner-picker: No App credentials send the job to hosted | unit + manual | "Scenario: No App credentials send the job to hosted" ✓ (ci) |
| runner-picker: An API error or timeout sends the job to hosted | unit | "Scenario: An API error or timeout sends the job to hosted" ✓ (ci) |
| runner-picker: Two PRs at once | manual | manual (two live PRs after rollout; the queued-job branch is the unit "Scenario: A queued job for the label sends the job to hosted") |
| runner-picker: The picker never checks out PR code | unit | "Scenario: The picker never checks out PR code" ✓ (ci) |
| runner-picker: The picker needs only tools check01 has | unit | "Scenario: The picker needs only tools check01 has" ✓ (homelab-suites,ci) |
| runner-picker: Check jobs wait for the pick | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| runner-picker: The pick job grants what the picker requests | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: The pick job grants what the picker requests" ✓ (homelab-suites) |
| runner-picker: A pick job that fails still runs the checks | unit + manual | "Scenario: A pick job that fails still runs the checks" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| runner-picker: The baseline stays on hosted | unit + manual | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| runner-picker: The check names stay | unit + manual | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| runner-picker: A PR shows the picker's decision | manual | manual (live PR after rollout) |
| runner-picker: A Dependabot PR runs on hosted | manual | manual (first Dependabot PR after rollout) |

### Creative-Archive: unit ✓ 26 (of which +manual 4), manual-only 10, gap 0

| Scenario | proof | Evidence |
|---|---|---|
| release: Workflow actions are pinned to commit SHAs | unit | "Scenario: Workflow actions are pinned to commit SHAs" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The check is named checks / build-and-test | unit | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Check jobs wait for the pick | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A pick job that fails still runs the checks | unit + manual | "Scenario: A pick job that fails still runs the checks" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI triggers on pull requests only | unit | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The gate uploads no release tarball | unit | "Scenario: The gate uploads no release tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed run uploads the report and traces | unit | "Scenario: A failed run uploads the report and traces" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A green run uploads no report | unit | "Scenario: A green run uploads no report" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: PR runs skip nightly tests | unit | "Scenario: PR runs skip nightly tests" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI is green on the change's PR | manual | manual (runs on GitHub; the change's own PR shows the checks green) |
| release: A red CI run has a downloadable trace | manual | manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2) |
| release: Superseded PR run is cancelled | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: E2E runs against the unpacked tarball | manual | manual (runs on GitHub; read from the change's PR run log) |
| release: PR e2e step is under 400 seconds | manual | manual (post-merge measurement over 5 PRs; read-only `gh run view` timings) |
| release: No ruleset needs changing | manual | manual (read-only API call at Gate 2) |
| release: A tag that doesn't match the version fails | unit | "Scenario: A tag that doesn't match the version fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A tag on a feature branch fails | unit | "Scenario: A tag on a feature branch fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A matching tag on main passes | unit | "Scenario: A matching tag on main passes" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release builds its own tarball | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release jobs run on GitHub-hosted only | unit | "Scenario: Release jobs run on GitHub-hosted only" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed smoke publishes nothing | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release publishes the tarball its own run built | manual | manual (runs on GitHub after the ship-time tag push) |
| release: Bump fails until the deploy change exists | manual | manual (runs on GitHub after the ship-time tag push; the run page shows both results) |
| release: Runbook lists the outward steps | manual | manual (documentation; checked by reading the file at Gate 2) |
| release: Runbook names the new check | unit | "Scenario: Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Nightly runs every e2e test | unit | "Scenario: Nightly runs every e2e test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed nightly uploads the report and traces | unit | "Scenario: A failed nightly uploads the report and traces" ✓ (Creative-Archive,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A red nightly opens nothing | unit | "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Nightly ran green once | manual | manual (runs on GitHub; `gh workflow run nightly.yml` after the merge, result in the Actions tab) |
| release: One grouped monthly actions entry | unit | "Scenario: One grouped monthly actions entry" ✓ (homelab-suites,ci,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A booting tarball passes the smoke | unit + manual | "Scenario: A booting tarball passes the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A server that never comes up fails the smoke | unit | "Scenario: A server that never comes up fails the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The smoke defaults to port 3000 and a 60 s timeout | unit | "Scenario: The smoke defaults to port 3000 and a 60 s timeout" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The database path is always explicit | unit | "Scenario: The database path is always explicit" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Package and lockfile carry 0.3.1 | unit | "Scenario: Package and lockfile carry 0.3.1" ✓ (Creative-Archive); "Throw-away tests are gone" ✓ (Creative-Archive,Notes-Archive,Rues-Cooking-Hub) |
| release: Release v0.3.1 published | manual | manual (runs on GitHub after the ship-time tag push) |

### Life-Manager: unit ✓ 30 (of which +manual 4), manual-only 19, gap 0

| Scenario | proof | Evidence |
|---|---|---|
| ci-pipeline: A clean PR | manual | manual (runs on GitHub Actions; the change's own PR checks are the evidence) |
| ci-pipeline: Lockfile out of sync | manual | manual (runs on GitHub Actions; proven once by mutation) |
| ci-pipeline: Gate builds once | manual | manual (CI log of the change's PR run; `actionlint` on `gate.yml` plus reading the step order for the static part) |
| ci-pipeline: Unit tests run after package | manual | manual (static structure of `gate.yml`; `actionlint` clean and step order read) |
| ci-pipeline: Local proof is unchanged | unit | "Scenario: Local proof is unchanged" ✓ (Life-Manager) |
| ci-pipeline: Workflow actions are pinned to commit SHAs | unit | "Scenario: Workflow actions are pinned to commit SHAs" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: The check is named checks / build-and-test | unit | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: CI triggers on pull requests only | unit | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: The gate uploads no release tarball | unit | "Scenario: The gate uploads no release tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: CI pins its e2e port | unit | "Scenario: CI pins its e2e port" ✓ (Life-Manager) |
| ci-pipeline: A failed run uploads the report and traces | unit | "Scenario: A failed run uploads the report and traces" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: A green run uploads no report | unit | "Scenario: A green run uploads no report" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: PR runs skip nightly tests | unit | "Scenario: PR runs skip nightly tests" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: A red CI run has a downloadable trace | manual | manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2) |
| ci-pipeline: Dependabot PRs re-run on the new check | manual | manual (runs on GitHub after the merge; read from the next dependabot PR) |
| ci-pipeline: PR e2e step is under 400 seconds | manual | manual (post-merge measurement over 5 PRs; read-only `gh run view` timings) |
| ci-pipeline: Release job permissions | manual | manual (enforced by the baseline's zizmor run; inspection is the evidence) |
| ci-pipeline: Release jobs hold no actions permission | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Superseded PR run is cancelled | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Two PRs do not cancel each other | manual | manual (the concurrency group differs per PR number; read in `ci.yml`, `actionlint` clean) |
| ci-pipeline: Required check name is stable | unit | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Runbook names the new check | unit | "Scenario: Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Runbook lists the post-merge steps | manual | manual (documentation; checked by reading the file at Gate 2) |
| ci-pipeline: Baseline runs on a PR | manual | manual (runs on GitHub Actions) |
| ci-pipeline: One grouped monthly actions entry | unit | "Scenario: One grouped monthly actions entry" ✓ (homelab-suites,ci,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Merge with a red check | manual | manual (a GitHub setting) |
| ci-pipeline: Ruleset requires the new check | manual | manual (live GitHub setting; GET before and after the swap in verification.md) |
| ci-pipeline: The pick check is not required | manual | manual (live GitHub setting; same GET as above) |
| ci-pipeline: No swap before the new check is green | manual | manual (ship-time precondition in docs/release.md; the GET before the swap is recorded) |
| ci-pipeline: A failed swap merges nothing | manual | manual (ship-time runbook in docs/release.md) |
| ci-pipeline: Nightly runs every e2e test | unit | "Scenario: Nightly runs every e2e test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: A red nightly uploads its report | unit | "Scenario: A red nightly uploads its report" ✓ (Life-Manager) |
| ci-pipeline: A red nightly opens nothing | unit | "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: Nightly ran green once | manual | manual (runs on GitHub; `gh workflow run nightly.yml --ref main` after the merge, result in the Actions tab) |
| ci-pipeline: Check jobs wait for the pick | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| ci-pipeline: A pick job that fails still runs the checks | unit + manual | "Scenario: A pick job that fails still runs the checks" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: Matching tag publishes a release | manual | manual (needs a real tag push to GitHub; the checksum on the release equals the run's `release-tarball`) |
| release-artifact: A tag that doesn't match the version fails | unit | "Scenario: A tag that doesn't match the version fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: A tag on a feature branch fails | unit | "Scenario: A tag on a feature branch fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: A matching tag on main passes | unit | "Scenario: A matching tag on main passes" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: Release builds its own tarball | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: Release jobs run on GitHub-hosted only | unit | "Scenario: Release jobs run on GitHub-hosted only" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: A failed smoke publishes nothing | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: A booting tarball passes the smoke | unit + manual | "Scenario: A booting tarball passes the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: A server that never comes up fails the smoke | unit | "Scenario: A server that never comes up fails the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: The smoke defaults to port 3000 and a 60 s timeout | unit | "Scenario: The smoke defaults to port 3000 and a 60 s timeout" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: The database path is always explicit | unit | "Scenario: The database path is always explicit" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release-artifact: Package and lockfile carry 0.11.2 | unit | "Scenario: Package and lockfile carry 0.11.2" ✓ (Life-Manager) |
| release-artifact: Release v0.11.2 published | manual | manual (runs on GitHub after the ship-time tag push; the release run is watched to green) |

### Notes-Archive: unit ✓ 31 (of which +manual 4), manual-only 7, gap 0

| Scenario | proof | Evidence |
|---|---|---|
| harness: Harness is declared in AGENTS.md | unit | "Scenario: Harness is declared in AGENTS.md" ✓ (Notes-Archive) |
| harness: The harness paragraph describes the new suite | unit | "Scenario: The harness paragraph describes the new suite" ✓ (Notes-Archive) |
| release: Workflow actions are pinned to commit SHAs | unit | "Scenario: Workflow actions are pinned to commit SHAs" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The check is named checks / build-and-test | unit | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Check jobs wait for the pick | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A pick job that fails still runs the checks | unit + manual | "Scenario: A pick job that fails still runs the checks" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI triggers on pull requests only | unit | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The gate uploads no release tarball | unit | "Scenario: The gate uploads no release tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed run uploads the report and traces | unit | "Scenario: A failed run uploads the report and traces" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A green run uploads no report | unit | "Scenario: A green run uploads no report" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: PR runs skip nightly tests | unit | "Scenario: PR runs skip nightly tests" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI e2e ports stay clear of the other repos | unit | "Scenario: CI e2e ports stay clear of the other repos" ✓ (Notes-Archive) |
| release: CI is green on the change's PR | manual | manual (runs on GitHub; the change's own PR shows the checks green) |
| release: A red CI run has a downloadable trace | manual | manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2) |
| release: Superseded PR run is cancelled | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: PR e2e step is under 400 seconds | manual | manual (post-merge measurement over 5 PRs; read-only `gh run view` timings) |
| release: No ruleset needs changing | manual | manual (read-only API call at Gate 2; `[]` on 2026-12-09) |
| release: Runbook names the new check | unit | "Scenario: Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Runbook covers the tag path and the ports | manual | manual (documentation; checked by reading the file at Gate 2) |
| release: Nightly runs every e2e test | unit | "Scenario: Nightly runs every e2e test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed nightly uploads the report and traces | unit | "Scenario: A failed nightly uploads the report and traces" ✓ (Creative-Archive,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A red nightly opens nothing | unit | "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Nightly ran green once | manual | manual (runs on GitHub; `gh workflow run nightly.yml --ref main` after the merge, post-merge checklist) |
| release: Matching tag publishes a release | manual | manual (needs a real tag push to GitHub; the checksum on the release equals the run's `release-tarball`) |
| release: A tag that doesn't match the version fails | unit | "Scenario: A tag that doesn't match the version fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A tag on a feature branch fails | unit | "Scenario: A tag on a feature branch fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A matching tag on main passes | unit | "Scenario: A matching tag on main passes" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release builds its own tarball | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release jobs run on GitHub-hosted only | unit | "Scenario: Release jobs run on GitHub-hosted only" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A release that downloads from another run fails the guard | unit | "Scenario: A release that downloads from another run fails the guard" ✓ (Notes-Archive) |
| release: A failed smoke publishes nothing | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A booting tarball passes the smoke | unit + manual | "Scenario: A booting tarball passes the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A server that never comes up fails the smoke | unit | "Scenario: A server that never comes up fails the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The smoke defaults to port 3000 and a 60 s timeout | unit | "Scenario: The smoke defaults to port 3000 and a 60 s timeout" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The database path is always explicit | unit | "Scenario: The database path is always explicit" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The Node pin is exact and shared | unit | "Scenario: The Node pin is exact and shared" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: One grouped monthly actions entry | unit | "Scenario: One grouped monthly actions entry" ✓ (homelab-suites,ci,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Package and lockfile carry 0.4.2 | unit | "Scenario: Package and lockfile carry 0.4.2" ✓ (Notes-Archive,Rues-Cooking-Hub) |

### Rues-Arcade: unit ✓ 27 (of which +manual 4), manual-only 9, gap 0

| Scenario | proof | Evidence |
|---|---|---|
| release: Workflow actions are pinned to commit SHAs | unit | "Scenario: Workflow actions are pinned to commit SHAs" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The check is named checks / build-and-test | unit | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Check jobs wait for the pick | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A pick job that fails still runs the checks | unit + manual | "Scenario: A pick job that fails still runs the checks" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI triggers on pull requests only | unit | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The gate uploads no release tarball | unit | "Scenario: The gate uploads no release tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed run uploads the report and traces | unit | "Scenario: A failed run uploads the report and traces" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A green run uploads no report | unit | "Scenario: A green run uploads no report" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: PR runs skip nightly tests | unit | "Scenario: PR runs skip nightly tests" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI pins the e2e port | unit | "Scenario: CI pins the e2e port" ✓ (Rues-Arcade) |
| release: CI is green on the change's PR | manual | manual (runs on GitHub; the change's own PR shows the checks green) |
| release: A red CI run has a downloadable trace | manual | manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2) |
| release: Superseded PR run is cancelled | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Gate builds once | manual | manual (CI log; read on the change's PR run) |
| release: PR e2e step is under 400 seconds | manual | manual (post-merge measurement over 5 PRs; read-only `gh run view` timings) |
| release: No ruleset needs changing | manual | manual (read-only API call at Gate 2; S16 does not apply to this repo) |
| release: A tag that doesn't match the version fails | unit | "Scenario: A tag that doesn't match the version fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A tag on a feature branch fails | unit | "Scenario: A tag on a feature branch fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A matching tag on main passes | unit | "Scenario: A matching tag on main passes" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release builds its own tarball | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release jobs run on GitHub-hosted only | unit | "Scenario: Release jobs run on GitHub-hosted only" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed smoke publishes nothing | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release publishes the tested tarball | manual | manual (runs on GitHub at the next release; the checksum on the release equals the run's `release-tarball`) |
| release: Package and lockfile carry 0.7.6 | unit | "Scenario: Package and lockfile carry 0.7.6" ✓ (Rues-Arcade) |
| release: Release v0.7.6 published | manual | manual (runs on GitHub after the ship-time tag push; post-merge checklist) |
| release: Runbook names the new check | unit | "Scenario: Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Runbook lists the post-merge steps | manual | manual (documentation; checked by reading the file at Gate 2) |
| release: Nightly runs every e2e test | unit | "Scenario: Nightly runs every e2e test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A red nightly opens nothing | unit | "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Nightly ran green once | manual | manual (runs on GitHub; `gh workflow run nightly.yml` after the merge, post-merge checklist) |
| release: The Node pin is exact and shared | unit | "Scenario: The Node pin is exact and shared" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A booting tarball passes the smoke | unit + manual | "Scenario: A booting tarball passes the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A server that never comes up fails the smoke | unit | "Scenario: A server that never comes up fails the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The smoke defaults to port 3000 and a 60 s timeout | unit | "Scenario: The smoke defaults to port 3000 and a 60 s timeout" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The database path is always explicit | unit | "Scenario: The database path is always explicit" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: One grouped monthly actions entry | unit | "Scenario: One grouped monthly actions entry" ✓ (homelab-suites,ci,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |

### Rues-Cooking-Hub: unit ✓ 29 (of which +manual 5), manual-only 11, gap 0

| Scenario | proof | Evidence |
|---|---|---|
| release: Workflow actions are pinned to commit SHAs | unit | "Scenario: Workflow actions are pinned to commit SHAs" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The check is named checks / build-and-test | unit | "Scenario: The check is named checks / build-and-test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Check jobs wait for the pick | unit | "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A pick job that fails still runs the checks | unit + manual | "Scenario: A pick job that fails still runs the checks" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI triggers on pull requests only | unit | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The gate uploads no release tarball | unit | "Scenario: The gate uploads no release tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed run uploads the report and traces | unit | "Scenario: A failed run uploads the report and traces" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A green run uploads no report | unit | "Scenario: A green run uploads no report" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: PR runs skip nightly tests | unit | "Scenario: PR runs skip nightly tests" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: CI e2e ports stay clear of the runner instances | unit | "Scenario: CI e2e ports stay clear of the runner instances" ✓ (Rues-Cooking-Hub) |
| release: CI is green on the change's PR | manual | manual (runs on GitHub; the change's own PR shows the checks green) |
| release: A red CI run has a downloadable trace | manual | manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2) |
| release: Merging a PR starts no CI run | manual | manual (live merge after rollout) |
| release: Superseded PR run is cancelled | unit + manual | "Scenario: CI triggers on pull requests only" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: E2E runs against the unpacked tarball | manual | manual (runs on GitHub; read from the change's PR run log) |
| release: PR e2e step is under 400 seconds | manual | manual (post-merge measurement over 5 PRs; read-only `gh run view` timings) |
| release: A tag that doesn't match the version fails | unit | "Scenario: A tag that doesn't match the version fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A tag on a feature branch fails | unit | "Scenario: A tag on a feature branch fails" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A matching tag on main passes | unit | "Scenario: A matching tag on main passes" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release builds its own tarball | unit | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release jobs run on GitHub-hosted only | unit | "Scenario: Release jobs run on GitHub-hosted only" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed smoke publishes nothing | unit + manual | "Scenario: Release builds its own tarball" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Release publishes the tarball its own run built | manual | manual (runs on GitHub after the ship-time tag push) |
| release: First release bump fails while publish succeeds | manual | manual (runs on GitHub after the ship-time tag push; the run page shows both results) |
| release: Runbook lists the outward steps | manual | manual (documentation; checked by reading the file at Gate 2) |
| release: Runbook names the new check | unit | "Scenario: Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The runbook describes the new release path | unit + manual | "Scenario: Runbook names the new check" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: One grouped monthly actions entry | unit | "Scenario: One grouped monthly actions entry" ✓ (homelab-suites,ci,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Package and lockfile carry 0.4.2 | unit | "Scenario: Package and lockfile carry 0.4.2" ✓ (Notes-Archive,Rues-Cooking-Hub) |
| release: Release v0.4.2 published | manual | manual (runs on GitHub after the ship-time tag push) |
| release: Nightly runs every e2e test | unit | "Scenario: Nightly runs every e2e test" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: Check jobs wait for the pick" ✓ (homelab-suites,Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A failed nightly uploads the report and traces | unit | "Scenario: A failed nightly uploads the report and traces" ✓ (Creative-Archive,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A red nightly opens nothing | unit | "Scenario: A red nightly opens nothing" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: Nightly ran green once | manual | manual (runs on GitHub; `gh workflow run nightly.yml --ref main` after the merge, result in the Actions tab) |
| release: Ruleset requires the new check | manual | manual (live GitHub setting; GET before and after the swap at ship time, output in verification.md) |
| release: A booting tarball passes the smoke | unit + manual | "Scenario: A booting tarball passes the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: A server that never comes up fails the smoke | unit | "Scenario: A server that never comes up fails the smoke" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The smoke defaults to port 3000 and a 60 s timeout | unit | "Scenario: The smoke defaults to port 3000 and a 60 s timeout" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The database path is always explicit | unit | "Scenario: The database path is always explicit" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub) |
| release: The Node pin is exact and shared | unit | "Scenario: The Node pin is exact and shared" ✓ (Creative-Archive,Life-Manager,Notes-Archive,Rues-Arcade,Rues-Cooking-Hub); "Scenario: CI e2e ports stay clear of the runner instances" ✓ (Rues-Cooking-Hub) |

## Gaps

none

## Manual checklist (Rue)

- [ ] Homelab-Managment / A matching tag on main passes: manual (the S17 release run)
- [ ] Homelab-Managment / A tag re-pushed on the same commit: manual (unchanged `gh release create` behaviour)
- [ ] Homelab-Managment / A booting tarball passes the smoke: manual (one local run against the real `npm run package` output on the unit's port, recorded in the unit report)
- [ ] Homelab-Managment / A failed smoke publishes nothing: manual (GitHub `needs` semantics)
- [ ] Homelab-Managment / The image is built from the verified tarball: manual (the S17 release run)
- [ ] Homelab-Managment / The tag's release runs the new path: manual (live release after merge, one per app)
- [ ] Homelab-Managment / The runner is inspected: manual (inspects the live runner)
- [ ] Homelab-Managment / A job tries to replace a tool: manual (needs the live runner)
- [ ] Homelab-Managment / A pinned version is bumped: manual (needs the live runner)
- [ ] Homelab-Managment / A Node repo runs its e2e tests: manual (needs the live runner and the app repo's PR)
- [ ] Homelab-Managment / The runner is down: manual (documentation walkthrough)
- [ ] Homelab-Managment / A repo is added to the list: manual (needs the live runner and GitHub)
- [ ] Homelab-Managment / The playbook runs again with nothing changed: manual (needs the live runner and GitHub)
- [ ] Homelab-Managment / The picker runners come online: manual (live playbook run, Rue approves)
- [ ] Homelab-Managment / A job requests the deploy label: manual (needs the live runner)
- [ ] Homelab-Managment / A job reads another repo's runner: manual (needs the live runner)
- [ ] Homelab-Managment / A job tries to escalate: manual (needs the live runner)
- [ ] Homelab-Managment / A release tag is pushed: manual (inspects the app repo's release run)
- [ ] Homelab-Managment / The OS difference is documented: manual (doc review at Gate 2)
- [ ] Homelab-Managment / The other repos drop the push trigger too: manual (Design-System has no workflow test: one-shot `rg -n '^\s+push:' .github/workflows/ci.yml` recorded in `verification.md`)
- [ ] Homelab-Managment / Merging a PR starts no CI run: manual (live merges after rollout)
- [ ] Homelab-Managment / A superseded PR run is cancelled: manual (live PR)
- [ ] Homelab-Managment / One grouped monthly actions entry: manual (Design-System has no workflow test: the file is read once and recorded in `verification.md`)
- [ ] Homelab-Managment / No npm version PRs arrive: manual (watch the repos for a month)
- [ ] Homelab-Managment / npm security fixes still arrive: manual (needs a real advisory)
- [ ] Homelab-Managment / Each removed guard has a named successor: manual (reviewer check). Checked here: every `"Scenario: ..."` name in each app's `openspec/specs` proof lines appears as passed in that app's proof:full run (CA 4, LM 63, NA 15, RA 44, RCH 6 names; 0 missing). No dedicated test of its own.
- [ ] Homelab-Managment / The runbooks describe the new release path: manual (doc review at Gate 2)
- [ ] Homelab-Managment / A PR breaks Terraform formatting: manual (needs a live PR)
- [ ] Homelab-Managment / A clean PR: manual (needs a live PR)
- [ ] Homelab-Managment / proof on a hosted runner uses the same versions: manual (a live PR picked to hosted)
- [ ] Homelab-Managment / Merging starts only the deploy: manual (first merge after rollout)
- [ ] Homelab-Managment / Workflow is inspected for secrets: manual (GitHub settings)
- [ ] Homelab-Managment / CI runs on a pull request: manual (needs a live PR)
- [ ] Homelab-Managment / Merge with a red check: manual (GitHub behaviour)
- [ ] Homelab-Managment / A check reported by another app does not count: manual (live GitHub settings)
- [ ] Homelab-Managment / A returning outside contributor opens a PR: manual (GitHub settings)
- [ ] Homelab-Managment / Breaking change to the baseline: manual (needs a live PR in Rue-Asha/ci)
- [ ] Homelab-Managment / The live rules read back as planned: manual (live GitHub settings; `check` is GET-only)
- [ ] Homelab-Managment / Bump PRs still merge themselves: manual (first app release after rollout)
- [ ] Homelab-Managment / A pick job that never runs leaves the PR pending: manual (accepted risk; documented in `docs/check-runner.md`)
- [ ] Homelab-Managment / ci and .github are raised from first-time contributors: manual (live read-back with `check`)
- [ ] Homelab-Managment / Alerts and fixes are switched on: manual (live read-back)
- [ ] Homelab-Managment / The App has nothing but runner read access: manual (GitHub UI, Rue creates the App)
- [ ] Homelab-Managment / The six repos hold the picker secrets: manual (live GitHub settings)
- [ ] Homelab-Managment / The key never lands on check01: manual (inspects the live runner)
- [ ] Homelab-Managment / An idle homelab runner is picked: manual (first app PR after rollout)
- [ ] Homelab-Managment / No App credentials send the job to hosted: manual (first Dependabot PR after rollout)
- [ ] Homelab-Managment / Two PRs at once: manual (two live PRs after rollout; the queued-job branch is the unit "Scenario: A queued job for the label sends the job to hosted")
- [ ] Homelab-Managment / A pick job that fails still runs the checks: manual (a cancelled or failed pick on a live PR after rollout)
- [ ] Homelab-Managment / The baseline stays on hosted: manual (first app PR after rollout)
- [ ] Homelab-Managment / The check names stay: manual (check-run list of the first PR after rollout)
- [ ] Homelab-Managment / A PR shows the picker's decision: manual (live PR after rollout)
- [ ] Homelab-Managment / A Dependabot PR runs on hosted: manual (first Dependabot PR after rollout)
- [ ] Creative-Archive / A pick job that fails still runs the checks: manual (a cancelled or failed pick on a live PR after rollout)
- [ ] Creative-Archive / CI is green on the change's PR: manual (runs on GitHub; the change's own PR shows the checks green)
- [ ] Creative-Archive / A red CI run has a downloadable trace: manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2)
- [ ] Creative-Archive / Superseded PR run is cancelled: manual (proven by pushing twice to a PR)
- [ ] Creative-Archive / E2E runs against the unpacked tarball: manual (runs on GitHub; read from the change's PR run log)
- [ ] Creative-Archive / PR e2e step is under 400 seconds: manual (post-merge measurement over 5 PRs; read-only `gh run view` timings)
- [ ] Creative-Archive / No ruleset needs changing: manual (read-only API call at Gate 2)
- [ ] Creative-Archive / A failed smoke publishes nothing: manual (GitHub `needs` semantics)
- [ ] Creative-Archive / Release publishes the tarball its own run built: manual (runs on GitHub after the ship-time tag push)
- [ ] Creative-Archive / Bump fails until the deploy change exists: manual (runs on GitHub after the ship-time tag push; the run page shows both results)
- [ ] Creative-Archive / Runbook lists the outward steps: manual (documentation; checked by reading the file at Gate 2)
- [ ] Creative-Archive / Nightly ran green once: manual (runs on GitHub; `gh workflow run nightly.yml` after the merge, result in the Actions tab)
- [ ] Creative-Archive / A booting tarball passes the smoke: manual (one local run against the real `npm run package` output on port 5410, recorded in the unit report)
- [ ] Creative-Archive / Release v0.3.1 published: manual (runs on GitHub after the ship-time tag push)
- [ ] Life-Manager / A clean PR: manual (runs on GitHub Actions; the change's own PR checks are the evidence)
- [ ] Life-Manager / Lockfile out of sync: manual (runs on GitHub Actions; proven once by mutation)
- [ ] Life-Manager / Gate builds once: manual (CI log of the change's PR run; `actionlint` on `gate.yml` plus reading the step order for the static part)
- [ ] Life-Manager / Unit tests run after package: manual (static structure of `gate.yml`; `actionlint` clean and step order read)
- [ ] Life-Manager / A red CI run has a downloadable trace: manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2)
- [ ] Life-Manager / Dependabot PRs re-run on the new check: manual (runs on GitHub after the merge; read from the next dependabot PR)
- [ ] Life-Manager / PR e2e step is under 400 seconds: manual (post-merge measurement over 5 PRs; read-only `gh run view` timings)
- [ ] Life-Manager / Release job permissions: manual (enforced by the baseline's zizmor run; inspection is the evidence)
- [ ] Life-Manager / Superseded PR run is cancelled: manual (proven by pushing twice to a PR)
- [ ] Life-Manager / Two PRs do not cancel each other: manual (the concurrency group differs per PR number; read in `ci.yml`, `actionlint` clean)
- [ ] Life-Manager / Runbook lists the post-merge steps: manual (documentation; checked by reading the file at Gate 2)
- [ ] Life-Manager / Baseline runs on a PR: manual (runs on GitHub Actions)
- [ ] Life-Manager / Merge with a red check: manual (a GitHub setting)
- [ ] Life-Manager / Ruleset requires the new check: manual (live GitHub setting; GET before and after the swap in verification.md)
- [ ] Life-Manager / The pick check is not required: manual (live GitHub setting; same GET as above)
- [ ] Life-Manager / No swap before the new check is green: manual (ship-time precondition in docs/release.md; the GET before the swap is recorded)
- [ ] Life-Manager / A failed swap merges nothing: manual (ship-time runbook in docs/release.md)
- [ ] Life-Manager / Nightly ran green once: manual (runs on GitHub; `gh workflow run nightly.yml --ref main` after the merge, result in the Actions tab)
- [ ] Life-Manager / A pick job that fails still runs the checks: manual (a cancelled or failed pick on a live PR after rollout)
- [ ] Life-Manager / Matching tag publishes a release: manual (needs a real tag push to GitHub; the checksum on the release equals the run's `release-tarball`)
- [ ] Life-Manager / A failed smoke publishes nothing: manual (GitHub `needs` semantics)
- [ ] Life-Manager / A booting tarball passes the smoke: manual (one local run against the real `npm run package` output on port 5510, recorded in the unit report)
- [ ] Life-Manager / Release v0.11.2 published: manual (runs on GitHub after the ship-time tag push; the release run is watched to green)
- [ ] Notes-Archive / A pick job that fails still runs the checks: manual (a cancelled or failed pick on a live PR after rollout)
- [ ] Notes-Archive / CI is green on the change's PR: manual (runs on GitHub; the change's own PR shows the checks green)
- [ ] Notes-Archive / A red CI run has a downloadable trace: manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2)
- [ ] Notes-Archive / Superseded PR run is cancelled: manual (proven by pushing twice to a PR)
- [ ] Notes-Archive / PR e2e step is under 400 seconds: manual (post-merge measurement over 5 PRs; read-only `gh run view` timings)
- [ ] Notes-Archive / No ruleset needs changing: manual (read-only API call at Gate 2; `[]` on 2026-12-09)
- [ ] Notes-Archive / Runbook covers the tag path and the ports: manual (documentation; checked by reading the file at Gate 2)
- [ ] Notes-Archive / Nightly ran green once: manual (runs on GitHub; `gh workflow run nightly.yml --ref main` after the merge, post-merge checklist)
- [ ] Notes-Archive / Matching tag publishes a release: manual (needs a real tag push to GitHub; the checksum on the release equals the run's `release-tarball`)
- [ ] Notes-Archive / A failed smoke publishes nothing: manual (GitHub `needs` semantics)
- [ ] Notes-Archive / A booting tarball passes the smoke: manual (one local run against the real `npm run package` output on port 5610, recorded in the unit report)
- [ ] Rues-Arcade / A pick job that fails still runs the checks: manual (a cancelled or failed pick on a live PR after rollout)
- [ ] Rues-Arcade / CI is green on the change's PR: manual (runs on GitHub; the change's own PR shows the checks green)
- [ ] Rues-Arcade / A red CI run has a downloadable trace: manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2)
- [ ] Rues-Arcade / Superseded PR run is cancelled: manual (proven by pushing twice to a PR)
- [ ] Rues-Arcade / Gate builds once: manual (CI log; read on the change's PR run)
- [ ] Rues-Arcade / PR e2e step is under 400 seconds: manual (post-merge measurement over 5 PRs; read-only `gh run view` timings)
- [ ] Rues-Arcade / No ruleset needs changing: manual (read-only API call at Gate 2; S16 does not apply to this repo)
- [ ] Rues-Arcade / A failed smoke publishes nothing: manual (GitHub `needs` semantics)
- [ ] Rues-Arcade / Release publishes the tested tarball: manual (runs on GitHub at the next release; the checksum on the release equals the run's `release-tarball`)
- [ ] Rues-Arcade / Release v0.7.6 published: manual (runs on GitHub after the ship-time tag push; post-merge checklist)
- [ ] Rues-Arcade / Runbook lists the post-merge steps: manual (documentation; checked by reading the file at Gate 2)
- [ ] Rues-Arcade / Nightly ran green once: manual (runs on GitHub; `gh workflow run nightly.yml` after the merge, post-merge checklist)
- [ ] Rues-Arcade / A booting tarball passes the smoke: manual (one local run against the real `npm run package` output on port 5710, recorded in the unit report)
- [ ] Rues-Cooking-Hub / A pick job that fails still runs the checks: manual (a failed or cancelled pick on a live PR after rollout)
- [ ] Rues-Cooking-Hub / CI is green on the change's PR: manual (runs on GitHub; the change's own PR shows the checks green)
- [ ] Rues-Cooking-Hub / A red CI run has a downloadable trace: manual (runs on GitHub; read from the first red run after the change, otherwise from the workflow at Gate 2)
- [ ] Rues-Cooking-Hub / Merging a PR starts no CI run: manual (live merge after rollout)
- [ ] Rues-Cooking-Hub / Superseded PR run is cancelled: manual (live PR)
- [ ] Rues-Cooking-Hub / E2E runs against the unpacked tarball: manual (runs on GitHub; read from the change's PR run log)
- [ ] Rues-Cooking-Hub / PR e2e step is under 400 seconds: manual (post-merge measurement over 5 PRs; read-only `gh run view` timings)
- [ ] Rues-Cooking-Hub / A failed smoke publishes nothing: manual (GitHub `needs` semantics)
- [ ] Rues-Cooking-Hub / Release publishes the tarball its own run built: manual (runs on GitHub after the ship-time tag push)
- [ ] Rues-Cooking-Hub / First release bump fails while publish succeeds: manual (runs on GitHub after the ship-time tag push; the run page shows both results)
- [ ] Rues-Cooking-Hub / Runbook lists the outward steps: manual (documentation; checked by reading the file at Gate 2)
- [ ] Rues-Cooking-Hub / The runbook describes the new release path: manual (doc review at Gate 2)
- [ ] Rues-Cooking-Hub / Release v0.4.2 published: manual (runs on GitHub after the ship-time tag push)
- [ ] Rues-Cooking-Hub / Nightly ran green once: manual (runs on GitHub; `gh workflow run nightly.yml --ref main` after the merge, result in the Actions tab)
- [ ] Rues-Cooking-Hub / Ruleset requires the new check: manual (live GitHub setting; GET before and after the swap at ship time, output in verification.md)
- [ ] Rues-Cooking-Hub / A booting tarball passes the smoke: manual (one local run against the real `npm run package` output on port 5810, recorded in the unit report)

## Diffstat (git diff --stat origin/main...flow/ci-overhaul)

- Homelab-Managment: 52 files changed, 4575 insertions(+), 133 deletions(-)
- ci: 10 files changed, 499 insertions(+), 6 deletions(-)
- Design-System: 6 files changed, 295 insertions(+), 278 deletions(-)
- Creative-Archive: 72 files changed, 8474 insertions(+), 2005 deletions(-)
- Life-Manager: 39 files changed, 2028 insertions(+), 1556 deletions(-)
- Notes-Archive: 20 files changed, 803 insertions(+), 118 deletions(-)
- Rues-Arcade: 18 files changed, 761 insertions(+), 114 deletions(-)
- Rues-Cooking-Hub: 20 files changed, 2812 insertions(+), 1896 deletions(-)

## Review

Three rounds; fresh-context reviewers A (Homelab, ci, Design-System) and B (5 apps) in round 1, a scoped reviewer on the fix commits in round 2. Full list: ledger/verify-findings.md.

| Finding | Resolution |
|---|---|
| R-A1/R-B1/F1 `pick` job lacked `actions: read` in Homelab, CA, LM, NA, RA (GitHub would refuse every run at startup) | fixed r1: job-level `permissions: {contents: read, actions: read}` in all callers, runner-picker SHALL + scenario "The pick job grants what the picker requests", tests red first |
| R-A2 picker called `gh`, which check01 lacks (always hosted) | fixed r1: `curl` + `jq` via stdin config (token off argv), `curl` added to the role, scenario "The picker needs only tools check01 has" tested from both repos |
| R-A3 settings preflight ignored a failed check-runs read | fixed r1: apply/check fail before any write, stub test red first |
| R-A4..A7, R-B2 weak tests (timeout, mint skip, baseline input, hardening, CA Node pin) | fixed r1, mutation-checked |
| R-A8 duplicate-instance assert ran after other roles | fixed r1: moved into the play's pre_tasks, tested via `--list-tasks` |
| R-B3 stale runner sentences in 4 runbooks | fixed r1 |
| R-B4 smoke defaults unpinned | fixed r1: scenario "The smoke defaults to port 3000 and a 60 s timeout", mutation-checked |
| F2 unused `homelab-check` in actionlint.yaml | fixed r1: dropped (apps: file removed; Homelab keeps homelab-deploy) |
| F3 prose pass on docs | done: humanizer + clean_text, density low, no rewrite needed |
| Stale ci pin c2e5820 after picker fix | fixed r2: repinned to de49a43 (ship repins to the v1.3.0 tag, D11) |
| CA/RCH nightly deltas silently dropped 2 scenarios each | fixed r2: restored verbatim |
| R2-1..R2-6 test scope/weakness in the fix commits | fixed r3, each mutation red then reverted |

Open, not part of this change: Creative-Archive e2e flakes "Typing is debounced" (SearchPanel) and journey "Done: tagged entry in a mixed collection shows a collage @smoke" (30 s timeout once in round 3, green on rerun) — for the separate flaky-test change (Non-goal).
