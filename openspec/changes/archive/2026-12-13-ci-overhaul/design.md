## Context

State on 2026-12-12, read from origin/main and the GitHub API (GET only):

- **Apps** (Creative-Archive CA, Life-Manager LM, Notes-Archive NA, Rues-Arcade RA, Rues-Cooking-Hub RCH) carry near-identical `ci.yml` (PR + push; `checks` calls `gate.yml` with `runner` = push ? `["ubuntu-24.04"]` : `["self-hosted","homelab-check"]`; `security-baseline` pinned to Rue-Asha/ci v1.1.0 `7b49f3d…`), `gate.yml` (one job `build-and-test`, `runs-on: ${{ fromJSON(inputs.runner) }}`, job-level `PORT` LM 4500 / CA 4400 / NA 4600 / RA 4700 / RCH 4800, `npx playwright install chromium`, `npm run package`, e2e against the unpacked tarball, unconditional `release-tarball` upload), `nightly.yml` (`nightly-e2e` on `["self-hosted","homelab-check"]`) and `release.yml` (`check-tag` compares tag and version, then waits for the `ci` push run on the commit and checks its artifact; `publish` downloads `release-tarball` by `run-id`, attests, releases; LM and RA also push a GHCR image; `bump` calls `bump-pin.yml` v1.1.0). No release path checks ancestry today.
- `@playwright/test` resolves to 1.64.1 in every lockfile; production is Node 22. (The Playwright container image is moot after the spike, see D9.)
- `/healthz` exists in all 5 apps. LM has no `migrations/` and no try/catch in `/healthz`; RA's default DB name differs (`DATABASE_PATH` must be explicit).
- **Rulesets:** LM 24460686 and RCH 25563035 (deletion, non_fast_forward, strict required checks, no `pull_request`), RA 24514889 (deletion, non_fast_forward, `pull_request`, no required checks), Homelab 24459531 (`pull_request`, strict required checks without `integration_id`, no deletion/non_fast_forward). CA, NA, Design-System, ci, .github: none. Account plan is Pro, so a ruleset on private Design-System works.
- **Reported check names** (recent PR head commits, app 15368): apps `checks / build-and-test` + `security-baseline / {workflow-lint,secret-scan,dependency-review}`; Homelab `proof` + the 3; Design-System `test`, `security-baseline / workflow-lint`, `security-baseline / secret-scan`, `security-baseline / dependency-review` (skipped, input `dependency-review: false`); ci the 3 baseline names; .github none (no workflows).
- **Fork-PR approval:** `all_external_contributors` on the apps and Homelab, `first_time_contributors` on ci and .github, 422 on private Design-System. **Vulnerability alerts and automated security fixes are off in all 9.**
- **Dependabot:** LM, CA, RCH `github-actions` + `npm` weekly with a typescript-major ignore; RA the same without the ignore; Homelab and ci `github-actions` weekly; NA, Design-System, .github none.
- **check01:** role `check_runner`, one instance per repo in `check_runner_repos` (6 repos), user `check-runner-<slug>`, runner `check01-<slug>`, label `homelab-check`, `PORT = 4173 + index`, `NoNewPrivileges`, egress firewall, no Docker/Podman; LXC `nesting` is on by module default.
- **Secrets:** `HOMELAB_BUMP_APP_ID/KEY` in the 5 apps only. gh token scopes: `repo`, `workflow`, `user`, `read:org`, `gist`, `project`, `read:packages`.
- **Harness:** apps `npm run proof` / `npm run proof:full`; CA, LM, RA, RCH `ship: merge`, `release: tag`; NA `ship: ask`, `release: none` (but it has a release workflow and tags); Homelab `scripts/proof.sh --all`, `ship: pr`; .github `bin/proof`, `ship: merge`; **Design-System and ci have no `## Harness`.**

## Goals / Non-Goals

**Goals:** every S-item of `scope.md` (S1–S17), staged so no app PR waits on a picker that does not exist yet (R5).

**Non-Goals:** as in proposal.md — no merge queue, no organisation or shared runner pool, no Dependabot auto-merge, no container for Homelab `proof`, no homelab runners for Design-System and ci, no flaky-test fixes, no ephemeral/JIT runners, no automatic fallback when check01 is down, no deploy.yml/runner01 changes.

## Decisions

