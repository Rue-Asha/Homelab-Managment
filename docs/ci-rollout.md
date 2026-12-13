# CI rollout runbook

Runbook for the `ci-overhaul` change: the runner picker, one ruleset per repo,
PR-only CI, and releases that build their own tarball. It is meant to be run in
the stages below, in order. A step marked **⚠** leaves the machine or changes live
GitHub or `check01` state, so ask Rue before each one, one line per step. Steps
without the mark are local or GET-only.

The nine repos are Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade,
Rues-Cooking-Hub, Design-System, Homelab-Managment, ci and .github, all under
`Rue-Asha`. The six picker repos are Creative-Archive, Life-Manager, Notes-Archive,
Rues-Arcade, Rues-Cooking-Hub and Homelab-Managment. The `gh` token needs the
scopes `repo` and `workflow`; check them with `gh auth status`. Run commands from
the root of the repo they name. Concepts and the day-2 runbook for the runners are
in `docs/check-runner.md`.

## Stage A: prerequisites

Nothing is pushed before these three steps are done, because the first PR run
would otherwise wait on a picker that does not exist.

### ⚠ A-1 Create and install the picker GitHub App (GitHub UI)

1. Open github.com, then your avatar → **Settings** → **Developer settings** →
   **GitHub Apps** → **New GitHub App**.
2. **GitHub App name**: `Rue-Asha runner picker` (any free name). **Homepage URL**:
   `https://github.com/Rue-Asha`.
3. **Webhook**: untick **Active**. Leave every webhook field empty.
4. **Permissions** → **Repository permissions** → **Administration** →
   **Read-only**, and **Actions** → **Read-only**. Change nothing else; Account and
   Organization permissions stay empty. The list on the page afterwards must show
   Administration: read and Actions: read as the only entries. (Actions: read
   arrived with `picker-global-cap`; an App created before it gets it in R-1 of
   "picker-global-cap rollout".)
5. **Where can this GitHub App be installed?** → **Only on this account**.
6. Click **Create GitHub App**.
7. On the App's page, copy the **App ID** (a number near the top).
8. Scroll to **Private keys** → **Generate a private key**. A `.pem` file
   downloads. This is the only copy of the key.
9. In the left menu choose **Install App** → **Install** next to `Rue-Asha` →
   **Only select repositories** and select exactly Creative-Archive,
   Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub and
   Homelab-Managment → **Install**.

### ⚠ A-2 Set the two secrets in the six repos

`PUT /repos/Rue-Asha/<repo>/actions/secrets/<name>` (after
`GET /repos/Rue-Asha/<repo>/actions/secrets/public-key`), scope `repo`. Put the
App ID from step 7 into `APP_ID` and the path of the downloaded key into `KEY`:

    APP_ID=<the App ID from step 7>
    KEY=<path of the downloaded .pem>
    for r in Creative-Archive Life-Manager Notes-Archive Rues-Arcade Rues-Cooking-Hub Homelab-Managment; do
      gh secret set RUNNER_PICKER_APP_ID --repo Rue-Asha/$r --body "$APP_ID"
      gh secret set RUNNER_PICKER_APP_KEY --repo Rue-Asha/$r < "$KEY"
    done

Then remove the key from disk (or move it into the password store): `check01`
never holds it.

    shred -u "$KEY"

Read back, GET only (each of the six lists both names, the other three list
neither):

    for r in Creative-Archive Life-Manager Notes-Archive Rues-Arcade Rues-Cooking-Hub Homelab-Managment Design-System ci .github; do
      echo "== $r"; gh api repos/Rue-Asha/$r/actions/secrets --jq '.secrets[].name'
    done

### ⚠ A-3 Fork approval, Dependabot alerts and security fixes on all nine

First the dry look (GET only, exit 1 on drift):

    scripts/github-settings.sh check --security --fork-approval

Then, scope `repo`:

    scripts/github-settings.sh apply --security --fork-approval

Endpoints: `PUT /repos/Rue-Asha/<repo>/vulnerability-alerts`,
`PUT /repos/Rue-Asha/<repo>/automated-security-fixes` and
`PUT /repos/Rue-Asha/<repo>/actions/permissions/fork-pr-contributor-approval`
with `{"approval_policy":"all_external_contributors"}`. Only repos that differ get
a write. Design-System is private, so the script prints that fork approval does
not apply. Run `check` again; it must exit 0.

