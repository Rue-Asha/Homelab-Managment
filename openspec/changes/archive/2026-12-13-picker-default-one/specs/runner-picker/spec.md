## MODIFIED Requirements

### Requirement: A reusable picker workflow chooses the runner

`Rue-Asha/ci` SHALL provide `.github/workflows/picker.yml`, callable with `on: workflow_call`, optional secrets `app_id` and `app_private_key`, an optional input `max_homelab`, and one output `runner`: the JSON string `["self-hosted","homelab-check"]` or `"ubuntu-24.04"`. Its single job `pick` SHALL run on `[self-hosted, homelab-picker]`, check out nothing from the caller, request only `actions: read` and `contents: read` for `GITHUB_TOKEN` and read nothing with it, mint one installation token of the picker App for the six runner repos, and output `["self-hosted","homelab-check"]` only when the homelab cap across the six repos is not reached, the calling repo's runner with label `homelab-check` is online and not busy, no job in a queued or in-progress run of that repo is queued for the label `homelab-check`, and the re-check after that decision is still below the cap; otherwise `"ubuntu-24.04"`. The decision logic SHALL live in `scripts/pick-runner.sh` in Rue-Asha/ci, which SHALL call the REST API with `curl` and read it with `jq`, each call under `timeout 10`, and SHALL need no other program than `bash`, `timeout`, `curl` and `jq` (no `gh`, no `sleep`); the `check_runner` role in this repo SHALL install `curl` and `jq` on `check01`, where `bash` and `timeout` come from Debian's essential packages. The job SHALL end green whatever it decides, and SHALL write the decision and its reason to the job summary as `runner: <value> — <reason>`.

#### Scenario: An idle homelab runner is picked
- **WHEN** the repo's `homelab-check` runner is online and idle, no job of the repo waits for that label, and fewer than the limit of `homelab-check` jobs are busy or queued across the six repos in both counts
- **THEN** the output is `["self-hosted","homelab-check"]` and the summary reads `runner: ["self-hosted","homelab-check"] — homelab runner idle`
- **proof:** unit ("Scenario: An idle homelab runner is picked" in `tests/pick-runner.sh`, stubbed `curl`); manual (first app PR after rollout)

#### Scenario: A busy runner sends the job to hosted
- **WHEN** the `homelab-check` runner reports `busy: true` and the cap is not reached
- **THEN** the output is `"ubuntu-24.04"` and the reason names the busy runner
- **proof:** unit ("Scenario: A busy runner sends the job to hosted" in `tests/pick-runner.sh`)

#### Scenario: A queued job for the label sends the job to hosted
- **WHEN** the runner is idle and the cap is not reached, but an in-progress run of the repo has a job with status `queued` whose labels include `homelab-check`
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
- **WHEN** minting the token, or a runner, runs or jobs API call for any of the six repos, fails or takes longer than 10 seconds
- **THEN** the job ends green with output `"ubuntu-24.04"` and the reason names the failed call and, for API calls, the repo
- **proof:** unit ("Scenario: An API error or timeout sends the job to hosted" in `tests/pick-runner.sh`)

#### Scenario: Two PRs at once
- **WHEN** two PRs in the same repo start their runs at the same time with the homelab runner idle
- **THEN** their pick jobs run one after another on the single `homelab-picker` runner, the first outputs `["self-hosted","homelab-check"]`, and the second sees the first run's queued or running check job, which at the default limit of 1 already reaches the cap, and outputs `"ubuntu-24.04"` with the summary reason `homelab cap reached: 1/1 busy`
- **proof:** manual (two live PRs after rollout, R-4); unit ("Scenario: At the default the own busy runner or queued job reaches the cap" in `tests/pick-runner.sh`)

#### Scenario: The picker never checks out PR code
- **WHEN** `picker.yml` is read
- **THEN** it has no `actions/checkout` of the caller's ref, its `runs-on` is exactly `[self-hosted, homelab-picker]`, and every `uses:` is pinned to a full SHA
- **proof:** unit ("Scenario: The picker never checks out PR code" in `tests/workflows.sh`)

#### Scenario: The picker needs only tools check01 has
- **WHEN** `scripts/pick-runner.sh` runs with nothing but `bash`, `timeout`, `curl` and `jq` on `PATH`, including runs that wait the jitter, and the `check_runner` role's package list is read
- **THEN** every decision path completes without a missing command, and `curl` and `jq` are in `check_runner_packages`, installed on the whole host
- **proof:** unit ("Scenario: The picker needs only tools check01 has" in Rue-Asha/ci `tests/pick-runner.sh` and in `scripts/tests/check-runner-instances.sh`)

### Requirement: Callers use the pick result for checks and never for releases

