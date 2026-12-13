# Check runner

`check01` is the shared check host: self-hosted GitHub Actions runners that run
the PR checks of every repo that deploys to the homelab (`Homelab-Managment`,
`Life-Manager`, `Rues-Arcade`, `Rues-Cooking-Hub`, `Creative-Archive`,
`Notes-Archive`; the list is `check_runner_repos` in `group_vars/check_runner`).
For this repo that is `proof`
(`scripts/proof.sh --all`, from `.github/workflows/ci.yml`). It is the PR-facing
counterpart to `runner01`, the deploy runner (`docs/deploy-runner.md`), and is
built the other way round: `runner01` holds the credentials and never sees PR
code, `check01` sees PR code and holds nothing, with one exception: a `pick`
job holds the runner-picker App key while it runs (see "The picker").

A PR does not request `check01` directly. Its `pick` job asks `check01` whether
the repo's check runner is free and answers with `check01` or `ubuntu-24.04`;
the check jobs run wherever it said. Merges to `main` start no CI run.

**Why runners per repo.** `Rue-Asha` is a personal account, so GitHub has no
account-wide runners or runner groups: a runner belongs to exactly one
repository. An organisation would give real groups, but moving the repos changes
every URL and breaks the `Rue-Asha.github.io` user Pages site. So the role runs
instances per listed repo on the one host, and registration is automated.
Release builds never run here: a tarball that gets deployed is built on
`ubuntu-24.04`.

**Two instances per repo.** Each repo in `check_runner_repos` gets a check
instance and a picker instance, so twelve instances for the six repos:

| | check instance | picker instance |
|---|---|---|
| User and unit | `check-runner-<slug>` | `check-picker-<slug>` |
| Runner name | `check01-<slug>` | `check01-<slug>-picker` |
| Label | `homelab-check` | `homelab-picker` |
| `PORT` | one per instance (`4173` + list index) | none |
| Job-started hook | `<slug>-job-started.sh` | `<slug>-picker-job-started.sh` |
| Runs | the PR and nightly checks | the `pick` job and nothing else |

No instance carries both labels or `homelab-deploy`. The picker instance is its
own runner so a pick never waits behind a running check: it needs to answer in
seconds, and one picker runner per repo serialises the picks of two PRs that
start together.

## What it holds and reaches

| | `check01` |
|---|---|
| Credentials | None on disk. No deploy key, vault password, PVE token or GitHub secret. The picker App key exists only as a secret of a running `pick` job (see "The picker") |
| Outbound network | DNS and TCP 80/443 to non-private addresses. No guest, no `proxmox1`, no `runner01` |
| Users | Two per repo, `check-runner-<slug>` and `check-picker-<slug>`, home `0700`, no sudo, a unit of the same name with `NoNewPrivileges` |
| Tools | Terraform and tflint in `/usr/local/bin`, ansible-core, ansible-lint and checkov in `/opt/check-runner/venv`. All root-owned |
| Workspace | Emptied by a per-instance root-owned hook before every job |
| Labels | `homelab-check` on every check instance, `homelab-picker` on every picker instance (never `homelab-deploy`) |

The runner is persistent, not ephemeral: an ephemeral one needs a registration
credential on the box. The cost is that a malicious job could leave state for
the next one; since the box holds and reaches nothing, the worst outcome is a
wrong green `proof`. Every repo requires approval for outside contributors' workflow runs (the
playbook refuses to register otherwise), and every PR is reviewed before
merging.

## The picker

The `pick` job comes from `Rue-Asha/ci/.github/workflows/picker.yml`, pinned in
each caller to a full commit SHA. It runs on `[self-hosted, homelab-picker]`,
checks out nothing from the PR and asks GitHub for the state of all six listed
repos, not only its own. It counts the busy `homelab-check` runners plus the jobs
queued for that label in queued and running runs. At or above the limit
(`max_homelab`, default 1, an optional input callers do not set) it outputs
`"ubuntu-24.04"` with the reason `homelab cap reached: <n>/<max> busy`, so normally
only one check suite runs on the four cores of `check01` (picks within the same
jitter window can exceed that). Below the limit the repo's
own rules apply: its `homelab-check` runner must be online and not busy, and no
queued or running job of the repo may wait for the label. If everything is good
it outputs `["self-hosted","homelab-check"]`, otherwise `"ubuntu-24.04"`. A
value of `max_homelab` that is not a whole number of 1 to 999 counts as 1, with
a note in the summary.