## Stage B: ci

1. Push `flow/ci-overhaul` of `Rue-Asha/ci` and open its PR. Its self-check runs
   on a hosted runner. Rue merges it.
2. ⚠ B-1 In a checkout of `Rue-Asha/ci`, tag the merge commit and push only that
   tag (scope `repo` and `workflow`):

       git fetch origin
       git tag v1.3.0 origin/main
       git push origin v1.3.0

3. Read the SHA the units pin (GET, scope `repo`):

       gh api repos/Rue-Asha/ci/commits/v1.3.0 --jq .sha

## Stage C: check01 and Homelab

1. In the Homelab worktree, repin to that SHA in one commit
   (`flow(ci-overhaul): repin Rue-Asha/ci to v1.3.0`) and run `scripts/proof.sh --all`:

       SHA=$(gh api repos/Rue-Asha/ci/commits/v1.3.0 --jq .sha)
       sed -i -E "s,(Rue-Asha/ci/\.github/workflows/(picker|security-baseline)\.yml)@[0-9a-f]{40} # v1\.[0-9]+\.[0-9]+,\1@${SHA} # v1.3.0," .github/workflows/*.yml

2. Dry run of the role, changes nothing (fine without asking). From a worktree,
   Ansible only finds its config and inventory after
   `export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg` and `scripts/fetch-inventory.sh`
   (it pulls `ansible/inventory/00-terraform.yml` from runner01):

       export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg
       scripts/fetch-inventory.sh
       ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml --check | cat

3. ⚠ C-1 The real run, from the Homelab worktree against `check01`. It mints
   `POST /repos/Rue-Asha/<repo>/actions/runners/registration-token` (scope `repo`)
   for each of the six new picker instances; the workstation's `gh` needs admin on
   all six repos:

       ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml | cat

   Same `ANSIBLE_CONFIG` and inventory as in step 2. The run takes about 10
   minutes, mostly registering and starting the twelve runners, so a quiet
   terminal is not a hang.

4. Confirm both runners of every repo are online (GET). Each repo lists
   `check01-<slug>` with `homelab-check` and `check01-<slug>-picker` with
   `homelab-picker`:

       for r in Creative-Archive Life-Manager Notes-Archive Rues-Arcade Rues-Cooking-Hub Homelab-Managment; do
         echo "== $r"
         gh api repos/Rue-Asha/$r/actions/runners --jq '.runners[] | select(.name|startswith("check01-")) | "\(.name) \(.status) \([.labels[].name]|join(","))"'
       done

5. Push Homelab's branch and open its PR. Its run is the first live pick: open the
   `pick / pick` job and read the summary line `runner: <value> — <reason>`. Rue
   merges. The Actions tab then shows only a `deploy` run for the merge commit.

## Stage D: apps and Design-System

For each of Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade and
Rues-Cooking-Hub, repin its branch with the same `sed` as in stage C (in
Design-System only `security-baseline.yml` is pinned, so the same command works
there), run the repo's proof, push the branch and open the PR. Read each PR's
`pick / pick` summary. Rue merges each PR; the Actions tab then shows no `ci` run
for the merge commit.

## Stage E: rulesets

1. Check, GET only. It exits 1 and prints `DRIFT` lines while a ruleset is not in
   place, and it refuses a context that no PR reports:

       scripts/github-settings.sh check --rulesets

2. ⚠ E-1 Apply, scope `repo`. Keep the output, it holds each previous ruleset as
   JSON:

       scripts/github-settings.sh apply --rulesets 2>&1 | tee ~/ruleset-previous.log

   It updates in place with
   `PUT /repos/Rue-Asha/Life-Manager/rulesets/24460686`,
   `PUT /repos/Rue-Asha/Rues-Cooking-Hub/rulesets/25563035`,
   `PUT /repos/Rue-Asha/Rues-Arcade/rulesets/24514889` and
   `PUT /repos/Rue-Asha/Homelab-Managment/rulesets/24459531`, and creates with
   `POST /repos/Rue-Asha/<repo>/rulesets` for Creative-Archive, Notes-Archive,
   Design-System, ci and .github. It stops with the ids if a repo has two rulesets
   on `main`, and stops naming the context if the latest PR did not report a
   required one.

3. Read it back; `check --rulesets` must exit 0, and each repo shows its rules:

       scripts/github-settings.sh check --rulesets
       gh api repos/Rue-Asha/<repo>/rules/branches/main --jq '[.[].type] | unique'

### Settings script usage

    scripts/github-settings.sh check|apply [--rulesets] [--security] [--fork-approval] [repo...]

No facet flag means all three. No repo means every file in `ci/github-settings/`.
`check` only reads. The wanted state per repo is `ci/github-settings/<repo>.json`.

### Restore a previous ruleset

`apply` prints `<repo>: previous ruleset <id> (restore source):` and the old
ruleset as one JSON line. To go back, cut that line out of `~/ruleset-previous.log`
into a file and send it as the body, keeping only the fields a ruleset accepts:

    jq '{name, target, enforcement, conditions, rules, bypass_actors}' previous-<repo>.json \
      | gh api -X PUT repos/Rue-Asha/<repo>/rulesets/<id> --input -

For a ruleset that `apply` created (Creative-Archive, Notes-Archive,
Design-System, ci, .github) there is no previous one; find its id and delete it:

    gh api repos/Rue-Asha/<repo>/rulesets --jq '.[] | "\(.id) \(.name)"'
    gh api -X DELETE repos/Rue-Asha/<repo>/rulesets/<id>

If the log is lost, the old rule sets of the four existing rulesets are described
in `openspec/changes/ci-overhaul/design.md` (Context, Rulesets) and can be rebuilt
by hand, or read from the repos' ruleset history in the GitHub UI.

## Stage F: releases

⚠ F-1 One tag per app, one at a time, after that app's PR is merged. Each tag
starts a release run that builds, smokes and publishes the tarball and opens a
bump PR in Homelab-Managment; that PR auto-merges and `deploy.yml` deploys the app
to production. Each bump normally is its own PR with auto-merge; the five bump PRs of
this rollout were collected into one (#102) as a one-off. Do not repeat that. Tag
apps a few minutes apart, because `check01` has 4 cores and the PR runs of
several apps at once slow each other down. Ask Rue for each tag (scope `repo` and
`workflow`). In a checkout of the app:

    git fetch origin
    git tag v<new version> origin/main
    git push origin v<new version>

The planned versions are Creative-Archive v0.3.1, Life-Manager v0.11.2,
Notes-Archive v0.4.2, Rues-Arcade v0.7.6 and Rues-Cooking-Hub v0.4.2. Watch the
run (GET):

    gh run list --repo Rue-Asha/<repo> --workflow release.yml --limit 1
    gh run watch --repo Rue-Asha/<repo> <run id>

`check-tag`, `build`, `smoke`, `publish` and `bump` must all be green. Then
`gh pr list --repo Rue-Asha/Homelab-Managment --search "bump to v<new version>"`
shows the bump PR, and after it merges the deploy run finishes green.

## picker-global-cap rollout

The change `picker-global-cap` adds a cap across the six picker repos to
`Rue-Asha/ci` (v1.4.0). The repo's own PR carries the code; this section carries
the live steps. Every **⚠** step changes live GitHub state or leaves the machine:
ask Rue first, one line per step, and wait for the answer. Run them in order.

1. **⚠ R-1 Grant Actions: read to the picker App.** Ask Rue. In github.com → avatar
   → **Settings** → **Developer settings** → **GitHub Apps** → the picker App →
   **Permissions & events** → **Repository permissions** → **Actions** →
   **Read-only** → **Save changes**. Then Settings → **Applications** → **Installed
   GitHub Apps** → **Configure** → **Review request** → **Accept new permissions**.
   Read it back:

       gh api user/installations --jq '.installations[] | select(.app_slug == "<the App slug>") | .permissions'

   It lists `actions` and `administration` as `read`, plus the `metadata` that
   GitHub always adds. Without this step v1.4.0 sends every pick to hosted (the
   token mint is refused, 422), so it must come before the first repin.
2. **⚠ R-2 Tag v1.4.0.** Ask Rue, after the `Rue-Asha/ci` PR is merged. In a clone
   of `Rue-Asha/ci`:

       git fetch origin
       git tag v1.4.0 origin/main
       git push origin v1.4.0
       gh api repos/Rue-Asha/ci/commits/v1.4.0 --jq .sha

   Push only that tag. The printed SHA is the pin in the next step.
3. **⚠ R-3 Repin, one repo at a time.** Ask Rue before each repo. Open one PR,
   wait for its CI, merge it, then start the next, because all CI shares `check01`.
   Every PR changes the picker and baseline pins to the v1.4.0 SHA with the
   comment `# v1.4.0`, and the lines that hardcode them:

       SHA=$(gh api repos/Rue-Asha/ci/commits/v1.4.0 --jq .sha)
       sed -i -E "s,(Rue-Asha/ci/\.github/workflows/(picker|security-baseline)\.yml)@[0-9a-f]{40} # v1\.[0-9]+\.[0-9]+,\1@${SHA} # v1.4.0," <the files below>

   - Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub:
     `.github/workflows/ci.yml`, `.github/workflows/nightly.yml` and
     `scripts/workflows.test.ts`. The spec that names the pin changes too:
     `openspec/specs/release/spec.md` in Creative-Archive and Rues-Cooking-Hub,
     `openspec/specs/ci-pipeline/spec.md` in Life-Manager.
   - Homelab-Managment: its own PR after the tag, staggered like the others and
     never part of the PR that carries this change. It changes
     `.github/workflows/ci.yml` (lines 33 and 85, the picker and the baseline) and
     the `# v1\.3\.0` regex in `scripts/tests/ci-workflow.sh`.
   - Design-System: `.github/workflows/ci.yml` line 28 (`security-baseline` only,
     no picker, no test pins it).

   The `bump-pin.yml` pins in every app's `release.yml` (v1.1.0 or v1.2.0) are
   release pins, not picker pins. They stay untouched: no repin PR changes
   `release.yml`.
4. **R-4 Observe.** With `check01` otherwise idle and `max_homelab` at its default,
   open two PRs in different repos at the same time. Usually at most 2 check jobs land
   on `check01`; a third is possible and not a failure (picks within the same jitter
   window can exceed the limit), and the rejected pick's `pick / pick` summary reads
   `runner: "ubuntu-24.04" — homelab cap reached: <n>/2 busy` (or the re-check
   form). The manual scenarios of the change are listed under "After the rollout:
   manual checks", "The picker cap".

Rollback: repin the callers to v1.3.0 (revert the repin PRs), or remove Actions:
read from the App, which sends every pick to hosted. The cap itself has no switch
besides the input `max_homelab`.

## picker-default-one rollout

The change `picker-default-one` makes `max_homelab` default to 1 in
`Rue-Asha/ci` (v1.4.1): the two e2e suites that ran at once after the v1.4.0
repin (Life-Manager #63 and Notes-Archive #18, picked 5 s apart) both timed out
and each passed alone. The section "picker-global-cap rollout" above stays as
history. Every **⚠** step changes live GitHub state or leaves the machine: ask Rue
first, one line per step, and wait for the answer. Run them in order.

1. **⚠ R-1 Tag v1.4.1.** Ask Rue, after the `Rue-Asha/ci` PR is merged. In a clone
   of `Rue-Asha/ci`:

       git fetch origin
       git tag -a v1.4.1 -m "v1.4.1: runner picker defaults max_homelab to 1" <merge commit>
       git push origin v1.4.1
       gh api repos/Rue-Asha/ci/commits/v1.4.1 --jq .sha

   Push only that tag. The printed SHA is the pin in the next step.
2. **⚠ R-2 Move each repin to v1.4.1, one repo at a time.** Ask Rue before each
   repo. Wait for its CI before the next, because the cap of 1 normally lets only one CI run use
   `check01`. Every PR changes the picker and baseline pins to the v1.4.1 SHA with
   the comment `# v1.4.1`:

       SHA=$(gh api repos/Rue-Asha/ci/commits/v1.4.1 --jq .sha)
       sed -i -E "s,(Rue-Asha/ci/\.github/workflows/(picker|security-baseline)\.yml)@[0-9a-f]{40} # v1\.[0-9]+\.[0-9]+,\1@${SHA} # v1.4.1," <the files below>

   - Creative-Archive #23, Notes-Archive #18, Rues-Arcade #66, Rues-Cooking-Hub
     #19: update the open `chore/repin-ci-v1.4.0` branch in place, in
     `.github/workflows/ci.yml`, `.github/workflows/nightly.yml` and
     `scripts/workflows.test.ts`, plus the spec that names the pin
     (`openspec/specs/release/spec.md` in Creative-Archive and Rues-Cooking-Hub).
   - Homelab-Managment #105: `.github/workflows/ci.yml` (lines 33 and 85) and
     `scripts/tests/ci-workflow.sh` (line 57), on its `chore/repin-ci-v1.4.0`
     branch.
   - Design-System #14: `.github/workflows/ci.yml` line 28 (`security-baseline`
     only, no picker, no test pins it), on its `chore/repin-ci-v1.4.0` branch.
   - Life-Manager: #63 was already merged on v1.4.0, so `main` pins v1.4.0. Open a
     new repin PR from `main` (branch `chore/repin-ci-v1.4.1`, confirmed by Rue at
     the gate) that changes the four files `.github/workflows/ci.yml`,
     `.github/workflows/nightly.yml`, `scripts/workflows.test.ts` and
     `openspec/specs/ci-pipeline/spec.md`.

   The `bump-pin.yml` pins in every app's `release.yml` are release pins, not
   picker pins. They stay untouched: no repin PR changes `release.yml`.
3. **⚠ R-3 Merge.** Rue merges each PR when its CI is green.
4. **R-4 Observe.** With `check01` otherwise idle and `max_homelab` at its default,
   open two PRs in different repos at the same time. Usually only 1 check job lands
   on `check01`, and the other pick's `pick / pick` summary reads
   `runner: "ubuntu-24.04" — homelab cap reached: 1/1 busy` (or the re-check
   form). A same-window pair that both land on `check01` is not a failure: picks
   within the same jitter window can exceed the limit.

Rollback: a caller passes `with: max_homelab: '2'` to `picker.yml`, or the callers
repin to v1.4.0.

## Rollback

- A repo's PR: revert it in that repo.
- `check01` or a picker instance down: the one-line `if: false` switch in
  `docs/check-runner.md`, "When `check01` is down".
- A ruleset: "Restore a previous ruleset" above.
- The picker App: uninstall it in GitHub → Settings → Applications → Installed
  GitHub Apps; without it every pick falls back to `ubuntu-24.04`.
- A tag pushed too early: do not delete a release tag that already has a release;
  fix forward with the next patch version.

## After the rollout: manual checks

Every scenario marked `manual` in the change's specs, with the command or action
that settles it. Replace `<repo>` and `<slug>` with the repo and its lower-case name
(`homelab-managment`, `life-manager`, `rues-arcade`, `rues-cooking-hub`,
`creative-archive`, `notes-archive`). Commands on `check01` are read-only unless
stated.

### The App and the secrets (runner-picker)

- **The App has nothing but runner and Actions read access:** open the App's
  settings page after Rue granted Actions: read. Administration: read and
  Actions: read are the only permissions, there is no webhook, **Install App**
  lists exactly the six picker repos, and no installation shows a pending
  permission request.
- **The six repos hold the picker secrets:** the read-back loop from A-2.
- **The key never lands on check01:**

      ansible check01 -b -m ansible.builtin.shell -a 'find /home /etc /root /opt /var/lib -xdev \( -name "*.pem" -o -name "*.key" \) 2>/dev/null; grep -rIl "<the App ID>" /home /etc 2>/dev/null'

  Nothing may be listed apart from the runner agents' own credential files
  (`.credentials`, `.credentials_rsaparams`, `.runner`). Run it after a pick job
  has run.

### The picker cap (runner-picker, picker-global-cap)

- **Two PRs in different repos at once:** after the rollout, open PRs in two repos
  at the same moment with `check01` otherwise idle. Usually only 1 of their check
  jobs runs on `check01`, and each rejected pick's summary reads
  `homelab cap reached: …`. Picks that start within the same jitter window (0 to
  15 s) can still exceed the limit, so a second job on `check01` is possible and not
  a failure: the cap narrows the window, it is not a hard limit:

      gh api repos/Rue-Asha/<repo>/actions/runs/<run id>/jobs --jq '.jobs[] | "\(.name) \(.runner_name)"'

- **The App has nothing but runner and Actions read access:** see "The App and the
  secrets" above.
- **The App lacks Actions read:** only if R-1 was skipped. The first pick after the
  repin goes hosted and its summary reads `App token mint failed`.
- **The first pick after the repin:** an idle-fleet PR still reads
  `runner: ["self-hosted","homelab-check"] — homelab runner idle`.

### Picker behaviour (runner-picker, ci-pipeline)

- **A PR shows the picker's decision, an idle runner is picked:** open a PR in an
  app with `check01` idle. The `pick / pick` summary reads
  `runner: ["self-hosted","homelab-check"] — homelab runner idle` and
  `checks / build-and-test` ran on `check01-<slug>`:

      gh api repos/Rue-Asha/<repo>/actions/runs/<run id>/jobs --jq '.jobs[] | "\(.name) \(.runner_name)"'

- **Two PRs at once:** open two PRs in one repo within a few seconds. The first
  pick says `homelab runner idle`, the second names the queued or running check
  job and sends the check to hosted.
- **The baseline stays on hosted:** in the same job list the three
  `security-baseline / …` jobs show a `GitHub Actions N` runner name next to a
  `check01-<slug>` check job.
- **The check names stay:** for a PR head commit,

      gh api repos/Rue-Asha/<repo>/commits/<sha>/check-runs --jq '.check_runs[].name'

  lists `checks / build-and-test` (Homelab: `proof`), the three
  `security-baseline / …` names and the new `pick / pick`.
- **A Dependabot PR runs on hosted:** the first Dependabot PR after the rollout
  lists only `GitHub Actions N` runner names in the job list above.
- **A pick job that fails still runs the checks:** apply the one-line switch from
  `docs/check-runner.md` on a throwaway PR. The skipped `pick` gives the same
  empty output as a failed one, and the checks must run hosted under their usual
  names.
- **Homelab CI on a PR:** `pick / pick` ran on `check01-homelab-managment-picker`,
  `proof` on the runner it chose, `security-baseline` on `ubuntu-24.04`.

### check01 (check-runner)

Run these as one instance user as in step 4 of "First-time setup" in
`docs/check-runner.md`.

- **The runner is inspected:** the `find` from that step, also after a `pick` job
  has run, lists nothing but each runner's own `.env`.
- **A job tries to replace a tool, escalate, or read another repo:** `touch
  /usr/local/bin/terraform`, `sudo -n true` and `ls /home/check-runner-<other-slug>`
  (also `ls /home/check-picker-<other-slug>`) all fail.
- **A repo is added to the list, the playbook runs again:** after adding a
  throwaway entry (or on the next real addition), the run registers two runners and
  restarts no other instance. A second run changes nothing and mints no token:

      ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml | cat

  The recap shows `changed=0`.
- **The picker runners come online:** the loop in stage C, step 4.
- **A job requests the deploy label:** no `check01-*` runner of any repo lists
  `homelab-deploy`:

      for r in Creative-Archive Life-Manager Notes-Archive Rues-Arcade Rues-Cooking-Hub Homelab-Managment; do
        gh api repos/Rue-Asha/$r/actions/runners --jq '.runners[] | select(.name|startswith("check01-")) | [.name, ([.labels[].name]|join(","))] | @tsv'
      done

- **A Node repo runs its e2e tests:** in the log of an app's `checks / build-and-test`
  on `check01-<slug>`, `npx playwright install chromium` and the e2e suite run
  without a missing shared library and without sudo.
- **The runner is down (R1):** ⚠ on `check01`, `sudo systemctl stop check-picker-<slug>`
  for one repo, open a PR there and see the required checks stay pending, then
  apply the `if: false` switch from `docs/check-runner.md` and see the checks run
  hosted under their usual names. Revert the switch and run
  `sudo systemctl start check-picker-<slug>`.
- **Release builds never run on check01:** for every app's release run,

      gh api repos/Rue-Asha/<repo>/actions/runs/<run id>/jobs --jq '.jobs[] | "\(.name) \(.runner_name)"'

  shows only `GitHub Actions N` runner names.
- **The OS difference is documented:** read "Where app checks run" in
  `docs/check-runner.md` at Gate 2.

### Homelab CI (ci-pipeline)

- **A PR breaks Terraform formatting:** on a disposable branch, mistype the
  indentation of one `.tf` line and open a PR; `proof` is red and its log holds
  `INVARIANT_VIOLATION: TERRAFORM_FMT_FAILED`. Close the PR unmerged.
- **A clean PR:** `proof` is green, on `check01` and, after a pick that chose
  hosted, on `ubuntu-24.04`.
- **proof on a hosted runner uses the same versions:** compare the line
  `Terraform v…` in the log of a hosted run (`gh run view <run id> --repo
  Rue-Asha/Homelab-Managment --log | rg 'Terraform v'`) with one from `check01`
  and with `ci/toolchain.env`.
- **Merging starts only the deploy; merge with a red check:** after the first
  merge, `gh run list --repo Rue-Asha/Homelab-Managment --branch main --limit 3`
  shows `deploy` and no `ci` run. A PR with a red `proof` cannot be merged.
- **The only secrets are the picker's:**

      gh api repos/Rue-Asha/Homelab-Managment/actions/secrets --jq '.secrets[].name'

  lists exactly `RUNNER_PICKER_APP_ID` and `RUNNER_PICKER_APP_KEY`.
- **A check reported by another app does not count:**

      gh api repos/Rue-Asha/Homelab-Managment/rulesets/24459531 --jq '.rules[] | select(.type=="required_status_checks") | .parameters.required_status_checks[] | "\(.context) \(.integration_id)"'

  prints every context with `15368`, and
  `gh api repos/Rue-Asha/Homelab-Managment/rulesets/24459531 --jq '[.rules[].type]'`
  includes `deletion` and `non_fast_forward`.

### Settings (github-repo-settings, ci-fleet)

- **The live rules read back as planned:**
  `scripts/github-settings.sh check` exits 0, and for each of the nine repos
  `gh api repos/Rue-Asha/<repo>/rules/branches/main --jq '[.[].type] | unique'`
  shows `deletion`, `non_fast_forward`, `pull_request` and, except for `.github`,
  `required_status_checks`.
- **Fork PRs need approval, returning contributor:** every public repo reports the
  policy below (Design-System is private and has none):

      gh api repos/Rue-Asha/<repo>/actions/permissions/fork-pr-contributor-approval --jq .approval_policy

  The answer is `all_external_contributors`.
- **Alerts and fixes read back:**
  `gh api repos/Rue-Asha/<repo>/vulnerability-alerts -i | head -1` answers 204 and
  `gh api repos/Rue-Asha/<repo>/automated-security-fixes --jq .enabled` answers
  `true`; `scripts/github-settings.sh check --security` does both for all nine.
- **Bump PRs still merge themselves:** during stage F the Homelab bump PR runs its
  required checks and auto-merges.
- **A pick job that never runs leaves the PR pending:** covered by "The runner is
  down".
- **Merging a PR starts no CI run:** after each merge, `gh run list --repo
  Rue-Asha/<repo> --branch main --event push --limit 3` lists no `ci` or
  `self-check` run (Homelab lists `deploy`).
- **A superseded PR run is cancelled:** push a second commit to a PR while the
  first run is in progress; the first run shows `cancelled`.
- **No npm version PRs arrive, npm security fixes still arrive:** after a month,
  `gh pr list --repo Rue-Asha/<repo> --author 'app/dependabot' --state all --json title,createdAt`
  shows at most one actions PR and no npm version bump. A security update PR
  appears only when a real advisory does, and its checks run hosted.
- **The runbooks describe the new release path:** doc review of each app's
  `docs/release.md` at Gate 2.

### Releases (app-release, check-runner, ci-security-baseline)

- **The tag's release runs the new path:** the stage F run shows all five jobs
  green, and

      gh release view v<new version> --repo Rue-Asha/<repo> --json assets --jq '.assets[].name'

  lists the tarball and its checksum.
- **The image is built from the verified tarball:** in Life-Manager and
  Rues-Arcade the `publish` job's image steps ran after the checksum step and the
  GHCR package has a version for the new tag.
- **A failed smoke publishes nothing, and a re-pushed tag:** both rest on GitHub's
  `needs` and `gh release create --verify-tag` behaviour. They need no extra step;
  if wanted, ⚠ delete and re-push a tag that has a release
  (`git push origin :refs/tags/v<version>`, then `git push origin v<version>`) and
  see `gh release create` fail on the existing release.
- **Breaking change to the baseline:** open a throwaway PR in `Rue-Asha/ci` that
  breaks the YAML of `security-baseline.yml`; its own check is red. Close it
  unmerged.
