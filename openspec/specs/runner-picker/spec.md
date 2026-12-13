# runner-picker Specification

## Purpose
TBD - created by archiving change ci-overhaul. Update Purpose after archive.
## Requirements
### Requirement: A dedicated GitHub App lets the picker read runner state

A GitHub App used only by the picker SHALL exist with the repository permission Administration: read and no other permission, no webhook, installed on Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub and Homelab-Managment only. Each of those six repos SHALL hold its id and private key as the Actions secrets `RUNNER_PICKER_APP_ID` and `RUNNER_PICKER_APP_KEY`. Rue creates and installs the App in the GitHub UI; the secrets are set with `gh secret set` after Rue's approval. The private key SHALL NOT be stored on `check01` or in any repo.

#### Scenario: The App has nothing but runner read access
- **WHEN** the App's settings page is opened after creation
- **THEN** it lists Administration: read as its only permission, no webhook and exactly the six repos as installations
- **proof:** manual (GitHub UI, Rue creates the App)

#### Scenario: The six repos hold the picker secrets
- **WHEN** `gh api repos/Rue-Asha/<repo>/actions/secrets --jq '.secrets[].name'` runs for each of the six repos
- **THEN** each lists `RUNNER_PICKER_APP_ID` and `RUNNER_PICKER_APP_KEY`, and Design-System, ci and .github list neither
- **proof:** manual (live GitHub settings)

#### Scenario: The key never lands on check01
- **WHEN** `check01` is searched for `*.pem` files and the App id after a picker job has run
- **THEN** nothing is found outside the runner agents' own credential files
- **proof:** manual (inspects the live runner)

### Requirement: A reusable picker workflow chooses the runner

`Rue-Asha/ci` SHALL provide `.github/workflows/picker.yml`, callable with `on: workflow_call`, optional secrets `app_id` and `app_private_key`, and one output `runner`: the JSON string `["self-hosted","homelab-check"]` or `"ubuntu-24.04"`. Its single job `pick` SHALL run on `[self-hosted, homelab-picker]`, check out nothing from the caller, request only `actions: read` and `contents: read` for `GITHUB_TOKEN`, mint an installation token of the picker App, and output `["self-hosted","homelab-check"]` only when the calling repo's runner with label `homelab-check` is online, not busy, and no job in a queued or in-progress run of that repo is queued for the label `homelab-check`; otherwise `"ubuntu-24.04"`. The decision logic SHALL live in `scripts/pick-runner.sh` in Rue-Asha/ci, which SHALL call the REST API with `curl` and read it with `jq`, each call under `timeout 10`, and SHALL need no other program than `bash`, `timeout`, `curl` and `jq` (no `gh`); the `check_runner` role in this repo SHALL install `curl` and `jq` on `check01`, where `bash` and `timeout` come from Debian's essential packages. The job SHALL end green whatever it decides, and SHALL write the decision and its reason to the job summary as `runner: <value> — <reason>`.

#### Scenario: An idle homelab runner is picked
- **WHEN** the repo's `homelab-check` runner is online and idle and no job waits for that label
- **THEN** the output is `["self-hosted","homelab-check"]` and the summary reads `runner: ["self-hosted","homelab-check"] — homelab runner idle`
- **proof:** unit ("Scenario: An idle homelab runner is picked" in `tests/pick-runner.sh`, stubbed `curl`); manual (first app PR after rollout)

#### Scenario: A busy runner sends the job to hosted
- **WHEN** the `homelab-check` runner reports `busy: true`
- **THEN** the output is `"ubuntu-24.04"` and the reason names the busy runner
- **proof:** unit ("Scenario: A busy runner sends the job to hosted" in `tests/pick-runner.sh`)

#### Scenario: A queued job for the label sends the job to hosted
- **WHEN** the runner is idle but an in-progress run of the repo has a job with status `queued` whose labels include `homelab-check`
- **THEN** the output is `"ubuntu-24.04"` and the reason names the queued job
- **proof:** unit ("Scenario: A queued job for the label sends the job to hosted" in `tests/pick-runner.sh`)

#### Scenario: An offline runner sends the job to hosted
- **WHEN** the repo has no `homelab-check` runner with `status: online`
- **THEN** the output is `"ubuntu-24.04"` and the reason says the homelab runner is offline
- **proof:** unit ("Scenario: An offline runner sends the job to hosted" in `tests/pick-runner.sh`)

#### Scenario: No App credentials send the job to hosted
- **WHEN** the caller passes empty secrets (a Dependabot PR or a fork PR)
- **THEN** no token is minted, no runner API call is made, the output is `"ubuntu-24.04"` and the reason says there are no picker credentials
- **proof:** unit ("Scenario: No App credentials send the job to hosted" in `tests/pick-runner.sh` and, for the skipped mint step, in `tests/workflows.sh`); manual (first Dependabot PR after rollout)

#### Scenario: An API error or timeout sends the job to hosted
- **WHEN** minting the token or a runner/jobs API call fails or takes longer than 10 seconds
- **THEN** the job ends green with output `"ubuntu-24.04"` and the reason names the failed call
- **proof:** unit ("Scenario: An API error or timeout sends the job to hosted" in `tests/pick-runner.sh`)

#### Scenario: Two PRs at once
- **WHEN** two PRs in the same repo start their runs at the same time with the homelab runner idle
- **THEN** their pick jobs run one after another on the single `homelab-picker` runner, the first outputs `["self-hosted","homelab-check"]`, and the second sees the first run's queued or running check job and outputs `"ubuntu-24.04"`
- **proof:** manual (two live PRs after rollout; the queued-job branch is the unit "Scenario: A queued job for the label sends the job to hosted")

