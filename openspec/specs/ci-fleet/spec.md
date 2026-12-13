# ci-fleet Specification

## Purpose
TBD - created by archiving change ci-overhaul. Update Purpose after archive.
## Requirements
### Requirement: No CI workflow runs on push to main

No CI workflow in any Rue-Asha repo SHALL trigger on `push` to `main`: app `ci.yml` (5 apps), Homelab-Managment `ci.yml`, Design-System `ci.yml` and ci `self-check.yml` SHALL trigger on `pull_request` to `main` only. App `nightly.yml` keeps `schedule` and `workflow_dispatch`; Homelab `deploy.yml` keeps its push trigger. PR runs SHALL share the concurrency group `ci-${{ github.event.pull_request.number }}` with `cancel-in-progress: true`, so a new push to a PR cancels its superseded run. Check jobs that take the picker's result (`runner-picker`) SHALL run even when the pick fails (`if: ${{ !cancelled() }}`, hosted fallback), and the `security-baseline` call SHALL always run on GitHub-hosted. The spec lives here like `ci-security-baseline`; each app's own specs point at it through the sibling change `ci-overhaul` (design D2).

#### Scenario: CI triggers on pull requests only
- **WHEN** an app's `ci.yml` is read
- **THEN** its `on:` has `pull_request` with `branches: [main]` and no `push`
- **proof:** unit ("Scenario: CI triggers on pull requests only" in each app's `scripts/workflows.test.ts`)

#### Scenario: The other repos drop the push trigger too
- **WHEN** Homelab `ci.yml`, Design-System `ci.yml` and ci `self-check.yml` are read
- **THEN** none has a `push` trigger, and Homelab `deploy.yml` still triggers on push to `main`
- **proof:** unit ("Scenario: CI triggers on pull requests only" in `scripts/tests/ci-workflow.sh` for Homelab; "Scenario: Self-check runs on pull requests only" in ci `tests/workflows.sh`); manual (Design-System has no workflow test: one-shot `rg -n '^\s+push:' .github/workflows/ci.yml` recorded in `verification.md`)

#### Scenario: Merging a PR starts no CI run
- **WHEN** a PR is merged to `main` in any of the nine repos
- **THEN** the Actions tab shows no `ci` or `self-check` run for the merge commit (Homelab shows only `deploy`)
- **proof:** manual (live merges after rollout)

#### Scenario: A superseded PR run is cancelled
- **WHEN** a second commit is pushed to a PR while its run is in progress
- **THEN** the first run is cancelled and the second runs
- **proof:** unit ("Scenario: CI triggers on pull requests only" asserts the group and `cancel-in-progress: true`); manual (live PR)

### Requirement: The gate still tests the packaged tarball and uploads nothing for releases

App `gate.yml` SHALL keep building the tarball with `npm run package`, verifying its sha256 and running e2e against the unpacked tarball (`E2E_APP_DIR`), and SHALL NOT upload a `release-tarball` artifact. The failure-only `playwright-report` upload stays.

#### Scenario: The gate uploads no release tarball
- **WHEN** an app's `gate.yml` is read
- **THEN** it runs `npm run package`, `sha256sum -c` and e2e with `E2E_APP_DIR`, and no step uploads an artifact named `release-tarball`
- **proof:** unit ("Scenario: The gate uploads no release tarball" in each app's `scripts/workflows.test.ts`)

### Requirement: Dependabot proposes action updates monthly and npm security fixes only

Every repo with workflows (the 5 apps, Design-System, ci, Homelab-Managment) SHALL have a `.github/dependabot.yml` with exactly one entry, `package-ecosystem: github-actions`, `directory: /`, `schedule.interval: monthly`, and one group matching every update (`patterns: ["*"]`). No repo SHALL configure `package-ecosystem: npm`, so the typescript-major ignore rules go away; npm security updates keep arriving through automated security fixes. .github has no workflows and gets no file.

#### Scenario: One grouped monthly actions entry
- **WHEN** an app's `.github/dependabot.yml` is read
- **THEN** it has one `updates` entry for `github-actions`, `interval: monthly`, one group with `patterns: ["*"]`, and no `npm` entry
- **proof:** unit ("Scenario: One grouped monthly actions entry" in each app's `scripts/workflows.test.ts`, in Homelab `scripts/tests/ci-workflow.sh` and in ci `tests/workflows.sh`); manual (Design-System has no workflow test: the file is read once and recorded in `verification.md`)

#### Scenario: No npm version PRs arrive
- **WHEN** a month passes after rollout
- **THEN** no new Dependabot npm version-update PR is opened in any repo, and at most one actions PR per repo
- **proof:** manual (watch the repos for a month)

#### Scenario: npm security fixes still arrive
- **WHEN** a high advisory is published for an npm dependency of an app
- **THEN** Dependabot opens a security update PR although no `npm` entry exists, and its checks run on hosted
- **proof:** manual (needs a real advisory)

### Requirement: App gate and nightly jobs pin the exact Node version

App `gate.yml` (`build-and-test`) and `nightly.yml` (`nightly-e2e`) SHALL run on the runner the picker chose without a container: the rootless Podman spike (S14, `docs/spikes/rootless-podman.md`) found that a `container:` job cannot start on `check01` (design D9). To keep the two runner kinds as close as possible, `actions/setup-node`, SHA-pinned, SHALL set an exact Node version, `node-version: 22.<minor>.<patch>`, the same string in gate, nightly and release `build`. `npx playwright install chromium` stays, at the `@playwright/test` version the lockfile pins (1.64.1 today), without `--with-deps` (the `check_runner` role installs the system libraries on `check01`). Each app's job-level `PORT` pin (LM 4500, CA 4400, NA 4600, RA 4700, RCH 4800) SHALL stay. The OS difference (Debian 13 on `check01`, Ubuntu 24.04 hosted) is accepted and documented in Homelab `docs/check-runner.md` (`check-runner`).

#### Scenario: The Node pin is exact and shared
- **WHEN** `gate.yml`, `nightly.yml` and `release.yml` are read
- **THEN** each `actions/setup-node` step is SHA-pinned and sets `node-version` to the same `22.<minor>.<patch>` string, gate and nightly declare no `container:` and run `npx playwright install chromium` without `--with-deps`, and the job-level `PORT` pin is unchanged
- **proof:** unit ("Scenario: The Node pin is exact and shared" in each app's `scripts/workflows.test.ts`; the existing port tests stay)

### Requirement: Guards that pinned the old shape are replaced

Every guard test, spec and runbook that named the push-run release path or the event-based runner choice SHALL be replaced by one that pins the new shape, never deleted without a successor: the app `scripts/workflows.test.ts` scenarios "Release still finds the push run" (all 5, including the Notes-Archive and Rues-Cooking-Hub variants), Notes-Archive's "A release that misses the push run fails the guard", "Nightly runs every e2e test" (which pins `runs-on: ["self-hosted","homelab-check"]`), Notes-Archive's exact `ci.yml` job list in "The check is named checks / build-and-test", the title "PR and push runs skip nightly tests"; the app specs `ci-pipeline` / `release` / `release-artifact` requirements that describe them; `docs/release.md` in the 5 apps; the Life-Manager, Notes-Archive, Rues-Arcade and Rues-Cooking-Hub README release lines; Homelab `docs/check-runner.md`, `README.md` and the `check-runner`/`ci-pipeline` specs.

#### Scenario: Each removed guard has a named successor
- **WHEN** the app's `scripts/workflows.test.ts` is read after the change
- **THEN** "Release still finds the push run" is gone and "Release builds its own tarball" exists, Notes-Archive's "A release that misses the push run fails the guard" is replaced by "A release that downloads from another run fails the guard", "Nightly runs every e2e test" asserts the pick instead of the fixed label, and "PR and push runs skip nightly tests" is renamed "PR runs skip nightly tests"
- **proof:** unit (the named tests themselves, in each app's `scripts/workflows.test.ts`); manual (the reviewer checks every `proof:` line in the app's `openspec/specs` still names an existing test: `rg -n 'proof:' openspec/specs` recorded in `verification.md`)

#### Scenario: The runbooks describe the new release path
- **WHEN** an app's `docs/release.md` is read
- **THEN** it says the tag's release run builds, smokes and publishes the tarball, mentions no `ci` push run and no artifact expiry, and keeps the lines the "Runbook names the new check" test asserts
- **proof:** unit ("Runbook names the new check" in each app's `scripts/workflows.test.ts`); manual (doc review at Gate 2)

