Build mode: units without `repo=` run through `flow-unit` in Homelab-Managment (worktree per unit, the orchestrator merges and ticks boxes). Units with `repo=` run per design D1: one `flow/ci-overhaul` branch and worktree per repo at `~/.cache/flow/<repo>/ci-overhaul` from `origin/main` after `git fetch`; an app's two units run one after the other on it; the orchestrator ticks their boxes here after each unit's proof is green. Every task that adds behaviour starts with its scenario test (`Scenario: <title>`, from the THEN clauses), watched red before the code. Unit ports (repo base + 10·k, k = 1 for the release unit, 2 for the runner unit): CA 5410/5420, LM 5510/5520, NA 5610/5620, RA 5710/5720, RCH 5810/5820; check each with `ss -ltn` first. No builder runs `graphify update` except in the task that says so. Unit 1 is run by the orchestrator with Rue (all live); the orchestrator ticks its boxes.

## 1. Spike: rootless Podman container jobs on check01 (S14)

> unit: depends=none · scope=S14 · files=docs/spikes/rootless-podman.md, openspec/changes/ci-overhaul/specs/ci-fleet/spec.md, openspec/changes/ci-overhaul/specs/check-runner/spec.md, openspec/changes/ci-overhaul/tasks.md

- [x] 1.1 ⚠ irreversible (live, host `check01`, Rue's go) For one instance (`check-runner-notes-archive`) install by hand with ad-hoc `ansible check01 -b …`: `podman`, `uidmap`, `passt` (or `slirp4netns`), a docker CLI package, a subuid/subgid range for the user, `loginctl enable-linger`, the user's `podman.socket`, `DOCKER_HOST=unix:///run/user/<uid>/podman/podman.sock` in that instance's runner `.env`; restart its unit. Record every command in `docs/spikes/rootless-podman.md`.
- [x] 1.2 ⚠ irreversible (live, host `check01`) As that user, under `systemd-run --uid=<user> -p NoNewPrivileges=yes`, run `docker run --rm --ipc=host --init mcr.microsoft.com/playwright:v1.64.1-noble` with `node -v`, `id`, `curl -k --max-time 5 https://192.168.0.22:8006` (must fail) and `curl -fsS https://github.com` (must pass); check `ps -o user,pid,cmd` on the host shows only the instance uid range, `sudo -n true` fails, no `docker` group. Record results against the check-runner scenarios "A container job runs as the instance user", "The container cannot escape the firewall", "The instance still cannot escalate".
- [x] 1.3 ⚠ irreversible (leaves the machine: `git push` of branch `spike/rootless-podman` to Rue-Asha/Notes-Archive, scope `repo` + `workflow`; `POST /repos/Rue-Asha/Notes-Archive/pulls` draft, scope `repo`) A throwaway `.github/workflows/spike-podman.yml` (`on: pull_request`, `runs-on: [self-hosted, homelab-check]`, `container:` the Playwright image with `--ipc=host --init`, steps `node -v`, `npx --yes playwright@1.64.1 --version`, the two curls, `id`). Record the run URL and outcome, then close the PR and delete the branch (`PATCH /repos/Rue-Asha/Notes-Archive/pulls/{n}` `state=closed`, `DELETE /repos/Rue-Asha/Notes-Archive/git/refs/heads/spike/rootless-podman`, scope `repo`).
- [x] 1.4 Write the verdict (yes/no) into `docs/spikes/rootless-podman.md` with the exact package list, files and unit settings the role must provision for yes, and commit it.
- [x] 1.5 On no: ⚠ irreversible (live, host `check01`) revert 1.1 by hand; replace the two container requirements with the design D9 fallback text in one commit, and mark unit 12's tasks "n/a: spike said no". On yes: leave the ad-hoc setup for unit 12's role run to converge. Either way, record the decision under D9 in `design.md`'s commit message.

## 2. ci: harness, picker workflow, PR-only self-check (S12, S9, S4, S16)

> unit: repo=/home/Rue/Repos/RA-Echosystem/ci · depends=none · scope=S12,S9,S4,S16 · files=AGENTS.md, bin/proof, scripts/pick-runner.sh, tests/pick-runner.sh, tests/workflows.sh, .github/workflows/picker.yml, .github/workflows/self-check.yml, .github/dependabot.yml, .github/actionlint.yaml, README.md

- [x] 2.1 Establish the harness: `bin/proof` runs every `tests/*.sh` (each prints its passed scenario names) and then `actionlint`, exits non-zero on any failure; add `## Harness` to `AGENTS.md` (`proof: bin/proof`, `ship: pr`, `release: none`). Run it green on the unchanged tree.
- [x] 2.2 `tests/pick-runner.sh` first (stub `gh` and `timeout` on `PATH`, stubs succeed by default, a test opts into failure): the six runner-picker scenarios that name it ("An idle homelab runner is picked", "A busy runner sends the job to hosted", "A queued job for the label sends the job to hosted", "An offline runner sends the job to hosted", "No App credentials send the job to hosted", "An API error or timeout sends the job to hosted"); watch them fail, then write `scripts/pick-runner.sh` per contract C2.
- [x] 2.3 `.github/workflows/picker.yml` per C1 (SHA-pinned `actions/create-github-app-token` only when both secrets are set, `continue-on-error: true`, then the script); `homelab-picker` in `.github/actionlint.yaml`; `tests/workflows.sh` "Scenario: The picker never checks out PR code" written first.
- [x] 2.4 `self-check.yml` on `pull_request` only, `.github/dependabot.yml` one monthly grouped `github-actions` entry; tests "Scenario: Self-check runs on pull requests only" and "Scenario: One grouped monthly actions entry" first.
- [x] 2.5 README: the picker (secrets, output, the `!cancelled()` + `|| '"ubuntu-24.04"'` caller shape, `RUNNER_PICKER_APP_ID`/`_KEY`, the App's single permission), v1.3.0 in the pin examples; `security-baseline.yml` stays unchanged (always hosted, Gate 1 A2). Report the branch tip SHA: units 7 and 13–17 pin it (D11).

## 3. Homelab: picker instances in the check_runner role, shared toolchain pins (S11)

> unit: depends=none · scope=S11 · files=ansible/roles/check_runner/defaults/main.yml, ansible/roles/check_runner/tasks/preflight.yml, ansible/roles/check_runner/tasks/instances.yml, ansible/roles/check_runner/tasks/user.yml, ansible/roles/check_runner/tasks/install.yml, ansible/roles/check_runner/tasks/register.yml, ansible/roles/check_runner/tasks/environment.yml, ansible/roles/check_runner/tasks/service.yml, ansible/roles/check_runner/templates/check-runner.service.j2, ansible/roles/check_runner/templates/env.j2, ansible/roles/check_runner/templates/job-started.sh.j2, ansible/roles/check_runner/README.md, ci/toolchain.env, scripts/tests/check-runner-instances.sh, scripts/proof.sh

- [x] 3.1 Split the instance derivation out of `preflight.yml` into `tasks/instances.yml` (imported by preflight) and write `scripts/tests/check-runner-instances.sh` first: it runs the derivation offline on localhost with fixture `check_runner_repos` and asserts "Scenario: Every repo gets a check and a picker instance" and "Scenario: Two entries would share an instance"; register it in `scripts/proof.sh` for changes under `ansible/roles/check_runner/` and the test itself. Watch both fail, then derive the picker instances per contract C7.
- [x] 3.2 Make user, install, register, environment and service handle both kinds (labels per kind, `PORT` only for `check`, own job-started hook per instance); test "Scenario: Picker instances get the same hardening" (renders the unit and checks `NoNewPrivileges=true`, home mode `0700`, no sudoers entry) first.
- [x] 3.3 Move the terraform/tflint versions and checksums into `ci/toolchain.env` (C8) and read them from role defaults with `lookup('ansible.builtin.ini', …, type='properties')`; extend the proof sensor "check runner role has no deploy credentials" to also refuse `RUNNER_PICKER_APP`. `ansible-lint`, syntax-check and the role README updated (two instances per repo).

## 4. Life-Manager: release builds, smokes and publishes its own tarball (S5, S6, S7, S8, S9, S16)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Life-Manager · depends=none · scope=S5,S6,S7,S8,S9,S16 · files=openspec/changes/ci-overhaul/**, scripts/release/check-tag.sh, scripts/release/smoke.sh, scripts/release.test.ts, scripts/workflows.test.ts, .github/workflows/release.yml, .github/workflows/ci.yml, .github/workflows/gate.yml, docs/release.md, README.md

- [x] 4.1 Create the sibling change `openspec/changes/ci-overhaul/` (proposal.md pointing at Homelab-Managment's `ci-overhaul`, Non-Goals, Done criteria, Appetite per this repo's config) with the release-side deltas from design D2 (LM `ci-pipeline` push/cancel requirements and every push-run scenario of `release-artifact`); `openspec validate ci-overhaul --strict` green. `rg -n 'proof:' openspec/specs` and keep or migrate every named test.
- [x] 4.2 `scripts/release.test.ts` first with "Scenario: A tag that doesn't match the version fails", "Scenario: A tag on a feature branch fails", "Scenario: A matching tag on main passes" (git fixture repo with an `origin`); then `scripts/release/check-tag.sh` per C9.
- [x] 4.3 Tests first for "Scenario: A booting tarball passes the smoke", "Scenario: A server that never comes up fails the smoke", "Scenario: The database path is always explicit" (fixture `build/index.js` servers); then `scripts/release/smoke.sh` per C9. Run it once against the real `npm run package` output with `SMOKE_PORT=5510` (check the port with `ss -ltn` first) and put the output tail in the report.
- [x] 4.4 `release.yml`: `check-tag` (script, `git fetch --no-tags origin main`, no `actions: read`) → `build` → `smoke` → `publish` (same-run artifact, GHCR from the verified tarball as today) → `bump` unchanged. In `scripts/workflows.test.ts` replace "Release still finds the push run" with "Scenario: Release builds its own tarball" and "Scenario: Release jobs run on GitHub-hosted only" (red against the old release.yml first).
- [x] 4.5 `ci.yml` on `pull_request` only with the C3 concurrency (runner input stays `'["self-hosted","homelab-check"]'` until unit 13), `gate.yml` without the `release-tarball` upload; tests "Scenario: CI triggers on pull requests only", "Scenario: The gate uploads no release tarball", and rename "PR and push runs skip nightly tests" to "PR runs skip nightly tests" (spec delta in the same commit).
- [x] 4.6 `docs/release.md` and README (lines 35–36, 65–66) describe the tag → build → smoke → publish path, no push run, no artifact expiry; keep every line "Runbook names the new check" asserts.

## 5. Design-System: harness, PR-only CI, actions-only Dependabot (S9, S4)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Design-System · depends=none · scope=S9,S4 · files=AGENTS.md, .github/workflows/ci.yml, .github/dependabot.yml, graphify-out/**

- [x] 5.1 Establish the harness: `## Harness` in `AGENTS.md` with `proof: npm test && npx --yes @fission-ai/openspec@1.4.1 validate --all --strict`, `ship: pr`, `release: none`; run it green.
- [x] 5.2 `ci.yml` on `pull_request` only with concurrency `ci-${{ github.event.pull_request.number }}`, `cancel-in-progress: true`; the baseline call unchanged (repinned in Ship stage D). Record `rg -n '^\s+push:' .github/workflows/ci.yml` (no hit) and `actionlint` output in the report.
- [x] 5.3 New `.github/dependabot.yml`: one `github-actions` entry, `interval: monthly`, one group `patterns: ["*"]`; record the file in the report.
- [x] 5.4 `graphify update .` and commit the graph (last task in this repo).

## 6. Homelab: settings as a tested script (S1, S2, S3)

> unit: depends=3 · scope=S1,S2,S3 · files=scripts/github-settings.sh, scripts/tests/github-settings.sh, ci/github-settings/Creative-Archive.json, ci/github-settings/Life-Manager.json, ci/github-settings/Notes-Archive.json, ci/github-settings/Rues-Arcade.json, ci/github-settings/Rues-Cooking-Hub.json, ci/github-settings/Design-System.json, ci/github-settings/Homelab-Managment.json, ci/github-settings/ci.json, ci/github-settings/.github.json, scripts/proof.sh

- [x] 6.1 `scripts/tests/github-settings.sh` first with a stubbed `gh` that records every call (stubs succeed by default): "Existing rulesets are updated, not duplicated", "A repo without a ruleset gets one", "Two rulesets on main refuse the apply", "A context no PR reports blocks the apply"; register it in `scripts/proof.sh`. Then the ruleset part of `scripts/github-settings.sh` (`check` GET-only, `apply --rulesets`, prints the previous body before a `PUT`).
- [x] 6.2 Tests first for "ci and .github are raised from first-time contributors", "The private repo is skipped", "Alerts and fixes are switched on", "Already enabled is a reported no-op"; then `--fork-approval` and `--security`.
- [x] 6.3 The nine `ci/github-settings/<repo>.json` files per C11 with the contexts from `github-repo-settings` and the existing ruleset ids; a test asserts every file parses, every context has `integration_id: 15368`, .github has no `required_status_checks`. Run `check` once (GET only) and put its output in the report; never run `apply`.

## 7. Homelab: CI on the picker, PR-only, hosted toolchain (S9, S13, S4, S10)

> unit: depends=2,3,6 · scope=S9,S13,S4,S10 · files=.github/workflows/ci.yml, .github/dependabot.yml, scripts/checks/workflow-triggers.py, scripts/tests/workflow-triggers.sh, scripts/tests/ci-workflow.sh, scripts/ci/install-toolchain.sh, scripts/proof.sh

- [x] 7.1 Fixture scenarios first in `scripts/tests/workflow-triggers.sh`: "Scenario: picker expression under a PR trigger" (pass, the exact fallback expression of C3), "Scenario: picker expression without a pinned picker" (fail), "Scenario: picker label under a PR trigger" (fail); the existing four stay. Then extend `workflow-triggers.py` per design D7.
- [x] 7.2 `scripts/tests/ci-workflow.sh` first (register in `scripts/proof.sh` for `.github/**` and itself): "Scenario: CI triggers on pull requests only" (and `deploy.yml` still on push), "Scenario: Check jobs wait for the pick", "Scenario: A pick job that fails still runs the checks", "Scenario: only the pick job reads secrets". Then `ci.yml` per C3: `proof` with `needs: pick`, `if: ${{ !cancelled() }}`, `runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}`; `security-baseline` without `needs: pick`; the ci pins at unit 2's tip SHA `# v1.3.0` (D11).
- [x] 7.3 Test "Scenario: role and hosted proof read the same pins" in `scripts/tests/ci-workflow.sh` first (asserts `install-toolchain.sh` and the role defaults both resolve from `ci/toolchain.env`); then `scripts/ci/install-toolchain.sh` (checksummed downloads into `$RUNNER_TEMP`, venv from `ci/requirements.txt`) and the `if: runner.environment == 'github-hosted'` steps in `ci.yml`.
- [x] 7.4 `.github/dependabot.yml` one monthly grouped `github-actions` entry, test "Scenario: One grouped monthly actions entry" in `scripts/tests/ci-workflow.sh` first.

## 8. Creative-Archive: release path (S5, S6, S7, S8, S9, S16)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Creative-Archive · depends=4 · scope=S5,S6,S7,S8,S9,S16 · files=openspec/changes/ci-overhaul/**, scripts/release/check-tag.sh, scripts/release/smoke.sh, scripts/release.test.ts, scripts/workflows.test.ts, .github/workflows/release.yml, .github/workflows/ci.yml, .github/workflows/gate.yml, docs/release.md, README.md

- [x] 8.1 Sibling change with CA's release-side deltas (design D2: `release` "CI workflow", "Release workflow", "Release runbook"); validate --strict; `rg -n 'proof:' openspec/specs` kept or migrated.
- [x] 8.2 Copy `scripts/release/check-tag.sh`, `scripts/release/smoke.sh` and `scripts/release.test.ts` byte-identical from Life-Manager's `flow/ci-overhaul` (`git -C …/Life-Manager show flow/ci-overhaul:<path>`); run the tests; smoke the real package once with `SMOKE_PORT=5410`.
- [x] 8.3 `release.yml` as in 4.4 (no GHCR here); replace "Release still finds the push run" with "Scenario: Release builds its own tarball" and "Scenario: Release jobs run on GitHub-hosted only", red first.
- [x] 8.4 `ci.yml` PR-only + concurrency, `gate.yml` without the upload; tests as in 4.5, rename to "PR runs skip nightly tests".
- [x] 8.5 `docs/release.md` and README lines 37/60 (no `ci / ci`, keep the asserted lines).

## 9. Notes-Archive: release path (S5, S6, S7, S8, S9, S16)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Notes-Archive · depends=4 · scope=S5,S6,S7,S8,S9,S16 · files=openspec/changes/ci-overhaul/**, scripts/release/check-tag.sh, scripts/release/smoke.sh, scripts/release.test.ts, scripts/workflows.test.ts, .github/workflows/release.yml, .github/workflows/ci.yml, .github/workflows/gate.yml, docs/release.md, README.md

- [x] 9.1 Sibling change with NA's release-side deltas (D2); validate --strict; `rg -n 'proof:' openspec/specs` kept or migrated.
- [x] 9.2 Copy the release scripts and tests from Life-Manager (as 8.2); smoke the real package once with `SMOKE_PORT=5610`.
- [x] 9.3 `release.yml` as in 4.4 (no GHCR); replace NA's "Release still finds the push run" (its `downloadsTarball` regex) with "Scenario: Release builds its own tarball" and "Scenario: Release jobs run on GitHub-hosted only", and "A release that misses the push run fails the guard" with "Scenario: A release that downloads from another run fails the guard" (mutates release.yml to add `run-id:` and expects the guard to fail), red first.
- [x] 9.4 `ci.yml` PR-only + concurrency, `gate.yml` without the upload (keep NA's `--strip-components=1` unpack); tests as in 4.5.
- [x] 9.5 `docs/release.md` (lines 7–8, 16–17, 21, "Runner and ports") and README lines 62–63.

## 10. Rues-Arcade: release path (S5, S6, S7, S8, S9, S16)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Rues-Arcade · depends=4 · scope=S5,S6,S7,S8,S9,S16 · files=openspec/changes/ci-overhaul/**, scripts/release/check-tag.sh, scripts/release/smoke.sh, scripts/release.test.ts, scripts/workflows.test.ts, .github/workflows/release.yml, .github/workflows/ci.yml, .github/workflows/gate.yml, docs/release.md, README.md

- [x] 10.1 Sibling change with RA's release-side deltas (D2, incl. "Tagged commit has no green push run"); validate --strict; proof lines kept or migrated.
- [x] 10.2 Copy the release scripts and tests from Life-Manager; smoke the real package once with `SMOKE_PORT=5710` (`DATABASE_PATH` explicit, RA's default name differs).
- [x] 10.3 `release.yml` as in 4.4 keeping RA's GHCR steps (lowercased image name, `image` context; check whether RA needs the Dockerfile sparse-checkout LM has); replace the push-run test as in 8.3, red first.
- [x] 10.4 `ci.yml` PR-only + concurrency, `gate.yml` without the upload; tests as in 4.5.
- [x] 10.5 `docs/release.md` (lines 25–28, 94–97; keep `PORT=4700`) and README lines 59–61.

## 11. Rues-Cooking-Hub: release path (S5, S6, S7, S8, S9, S16)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Rues-Cooking-Hub · depends=4 · scope=S5,S6,S7,S8,S9,S16 · files=openspec/changes/ci-overhaul/**, scripts/release/check-tag.sh, scripts/release/smoke.sh, scripts/release.test.ts, scripts/workflows.test.ts, .github/workflows/release.yml, .github/workflows/ci.yml, .github/workflows/gate.yml, docs/release.md, README.md

- [x] 11.1 Sibling change with RCH's release-side deltas (D2, incl. "First release bump fails while publish succeeds" only if it names the push run); validate --strict; proof lines kept or migrated.
- [x] 11.2 Copy the release scripts and tests from Life-Manager; smoke the real package once with `SMOKE_PORT=5810`.
- [x] 11.3 `release.yml` as in 4.4 (no GHCR); replace RCH's "Release still finds the push run" (`--event push` variant) as in 8.3, red first.
- [x] 11.4 `ci.yml` PR-only + concurrency, `gate.yml` without the upload; tests as in 4.5.
- [x] 11.5 `docs/release.md` (lines 118, 236; keep the four-context block and `"context": "ci / ci"` the runbook test asserts) and README lines 47–48.

## 12. Homelab: rootless Podman for check instances (S15)

> unit: depends=1,3 · scope=S15 · files=ansible/roles/check_runner/tasks/podman.yml, ansible/roles/check_runner/tasks/main.yml, ansible/roles/check_runner/defaults/main.yml, ansible/roles/check_runner/templates/env.j2, ansible/roles/check_runner/README.md, scripts/tests/check-runner-instances.sh

- [x] 12.1 n/a: spike said no. Test "Scenario: Only check instances get a Podman socket" in `scripts/tests/check-runner-instances.sh` first (rendered `env.j2` has `DOCKER_HOST` for `check` instances only; the derived subuid ranges don't overlap).
- [x] 12.2 n/a: spike said no. `tasks/podman.yml` (imported from `main.yml` after `user.yml`) provisioning exactly what `docs/spikes/rootless-podman.md` lists for check instances: packages as one list, subuid/subgid via a template or dedicated module (no `lineinfile`), linger, the user socket, `DOCKER_HOST` in `env.j2`; idempotent (`ansible-lint`, syntax-check). The live run is Ship stage C.

## 13. Life-Manager: picker, exact Node pin, Dependabot, version bump (S13, S15, S4, S16, S17)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Life-Manager · depends=1,2,4 · scope=S13,S15,S4,S16,S17 · files=openspec/changes/ci-overhaul/**, .github/workflows/ci.yml, .github/workflows/gate.yml, .github/workflows/nightly.yml, .github/workflows/release.yml, .github/dependabot.yml, scripts/workflows.test.ts, package.json, package-lock.json, AGENTS.md, graphify-out/**

- [x] 13.1 Runner-side deltas in the sibling change (LM "CI picks its runner by event" REMOVED → ADDED picker requirement, "Shared security baseline", "Nightly e2e workflow", "CI is a required merge check"); tests "Scenario: Check jobs wait for the pick" and "Scenario: A pick job that fails still runs the checks" first, then `ci.yml` per C3 (`!cancelled()` + hosted fallback; `security-baseline` without the pick) pinned to unit 2's tip SHA `# v1.3.0`.
- [x] 13.2 Tests first (D9 fallback, spike said no): "Scenario: The Node pin is exact and shared" (every `actions/setup-node` step in `gate.yml`, `nightly.yml` and `release.yml` is SHA-pinned and sets the same exact `22.<minor>.<patch>` string; gate and nightly have no `container:` key and run `npx playwright install chromium` without `--with-deps`) and "Nightly runs every e2e test" asserting the pick instead of the fixed label; watch them fail. Then `gate.yml`, `nightly.yml` and release `build` per C10 with one exact Node 22 version (take the current 22.x LTS patch), and `nightly.yml` gains the `pick` job with `nightly-e2e` on `needs: pick`, `if: ${{ !cancelled() }}`, `runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}` exactly. "CI pins its e2e port" (`^ {4}env:`) must stay green.
- [x] 13.3 `.github/dependabot.yml` per `ci-fleet` with test "Scenario: One grouped monthly actions entry" first; AGENTS.md Harness lines only if a sentence about CI became false.
- [x] 13.4 Version bump (patch, Gate 1: 0.11.1 → 0.11.2) in `package.json` and `package-lock.json`, the version requirement in the sibling change and the retitled test "Scenario: Package and lockfile carry 0.11.2".
- [x] 13.5 `graphify update .` and commit the graph (last task in this repo).

## 14. Creative-Archive: picker, exact Node pin, Dependabot, version bump (S13, S15, S4, S16, S17)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Creative-Archive · depends=1,2,8,13 · scope=S13,S15,S4,S16,S17 · files=openspec/changes/ci-overhaul/**, .github/workflows/ci.yml, .github/workflows/gate.yml, .github/workflows/nightly.yml, .github/workflows/release.yml, .github/dependabot.yml, scripts/workflows.test.ts, package.json, package-lock.json, AGENTS.md, graphify-out/**

- [x] 14.1 Runner-side deltas ("CI workflow" again, "Nightly e2e workflow"); "Scenario: Check jobs wait for the pick" and "Scenario: A pick job that fails still runs the checks" first, then `ci.yml` per C3 (`!cancelled()` + hosted fallback; `security-baseline` without the pick).
- [x] 14.2 Exact-Node-pin and nightly-pick tests, then `gate.yml`, `nightly.yml` and release `build` as 13.2 (same Node string as Life-Manager's 13.2, no `container:`, `npx playwright install chromium` kept, exact pick fallback expression); the CA port regression (`^ {6}PORT: "(\d+)"$` ≥ 4200) must stay green.
- [x] 14.3 `.github/dependabot.yml` (drops `npm` and the typescript ignore) with its test first; CA `release` "Dependabot" requirement modified in the sibling change.
- [x] 14.4 Version bump (patch, Gate 1: 0.3.0 → 0.3.1) with the version requirement and a version test "Scenario: Package and lockfile carry 0.3.1".
- [x] 14.5 `graphify update .` and commit the graph (last task in this repo).

## 15. Notes-Archive: picker, exact Node pin, Dependabot, version bump (S13, S15, S4, S16, S17)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Notes-Archive · depends=1,2,9,13 · scope=S13,S15,S4,S16,S17 · files=openspec/changes/ci-overhaul/**, .github/workflows/ci.yml, .github/workflows/gate.yml, .github/workflows/nightly.yml, .github/workflows/release.yml, .github/dependabot.yml, scripts/workflows.test.ts, package.json, package-lock.json, AGENTS.md

- [x] 15.1 Runner-side deltas; "The check is named checks / build-and-test" exact job list gains `pick` and "Scenario: Check jobs wait for the pick" and "Scenario: A pick job that fails still runs the checks" first, then `ci.yml` per C3 (`!cancelled()` + hosted fallback; `security-baseline` without the pick).
- [x] 15.2 Exact-Node-pin and nightly-pick tests, then `gate.yml`, `nightly.yml` and release `build` as 13.2 (same Node string as Life-Manager's 13.2, no `container:`, `npx playwright install chromium` kept, exact pick fallback expression); "CI e2e ports stay clear of the other repos" (`PORT: "4600"`) stays green.
- [x] 15.3 New `.github/dependabot.yml` with its test first.
- [x] 15.4 Version bump (patch, Gate 1: 0.4.1 → 0.4.2) with the version requirement and "Scenario: Package and lockfile carry 0.4.2".
- [x] 15.5 `AGENTS.md` `## Harness`: `ship: ask` → `ship: merge`, `release: none` → `release: tag` (Gate 1, A3), matching the release workflow it already has; `proof` and `proof-full` lines unchanged.

## 16. Rues-Arcade: picker, exact Node pin, Dependabot, version bump (S13, S15, S4, S16, S17)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Rues-Arcade · depends=1,2,10,13 · scope=S13,S15,S4,S16,S17 · files=openspec/changes/ci-overhaul/**, .github/workflows/ci.yml, .github/workflows/gate.yml, .github/workflows/nightly.yml, .github/workflows/release.yml, .github/dependabot.yml, scripts/workflows.test.ts, package.json, package-lock.json, AGENTS.md

- [x] 16.1 Runner-side deltas; "Scenario: Check jobs wait for the pick" and "Scenario: A pick job that fails still runs the checks" first, then `ci.yml` per C3 (`!cancelled()` + hosted fallback; `security-baseline` without the pick).
- [x] 16.2 Exact-Node-pin and nightly-pick tests, then `gate.yml`, `nightly.yml` and release `build` as 13.2 (same Node string as Life-Manager's 13.2, no `container:`, `npx playwright install chromium` kept, exact pick fallback expression); "CI pins the e2e port" (4700) stays green.
- [x] 16.3 `.github/dependabot.yml` (drops `npm`) with its test first.
- [x] 16.4 Version bump (patch, Gate 1: 0.7.5 → 0.7.6): RA "Version 0.7.5" requirement becomes 0.7.6 in the sibling change, version test retitled.

## 17. Rues-Cooking-Hub: picker, exact Node pin, Dependabot, version bump (S13, S15, S4, S16, S17)

> unit: repo=/home/Rue/Repos/RA-Echosystem/Rues-Cooking-Hub · depends=1,2,11,13 · scope=S13,S15,S4,S16,S17 · files=openspec/changes/ci-overhaul/**, .github/workflows/ci.yml, .github/workflows/gate.yml, .github/workflows/nightly.yml, .github/workflows/release.yml, .github/dependabot.yml, scripts/workflows.test.ts, package.json, package-lock.json, AGENTS.md, graphify-out/**

- [x] 17.1 Runner-side deltas (incl. "Required check on main"); "Scenario: Check jobs wait for the pick" and "Scenario: A pick job that fails still runs the checks" first, then `ci.yml` per C3 (`!cancelled()` + hosted fallback; `security-baseline` without the pick).
- [x] 17.2 Exact-Node-pin and nightly-pick tests, then `gate.yml`, `nightly.yml` and release `build` as 13.2 (same Node string as Life-Manager's 13.2, no `container:`, `npx playwright install chromium` kept, exact pick fallback expression); "CI e2e ports stay clear of the runner instances" (4800) stays green.
- [x] 17.3 `.github/dependabot.yml` (drops `npm` and the typescript ignore) with its test first; RCH "Dependabot" requirement modified.
- [x] 17.4 Version bump (patch, Gate 1: 0.4.1 → 0.4.2) with the version requirement and "Scenario: Package and lockfile carry 0.4.2".
- [x] 17.5 `graphify update .` and commit the graph (last task in this repo).

## 18. Homelab: runbooks and docs (S16, S10, S11)

> unit: depends=1,3,6,7,12 · scope=S16,S10,S11 · files=docs/check-runner.md, docs/ci-rollout.md, README.md, AGENTS.md, graphify-out/**

- [x] 18.1 `docs/check-runner.md`: two instances per repo (users, labels, what the picker runner holds), the guard's accepted picker expression, "When `check01` is down" rewritten as the one-line switch of the `pick` result per repo and its revert.
- [x] 18.2 `docs/check-runner.md` paragraph for the check-runner scenario "The OS difference is documented": app checks run on Debian 13 on `check01` and on Ubuntu 24.04 on hosted runners with the same exact Node and Playwright versions, the difference is accepted, and no container is used because the rootless Podman spike said no (link `docs/spikes/rootless-podman.md`).
- [x] 18.3 `docs/ci-rollout.md`: the stages A–F of design's Migration Plan as a runbook, each ⚠ step with its exact command, endpoint and `gh` scope; the App creation clicks; `scripts/github-settings.sh check|apply` usage and how to restore a previous ruleset; the post-rollout checks behind every `manual` scenario.
- [x] 18.4 README (line 110: CI runs on every PR, not on push) and AGENTS.md CI paragraph; `rg -n 'proof:' openspec/specs` and the change's delta specs: every named test exists.
- [x] 18.5 `graphify update .` and commit the graph (last task in this repo).

## Ship stages (not a unit: no checkboxes; run after Gate 2 per design Migration Plan and `docs/ci-rollout.md`)

- ⚠ irreversible A-1 Rue creates and installs the picker GitHub App (UI).
- ⚠ irreversible A-2 `gh secret set RUNNER_PICKER_APP_ID|RUNNER_PICKER_APP_KEY --repo Rue-Asha/<repo>` ×6 — `PUT /repos/{owner}/{repo}/actions/secrets/{name}`, scope `repo`.
- ⚠ irreversible A-3 `scripts/github-settings.sh apply --security --fork-approval` ×9 — `PUT …/vulnerability-alerts`, `PUT …/automated-security-fixes`, `PUT …/actions/permissions/fork-pr-contributor-approval`, scope `repo`.
- B ci PR (Gate 2 consent), Rue merges; ⚠ irreversible B-1 `git push origin v1.3.0` in Rue-Asha/ci, scope `repo` + `workflow`.
- C repin Homelab (D11); ⚠ irreversible C-1 `ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml` on host `check01` (mints `POST /repos/Rue-Asha/<repo>/actions/runners/registration-token`, scope `repo`); Homelab PR, Rue merges.
- D repin apps and Design-System; six PRs; Rue merges each.
- ⚠ irreversible E-1 `scripts/github-settings.sh apply --rulesets` ×9 — `PUT /repos/Rue-Asha/<repo>/rulesets/<id>` (LM, RCH, RA, Homelab), `POST /repos/Rue-Asha/<repo>/rulesets` (CA, NA, Design-System, ci, .github), scope `repo`.
- ⚠ irreversible F-1 per app `git push origin v<new version>` (scope `repo` + `workflow`); the bump PR auto-merges and deploys.
