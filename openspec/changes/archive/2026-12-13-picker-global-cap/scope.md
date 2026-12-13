# Scope: picker-global-cap

Triage: tweak + live. The picker in Rue-Asha/ci gets a global cap on concurrent homelab jobs across the six runner repos. Code and tests in ci (v1.4.0), specs and docs in Homelab-Managment, repin of 6 callers + Design-System. Appetite: two sessions, staged rollout.

## Problem
On 2026-12-13 five app PRs picked check01 in the same minute, because each picker only looks at its own repo's runner and queue. Five full suites ran on 4 cores and unit (5 s) and e2e (30 s) tests hit timeouts. Rue pays for it in red, flaky CI.

## Flows
- PR in repo X: `pick` job on X's picker runner → (jitter) → count busy `homelab-check` runners + queued `homelab-check` jobs across all six repos → n < max and X's own runner online and idle and X has no queued job → `["self-hosted","homelab-check"]`, else `"ubuntu-24.04"` with reason in the job summary.
- Cap reached: summary reads `homelab cap reached: n/2 busy`, job runs hosted.
- API failure in any repo call: hosted, reason in summary (as today).

## Decisions (explore, with Rue)
- Default limit 2, optional caller input `max_homelab` (default 2) on picker.yml; callers stay unchanged.
- Cross-repo race: jitter (random 0–15 s) before counting, and a second count after a positive pick; a positive pick that no longer fits goes hosted. The race is not closed: a check job gets its label only after its pick job ended, so concurrent picks never see each other. The cap is not a hard limit.
- Any failed call while counting across repos: hosted. No partial counts.
- Only bash, timeout, curl, jq on check01: sleep via bash `read -t`, jitter via `$RANDOM`; tests set the jitter to 0.

## In scope
- **S1** `pick-runner.sh` counts, over the six repos, busy online `homelab-check` runners plus jobs with status `queued` and label `homelab-check` (in queued and in_progress runs). When the count is at or above the limit it picks `"ubuntu-24.04"` and writes `homelab cap reached: <n>/<max> busy` as reason to GITHUB_OUTPUT and the job summary. The existing per-repo rules (own runner online and idle, no own queued job) still apply after the cap check.
  - edges: n = max-1 → homelab (if own rules pass) · n > max (earlier over-pick) → hosted, shows `n/max` · own runner idle but cap reached → hosted · another repo's runner offline or label missing → not counted · a busy runner's job is `in_progress`, not queued, so it is not counted twice · runs with label on a different job name ignored · `per_page=100` limit unchanged (accepted).
- **S2** The limit is `max_homelab`, an optional input of picker.yml (default 2) passed to the script as `MAX_HOMELAB`. A non-numeric or < 1 value is treated as the default and noted in the summary.
  - edges: callers without `with:` get 2 · value 0 or "abc" → 2 + note.
- **S3** The picker mints one installation token for `owner: Rue-Asha` and the six repositories with `permission-administration: read` and `permission-actions: read`, and uses it for all runner, run and job calls (`GITHUB_TOKEN` is no longer used for cross-repo reads). The repo list is fixed in picker.yml. Any non-2xx or timeout (10 s each, still `timeout`) on any counted call → hosted, reason names the repo and call.
  - edges: token mint fails → hosted ("App token mint failed") · no credentials (Dependabot, fork) → hosted · the App lacks Actions: read until Rue approves the new permission → token mint refused (422) → "App token mint failed" → hosted, never a crash · caller `pick` job permissions unchanged (contents: read, actions: read) · the key stays off check01 and off argv as today.
- **S4** Race reduction: before counting, sleep a random 0–15 s (`PICK_JITTER_MAX`, default 15); after a positive decision count once more, and decide hosted if the second count reaches the limit. Both counts appear in the summary only on rejection.
  - edges: tests set `PICK_JITTER_MAX=0` · second count API failure → hosted · API call budget stays bounded (per count: 6 runner calls + run lists + job calls; documented).
