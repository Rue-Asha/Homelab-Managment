# Scope: ci-overhaul

Triage: feature + live — CI overhaul across 9 Rue-Asha repos (rulesets, release build in release.yml, homelab-first runner picker, container checks, dependabot security-only). Live steps on check01 and GitHub settings. Appetite: 3–4 sessions, staged rollout.

## Problem
Rue's CI runs the same gate twice (PR and push to main), the push run is secretly the release build, rulesets are missing or incomplete in 6 of 9 repos, each repo's single homelab runner is a bottleneck with no fallback, PR checks and push runs use different runner types, and Dependabot version PRs rot unmerged.

## Flows
- PR: open/update PR → `pick` job on check01 picker runner → checks + security-baseline on homelab runner (idle) or GitHub-hosted (busy/offline/no token) → required checks green, branch up to date (strict) → merge → no CI run on main.
- Release: Rue tags `v*` on a main commit → `check-tag` (tag == package.json version, commit is on origin/main) → `build` on GitHub-hosted (npm ci, package, sha256) → `smoke` (unpack, `node build`, `/healthz` 200) → `publish` (attest, GitHub Release, GHCR image for Life-Manager/Rues-Arcade) → `bump` PR into Homelab-Managment.
- Dependabot security PR or fork PR: opened → picker has no token → everything on GitHub-hosted → Rue merges by hand.
- Dependabot actions update: once a month one grouped PR per repo bumping action/ci SHA pins → CI on GitHub-hosted → Rue merges by hand.
- Nightly: cron → picker → full e2e on homelab or hosted.
- check01 down: picker jobs stay queued → Rue follows the runbook and switches the picker's `runs-on` to GitHub-hosted (one line), or waits.

## Runner model (confirmed with Rue)
- Per runner repo (5 apps + Homelab-Managment) on check01: one `homelab-check` runner (exists) + one new `homelab-picker` runner (only runs the picker job).
- GitHub-hosted `ubuntu-24.04` is the fallback pool for checks and the only pool for release builds.
- Design-System, ci, .github: GitHub-hosted only, no picker.

## In scope

### Settings (GitHub, ⚠ live)
- **S1** Every repo (Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub, Design-System, Homelab-Managment, ci, .github) has exactly one active ruleset on `main` with `deletion`, `non_fast_forward`, `pull_request` (0 approvals, no bypass actors), and — in every repo with CI — `required_status_checks` with `strict_required_status_checks_policy: true`, contexts pinned to GitHub Actions (integration 15368).
  - Required contexts: apps `checks / build-and-test`, `security-baseline / workflow-lint`, `security-baseline / secret-scan`, `security-baseline / dependency-review`; Homelab-Managment `proof` + the 3 baseline checks; Design-System `test` + the baseline checks it reports; ci the baseline checks its self-check reports; .github none (no workflows).
  - edges: existing rulesets (Life-Manager 24460686, Rues-Cooking-Hub 25563035, Rues-Arcade 24514889, Homelab-Managment 24459531) are updated in place, not duplicated · a context name that no PR run reports would block every merge → names are taken from a real PR run's check list after the workflow changes land · bump-pin PRs in Homelab still auto-merge (they come through a PR) · a pick job that never runs leaves required checks pending (accepted, R1).
- **S2** Fork-PR approval policy is `all_external_contributors` on every public repo.
  - edges: private Design-System → endpoint may not apply; skip and say so.
- **S3** Dependabot vulnerability alerts and automated security fixes are enabled on all 9 repos (including Notes-Archive and Design-System, which have no dependabot.yml).
  - edges: already enabled → no-op, reported.

### Dependabot config
- **S4** No repo has npm version updates any more; every repo with workflows has one `github-actions` entry, `interval: monthly`, one group covering all updates, so at most one actions PR per repo per month. Repos: 5 apps, Design-System (new file), ci, Homelab-Managment.
  - edges: the typescript-major ignore rules go away with the npm entry · security updates for npm still arrive (they need no npm entry) · specs with a Dependabot requirement (Creative-Archive and Rues-Cooking-Hub `release`) are updated · .github has no workflows → no file.

### Release moves into release.yml (5 apps)
- **S5** `check-tag` fails, and nothing is built or published, when the tag doesn't match package.json's version or the tagged commit isn't an ancestor of origin/main. It no longer looks for a CI run.
  - edges: tag on a feature branch → fails with a message naming the commit · tag re-pushed on the same commit → existing `gh release create` behaviour, unchanged.