Every caller SHALL run the picker as job `pick` (`uses: Rue-Asha/ci/.github/workflows/picker.yml@<full SHA> # v1.4.1`, secrets `app_id: ${{ secrets.RUNNER_PICKER_APP_ID }}`, `app_private_key: ${{ secrets.RUNNER_PICKER_APP_KEY }}`, no `with:`, so the default `max_homelab` of 1 applies). That `pick` job SHALL grant `permissions: {contents: read, actions: read}`: a called workflow's job can only narrow what its caller job holds, so with a workflow-level `contents: read` alone (`actions: none`) GitHub refuses the whole run at startup because the picker job requests `actions: read`. Every heavy check job SHALL declare `needs: pick` and `if: ${{ !cancelled() }}` and take its runner from `${{ needs.pick.outputs.runner || '"ubuntu-24.04"' }}`, so a pick job that fails or crashes still runs the checks, on `ubuntu-24.04` (Gate 1, A1). This covers the app `checks` (gate.yml) and `nightly-e2e` (nightly.yml) jobs and Homelab-Managment `proof`. The `security-baseline` call SHALL NOT depend on the pick and SHALL run on GitHub-hosted in every repo (Gate 1, A2); a GitHub-hosted outage that holds those three required checks is accepted. No job of a release workflow SHALL use the pick result. Design-System and ci SHALL call the baseline without a picker.