The default is 1 because two full e2e suites at once overloaded the four cores:
on 2026-12-13 Life-Manager #63 and Notes-Archive #18 were picked 5 s apart under
the old cap of 2, both timed out, and each passed alone. A caller can still raise
the limit with `with: max_homelab: '2'`. At the default, the calling repo's own
busy runner or own queued job already counts toward the cap, so the summary shows
`homelab cap reached: 1/1 busy` instead of the own-rule reasons.

Picks in different repos run on different picker runners, so two can count at the
same moment, and a pick's check job only gets the `homelab-check` label after its
pick job finished, so picks that are still counting cannot see each other. The
script waits a random 0 to 15 seconds before counting, which spreads picks that
start together, and counts once more after a positive decision, which catches a
pick that finished and queued its job in between; if the second count reaches the
limit the pick goes hosted (`homelab cap reached on re-check: …`). Picks that start
within the same jitter window can still exceed the limit: the cap narrows the
window, it is not a hard limit. Any API error or timeout (10 seconds per call) in any of
the six repos, or a pick that runs out of its 90-second time budget, also gives
`ubuntu-24.04`, and the job always ends green. The script calls the API with
`curl` and `jq`, which the role installs; `check01` has no `gh` and no `sleep`.
Its summary reads `runner: <value> — <reason>`; open the `pick / pick` job of a PR
to see why a check ran where it did. Dependabot and fork PRs get no secrets, so
they always run hosted.

To read runner state the job mints one token from the picker GitHub App for the
six listed repos, with Administration: read (runners) and Actions: read (runs and
jobs). The App holds those two read permissions and nothing else, is installed on
the six listed repos only and has no webhook. Until the App holds Actions: read
GitHub refuses to mint the token, the summary reads `App token mint failed` and
every pick goes hosted. Its id and private key
are the Actions secrets `RUNNER_PICKER_APP_ID` and `RUNNER_PICKER_APP_KEY` of
those six repos. The key is never written to `check01` and no PR code reaches the
picker instance. This is the accepted exception to "holds nothing": during a pick
the key exists only as a masked secret of the running job. Creating the App and
its secrets is in `docs/ci-rollout.md`.

The callers use the result like this (`ci.yml` of each repo, `nightly.yml` of the
apps):

    pick:
      uses: Rue-Asha/ci/.github/workflows/picker.yml@<40-hex SHA> # v1.4.1
      permissions:
        contents: read
        actions: read
      secrets:
        app_id: ${{ secrets.RUNNER_PICKER_APP_ID }}
        app_private_key: ${{ secrets.RUNNER_PICKER_APP_KEY }}
    proof:                       # apps: checks, with the same needs and if
      needs: pick
      if: ${{ !cancelled() }}
      runs-on: ${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}

The `permissions` block on `pick` is required: the picker job reads runs and jobs
with `actions: read`, a called job only gets what its caller job grants, and the
workflow-level `contents: read` leaves `actions` at `none`. Without it GitHub
refuses the whole run at startup, before any job, so the fallback cannot help.
A pick that fails or is lost still runs the checks, on `ubuntu-24.04`.
`security-baseline` does not wait for the pick and always runs hosted. A pick that
never starts because the picker runner is offline leaves the required checks
pending; that case is "When `check01` is down".

`scripts/checks/workflow-triggers.py` allows exactly two `runs-on` values under a
PR trigger and refuses everything else, including `homelab-deploy` and
`homelab-picker`:

- the list `[self-hosted, homelab-check]`
- the string `${{ fromJSON(needs.pick.outputs.runner || '"ubuntu-24.04"') }}`, on
  a job that has `pick` in its `needs`, where the `pick` job `uses:`
  `Rue-Asha/ci/.github/workflows/picker.yml@` plus a 40-character SHA