### D1 Repo units

`flow-unit` and `flow-status` cover one repo (this one). Units with `repo=` in their annotation run in another repo and the orchestrator handles them by hand:

1. `git -C <repo> fetch origin`, then `git -C <repo> worktree add ~/.cache/flow/<repo>/ci-overhaul -b flow/ci-overhaul origin/main` (never in the primary checkout; local checkouts are dirty or behind). A repo with two units (the apps) runs them one after the other on that one branch in that one worktree (serial mode: the builder commits one commit per task and the orchestrator ticks the boxes here).
2. The builder works in that worktree and commits after the repo's own `proof` is green. Repos without a harness get one in their first task (ci, Design-System).
3. There is no merge into this repo. Each repo's `flow/ci-overhaul` is that repo's feature branch; Verify reads them with `git -C <repo> diff origin/main...flow/ci-overhaul`.
4. Close archives each repo's sibling change (D2) on its branch; Ship follows the staged plan below and each repo's ship policy (all `pr` under the `live` flag: flow never merges, Rue does).
5. `graphify update .` runs only as the last task of the last unit per repo that has `graphify-out/` (Homelab U18, LM U13, CA U14, RCH U17, Design-System U5). NA, RA, ci have no graph.

### D2 Specs across repos

- **Fleet specs live here**, following the precedent of `ci-security-baseline` ("its code lives in Rue-Asha/ci; its spec lives here"): `runner-picker` (picker workflow, App, caller shape), `github-repo-settings` (S1–S3), `ci-fleet` (no push run, gate tarball, Dependabot shape, exact Node pin without a container, guard replacement) and `app-release` (S5–S8, S17). Rue-Asha/ci has no `openspec/` and gets none.
- **App specs** change through a sibling OpenSpec change named `ci-overhaul` in each app repo (`openspec/changes/ci-overhaul/proposal.md` pointing here, plus delta specs), created by the app's release unit, extended by its runner unit, validated with `openspec validate ci-overhaul --strict` in that repo as part of the unit's proof, and archived by Close on the app's branch, so each app PR carries its own spec sync. The app deltas MODIFY or REMOVE every requirement that pins the old shape and point at the fleet spec instead of restating it; scenario titles in the app deltas match the test names in that app's `scripts/workflows.test.ts` / `scripts/release.test.ts`. Requirements to touch (from origin/main):
  - **LM** `ci-pipeline`: "CI gate on every change to main", "Shared security baseline", "CI is a required merge check", "CI cancels superseded PR runs" (drop "Push runs on main are not cancelled"), "CI picks its runner by event" (REMOVED, replaced by an ADDED requirement on the picker), "Nightly e2e workflow", "Release runbook"; `release-artifact`: every scenario on the push run ("Tag pushed before the push run is listed", "Tagged commit has no push run", "Red push run publishes nothing", "Expired or missing artifact", "Release workflow has no gate call") and the version requirement (0.11.1 → new version).
  - **CA, NA, RA, RCH** `release`: "CI workflow" (text that pins `--workflow ci.yml`, `release-tarball` in gate, push runner), "Release workflow", "Release runbook", "Nightly e2e workflow"; CA and RCH "Dependabot"; RCH "Required check on main"; RA "Version 0.7.5". `harness` specs need no change.
- Design-System has no CI capability in its specs; its CI change is covered by `ci-fleet` and `github-repo-settings` here, so it gets no sibling change.

### D3 Staged rollout and the single Gate 2

Build and Verify run fully offline (fixture tests, workflow-text tests, actionlint, `openspec validate`), except the S14 spike. Gate 2 approves one staged Ship plan (Migration Plan below). Gate 2 consent covers pushing each repo's `flow/ci-overhaul` and opening its PR; every other step that leaves the machine (App creation, secrets, settings, playbook run, tag pushes) is a ⚠ step that the orchestrator asks Rue for at that point, one line each, as ship.md requires for settings and extra tags. Stages are ordered so that every PR's own run finds what it needs. The live behaviour (picker decisions, container on both kinds, no push runs, releases) is proven only after the stages, through the manual checklist in `verification.md` and the runbook in `docs/ci-rollout.md`; no unit holds post-merge tasks.

### D4 Picker

