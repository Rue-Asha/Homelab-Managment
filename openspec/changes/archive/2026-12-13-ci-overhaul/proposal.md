## Why

Rue's CI runs the same gate twice (PR and push to main), the push run is secretly the release build, rulesets are missing or incomplete in 6 of 9 repos, each repo's single homelab runner is a bottleneck with no fallback, PR checks and push runs use different runner types, and Dependabot version PRs rot unmerged.

## What Changes

Across the 9 Rue-Asha repos (Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub, Design-System, Homelab-Managment, ci, .github):

- **Settings (live):** one active `main` ruleset per repo with `deletion`, `non_fast_forward`, `pull_request` (0 approvals, no bypass) and, where CI exists, strict required status checks pinned to GitHub Actions (S1); fork-PR approval `all_external_contributors` on every public repo (S2); Dependabot vulnerability alerts and automated security fixes on all 9 (S3).
- **Dependabot:** npm version updates removed everywhere; one monthly grouped `github-actions` entry per repo with workflows (S4).
- **Release moves into release.yml (5 apps):** `check-tag` checks tag == package.json version and ancestry on origin/main instead of looking for a CI run (S5); a GitHub-hosted `build` job makes the tarball (S6); a `smoke` step boots it and requires `/healthz` 200 (S7); `publish` works from the same run, behaviour as today (S8).
- **BREAKING — no CI on push to main** in any repo; gate.yml stops uploading `release-tarball`; PR runs cancel superseded ones (S9).
- **Runner picker:** a minimal GitHub App (Administration: read) with secrets in the 5 apps + Homelab (S10); one `homelab-picker` runner per runner repo on check01 (S11); a reusable picker workflow in Rue-Asha/ci that chooses the homelab runner when it is idle and GitHub-hosted otherwise (S12); the heavy check jobs (gate, nightly, Homelab `proof`) run where the picker says and still run on hosted if the pick fails; the security baseline always runs on GitHub-hosted; release jobs never use the picker (S13).
- **Same environment on both runner kinds:** a wave-1 spike on rootless Podman on check01 (S14) decides whether gate and nightly jobs run in the Playwright container on both kinds (S15) or fall back to exact pins.
- **Guards, specs, docs** that name the old shape are replaced, not silently deleted (S16); each app ships a patch version bump and tag whose release runs through the new release.yml (S17).

## Capabilities

### New Capabilities
- `runner-picker`: the reusable picker workflow in Rue-Asha/ci, its GitHub App and how callers use its output (spec lives here like `ci-security-baseline`, since Rue-Asha/ci carries no planning).
- `github-repo-settings`: rulesets, fork-PR approval and Dependabot security settings for all 9 repos.
- `ci-fleet`: rules every repo's CI follows: no push run, the gate's tarball without a release upload, the Dependabot shape, the Playwright container, replaced guards.
- `app-release`: the 5 apps' tag-driven release path (check-tag, build, smoke, publish) and the version bump that proves it.

### Modified Capabilities
- `check-runner`: a second, picker-only runner per repo; the picker key is present during picker jobs; nightly joins PR checks as homelab work; rootless Podman (or the pin fallback) for the Playwright container; the check01-down runbook switches the picker.
- `ci-pipeline`: no push run; `proof` runs where the picker says, with the pinned toolchain installed on hosted; picker secrets are the only Actions secrets; the self-hosted guard accepts the picker labels and expression; strict required checks.
- `ci-security-baseline`: the ci self-check runs on PRs only (the baseline itself stays on GitHub-hosted, no new input).

The apps' own capabilities (`ci-pipeline`, `release`, `release-artifact`, and the Dependabot requirements in Creative-Archive and Rues-Cooking-Hub `release`) change through a sibling OpenSpec change named `ci-overhaul` in each app repo (design D2). Design-System has no CI capability and gets no sibling change.

## Impact

- Rue-Asha/ci: new `picker.yml` + `scripts/pick-runner.sh`, `self-check.yml` trigger, dependabot.yml, harness, tag v1.3.0.
- 5 apps: `.github/workflows/{ci,gate,nightly,release}.yml`, `.github/dependabot.yml`, `scripts/workflows.test.ts`, `scripts/release/`, openspec specs, `docs/release.md`, READMEs, version bump; Notes-Archive's Harness becomes `ship: merge`, `release: tag`.
- Homelab-Managment: `ansible/roles/check_runner/`, `ci/toolchain.env`, `.github/workflows/ci.yml`, `.github/dependabot.yml`, `scripts/checks/workflow-triggers.py`, `scripts/tests/{workflow-triggers,ci-workflow,check-runner-instances,github-settings}.sh`, `scripts/ci/install-toolchain.sh`, `scripts/github-settings.sh` with `ci/github-settings/<repo>.json`, `docs/check-runner.md`, `docs/ci-rollout.md`, `docs/spikes/rootless-podman.md`, README/AGENTS CI lines.
- Design-System: `ci.yml`, new `dependabot.yml`.
- Live: GitHub App (created by Rue), Actions secrets in 6 repos, repo settings and rulesets in 9 repos, playbook run on check01, a podman spike on check01, tag pushes.

## Non-Goals

- Merge queue — not available on a User account.
- Moving repos into an organization / shared runner pool — too large, Rue picked option B.
- Auto-merge for Dependabot PRs — Rue merges by hand.
- A container image for Homelab `proof` — toolchain pins cover it.
- Homelab runners for Design-System and ci — light checks, stay hosted.
- Fixing flaky e2e tests — separate change.
- Ephemeral/JIT runners — conflicts with credential-free check01.
- Automatic fallback when check01 itself is down — picker on check01 is an accepted single point of failure; manual switch in the runbook.
- deploy.yml / runner01 changes.

## Done criteria

- [ ] `gh api repos/Rue-Asha/<repo>/rules/branches/main` shows pull_request, deletion, non_fast_forward and strict required checks for all 9 repos; fork-PR approval reads `all_external_contributors`.
- [ ] Merging a PR to main starts no CI run in any repo (Actions tab).
- [ ] A PR in an app repo shows the picker's decision in the job summary; with check01 idle it runs on homelab, a second simultaneous PR runs on hosted.
- [ ] A Dependabot PR's checks run on hosted.
- [ ] Each app's new tag publishes a release through build → smoke → publish, and a Homelab bump PR appears.
- [ ] No new npm version PRs from Dependabot; the actions config says monthly + grouped.
- [ ] Gate/nightly jobs run in the Playwright container on both runner kinds (or the spike's fallback is documented).

## Appetite

3–4 sessions, staged rollout.