It runs from the PR's own checkout, so it guards against mistakes, not against a
PR that edits the check itself.

## Where app checks run

App checks (gate and nightly) run without a container, directly on whichever
runner the picker chose. On `check01` that is Debian 13; on a hosted runner it is
Ubuntu 24.04. Both install the same exact Node version (`actions/setup-node` with
one `22.x.y` string, identical in gate, nightly and release) and the same
Playwright version, the one the app's lockfile pins, through
`npx playwright install chromium`. On `check01` Chromium's system libraries come
from the role's apt package list, so no job needs `--with-deps` or sudo. The two
operating systems differ in system libraries, kernel and tool defaults. That
difference is accepted: a failure that shows up on only one kind is rare, and the
alternative needs a container.

There is no container because the rootless Podman spike answered no. A
`container:` job cannot start on `check01`: the runner puts the job container on
its own network, which needs `/dev/net/tun` in the LXC, and it bind-mounts
`/var/run/docker.sock`, which a per-user Podman does not provide. The role
therefore installs no container runtime and sets no `DOCKER_HOST`. Evidence and
what a yes would take: `docs/spikes/rootless-podman.md`.

## First-time setup

1. **Create the LXC.** `check01` is in `terraform/environments/homelab/hosts.auto.tfvars`.
   Merging that change runs the `deploy` workflow: approve the `infrastructure`
   environment and `apply` creates it. Pull the inventory with
   `scripts/fetch-inventory.sh`.

2. **Converge it** like any guest from the template (this removes the deploy key
   the template put on it, see `group_vars/check_runner`):

       ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/bootstrap.yml -l check01

3. **Configure and register the runners.** Prerequisites on the workstation:
   `gh auth status` logged in with admin on every listed repo, and each repo's
   fork-PR approval set to "all external contributors" (Settings → Actions →
   General). The playbook reads that setting and fails, naming the repo, if it
   differs; it never changes it. It mints each registration token with `gh`
   itself, only for instances that aren't registered yet. From a flow worktree,
   first `export ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg` and run
   `scripts/fetch-inventory.sh`, or Ansible finds no config and no `check_runner`
   host:

       ansible-playbook ansible/playbooks/01_BASE_CONFIGURATION/check_runner.yml

   A first run on a fresh host takes about 10 minutes (runner registration and
   start); it is not hanging. `--check` first is safe, and on a first run it skips
   the runner unpack because the instance users do not exist yet.

   Each repo's Settings → Actions → Runners shows two runners,
   `check01-<slug>` with the label `homelab-check` and `check01-<slug>-picker` with
   the label `homelab-picker`, both `idle`. A second run mints nothing and
   changes nothing.

4. **Check the boundaries** on `check01`, as one instance's user
   (`sudo -u check-runner-<slug> -i` from the `ansible` user; repeat once as
   `check-picker-<slug>`):

   - `ssh ansible@192.168.0.223 true` fails
   - `curl -k --max-time 5 https://192.168.0.22:8006` fails
   - `curl -I https://github.com` succeeds
   - `sudo -n true` fails
   - `touch /usr/local/bin/terraform` fails
   - `find ~ /etc -name '*.env' -o -name 'id_*'` lists nothing but the runner's own `.env`
   - `ls /home/check-runner-<other-slug>` fails with permission denied (a job in
     one repo cannot read another repo's runner, nor its own repo's picker)

5. **Switch the callers to the picker.** The `ci.yml` of each repo gets the `pick`
   job and the `runs-on` expression shown under "The picker". The `proof` check
   must go green on `check01` and on a hosted runner before that PR merges.
   Secrets, App and ruleset steps, in order, are in `docs/ci-rollout.md`.

## Day 2

- **Bump a tool:** `ci/requirements.txt` for ansible-core, ansible-lint and
  checkov; `check_runner_terraform_version` and `_sha256` for Terraform (keep it
  equal to `github_runner_terraform_version`); `check_runner_tflint_version` and
  `_sha256` for tflint. Then re-run `check_runner.yml`. Until that run `proof`
  still uses the old version, so a PR that bumps a pin is not tested against it.
