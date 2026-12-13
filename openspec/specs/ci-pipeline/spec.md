# ci-pipeline Specification

## Purpose

GitHub Actions gives this repo an independent merge verdict: every pull request
and push to `main` runs `scripts/proof.sh --all` on the isolated check runner
plus the shared security baseline, without reaching the homelab or holding
secrets, and
`main` cannot merge while a required check is red. Archived from `ci-homelab`.
## Requirements
### Requirement: CI runs the full proof on every change to main

`.github/workflows/ci.yml` SHALL run on `pull_request` targeting `main` only, never
on `push`, with concurrency group `ci-${{ github.event.pull_request.number }}` and
`cancel-in-progress: true`. A `pick` job SHALL call the runner picker, and the
`proof` job (`needs: pick`, `if: ${{ !cancelled() }}`) SHALL run
`scripts/proof.sh --all` on the runner it chose
(`runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}`, so a
failed pick still runs `proof` on hosted) from a fresh checkout and SHALL fail
when the script exits non-zero. The `security-baseline` call SHALL run on
GitHub-hosted without depending on the pick. On a GitHub-hosted runner the job
SHALL first install the pinned toolchain from `ci/toolchain.env` and
`ci/requirements.txt`; on `check01` it SHALL use the root-owned toolchain. The job
SHALL NOT define its own list of checks.

#### Scenario: A PR breaks Terraform formatting
- **WHEN** a PR changes a `.tf` file so that it is not `terraform fmt` clean
- **THEN** the `proof` check on the PR is red and its log contains `INVARIANT_VIOLATION: TERRAFORM_FMT_FAILED`
- **proof:** manual (needs a live PR)

#### Scenario: A clean PR
- **WHEN** a PR changes only files that pass every sensor
- **THEN** the `proof` check on the PR is green, on whichever runner the picker chose
- **proof:** manual (needs a live PR)

#### Scenario: proof on a hosted runner uses the same versions
- **WHEN** the picker chooses `ubuntu-24.04` for `proof`
- **THEN** the job installs terraform and tflint at the versions and checksums in `ci/toolchain.env` and the venv from `ci/requirements.txt`, and its log prints the same `terraform version` as `check01`
- **proof:** unit ("Scenario: role and hosted proof read the same pins" in `scripts/tests/ci-workflow.sh`); manual (a live PR picked to hosted)

#### Scenario: Merging starts only the deploy
- **WHEN** a PR is merged to `main`
- **THEN** `ci.yml` does not run for the merge commit; `deploy.yml` runs as before
- **proof:** unit ("Scenario: CI triggers on pull requests only" in `scripts/tests/ci-workflow.sh`); manual (first merge after rollout)

### Requirement: Missing tools fail CI

Every tool `proof.sh --all` invokes SHALL be installed on the check runner at a
pinned version. A `SENSOR_UNAVAILABLE` violation in CI SHALL fail the job.

#### Scenario: A tool is missing from the runner
- **WHEN** `tflint` is not installed on `check01`
- **THEN** the `proof` check is red with `INVARIANT_VIOLATION: SENSOR_UNAVAILABLE (tflint)`
- **proof:** manual (needs the live runner)

### Requirement: CI never reaches the homelab and holds no secrets

No job in `.github/workflows/ci.yml` SHALL contact the Proxmox node or a
managed guest. The only repository secrets SHALL be `RUNNER_PICKER_APP_ID` and
`RUNNER_PICKER_APP_KEY`, referenced only by the `pick` job; no environment
secret SHALL be configured for any workflow in this repo, and the deploy
workflow's credentials live on the deploy runner. In CI, `terraform` SHALL be
initialised with `-backend=false`, and Ansible SHALL run with a vault password
file that holds no real password. `.github/workflows/deploy.yml` is the only
workflow permitted to reach the homelab.

#### Scenario: Workflow is inspected for secrets
- **WHEN** the repo's workflows and settings are inspected
- **THEN** the only `secrets.*` references besides `GITHUB_TOKEN` are `RUNNER_PICKER_APP_ID` and `RUNNER_PICKER_APP_KEY` in the `pick` job, and the repository's Actions secrets are exactly those two
- **proof:** unit ("Scenario: only the pick job reads secrets" in `scripts/tests/ci-workflow.sh`); manual (GitHub settings)