`picker.yml` (C1) runs `scripts/pick-runner.sh` on `[self-hosted, homelab-picker]`. The App token is minted by `actions/create-github-app-token` (SHA-pinned, as in `bump-pin.yml`) only when both secrets are non-empty, with `continue-on-error: true`. The script reads runners with the App token (`GET /repos/{repo}/actions/runners`, needs Administration: read) and queued work with `GITHUB_TOKEN` (`GET /repos/{repo}/actions/runs?status=queued` and `?status=in_progress`, then `GET …/runs/{id}/jobs?filter=latest`, needs `actions: read`), each call a `curl` under `timeout 10` (C2). Any failure → `"ubuntu-24.04"` with the reason. The single picker runner per repo serialises picks, and the queued-job check covers the gap between one pick's decision and its check job starting (R4). The script always exits 0.

### D5 Picker runners in the role

The instance derivation in `preflight.yml` yields two instances per repo (C7). Picker instances reuse the user, install, register, environment and service task files with `kind`-dependent values (label, PORT only for `check`). Fork-policy preflight, registration-token minting on the controller and the hardening are shared.

### D6 Homelab `proof` on a hosted runner

Terraform and tflint pins move from role defaults into `ci/toolchain.env` (C8); the role reads them with `lookup('ansible.builtin.ini', …, type='properties')`, and `scripts/ci/install-toolchain.sh` installs the same versions (checksummed) plus the `ci/requirements.txt` venv into `$RUNNER_TEMP` when `runner.environment == 'github-hosted'`. The pre-flip hosted steps in `git log -p -- .github/workflows/ci.yml` are the starting point.

### D7 Guard for the picker expression

`workflow-triggers.py` accepts, under untrusted triggers, exactly `[self-hosted, homelab-check]` or exactly `${{ fromJSON(needs.pick.outputs.runner) }}` on a job whose `needs` contains `pick`, where job `pick` `uses: Rue-Asha/ci/.github/workflows/picker.yml@<40 hex>`. `homelab-picker` in this repo's workflows is refused (only picker.yml in Rue-Asha/ci requests it).

### D8 Release scripts, one reference implementation

`scripts/release/check-tag.sh` and `scripts/release/smoke.sh` (C9) are written test-first in Life-Manager (U4, wave 1, the hardest case with GHCR and no migrations). The CA, NA, RA, RCH release units copy both scripts byte-identical from LM's `flow/ci-overhaul` and adapt only `scripts/release.test.ts` paths if needed. Alternative considered: a reusable `release-build.yml` in Rue-Asha/ci; rejected because scope keeps the release path in each app's `release.yml` and it would add a third ci release to the rollout.

### D9 Container, and the fallback if the spike says no

Yes (not taken): a `container: mcr.microsoft.com/playwright` block in gate and nightly, rootless Podman on check01 check instances (U12). The runner talks to a per-user `podman.socket` started by the user's lingering systemd manager, outside the runner unit's `NoNewPrivileges`, through a docker CLI with `DOCKER_HOST`; the spike verifies exactly that and the egress rules for container traffic.

No: U12 is dropped (its boxes ticked as "n/a: spike said no" by the orchestrator), and before the app runner units are briefed the orchestrator replaces, in one commit, `ci-fleet` "App gate and nightly jobs run in the Playwright container" and `check-runner` "Check instances run container jobs with rootless Podman" with: *gate and nightly run on the runner the picker chose without a container; `actions/setup-node` pins the exact Node version (`node-version: 22.<minor>.<patch>`, the same in gate, nightly and release `build`), `npx playwright install chromium` stays (the lockfile pins 1.64.1), and the OS difference between Debian 13 on check01 and Ubuntu 24.04 hosted is documented as accepted in `docs/check-runner.md`*; scenarios: "The Node pin is exact and shared" (unit, workflows.test.ts) and "The OS difference is documented" (manual). The app runner units' task x.2 then implements that instead.

Decision (U1 spike, 2026-12-13): no, so the fallback applies and U12 is n/a. Rootless Podman works for a check user once its subuid range lies inside the LXC's 65536 ids, but a `container:` job never starts: the runner puts the job container on its own user-defined network, which needs `pasta` and so `/dev/net/tun` (absent on check01), rejects `--network host` in `options`, and always bind-mounts `/var/run/docker.sock`, which does not exist. The firewall and no-escalation checks held where a container ran. Evidence, the revert and what a yes would take: `docs/spikes/rootless-podman.md`.