#### Scenario: Check jobs wait for the pick
- **WHEN** an app's `ci.yml`, `nightly.yml` or Homelab's `ci.yml` is read
- **THEN** every heavy check job declares `needs: pick` and `if: ${{ !cancelled() }}` and takes its runner from `needs.pick.outputs.runner || '"ubuntu-24.04"'`, the `security-baseline` call has no `needs: pick` and no `runner` input, and `release.yml` has no `pick` job and no reference to `needs.pick`
- **proof:** unit ("Scenario: Check jobs wait for the pick" for `ci.yml` and "Scenario: A red nightly opens nothing" for `nightly.yml`, both in each app's `scripts/workflows.test.ts`; "Scenario: Check jobs wait for the pick" in `scripts/tests/ci-workflow.sh` for Homelab)

#### Scenario: Callers pin v1.4.1
- **WHEN** after the rollout the `pick` and `security-baseline` calls in each app's `ci.yml` and `nightly.yml`, in Homelab's `ci.yml` and the `security-baseline` call in Design-System's `ci.yml` are read
- **THEN** each `uses:` names the full SHA of the `v1.4.1` tag followed by `# v1.4.1`, none has a `with:` for `max_homelab`, and every app's `release.yml` still pins `bump-pin.yml` as before
- **proof:** unit ("Scenario: Check jobs wait for the pick", which asserts the pin, in each app's `scripts/workflows.test.ts` and in `scripts/tests/ci-workflow.sh` for Homelab, on the repin branches); manual (Design-System, no test pins it; green CI of each repin PR, R-2)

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

### Requirement: The picker caps concurrent homelab jobs across the six repos

`scripts/pick-runner.sh` SHALL count n = the busy runners with `status: online` and a label `homelab-check`, plus the jobs with status `queued` whose labels include `homelab-check` in the queued and in-progress runs, over Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub and Homelab-Managment, reading the first page (`per_page=100`) of each runner, run and job list. When n is at or above the limit it SHALL output `"ubuntu-24.04"` and write `homelab cap reached: <n>/<max> busy` as the reason to `GITHUB_OUTPUT` and the job summary. The cap check SHALL come before the calling repo's own rules (runner online and idle, no own queued job), which still apply when the cap is not reached. Job names SHALL NOT matter; only status and label do.

#### Scenario: The cap is reached
- **WHEN** the calling repo's runner is online and idle with no own queued job, another repo has one busy `homelab-check` runner, a third repo has one job queued for `homelab-check`, and the limit is 2
- **THEN** the output is `"ubuntu-24.04"`, the reason is `homelab cap reached: 2/2 busy`, the summary reads `runner: "ubuntu-24.04" — homelab cap reached: 2/2 busy`, and the job ends green
- **proof:** unit ("Scenario: The cap is reached" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: One below the cap the own rules decide
- **WHEN** n is 1 with the limit 2, and the calling repo's runner is online and idle with no own queued job
- **THEN** the output is `["self-hosted","homelab-check"]` with the reason `homelab runner idle`; with the calling repo's runner busy instead, the output is `"ubuntu-24.04"` with the busy-runner reason
- **proof:** unit ("Scenario: One below the cap the own rules decide" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: An earlier over-pick shows the real count
- **WHEN** three `homelab-check` jobs are busy or queued across the six repos and the limit is the default 1
- **THEN** the output is `"ubuntu-24.04"` and the reason is `homelab cap reached: 3/1 busy`
- **proof:** unit ("Scenario: An earlier over-pick shows the real count" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: At the default the own busy runner or queued job reaches the cap
- **WHEN** no limit is passed, no other repo has a busy or queued `homelab-check` job, and the calling repo's own `homelab-check` runner is online and busy; and in a further run its runner is idle but one of its own in-progress runs has a job queued for `homelab-check`
- **THEN** each run outputs `"ubuntu-24.04"` with the reason `homelab cap reached: 1/1 busy`, not `homelab runner <name> is busy` or `job <name> of run <id> is queued for homelab-check`, and ends green
- **proof:** unit ("Scenario: At the default the own busy runner or queued job reaches the cap" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: Busy runners and queued jobs in other repos count
- **WHEN** one repo has a busy online `homelab-check` runner, another has a queued `homelab-check` job in an in-progress run, and a third has a queued `homelab-check` job in a queued run, and the limit is 4
- **THEN** n is 3, every one of the six repos was asked for runners and both run lists, and the pick is decided by the calling repo's own rules
- **proof:** unit ("Scenario: Busy runners and queued jobs in other repos count" in Rue-Asha/ci `tests/pick-runner.sh`, asserting the calls per repo and, with the limit 3, the reason `homelab cap reached: 3/3 busy`)

#### Scenario: Offline runners and other labels are not counted
- **WHEN** another repo has a busy runner that is offline, a busy runner with only `homelab-picker`, a runner online with `homelab-check` but not busy, a queued job labelled `ubuntu-24.04` named `build-and-test`, and a completed job labelled `homelab-check`, and the limit is 1
- **THEN** n is 0 and the output is `["self-hosted","homelab-check"]`
- **proof:** unit ("Scenario: Offline runners and other labels are not counted" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: A running job is not counted twice
- **WHEN** another repo's `homelab-check` runner is busy and its in-progress run holds the running `homelab-check` job (status `in_progress`), and the limit is 2
- **THEN** n is 1 and the pick is decided by the calling repo's own rules
- **proof:** unit ("Scenario: A running job is not counted twice" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: Each list call reads one page of 100
- **WHEN** a pick counts across the six repos
- **THEN** every runner, run and job list URL it calls carries `per_page=100` and no call asks for a second page
- **proof:** unit ("Scenario: Each list call reads one page of 100" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: Two PRs in different repos at once
- **WHEN** after the rollout two or more PRs in different repos start at the same time with `check01` otherwise idle and the default limit
- **THEN** normally only 1 of their check jobs runs on `check01` and each rejected pick's summary reads `homelab cap reached: …`; picks that start within the same jitter window can still exceed the limit, so the cap is not a hard limit and a second job is not a failure
- **proof:** manual (live PRs in two repos after rollout, R-4)

### Requirement: The cap limit is an optional caller input

`picker.yml` SHALL declare the input `max_homelab` (type string, not required, default `'1'`) and pass it to the script as `MAX_HOMELAB`. The script SHALL use 1 when `MAX_HOMELAB` is unset or empty. When it is set to anything other than a whole number from 1 to 999 (at most three digits), the script SHALL use 1 and add the line `max_homelab "<value>" is not a whole number of at least 1; using 1` to the job summary. README `## picker` in Rue-Asha/ci and this repo's `docs/check-runner.md` SHALL name the default 1, the fallback to 1 and the caller pin `# v1.4.1`.

#### Scenario: Callers without a limit get 1
- **WHEN** a caller passes no `with:`, and the script runs without `MAX_HOMELAB`
- **THEN** `picker.yml` declares `max_homelab` with type string, `required: false` and default `'1'`, passes `MAX_HOMELAB: ${{ inputs.max_homelab }}` to the script, and the script caps at 1 (one busy job elsewhere gives `homelab cap reached: 1/1 busy`)
- **proof:** unit ("Scenario: Callers without a limit get 1" in Rue-Asha/ci `tests/workflows.sh` and `tests/pick-runner.sh`)

#### Scenario: A bad limit falls back to 1 with a note
- **WHEN** `MAX_HOMELAB` is `0`, and in further runs `abc`, `1000` and `99999999999999999999`, with one busy job elsewhere
- **THEN** each run caps at 1 with the reason `homelab cap reached: 1/1 busy`, its summary also holds `max_homelab "0" is not a whole number of at least 1; using 1` (or `"abc"`, `"1000"`, `"99999999999999999999"`), and it ends green
- **proof:** unit ("Scenario: A bad limit falls back to 1 with a note" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: A caller's limit replaces the default
- **WHEN** `MAX_HOMELAB` is `2`, one `homelab-check` job is busy elsewhere, and the calling repo's runner is idle; and in a further run `MAX_HOMELAB` is `2` with two busy elsewhere
- **THEN** the first run outputs `["self-hosted","homelab-check"]` and its summary has no `max_homelab` note; the second outputs `"ubuntu-24.04"` with the reason `homelab cap reached: 2/2 busy`
- **proof:** unit ("Scenario: A caller's limit replaces the default" in Rue-Asha/ci `tests/pick-runner.sh`)

#### Scenario: The docs name the default 1
- **WHEN** README `## picker` in Rue-Asha/ci, `docs/check-runner.md` and the "picker-default-one rollout" section of `docs/ci-rollout.md` are read
- **THEN** they name the default 1, the fallback note with `using 1` (README), the reason why 1 (two suites at once timed out on `check01`, each passed alone), and pin examples with `# v1.4.1`; no line outside the "picker-global-cap rollout" history says the default is 2
- **proof:** manual (doc review at Gate 2)