- **Upgrade the runner:** bump `check_runner_version` and `_sha256` together,
  re-run `check_runner.yml`.
- **Re-register one instance:** delete `~check-runner-<slug>/actions-runner/.runner`
  (or `~check-picker-<slug>/actions-runner/.runner` for the picker) and re-run; a
  fresh token is minted for it.
- **Add a repo:**
  1. Set its fork-PR approval to "all external contributors".
  2. Install the picker App on the repo (the App's settings page → Install App
     → Configure) and set `RUNNER_PICKER_APP_ID` and `RUNNER_PICKER_APP_KEY` as
     its Actions secrets (`docs/ci-rollout.md`, step A-2).
  3. Append `- repo: Rue-Asha/<name>` to `check_runner_repos`.
  4. Run `check_runner.yml`. Only the two new instances register; the others are
     not restarted.
  5. Add the repo to `PICK_REPOS` in `Rue-Asha/ci` `picker.yml`, tag a new
     version there and repin the callers to it.
  6. Give its PR check jobs the `pick` job and the picked `runs-on` from "The
     picker". Keep release builds on `ubuntu-24.04`.
- **Remove a repo:**
  1. Delete its entry from `check_runner_repos` and re-run `check_runner.yml`.
     This stops and disables `check-runner-<slug>` and `check-picker-<slug>`; it
     removes nothing else.
  2. Delete both registrations:
     `gh api repos/Rue-Asha/<name>/actions/runners --jq '.runners[] | select(.name|startswith("check01-<slug>")) | "\(.id) \(.name)"'`,
     then `gh api -X DELETE repos/Rue-Asha/<name>/actions/runners/<id>` for each id.
  3. On `check01`, for the check instance `rm /etc/systemd/system/check-runner-<slug>.service`,
     `rm /usr/local/lib/check-runner/<slug>-job-started.sh`, then
     `userdel -r check-runner-<slug>`; for the picker instance
     `rm /etc/systemd/system/check-picker-<slug>.service`,
     `rm /usr/local/lib/check-runner/<slug>-picker-job-started.sh`, then
     `userdel -r check-picker-<slug>`.
  4. Remove the repo from the picker App's installation and delete its two
     picker secrets.
  5. Remove the repo from `PICK_REPOS` in `Rue-Asha/ci` `picker.yml`, tag a new
     version there and repin the callers to it.
- **Changes to the role never deploy on merge:** the playbook is outside
  `02_SERVICES`.

## When `check01` is down

If a check runner is offline or busy, the picker already sends the checks to a
hosted runner and nothing needs doing. The switch below is for the one case the
picker cannot cover: `check01` or a repo's picker instance is down, the `pick` job
never starts, and the required checks that wait for it stay pending. That blocks
every merge in every listed repo until each one is switched.

**The switch.** In each repo, add one line, `if: false`, to the `pick` job of
`.github/workflows/ci.yml`:

    pick:
      if: false
      uses: Rue-Asha/ci/.github/workflows/picker.yml@<unchanged SHA> # v1.4.1

A skipped `pick` has no output, so the check jobs (`needs: pick` with
`if: ${{ !cancelled() }}`) take the fallback `"ubuntu-24.04"` and run hosted. The
check names stay the same, so no ruleset changes. Open it as a PR; the PR's own
run already uses the changed file. If a nightly run is wanted while `check01` is
down, add the same line to `pick` in `nightly.yml` (apps only).

**The revert.** Delete the `if: false` line in a second PR once
`gh api repos/Rue-Asha/<name>/actions/runners --jq '.runners[] | select(.name|startswith("check01-")) | "\(.name) \(.status)"'`
shows both `check01-<slug>` and `check01-<slug>-picker` as `online`, then confirm
the next PR's `pick / pick` summary names `check01`.

The repos: `Homelab-Managment`, `Life-Manager`, `Rues-Arcade`,
`Rues-Cooking-Hub`, `Creative-Archive`, `Notes-Archive`. Design-System, `ci` and
`.github` never use the picker and need nothing.
