## MODIFIED Requirements

### Requirement: The check runner holds no credentials

`check01` SHALL hold no deploy key, vault password, Terraform environment file,
PVE token, GitHub token or registration token other than the credential each
runner instance's agent keeps for itself. No key on `check01` SHALL be
authorised on any other host. The role SHALL NOT reference the variables or
files `github_runner` uses for those credentials. The `gh` login used to mint
registration tokens SHALL stay on the workstation. The one exception is the
runner-picker App key: it SHALL reach `check01` only as a secret of a running
`pick` job on a `homelab-picker` instance, SHALL never be written to disk by the
job or the role, and the App SHALL hold Administration: read and Actions: read
and nothing else (accepted, R3; the installation token a `pick` job mints covers
the six runner repos and is read-only).

#### Scenario: The runner is inspected
- **WHEN** every instance user's home and `/etc` on `check01` are searched for private keys, `*.env` files and `gh` configuration other than the runner agents' own files
- **THEN** none are found, also after a `pick` job has run
- **proof:** manual (inspects the live runner)

#### Scenario: The role is searched for deploy credentials
- **WHEN** `ansible/roles/check_runner` is searched for `deploy_ed25519`, `vault_pass`, `terraform.env` and `RUNNER_PICKER_APP`
- **THEN** no match is found
- **proof:** unit ("Scenario: check runner role has no deploy credentials" in `scripts/proof.sh`)