#### Scenario: The picker never checks out PR code
- **WHEN** `picker.yml` is read
- **THEN** it has no `actions/checkout` of the caller's ref, its `runs-on` is exactly `[self-hosted, homelab-picker]`, and every `uses:` is pinned to a full SHA
- **proof:** unit ("Scenario: The picker never checks out PR code" in `tests/workflows.sh`)

#### Scenario: The picker needs only tools check01 has
- **WHEN** `scripts/pick-runner.sh` runs with nothing but `bash`, `timeout`, `curl` and `jq` on `PATH`, and the `check_runner` role's package list is read
- **THEN** every decision path completes without a missing command, and `curl` and `jq` are in `check_runner_packages`, installed on the whole host
- **proof:** unit ("Scenario: The picker needs only tools check01 has" in Rue-Asha/ci `tests/pick-runner.sh` and in `scripts/tests/check-runner-instances.sh`)

### Requirement: Callers use the pick result for checks and never for releases

Every caller SHALL run the picker as job `pick` (`uses: Rue-Asha/ci/.github/workflows/picker.yml@<full SHA> # v1.3.0`, secrets `app_id: ${{ secrets.RUNNER_PICKER_APP_ID }}`, `app_private_key: ${{ secrets.RUNNER_PICKER_APP_KEY }}`). That `pick` job SHALL grant `permissions: {contents: read, actions: read}`: a called workflow's job can only narrow what its caller job holds, so with a workflow-level `contents: read` alone (`actions: none`) GitHub refuses the whole run at startup because the picker job requests `actions: read`. Every heavy check job SHALL declare `needs: pick` and `if: ${{ !cancelled() }}` and take its runner from `${{ needs.pick.outputs.runner || '"ubuntu-24.04"' }}`, so a pick job that fails or crashes still runs the checks, on `ubuntu-24.04` (Gate 1, A1). This covers the app `checks` (gate.yml) and `nightly-e2e` (nightly.yml) jobs and Homelab-Managment `proof`. The `security-baseline` call SHALL NOT depend on the pick and SHALL run on GitHub-hosted in every repo (Gate 1, A2); a GitHub-hosted outage that holds those three required checks is accepted. No job of a release workflow SHALL use the pick result. Design-System and ci SHALL call the baseline without a picker.

#### Scenario: Check jobs wait for the pick
- **WHEN** an app's `ci.yml`, `nightly.yml` or Homelab's `ci.yml` is read
- **THEN** every heavy check job declares `needs: pick` and `if: ${{ !cancelled() }}` and takes its runner from `needs.pick.outputs.runner || '"ubuntu-24.04"'`, the `security-baseline` call has no `needs: pick` and no `runner` input, and `release.yml` has no `pick` job and no reference to `needs.pick`
- **proof:** unit ("Scenario: Check jobs wait for the pick" for `ci.yml` and "Scenario: A red nightly opens nothing" for `nightly.yml`, both in each app's `scripts/workflows.test.ts`; "Scenario: Check jobs wait for the pick" in `scripts/tests/ci-workflow.sh` for Homelab)

#### Scenario: The pick job grants what the picker requests
- **WHEN** the `pick` job of an app's `ci.yml` or `nightly.yml`, or of Homelab's `ci.yml`, is read
- **THEN** it declares `permissions` with exactly `contents: read` and `actions: read`
- **proof:** unit ("Scenario: Check jobs wait for the pick" for `ci.yml` and "Scenario: A red nightly opens nothing" for `nightly.yml`, both in each app's `scripts/workflows.test.ts`; "Scenario: The pick job grants what the picker requests" in `scripts/tests/ci-workflow.sh` for Homelab)

#### Scenario: A pick job that fails still runs the checks
- **WHEN** the `pick` job fails or is lost before it sets an output
- **THEN** the heavy check jobs still run, on `ubuntu-24.04`, and report the required check names
- **proof:** unit ("Scenario: A pick job that fails still runs the checks" in each app's `scripts/workflows.test.ts` and in `scripts/tests/ci-workflow.sh` for Homelab, asserting the `!cancelled()` condition and the fallback expression); manual (a cancelled or failed pick on a live PR after rollout)

#### Scenario: The baseline stays on hosted
- **WHEN** the picker chooses `["self-hosted","homelab-check"]` for a PR
- **THEN** the three `security-baseline / …` jobs still run on `ubuntu-24.04`, in parallel with the check on `check01`
- **proof:** unit ("Scenario: Check jobs wait for the pick" asserts the baseline call has no pick); manual (first app PR after rollout)

#### Scenario: The check names stay
- **WHEN** a PR runs in an app repo after the change
- **THEN** it reports `checks / build-and-test` and the three `security-baseline / …` checks, plus a new `pick / pick` that no ruleset requires; Homelab-Managment reports `proof` and the three baseline checks
- **proof:** unit ("Scenario: The check is named checks / build-and-test" in each app's `scripts/workflows.test.ts`); manual (check-run list of the first PR after rollout)

#### Scenario: A PR shows the picker's decision
- **WHEN** a PR in an app repo runs with check01 idle
- **THEN** the `pick / pick` job summary names the chosen runner and the reason, and `checks / build-and-test` runs on `check01-<slug>`
- **proof:** manual (live PR after rollout)

#### Scenario: A Dependabot PR runs on hosted
- **WHEN** Dependabot opens a PR in an app repo
- **THEN** every check job of the run executes on a GitHub-hosted runner
- **proof:** manual (first Dependabot PR after rollout)