### D10 Settings as a tested script

`scripts/github-settings.sh check|apply [--rulesets|--security|--fork-approval] [repo…]` with the desired state in `ci/github-settings/<repo>.json` (C11). `check` is GET-only and also confirms each required context appears in the latest PR's check-runs; `apply` refuses on a missing context or two rulesets on `main`, updates by id, creates only where none exists, and prints the previous ruleset JSON before replacing it (rollback source). Smaller alternative: a runbook of hand-run `gh api` calls with the JSON inline; the script buys tested idempotence (update in place, skip private, no-op when enabled) and a one-command Done check.

### D11 Pinning a ci release that doesn't exist yet

Units pin `Rue-Asha/ci/.github/workflows/picker.yml@<SHA> # v1.3.0` (and move the `security-baseline.yml` pin to the same SHA, so one repo pins one ci release) with SHA = the tip of ci's `flow/ci-overhaul` after U2 (a well-formed 40-hex pin that the format tests accept). Ship stage B tags the merged ci commit `v1.3.0`; stages C and D repin every repo branch to that tag's commit SHA in one mechanical commit per repo (`flow(ci-overhaul): repin Rue-Asha/ci to v1.3.0`) and rerun that repo's proof before pushing. Design-System moves from v1.2.0 to v1.3.0 in the same way (no input change for it).

### D12 Required contexts

Exactly the names reported today (Context); the new `pick / pick` check is not required, so a Dependabot or fork PR never waits on it beyond the pick job itself. Design-System requires `test` and the two baseline checks that actually run; its `dependency-review` is always skipped and is not required. No required name changes with the picker.

### D13 Version bump

Scope says patch, ship.md's track default for a feature is minor. Shipped app code does not change (only workflows, tests, scripts outside the tarball and the version), so the plan used patch and Rue confirmed patch at Gate 1. Planned: CA 0.3.0 → 0.3.1, LM 0.11.1 → 0.11.2, NA 0.4.1 → 0.4.2, RA 0.7.5 → 0.7.6, RCH 0.4.1 → 0.4.2 (minor would be 0.4.0, 0.12.0, 0.5.0, 0.8.0, 0.5.0). The bump is the last code task of each app runner unit, with the version requirement in the app's sibling change and its retitled version test.

## Contracts

**C1 Picker workflow** — `Rue-Asha/ci/.github/workflows/picker.yml`, `on: workflow_call`; `secrets: app_id (required: false), app_private_key (required: false)`; `outputs: runner` = `jobs.pick.outputs.runner`; job id `pick`, `name: pick` (check name `pick / pick`), `runs-on: [self-hosted, homelab-picker]`, `timeout-minutes: 2`, `permissions: {contents: read, actions: read}`, no checkout of the caller. Summary line: `runner: <value> — <reason>`. A called job can only narrow its caller job's permissions, so every caller's `pick` job grants the same `permissions: {contents: read, actions: read}` (C3); without it GitHub refuses the caller's run at startup.

**C2 `scripts/pick-runner.sh`** (Rue-Asha/ci) — env in: `APP_TOKEN` (may be empty), `GH_TOKEN` (= `GITHUB_TOKEN`), `GITHUB_REPOSITORY`, `GITHUB_OUTPUT`, `GITHUB_STEP_SUMMARY`; writes `runner=<json>` and `reason=<text>` to `$GITHUB_OUTPUT`; `<json>` is exactly `["self-hosted","homelab-check"]` or `"ubuntu-24.04"`; exit 0 always. Calls the REST API (`${GITHUB_API_URL:-https://api.github.com}`) with `timeout 10 curl -fsS`, the token passed on stdin through `--config -` so it never shows in the process list, and reads it with `jq`; `check01` has no `gh`, and the `check_runner` role installs `curl` and `jq`. Tests stub `curl` and `timeout` and run the script with only `bash`, `timeout`, `curl` and `jq` on `PATH` (`tests/pick-runner.sh`).

**C3 Caller shape** (5 apps `ci.yml`, Homelab `ci.yml`; apps `nightly.yml` analog):

