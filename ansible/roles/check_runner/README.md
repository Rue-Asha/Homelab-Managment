# check_runner

The shared check host: self-hosted GitHub Actions runners that run each listed
repo's PR checks (`scripts/proof.sh --all` here). It holds nothing and reaches
nothing in the homelab; it is the PR-facing counterpart to `github_runner`.

- **Instances:** two per entry in `check_runner_repos`, each under its own user
  (home `0700`, no sudo) and systemd unit with `NoNewPrivileges`, so a job can
  neither become root and change the egress firewall nor read another
  instance's runner. A `check` instance (`check-runner-<slug>`, runner
  `check01-<slug>`, label `homelab-check`, own `PORT`) runs the PR checks; a
  `picker` instance (`check-picker-<slug>`, runner `check01-<slug>-picker`,
  label `homelab-picker`, no `PORT`) only runs the runner-picker workflow. No
  instance carries both labels. Two entries that resolve to the same user, unit,
  runner name or hook (`x` and `x-picker`, or names differing only in case)
  fail the play before anything changes.
- **Runner:** the pinned `check_runner_version`, checksum-verified, registered
  with `--disableupdate` as a repository runner.
  Persistent, not ephemeral: an ephemeral runner needs a registration
  credential on the box. Tokens are minted by `gh` on the controller and
  never stored; the play first asserts each repo's fork-PR approval policy.
- **Toolchain:** Terraform and tflint in `/usr/local/bin`, versions and
  checksums read from `ci/toolchain.env` (the file the hosted `proof` job
  installs from), ansible-core,
  ansible-lint and checkov in a root-owned venv built from `ci/requirements.txt`
  and first on the job `PATH`. A job can run them, not replace them.
  The apt list `check_runner_browser_packages` covers headless Chromium.
- **Workspace:** a root-owned job-started hook per instance empties the
  checkout directory before every job.
- **Credentials:** none. No deploy key, vault password, PVE token or secret.
  The role does not reference any of those variables.
- **Network:** the `egress_firewall` role with no SSH or API targets (see
  `group_vars/check_runner`): DNS and TCP 80/443 to non-private addresses.

## Usage

Via `playbooks/01_BASE_CONFIGURATION/check_runner.yml`, by hand only. See
`docs/check-runner.md`.

## Variables

| Variable | Default | Purpose |
|---|---|---|
| `check_runner_repos` | `[]` | `{repo: owner/name}` entries, two runner instances each (check and picker) |
| `check_runner_labels` | `[homelab-check]` | Labels of the check instances, on top of the default `self-hosted` ones |
| `check_runner_picker_labels` | `[homelab-picker]` | Labels of the picker instances |
| `check_runner_version` / `_sha256` | `2.337.0` / pinned | Runner release and its checksum |
| `check_runner_toolchain_file` | `ci/toolchain.env` | Properties file holding the Terraform and tflint pins |
| `check_runner_terraform_version` / `_sha256` | from `TERRAFORM_VERSION` / `_SHA256` | Terraform release |
| `check_runner_tflint_version` / `_sha256` | from `TFLINT_VERSION` / `_SHA256` | tflint release |
| `check_runner_python_requirements` | from `ci/requirements.txt` | pip requirements for the venv |
| `check_runner_browser_packages` | Debian 13 Chromium libraries | apt packages so jobs never need `--with-deps` |
| `check_runner_port_base` | `4173` | First `PORT` handed to jobs; check instance N gets base+N so concurrent e2e runs don't collide |