- **S5** Delivery: tests with stubbed curl (cap reached, n = max-1, other repos busy/queued, partial failure, bad `max_homelab`, jitter, re-check) and tests/workflows.sh assertions for the repo list, permissions and input; README `## picker` updated; tag `v1.4.0` in Rue-Asha/ci; the six callers (`ci.yml`, `nightly.yml`) and Design-System's baseline pin repinned to v1.4.0; Homelab specs `runner-picker` and `check-runner` and docs (`check-runner.md`, `ci-rollout.md`) updated.
  - edges: Homelab-Managment has no nightly → only ci.yml · bump-pin lines in release.yml are release pins, not picker pins → untouched unless they point at ci · Design-System only calls security-baseline → pin only.

## Rollout (⚠ live, each step needs Rue's approval)
- R-1 ⚠ Rue approves the new App permission Actions: read in the GitHub UI (App settings, then each installation). Without it, v1.4.0 only sends everything to hosted.
- R-2 ⚠ tag `v1.4.0` after the ci PR is merged.
- R-3 ⚠ repin PRs in six callers + Design-System, opened and merged staggered (one repo, wait for its CI, next) because all CI runs share check01.
- R-4 Observe: open two PRs in different repos at once, check the summary.

## Non-goals
- Cross-host lock or a central queue service — the soft cap plus re-check is enough for six repos.
- Weighting jobs (e2e heavier than unit) or CPU-load sensing.
- A cap per label other than `homelab-check`; picker runner counts stay as they are.
- Org-level variable for the limit.
- Pagination beyond 100 runs/jobs (accepted, as today).

## Codebase touchpoints
- `ci/scripts/pick-runner.sh` — counting, cap, jitter, re-check (explorer: how pick-runner.sh works)
- `ci/.github/workflows/picker.yml` — `max_homelab` input, token `owner`/`repositories`/`permission-actions` (explorer: picker.yml)
- `ci/tests/pick-runner.sh`, `ci/tests/workflows.sh` — stub URL matcher is hardwired per repo path; fixtures keyed by repo (explorer: tests)
- `ci/README.md` `## picker` — rules and App permission text
- callers: `.github/workflows/ci.yml`, `nightly.yml` in Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub, Homelab-Managment; Design-System `ci.yml:28` (pins SHA 86931b40…, v1.3.0)
- Homelab `openspec/specs/runner-picker/spec.md` ("Administration: read and no other permission", "Two PRs at once"), `check-runner/spec.md`, `docs/check-runner.md`, `docs/ci-rollout.md`

## Risks
- R1 Cross-repo race between per-repo picker runners → not closed by jitter plus re-check, because a pick's check job only gets the label after its pick job finished, so picks still counting never see each other. Rue decided ("Jitter weiten + ehrlich dokumentieren"): default jitter 0–15 s, re-check kept for picks that finish between the counts, no bound on the overshoot claimed.
- R2 Widened token (six repos, Actions: read) → accepted: still read-only, minted only in `pick` jobs, the App is already installed on exactly those six repos.
- R3 App permission change needs manual approval; until then v1.4.0 degrades to hosted → accepted, rollout orders R-1 before the repin.
- R4 Call count per pick grows (6 repos × runs × jobs) and the 10 s per-call timeout stays → accepted; planner checks a worst case against the 2-minute job timeout.
- R5 A test or the real CI stub could still run with sleep → tests pin jitter to 0.

## Done when
`bin/proof` in ci is green with the new scenarios, v1.4.0 is tagged, all seven callers pin v1.4.0, two simultaneous PRs from different repos normally produce at most 2 homelab jobs with the rejection reason in the summary (a third job from picks in the same jitter window is not a failure), and the Homelab specs and docs describe the cap.

## Split off
- Flaky-test hunt from ci-overhaul-followups, separate change.