```yaml
on:
  pull_request:
    branches: [main]
concurrency:
  group: ci-${{ github.event.pull_request.number }}
  cancel-in-progress: true
jobs:
  pick:
    uses: Rue-Asha/ci/.github/workflows/picker.yml@<sha> # v1.3.0
    permissions:               # the picker job requests actions: read (C1)
      contents: read
      actions: read
    secrets:
      app_id: ${{ secrets.RUNNER_PICKER_APP_ID }}
      app_private_key: ${{ secrets.RUNNER_PICKER_APP_KEY }}
  checks:                      # Homelab: proof, runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}
    needs: pick
    if: ${{ !cancelled() }}
    uses: ./.github/workflows/gate.yml
    with:
      runner: ${{ needs.pick.outputs.runner || '"ubuntu-24.04"' }}
  security-baseline:           # always GitHub-hosted, no needs: pick (Gate 1, A2)
    uses: Rue-Asha/ci/.github/workflows/security-baseline.yml@<sha> # v1.3.0
```

`nightly.yml` gets the same `pick` job, and `nightly-e2e` the same `needs`, `if` and fallback runner (`runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}`). The fallback expression keeps a failed or lost pick from skipping the checks (Gate 1, A1).

**C4 Baseline** — unchanged interface: no `runner` input (Gate 1, A2: the baseline always runs on `ubuntu-24.04`); job ids/names and the `dependency-review` input stay.

**C5 Secrets** — `RUNNER_PICKER_APP_ID`, `RUNNER_PICKER_APP_KEY` in CA, LM, NA, RA, RCH, Homelab-Managment.

**C6 ci pins** — see D11.

**C7 Instances** — per `check_runner_repos` entry, `kind: check`: user/unit `check-runner-<slug>`, runner `check01-<slug>`, labels `[homelab-check]`, `port` as today; `kind: picker`: user/unit `check-picker-<slug>`, runner `check01-<slug>-picker`, labels `[homelab-picker]`, no `port`, own hook `<hook_dir>/<slug>-picker-job-started.sh`. Defaults `check_runner_labels: [homelab-check]` stays, new `check_runner_picker_labels: [homelab-picker]`.

