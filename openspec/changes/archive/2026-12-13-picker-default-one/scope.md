# Scope: picker-default-one

Triage: tweak + live. The default of `max_homelab` goes from 2 to 1 in Rue-Asha/ci (new tag v1.4.1), with specs and docs in Homelab. The seven open repin PRs (v1.4.0) are retargeted to v1.4.1 instead of merged. Appetite: one session.

## Problem
After the v1.4.0 repin, two homelab e2e suites ran at once on check01's 4 cores (Life-Manager #63 and Notes-Archive #18, picked 5 s apart, both under the cap of 2). Both failed with timeouts (2 and 4 e2e tests), took 18–22 minutes, and both passed alone in 9 and 13 minutes. A cap of 2 is too high for full e2e suites.

## Flows
- Same as picker-global-cap, with the limit 1: a pick goes homelab only while no other homelab-check job is busy or queued in the six repos; `homelab cap reached: 1/1 busy` otherwise.

## Decisions (with Rue)
- Default 1 (data: two concurrent suites timed out, each passes alone). Callers can still raise it with `with: max_homelab: 2`.
- The cap stays soft: two picks in the same jitter window can still both pass (the two failing runs were picked 5 s apart, jitter was 0–15 s). Hardening that (a lock) stays a Non-Goal; the default of 1 only narrows the overload to the race case.
- Release v1.4.1 (patch). The seven open repin PRs are updated to v1.4.1, not merged on v1.4.0.

## In scope
- **S1** `picker.yml` declares `max_homelab` with default `'1'`; `pick-runner.sh` uses 1 when `MAX_HOMELAB` is unset, empty or not a whole number from 1 to 999, and the fallback note reads `max_homelab "<value>" is not a whole number of at least 1; using 1`. With one busy job elsewhere the reason is `homelab cap reached: 1/1 busy`.
  - edges: caller passes `max_homelab: '2'` → cap 2 as before · `0`, `abc`, `1000`, `99999999999999999999` → 1 plus the note · an earlier over-pick (n > max) still shows the real count, e.g. `3/1 busy`.
- **S2** Tests follow: every test that assumed the default 2 (cap reached `2/2`, default invocation, bad-limit fallback, caller limit replaces the default) is updated to the default 1 with the spec's wording; a test pins that `max_homelab: 2` from a caller still allows a second job.
  - edges: none (the stubs and fixtures stay as they are).
- **S3** ci README `## picker` and Homelab specs (`runner-picker` requirements and scenarios that name the default 2, the caller pin `# v1.4.0` → `# v1.4.1`) and docs (`check-runner.md`, `ci-rollout.md`: default, the pin example, a v1.4.1 rollout section, a note on why 1) say default 1.
  - edges: the history in `ci-rollout.md` (picker-global-cap rollout) stays as history; the spec's soft-cap wording stays.
- **S4** Delivery: ci PR, tag `v1.4.1` after merge (⚠), and the seven open repin PRs (Creative-Archive #23, Life-Manager #63, Notes-Archive #18, Rues-Arcade #66, Rues-Cooking-Hub #19, Homelab-Managment #105, Design-System #14) are retargeted to the v1.4.1 SHA and `# v1.4.1`, including the tests and specs that name the pin (⚠ push to those branches). `release.yml` bump-pin pins stay untouched.
  - edges: Design-System only changes the baseline pin · each retargeted PR re-runs CI, run them one repo after another because of the cap.

## Non-goals
- A real cross-repo lock, per-repo or per-suite limits, weighting e2e vs unit.
- Changing jitter, budget or the call logic.
- Merging anything on v1.4.0.

## Codebase touchpoints
- `ci/.github/workflows/picker.yml` (input default), `ci/scripts/pick-runner.sh` (default, fallback, note), `ci/tests/pick-runner.sh`, `ci/tests/workflows.sh`, `ci/README.md`
- Homelab `openspec/specs/runner-picker/spec.md` (requirements naming default 2 and `# v1.4.0`), `docs/check-runner.md`, `docs/ci-rollout.md`
- the seven open PR branches `chore/repin-ci-v1.4.0` (workflow pins, `scripts/workflows.test.ts` or `scripts/tests/ci-workflow.sh`, specs naming the pin)

## Risks
- R1 The cap stays soft: two picks within the jitter window can both pass → accepted (data: that is how the failing pair happened); a lock would be its own change.
- R2 Retargeting seven PRs → accepted: one agent per repo, sequential CI, no merge before Rue says so.

## Done when
`bin/proof` in ci green, v1.4.1 tagged, the seven PRs pin v1.4.1 with green CI, and a fresh pair of PRs in two repos at once gives one homelab job and one `homelab cap reached: 1/1 busy` summary (soft: a same-window pair is not a failure).

## Split off
- Hardening the race (lock on check01) · flaky-test hunt.
