## Why

After the v1.4.0 repin, two homelab e2e suites ran at once on `check01`'s 4 cores: Life-Manager #63 and Notes-Archive #18, picked 5 s apart, both under the cap of 2. Both failed with e2e timeouts (2 and 4 tests) after 18–22 minutes, and both passed alone in 9 and 13 minutes. A cap of 2 is too high for full e2e suites, so the default goes to 1.

## What Changes

- `Rue-Asha/ci` `.github/workflows/picker.yml`: the input `max_homelab` defaults to `'1'`.
- `Rue-Asha/ci` `scripts/pick-runner.sh`: the limit is 1 when `MAX_HOMELAB` is unset, empty or not a whole number from 1 to 999; the fallback note reads `max_homelab "<value>" is not a whole number of at least 1; using 1`. With one busy job elsewhere the reason is `homelab cap reached: 1/1 busy`. A caller can still pass `with: max_homelab: '2'`.
- Tests in ci (`tests/pick-runner.sh`, `tests/workflows.sh`) follow the new default; a test pins that a caller's `max_homelab: 2` still allows a second job. README `## picker` names the default 1 and pins `# v1.4.1`.
- Homelab-Managment: the `runner-picker` spec (default 1, caller pin `# v1.4.1`), `docs/check-runner.md` (default, why 1, pin example) and a "picker-default-one rollout" section in `docs/ci-rollout.md`. The picker-global-cap rollout section stays as history.
- Release `v1.4.1` (patch). The open repin PRs move from v1.4.0 to v1.4.1 instead of being merged on v1.4.0.

## Capabilities

### New Capabilities
- none

### Modified Capabilities
- `runner-picker`: the default `max_homelab` is 1 (fallback and note too); callers pin `# v1.4.1`; the two-PR observation expects at most 1 homelab job; the over-pick example reads `3/1`.

## Impact

