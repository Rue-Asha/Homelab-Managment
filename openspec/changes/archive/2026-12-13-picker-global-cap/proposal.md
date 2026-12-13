## Why

On 2026-12-13 five app PRs picked `check01` in the same minute, because each picker looks only at its own repo's runner and queue. Five full suites ran on 4 cores, and unit (5 s) and e2e (30 s) tests hit their timeouts. The picker needs one limit across all six runner repos.

## What Changes

- `Rue-Asha/ci` `scripts/pick-runner.sh` counts, over the six runner repos, busy online `homelab-check` runners plus jobs queued for `homelab-check` (in queued and in-progress runs). At or above the limit it picks `"ubuntu-24.04"` with the reason `homelab cap reached: <n>/<max> busy`. The existing per-repo rules (own runner online and idle, no own queued job) still apply after the cap check.
- `picker.yml` gets an optional string input `max_homelab` (default `2`), passed as `MAX_HOMELAB`. A value that is not a whole number ≥ 1 falls back to 2, with a note in the summary. Callers stay unchanged.
- `picker.yml` mints one App token for `owner: Rue-Asha` and the six repos, fixed in `picker.yml`, with `permission-administration: read` and `permission-actions: read`. Every runner, run and job call uses it; `GITHUB_TOKEN` no longer reads anything. Any failed or timed-out call (10 s each) means hosted, and the reason names the repo and the call.
- Race reduction: a random 0–15 s wait before counting (`PICK_JITTER_MAX`, bash `$RANDOM` and `read -t`, no `sleep`), and a second count after a positive decision. If the second count reaches the limit, the pick goes hosted and the reason shows both counts.
- Call budget: per count, 6 runner calls, 12 run-list calls and one jobs call per listed run; up to two counts per pick. A time-budget guard (`PICK_BUDGET`, default 90 s, bash `$SECONDS`) sends the pick hosted before the 2-minute job timeout can kill it (see design.md, D3).
- Tests in ci (`tests/pick-runner.sh` with stubs keyed by repo, `tests/workflows.sh`), README `## picker`, tag `v1.4.0`.
- Homelab-Managment: the `runner-picker` and `check-runner` specs, `docs/check-runner.md` and a rollout runbook section in `docs/ci-rollout.md`.

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `runner-picker`: the App gains Actions: read. The picker workflow counts across six repos with one token. New requirements for the cap, the `max_homelab` input, the cross-repo token and the race reduction. Callers pin v1.4.0.
- `check-runner`: the credentials exception now names the App's two read permissions.

## Non-Goals

- A cross-host lock or a central queue service. For six repos the soft cap, a wide jitter and a re-check are enough; the cap is not a hard limit and picks that start within the same jitter window can exceed it.
- Weighting jobs (e2e heavier than unit) or sensing CPU load.
- A cap for any label other than `homelab-check`. Picker runners are not counted.
- An org-level variable for the limit.
- Pagination beyond 100 runs or jobs per list call (accepted, as today).
- Parallel API calls. The budget is handled serially (design.md, D3).
- Changing the callers' `pick` job permissions (`contents: read`, `actions: read` stay).

## Done criteria

- [ ] `bin/proof` in Rue-Asha/ci is green, and its output names every new "Scenario: …" test from the delta specs.
- [ ] `scripts/proof.sh --all` in Homelab-Managment is green.
- [ ] Tag `v1.4.0` exists in Rue-Asha/ci on the merge commit.
- [ ] All six callers (`ci.yml`, plus `nightly.yml` in the five apps) and Design-System's `security-baseline` call pin the v1.4.0 SHA with `# v1.4.0`.
- [ ] Two PRs opened at the same time in different repos normally produce at most 2 homelab check jobs, and a rejected pick's summary reads `homelab cap reached: …`.
- [ ] The Homelab specs (`runner-picker`, `check-runner`) and docs (`check-runner.md`, `ci-rollout.md`) describe the cap, the six-repo token and Actions: read.

## Appetite

Two sessions: the ci change with specs and docs, then the staged rollout. Exceeding it means renegotiating scope.

## Post-merge checklist (manual, live)

These steps are rollout, not build tasks. Each ⚠ step leaves the machine or changes live GitHub state and needs Rue's go. The commands are in `docs/ci-rollout.md`, section "picker-global-cap rollout".

1. ⚠ R-1 Rue grants the picker App the new repository permission Actions: read (App settings), then accepts the permission request on the installation. Without this, v1.4.0 sends every pick to hosted (the token mint is refused, so the reason reads `App token mint failed`).
2. ⚠ R-2 After the ci PR is merged, tag `v1.4.0` on its merge commit and push only that tag.
3. ⚠ R-3 Repin PRs, opened and merged one repo at a time (open, wait for its CI, merge, next), because all CI shares `check01`. Each PR changes the pin and the test/spec lines that hardcode it:
   - Homelab-Managment: `.github/workflows/ci.yml` (picker + baseline) and `scripts/tests/ci-workflow.sh` (`# v1\.3\.0` regex). Its own R-3 PR after the tag, staggered like the others (Rue, gate). This change's Homelab PR carries only specs and docs.
   - All five apps: `.github/workflows/ci.yml`, `.github/workflows/nightly.yml` and `scripts/workflows.test.ts`. The spec that names the pin changes too: `openspec/specs/release/spec.md` in Creative-Archive and Rues-Cooking-Hub, `openspec/specs/ci-pipeline/spec.md` in Life-Manager.
   - Design-System: `.github/workflows/ci.yml:28` (`security-baseline` only, no picker, no test pins it).
   - Every app's `release.yml` pins `Rue-Asha/ci` `bump-pin.yml` at v1.1.0 or v1.2.0. That is a release pin, not a picker pin, and it stays untouched (Rue, gate). No repin PR changes `release.yml`.
4. R-4 Observe: open two PRs in different repos at the same time, while `check01` is otherwise idle and `max_homelab` is at its default. Check that normally at most 2 check jobs land on `check01` (a third job from picks in the same jitter window is not a failure), and that a rejected `pick / pick` summary reads `runner: "ubuntu-24.04" — homelab cap reached: <n>/2 busy` (or the re-check form).
5. The manual scenarios of the delta specs, listed in `docs/ci-rollout.md`.

## Additions

- none. The D3 time-budget guard (`PICK_BUDGET`, 90 s) was approved by Rue at the gate and is part of S4.