**C8 `ci/toolchain.env`** — `KEY=value` lines: `TERRAFORM_VERSION`, `TERRAFORM_SHA256`, `TFLINT_VERSION`, `TFLINT_SHA256` (values as in today's role defaults).

**C9 Release scripts** (each app) — `scripts/release/check-tag.sh <tag> <sha>`: run from the repo root after `git fetch --no-tags origin main`; exit 1 with `check-tag: <tag> does not match package.json version <v>` or `check-tag: <tag> (<sha>) is not on origin/main`. `scripts/release/smoke.sh <dir>`: env `SMOKE_PORT` (default 3000), `SMOKE_TIMEOUT` (seconds, default 60); starts `node build` in `<dir>` with `PORT`, `HOST=127.0.0.1`, `DATABASE_PATH=$(mktemp -d)/smoke.db`; exit 0 on `/healthz` 200, else prints the server log and exits 1; always kills the server. Tests: `scripts/release.test.ts` (vitest, picked up by `npm run test:unit`).

**C10 Node and browser setup, no container** (gate `build-and-test`, nightly `nightly-e2e`, release `build`; D9 fallback):

```yaml
    env:
      PORT: "<app port>"          # gate and nightly only, unchanged
    steps:
      - uses: actions/setup-node@<sha> # vX.Y.Z
        with:
          node-version: 22.24.0   # one exact string (latest 22 LTS, 2026-12-07; orchestrator pick so U13–U17 run in parallel), identical in gate, nightly and release build
      - run: npm ci
      - run: npx playwright install chromium  # gate and nightly; no --with-deps
```

No `container:` key anywhere. `@playwright/test` stays at the lockfile's 1.64.1, so `npx playwright install chromium` fetches the matching browser on both runner kinds; on `check01` its system libraries come from the role's package list. The OS difference (Debian 13 on `check01`, Ubuntu 24.04 hosted) is accepted and documented in `docs/check-runner.md` (U18). The guard "Scenario: The Node pin is exact and shared" reads the `node-version` of every `actions/setup-node` step in gate, nightly and release and requires one identical `22.x.y` string.

**C11 `ci/github-settings/<repo>.json`** — `{"repo": "<name>", "private": <bool>, "ruleset_id": <int|null>, "ruleset": <POST/PUT body: name "main", target "branch", enforcement "active", conditions.ref_name.include ["~DEFAULT_BRANCH"], bypass_actors [], rules [...]>}`; required contexts as in `github-repo-settings`.

## Per repo

| Repo | proof | ship · release | version → planned |
|---|---|---|---|
| Creative-Archive | `npm run proof` / `npm run proof:full` | merge · tag | 0.3.0 → 0.3.1 |
| Life-Manager | same | merge · tag | 0.11.1 → 0.11.2 |
| Notes-Archive | same | ask · none → U15 sets `merge` · `tag` (Gate 1, A3) | 0.4.1 → 0.4.2 |
| Rues-Arcade | same | merge · tag | 0.7.5 → 0.7.6 |
| Rues-Cooking-Hub | same | merge · tag | 0.4.1 → 0.4.2 |
| Design-System | none → U5 adds `npm test && npx --yes @fission-ai/openspec@1.4.1 validate --all --strict` | none → `pr` · none | — |
| Homelab-Managment | `scripts/proof.sh --all` | pr · none | — |
| ci | none → U2 adds `bin/proof` (every `tests/*.sh`, then `actionlint`) | none → `pr` · none (tags are ⚠ steps) | v1.2.0 → v1.3.0 |
| .github | `bin/proof` | merge · none | no file changes |

The `live` flag makes every repo `pr` for this change: Rue merges every PR; tags are ⚠ steps after her merge.

**Ports** for units that start a server (the local smoke run): repo base + 10·k, k = 1 for the release unit, 2 for the runner unit: CA 5410/5420, LM 5510/5520, NA 5610/5620, RA 5710/5720, RCH 5810/5820. No unit runs the full e2e suite; `proof:full` is not needed for workflow-only changes.

## Guards and their owners

| Guard | Repo | Owner |
|---|---|---|
| "Release still finds the push run" (incl. NA/RCH variants) → "Release builds its own tarball", "Release jobs run on GitHub-hosted only" | 5 apps | release unit (U4, U8–U11) |
| NA "A release that misses the push run fails the guard" → "A release that downloads from another run fails the guard" | NA | U9 |
| "PR and push runs skip nightly tests" → "PR runs skip nightly tests" | 5 apps | release unit |
| "Runbook names the new check" (keep its asserted lines: RCH four-context block and `"context": "ci / ci"`, RA `PORT=4700`, CA/NA/RA no `ci / ci`, LM `before`) | 5 apps | release unit (edits `docs/release.md`) |
| "The check is named checks / build-and-test" (NA exact `ci.yml` job list gains `pick`) | 5 apps | runner unit (U13–U17) |
| "Nightly runs every e2e test" (fixed label → pick) | 5 apps | runner unit |
| "Workflow actions are pinned to commit SHAs" (file list unchanged; new `uses:` pinned) | 5 apps | runner unit |
| LM "CI pins its e2e port", CA/NA/RA/RCH port regex (`^ {4}env:` / `^ {6}PORT:` indentation must survive the setup-node change) | 5 apps | runner unit |
| LM spec "CI picks its runner by event" | LM | U13 |
| LM version test "Package and lockfile carry 0.11.1", RA "Version 0.7.5" | LM, RA | runner unit (bump task) |
| `scripts/checks/workflow-triggers.py` + `scripts/tests/workflow-triggers.sh` | Homelab | U7 |
| `scripts/proof.sh` sensor "check runner role has no deploy credentials" | Homelab | U3 |
| Homelab specs `check-runner`, `ci-pipeline` proof lines | Homelab | delta specs here; U18 checks with `rg -n 'proof:' openspec/specs` |
| ci README job names / pin policy | ci | U2 |

`scripts/coverage.test.ts` ("Coverage is not a CI gate") and the terraform-provisioning use of `workflow-triggers.py` on `deploy.yml` survive unchanged. Every builder in an app runs `rg -n 'proof:' openspec/specs` and keeps or migrates each test it names.

## Risks / Trade-offs

- [R1 picker on check01 is a single point of failure] → accepted; `docs/check-runner.md` one-line switch.
- [R2 rootless Podman unproven] → U1 spike first, D9 fallback.
- [R3 picker key on check01 during pick jobs] → accepted; Administration-read-only App, never on disk, spec updated.
- [R5 PRs hang if the picker is used before it exists] → stages A–C before any app PR is pushed.
- [R6 strict without merge queue] → accepted.
- [R7 context drift] → `github-settings.sh` refuses contexts no PR reports.
- [R8 6 more processes on check01] → accepted.
- [Baseline always on GitHub-hosted] → a GitHub-hosted outage holds the three required baseline checks on every PR; accepted at Gate 1 (A2). In exchange the baseline never queues behind `checks` on the single homelab runner.
- [A pick that fails] → the heavy checks run on hosted through `!cancelled()` and the fallback expression (Gate 1, A1); a pick that never starts (picker runner offline) still leaves them pending (R1).
- [Tag pushes in stage F deploy to production] → each bump PR auto-merges and `deploy.yml` deploys the app; Rue approves each tag.

## Migration Plan

Stage order (each ⚠ step asks Rue at that moment; endpoints and scopes are for Rue's `gh` token, which has `repo` and `workflow`):

- **A — prerequisites** (before any push):
  - ⚠ A-1 Rue creates the GitHub App in the UI (Settings → Developer settings → GitHub Apps → New: webhook off, Repository permissions → Administration: Read-only, nothing else, "Only on this account"), generates a private key, installs it on CA, LM, NA, RA, RCH, Homelab-Managment.
  - ⚠ A-2 `gh secret set RUNNER_PICKER_APP_ID` / `RUNNER_PICKER_APP_KEY --repo Rue-Asha/<repo>` for those six (`GET /repos/{owner}/{repo}/actions/secrets/public-key`, `PUT /repos/{owner}/{repo}/actions/secrets/{name}`; scope `repo`). Rue then removes the downloaded `.pem` from disk (or moves it to her password store).
  - ⚠ A-3 `scripts/github-settings.sh apply --security --fork-approval` for all nine (`PUT /repos/{owner}/{repo}/vulnerability-alerts`, `PUT /repos/{owner}/{repo}/automated-security-fixes`, `PUT /repos/{owner}/{repo}/actions/permissions/fork-pr-contributor-approval` for ci and .github; scope `repo`).
- **B — ci:** push ci `flow/ci-overhaul`, open the PR (its self-check runs hosted), Rue merges; ⚠ B-1 the orchestrator tags the merge commit `v1.3.0` and pushes only that tag (`git push origin v1.3.0`; scope `repo` + `workflow`).
- **C — check01 and Homelab:** repin Homelab's branch (D11), `proof`; `ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml --check` (unprompted); ⚠ C-1 the real run from the Homelab worktree on host `check01` (mints `POST /repos/Rue-Asha/<repo>/actions/runners/registration-token` for the six new picker instances; scope `repo`); confirm `check01-<slug>-picker` online (GET). Push Homelab's branch and open its PR: its run is the first live pick. Rue merges.
- **D — apps and Design-System:** repin each branch (D11), `proof`, push, open the PRs; read each `pick / pick` summary. Rue merges each; the Actions tab shows no run on the merge commit.
- **E — rulesets:** `scripts/github-settings.sh check` (GET), then ⚠ E-1 `apply --rulesets` for all nine (`PUT /repos/Rue-Asha/{Life-Manager/rulesets/24460686, Rues-Cooking-Hub/rulesets/25563035, Rues-Arcade/rulesets/24514889, Homelab-Managment/rulesets/24459531}`, `POST /repos/Rue-Asha/{Creative-Archive, Notes-Archive, Design-System, ci, .github}/rulesets`; scope `repo`).
- **F — releases:** ⚠ F-1 per app, the orchestrator tags the merge commit `v<new version>` and pushes that tag; watch build → smoke → publish → bump; the Homelab bump PR auto-merges and `deploy.yml` deploys the app.
- **After:** the manual checklist in `verification.md` (Done criteria and every `manual` scenario).

Rollback: revert the PR in the affected repo; a down picker is the runbook switch; `apply` printed each previous ruleset body, which a `PUT` restores; the picker App can be uninstalled without touching anything else.

## Open Questions

None. Gate 1 (Rue): patch bumps; A1 yes (failed pick → checks on hosted via `!cancelled()`); A2 yes (security-baseline always hosted, no `runner` input in Rue-Asha/ci); A3 yes (Notes-Archive Harness → `ship: merge`, `release: tag`, task 15.5).