- ci: `scripts/pick-runner.sh`, `.github/workflows/picker.yml`, `tests/pick-runner.sh`, `tests/workflows.sh`, `README.md`; new tag `v1.4.1`.
- Homelab-Managment: `docs/check-runner.md`, `docs/ci-rollout.md`; the delta spec is synced into `openspec/specs/runner-picker/spec.md` at archive.
- Callers: the pin in `ci.yml`, `nightly.yml` (apps), the tests and specs that name it, on the repin branches (rollout, not this change's PRs).

## Non-Goals

- A real cross-repo lock, per-repo or per-suite limits, weighting e2e against unit. The cap stays soft: two picks in the same jitter window can still both go homelab (that is how the failing pair happened, 5 s apart); the default 1 narrows the overload to that race.
- Changing the jitter, the time budget or the call logic.
- Merging anything new on v1.4.0.
- Touching the `bump-pin.yml` pins in the apps' `release.yml`.

## Done criteria

- [ ] `bin/proof` in Rue-Asha/ci is green and its output names every changed "Scenario: …" test from the delta spec ("Callers without a limit get 1", "A bad limit falls back to 1 with a note", "A caller's limit replaces the default", "An earlier over-pick shows the real count", "At the default the own busy runner or queued job reaches the cap").
- [ ] `scripts/proof.sh --all` in Homelab-Managment is green.
- [ ] `git show origin/main:.github/workflows/picker.yml` in ci shows `default: '1'`; README `## picker`, `docs/check-runner.md` and `docs/ci-rollout.md` name default 1 and the pin `# v1.4.1` (the picker-global-cap section excepted).
- [ ] Tag `v1.4.1` exists in Rue-Asha/ci on the merge commit of the ci PR.
- [ ] Every caller (six `ci.yml`, five `nightly.yml`) and Design-System's `security-baseline` call pin the v1.4.1 SHA with `# v1.4.1`, each with green CI.
- [ ] Two PRs opened at the same time in two repos give one homelab job and one `pick / pick` summary with `homelab cap reached: 1/1 busy` (a same-window pair that both go homelab is not a failure).

## Appetite

One session: the ci change with specs and docs, then the retargeting. Exceeding it means renegotiating scope.

## Post-merge checklist (manual, live)

These steps are rollout, not build tasks. Each ⚠ step leaves the machine or changes live GitHub state: ask Rue first, one step per question. The commands are in `docs/ci-rollout.md`, section "picker-default-one rollout".

1. ⚠ R-1 Ask Rue: after the ci PR is merged, tag `v1.4.1` on its merge commit as an annotated tag (like v1.3.0 and v1.4.0), push only that tag, read back its commit SHA.
2. ⚠ R-2 Ask Rue before each repo: move the repin to the v1.4.1 SHA with `# v1.4.1`, one repo at a time; wait for its CI before starting the next, because the cap of 1 lets only one CI run use `check01`. Files that name the pin:
   - Creative-Archive #23 (`chore/repin-ci-v1.4.0`): `.github/workflows/ci.yml`, `.github/workflows/nightly.yml`, `scripts/workflows.test.ts`, `openspec/specs/release/spec.md`.
   - Life-Manager: #63 was already merged on v1.4.0 (2026-12-13 14:22 UTC), so `main` pins v1.4.0. It gets a new repin PR from `main` (branch `chore/repin-ci-v1.4.1`, not a retarget; confirmed by Rue at the gate) with `.github/workflows/ci.yml`, `.github/workflows/nightly.yml`, `scripts/workflows.test.ts`, `openspec/specs/ci-pipeline/spec.md`.
   - Notes-Archive #18: `.github/workflows/ci.yml`, `.github/workflows/nightly.yml`, `scripts/workflows.test.ts`.
   - Rues-Arcade #66: `.github/workflows/ci.yml`, `.github/workflows/nightly.yml`, `scripts/workflows.test.ts`.
   - Rues-Cooking-Hub #19: `.github/workflows/ci.yml`, `.github/workflows/nightly.yml`, `scripts/workflows.test.ts`, `openspec/specs/release/spec.md`.
   - Homelab-Managment #105: `.github/workflows/ci.yml` lines 33 and 85 (picker and baseline), `scripts/tests/ci-workflow.sh` line 57 (the `# v1\.4\.0` regex).
   - Design-System #14: `.github/workflows/ci.yml` line 28 (`security-baseline` only).
   - Every app's `release.yml` `bump-pin.yml` pin stays untouched.
3. ⚠ R-3 Rue merges each PR, one after the other, when its CI is green.
4. R-4 Observe: open a fresh pair of PRs in two repos at the same moment with `check01` otherwise idle and no `with:` in the callers. One check job lands on `check01`; the other pick's summary reads `runner: "ubuntu-24.04" — homelab cap reached: 1/1 busy` (or the re-check form). Two homelab jobs from a same-window pair are not a failure.

## Additions

- Accepted by Rue at the gate (part of S1/S2): the scenario "At the default the own busy runner or queued job reaches the cap". With the default 1 the calling repo's own busy runner or own queued job already reaches the cap, so the summary shows `homelab cap reached: 1/1 busy` instead of the busy-runner or queued-job reason (design.md, D1). Unit test in task 1.1.
- Declined by Rue at the gate: README pin examples outside `## picker` (lines 25 and 76 of ci `README.md`) stay as they are.

## Coverage

- S1 → task 1.3, 1.4 (scenarios: Callers without a limit get 1, A bad limit falls back to 1 with a note, A caller's limit replaces the default, An earlier over-pick shows the real count, At the default the own busy runner or queued job reaches the cap)
- S2 → task 1.1, 1.2 (the same tests, plus `MAX_HOMELAB=2` on the tests that name the limit 2)
- S3 → task 1.5, 1.6 (The docs name the default 1)
- S4 → rollout R-1 to R-4 (Callers pin v1.4.1, Two PRs in different repos at once)