- **S6** A `build` job on GitHub-hosted `ubuntu-24.04` (never check01) runs npm ci, `npm run package` and the sha256 check, and uploads `release-tarball` inside the release run.
- **S7** A smoke step unpacks the tarball, starts `node build` with a temp `DATABASE_PATH` and a fixed PORT, and requires `GET /healthz` → 200 within a timeout; on failure nothing is published and the server log is in the job output.
  - edges: Life-Manager has no `migrations/` and no try/catch in healthz (200 still means booted) · Rues-Arcade's default DB name differs (set DATABASE_PATH explicitly) · server never comes up → timeout fails the job.
- **S8** `publish` takes the tarball from the same run: sha256 verify, provenance attestation, GitHub Release, GHCR image built from the verified tarball (Life-Manager, Rues-Arcade), `bump` PR into Homelab-Managment — behaviour as today.
- **S9** No CI workflow runs on push to main in any repo: app ci.yml, Homelab ci.yml (deploy.yml stays), Design-System ci.yml, ci self-check.yml. gate.yml keeps the e2e run against the packaged tarball but no longer uploads `release-tarball`. PR concurrency cancels superseded runs.
  - edges: the "Release still finds the push run" guard scenarios (5 apps, Notes-Archive's extra "A release that misses the push run fails the guard") are replaced, not deleted silently.

### Runner picker
- **S10** A dedicated GitHub App (Administration: read, nothing else) is installed on the 5 apps + Homelab-Managment; each has secrets for its app id and private key. ⚠ Rue creates the app in the GitHub UI; secrets are set via gh after approval.
- **S11** check01 runs one extra persistent runner per runner repo with label `homelab-picker`, provisioned by the `check_runner` role (own user, same hardening). ⚠ live playbook run, Rue approves.
  - edges: role re-run is idempotent · picker runner offline → picker jobs queue (R1).
- **S12** A reusable picker workflow in Rue-Asha/ci runs on `[self-hosted, homelab-picker]`, mints an installation token, and outputs `["self-hosted","homelab-check"]` when the repo's `homelab-check` runner is online, not busy, and no queued job in the repo waits for that label; otherwise `"ubuntu-24.04"`. It writes the decision and its reason to the job summary.
  - edges: no token (Dependabot, fork PR) → hosted · API error or timeout → hosted · runner offline → hosted · two PRs at once → picker jobs run one after another on the single picker runner, the second sees the first's queued job → hosted.
- **S13** Every heavy check job uses the picker result: app `checks` (gate.yml), app `nightly.yml`, Homelab `proof`. The `security-baseline` jobs always run on GitHub-hosted (Gate 1, A2). Release jobs never use the picker.
  - edges: pick job fails or crashes → the check jobs still run (`!cancelled()`) on `"ubuntu-24.04"` (Gate 1, A1) · Homelab `proof` on hosted installs the pinned toolchain (pins shared with the check_runner role) and on check01 uses the root-owned one — same versions · Homelab `scripts/checks/workflow-triggers.py` + its tests accept the picker expression · the check names stay `checks / build-and-test` and `proof` (required contexts unchanged) · Design-System and ci keep hosted and call the baseline without picker.

### Same environment on both runner kinds
- **S14** spike (wave 1, live on check01 ⚠): can a `check-runner-<slug>` user run a GitHub Actions `container:` job with rootless Podman (docker-compatible socket per user) in the unprivileged LXC — no root, no sudo, no docker group, egress firewall still enforced for the container? → yes: S15 uses containers on both kinds · no: S15 falls back to exact pins (Node patch version + same Playwright version) and the OS difference is documented as accepted.
- **S15** App gate and nightly jobs run inside `mcr.microsoft.com/playwright:v1.64.1-noble` on homelab and hosted runners, without a `playwright install` step.
  - edges: a guard test fails when the image tag and the locked `@playwright/test` version differ · the image's Node major must match production Node 22 (else setup-node inside the container) · `--ipc=host`/`--init` options as Playwright recommends · per-repo PORT pins stay.

### Guards, specs, docs, ship
- **S16** Every guard test, spec and runbook that names the old shape is updated: app `scripts/workflows.test.ts`, openspec `ci-pipeline` / `release` / `release-artifact` specs per app, Homelab `check-runner` and `ci-pipeline` specs (secrets on the picker, no push run), `docs/release.md` (5 apps), `docs/check-runner.md` (picker, podman, "check01 down" one-line switch), Life-Manager README.
- **S17** Each app ships with a patch bump and a tag; the tag's release runs green through the new release.yml and opens the Homelab bump PR (live proof of S5–S8).

## Non-goals
- Merge queue — not available on a User account.
- Moving repos into an organization / shared runner pool — too large, Rue picked option B.
- Auto-merge for Dependabot PRs — Rue merges by hand.
- A container image for Homelab `proof` — toolchain pins cover it.
- Homelab runners for Design-System and ci — light checks, stay hosted.
- Fixing flaky e2e tests — separate change.
- Ephemeral/JIT runners — conflicts with credential-free check01.
- Automatic fallback when check01 itself is down — picker on check01 is an accepted single point of failure; manual switch in the runbook.
- deploy.yml / runner01 changes.

## Codebase touchpoints
- `Rue-Asha/ci`: new picker workflow; `security-baseline.yml` gets a `runner` input; `self-check.yml` loses push; new tag (v1.3.0). (explorer: release path)
- 5 apps: `.github/workflows/ci.yml` (no push, `pick` job, runner from picker), `gate.yml` (container, no release-tarball upload), `nightly.yml` (picker, container), `release.yml` (check-tag ancestry, build, smoke, publish from same run), `.github/dependabot.yml`, `scripts/workflows.test.ts`, openspec specs, `docs/release.md`. (explorer: release path)
- Homelab-Managment: `ansible/roles/check_runner/` (picker runners, rootless podman), `ansible/inventory/group_vars/check_runner/vars.yml`, `.github/workflows/ci.yml`, `scripts/checks/workflow-triggers.py` + `scripts/tests/workflow-triggers.sh`, `docs/check-runner.md`, specs `check-runner`, `ci-pipeline`. (explorer: check01)
- Design-System: `ci.yml` (no push), new `dependabot.yml`.
- `/healthz` exists in all 5 apps (`src/routes/healthz/+server.ts`). (explorer: release path)

## Risks
- R1 Picker on check01 is a single point of failure → accepted (Rue's choice): runbook one-line switch.
- R2 Rootless Podman + Actions `container:` in an unprivileged LXC is unproven → spike S14 with fallback.
- R3 The picker app key is present on check01 during picker jobs, against the check-runner "credential-free" spec → accepted: Administration-read-only app, key never stored on the host, untrusted code never reaches check01 (S12 edges); spec updated in S16.
- R4 Race between two picks → resolved by S12 (serial picker runner + queued-job check).
- R5 Rollout order: an app PR that uses the picker before picker runners, app and ci tag exist would hang → resolved: staged rollout (app + secrets → Homelab role + playbook → ci tag → apps), each live step ⚠.
- R6 strict without merge queue re-runs open PRs after each merge → accepted.
- R7 Required context names drift from reported names → resolved in S1 edges (taken from a real PR run).
- R8 check01 (4 cores) gets 6 more runner processes → accepted: picker jobs are seconds long.

## Decisions
- Push-to-main CI run goes away everywhere; the release build moves into release.yml — strict + required checks already test the tree that lands on main (Rue).
- No full gate at release; build + smoke of the artifact only — code is tested in the PR, the new artifact isn't (Rue).
- Release builds stay on GitHub-hosted — trust: check01 runs PR code.
- Runner option B: picker, homelab first, hosted fallback (Rue), picker on its own check01 runner (Rue), via a new minimal GitHub App (Rue), untrusted PRs always hosted (Rue).
- pull_request rule everywhere, no bypass (Rue).
- Containers via rootless Podman after a spike, fallback exact pins (Rue).
- Dependabot: npm version updates off, actions monthly grouped, security updates on (Rue).
- Design-System and ci stay hosted-only (Rue).
- Apps ship with a patch bump + tag (memory: release tags on ship); patch confirmed by Rue at Gate 1.
- Gate 1: A1 accepted (failed pick → checks on hosted), A2 accepted (security-baseline always hosted; a hosted outage blocking those 3 required checks is accepted), A3 accepted (Notes-Archive Harness → `ship: merge`, `release: tag`).

## Done when
- `gh api repos/Rue-Asha/<repo>/rules/branches/main` shows pull_request, deletion, non_fast_forward and strict required checks for all 9 repos; fork-PR approval reads `all_external_contributors`.
- Merging a PR to main starts no CI run in any repo (Actions tab).
- A PR in an app repo shows the picker's decision in the job summary; with check01 idle it runs on homelab, a second simultaneous PR runs on hosted.
- A Dependabot PR's checks run on hosted.
- Each app's new tag publishes a release through build → smoke → publish, and a Homelab bump PR appears.
- No new npm version PRs from Dependabot; the actions config says monthly + grouped.
- Gate/nightly jobs run in the Playwright container on both runner kinds (or the spike's fallback is documented).

## Split off
- none