#### Scenario: CI runs on a pull request
- **WHEN** `ci.yml` runs for a PR
- **THEN** `pick / pick` runs on `check01-homelab-managment-picker`, `proof` runs on the runner it chose, and every `security-baseline` job runs on `ubuntu-24.04`
- **proof:** manual (needs a live PR)

### Requirement: Workflows follow the publishing controls

Every workflow in this repo SHALL declare `permissions` explicitly with
`contents: read` at the top level, SHALL pin every third-party action to a full
commit SHA with the release named in a trailing comment, and SHALL NOT trigger
on `pull_request_target`.

#### Scenario: An action is pinned to a tag
- **WHEN** a workflow references `actions/checkout@v7`
- **THEN** the security baseline's workflow lint fails the PR

### Requirement: CI is a required merge check

`main` SHALL be protected by its one ruleset (`github-repo-settings`) so that a PR
cannot be merged unless the `proof` check and every `security-baseline` job are
green on a branch that is up to date with `main`. The ruleset SHALL list each
check by its exact name, pinned to GitHub Actions (`integration_id: 15368`),
since rulesets do not match wildcards, and SHALL also block deletion and
non-fast-forward pushes of `main`.

#### Scenario: Merge with a red check
- **WHEN** a PR's `proof` check is red
- **THEN** GitHub refuses the merge
- **proof:** manual (GitHub behaviour)

#### Scenario: A check reported by another app does not count
- **WHEN** `gh api repos/Rue-Asha/Homelab-Managment/rulesets/24459531` is read after the apply
- **THEN** every required context carries `integration_id: 15368`, and the rules include `deletion` and `non_fast_forward`
- **proof:** manual (live GitHub settings)

### Requirement: Self-hosted runners are unreachable from untrusted events

A job SHALL NOT request a self-hosted runner in a workflow triggered by
`pull_request`, `pull_request_target`, `issues`, `issue_comment`, or any other
event a non-collaborator can cause, except one whose labels are exactly
`self-hosted` and `homelab-check`, or whose `runs-on` is exactly
`${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}` in a job that needs a `pick` job
calling `Rue-Asha/ci/.github/workflows/picker.yml` pinned to a full commit SHA.
A job carrying `homelab-deploy`, `homelab-picker`, any other self-hosted label,
or any other label expression SHALL be refused. The proof SHALL fail a change
that introduces one. The repository SHALL require approval before running
workflows from fork PRs for all external contributors.

#### Scenario: A workflow mixes PR triggers with the deploy runner
- **WHEN** a change adds `runs-on: [self-hosted, homelab-deploy]` to a workflow that has an `on: pull_request` trigger
- **THEN** the proof fails with a violation naming the workflow
- **proof:** unit ("Scenario: deploy label under a PR trigger" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: A PR workflow uses the check runner
- **WHEN** a workflow with an `on: pull_request` trigger has a job with `runs-on: [self-hosted, homelab-check]`
- **THEN** the proof passes
- **proof:** unit ("Scenario: check label under a PR trigger" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: Both labels on one job
- **WHEN** a PR-triggered job requests `[self-hosted, homelab-check, homelab-deploy]`
- **THEN** the proof fails
- **proof:** unit ("Scenario: mixed labels under a PR trigger" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: A label comes from an expression
- **WHEN** a PR-triggered job has `runs-on: ${{ vars.RUNNER }}`
- **THEN** the proof fails
- **proof:** unit ("Scenario: expression under a PR trigger" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: The picker expression is accepted
- **WHEN** a PR-triggered job has `needs: pick`, `runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}`, and `pick` uses `Rue-Asha/ci/.github/workflows/picker.yml@<40 hex>`
- **THEN** the proof passes
- **proof:** unit ("Scenario: picker expression under a PR trigger" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: The picker expression without a pinned picker
- **WHEN** the same `runs-on` appears but `pick` is missing, is not in `needs`, or calls the picker by tag or branch
- **THEN** the proof fails
- **proof:** unit ("Scenario: picker expression without a pinned picker" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: A workflow requests the picker label directly
- **WHEN** a PR-triggered job requests `[self-hosted, homelab-picker]`
- **THEN** the proof fails
- **proof:** unit ("Scenario: picker label under a PR trigger" in `scripts/tests/workflow-triggers.sh`)

#### Scenario: A returning outside contributor opens a PR
- **WHEN** someone who has had a PR merged before opens a PR from a fork
- **THEN** its workflows wait for maintainer approval before running
- **proof:** manual (GitHub settings)

