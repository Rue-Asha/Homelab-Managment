# github-repo-settings Specification

## Purpose
TBD - created by archiving change ci-overhaul. Update Purpose after archive.
## Requirements
### Requirement: Every repo has one main ruleset with strict required checks

Each of Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub, Design-System, Homelab-Managment, ci and .github SHALL have exactly one active ruleset targeting `main` (`~DEFAULT_BRANCH`) with the rules `deletion`, `non_fast_forward` and `pull_request` (0 required approvals, no bypass actors) and, in every repo with CI, `required_status_checks` with `strict_required_status_checks_policy: true` and every context pinned to GitHub Actions (`integration_id: 15368`). The required contexts SHALL be:

- the 5 apps: `checks / build-and-test`, `security-baseline / workflow-lint`, `security-baseline / secret-scan`, `security-baseline / dependency-review`
- Homelab-Managment: `proof`, `security-baseline / workflow-lint`, `security-baseline / secret-scan`, `security-baseline / dependency-review`
- Design-System: `test`, `security-baseline / workflow-lint`, `security-baseline / secret-scan` (its baseline call skips dependency review)
- ci: `security-baseline / workflow-lint`, `security-baseline / secret-scan`, `security-baseline / dependency-review`
- .github: none (no workflows)

The desired state SHALL be stored per repo in `ci/github-settings/<repo>.json` in this repo and applied by `scripts/github-settings.sh apply`, which updates an existing ruleset in place (Life-Manager 24460686, Rues-Cooking-Hub 25563035, Rues-Arcade 24514889, Homelab-Managment 24459531) and creates one only where none exists.

#### Scenario: Existing rulesets are updated, not duplicated
- **WHEN** `scripts/github-settings.sh apply Life-Manager` runs while ruleset 24460686 exists
- **THEN** it sends `PUT repos/Rue-Asha/Life-Manager/rulesets/24460686` and no `POST …/rulesets`
- **proof:** unit ("Scenario: Existing rulesets are updated, not duplicated" in `scripts/tests/github-settings.sh`, stubbed `gh`)

#### Scenario: A repo without a ruleset gets one
- **WHEN** `apply` runs for Creative-Archive, which has no ruleset
- **THEN** it sends one `POST repos/Rue-Asha/Creative-Archive/rulesets` with the body from `ci/github-settings/Creative-Archive.json`
- **proof:** unit ("Scenario: A repo without a ruleset gets one" in `scripts/tests/github-settings.sh`)

#### Scenario: Two rulesets on main refuse the apply
- **WHEN** a repo has two rulesets targeting `main`
- **THEN** `apply` exits non-zero naming both ids and changes nothing
- **proof:** unit ("Scenario: Two rulesets on main refuse the apply" in `scripts/tests/github-settings.sh`)

#### Scenario: A context no PR reports blocks the apply
- **WHEN** a required context in the repo's JSON is missing from the check-runs of the head commit of the repo's most recent PR, or those check-runs cannot be read
- **THEN** `apply` exits non-zero naming the context (or the failed read) and the PR, before any write
- **proof:** unit ("Scenario: A context no PR reports blocks the apply" in `scripts/tests/github-settings.sh`)

#### Scenario: The live rules read back as planned
- **WHEN** `gh api repos/Rue-Asha/<repo>/rules/branches/main` runs for each of the 9 repos after the apply
- **THEN** it shows `pull_request`, `deletion`, `non_fast_forward`, and, except for .github, `required_status_checks` with strict policy and the contexts above, and `scripts/github-settings.sh check` exits 0
- **proof:** manual (live GitHub settings; `check` is GET-only)

#### Scenario: Bump PRs still merge themselves
- **WHEN** a release opens a bump PR in Homelab-Managment after the ruleset update
- **THEN** its required checks run on the PR and auto-merge merges it once they are green
- **proof:** manual (first app release after rollout)

#### Scenario: A pick job that never runs leaves the PR pending
- **WHEN** the `homelab-picker` runner is offline and a PR is opened
- **THEN** the required checks stay pending and the PR cannot merge until the pick runs or the runbook switch is applied (accepted, R1)
- **proof:** manual (accepted risk; documented in `docs/check-runner.md`)

### Requirement: Fork PRs need approval on every public repo

Every public repo of the nine SHALL have the fork-PR contributor approval policy `all_external_contributors`. Design-System is private, where the endpoint does not apply; `apply` SHALL skip it and say so.

#### Scenario: ci and .github are raised from first-time contributors
- **WHEN** `apply` runs for ci and .github, whose policy is `first_time_contributors`
- **THEN** it sends `PUT repos/Rue-Asha/<repo>/actions/permissions/fork-pr-contributor-approval` with `{"approval_policy":"all_external_contributors"}`
- **proof:** unit ("Scenario: ci and .github are raised from first-time contributors" in `scripts/tests/github-settings.sh`); manual (live read-back with `check`)

#### Scenario: The private repo is skipped
- **WHEN** `apply` runs for Design-System
- **THEN** it sends no fork-approval request and prints `Design-System: private, fork-PR approval does not apply`
- **proof:** unit ("Scenario: The private repo is skipped" in `scripts/tests/github-settings.sh`)

### Requirement: Dependabot security alerts and fixes are on everywhere

All nine repos SHALL have Dependabot vulnerability alerts and automated security fixes enabled, including Notes-Archive and Design-System, which have no `dependabot.yml`.

#### Scenario: Alerts and fixes are switched on
- **WHEN** `apply` runs for a repo where `GET …/vulnerability-alerts` returns 404
- **THEN** it sends `PUT repos/Rue-Asha/<repo>/vulnerability-alerts` and then `PUT repos/Rue-Asha/<repo>/automated-security-fixes`
- **proof:** unit ("Scenario: Alerts and fixes are switched on" in `scripts/tests/github-settings.sh`); manual (live read-back)

#### Scenario: Already enabled is a reported no-op
- **WHEN** alerts return 204 and automated security fixes read `"enabled": true`
- **THEN** `apply` sends no write for them and prints `unchanged` for the repo's security settings
- **proof:** unit ("Scenario: Already enabled is a reported no-op" in `scripts/tests/github-settings.sh`)

