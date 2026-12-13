## MODIFIED Requirements

### Requirement: The baseline lints itself

`Rue-Asha/ci` SHALL run its own baseline on every PR, calling it by relative
path, and SHALL NOT run it on push to `main`: `self-check.yml` triggers on
`pull_request` only.

#### Scenario: Breaking change to the baseline
- **WHEN** a PR to `Rue-Asha/ci` makes `security-baseline.yml` invalid
- **THEN** that PR's own check is red
- **proof:** manual (needs a live PR in Rue-Asha/ci)

#### Scenario: Self-check runs on pull requests only
- **WHEN** `self-check.yml` is read
- **THEN** its only trigger is `pull_request` to `main`
- **proof:** unit ("Scenario: Self-check runs on pull requests only" in ci `tests/workflows.sh`)
