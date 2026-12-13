#!/usr/bin/env bash
# Installs the toolchain proof.sh needs on a GitHub-hosted runner, from the same
# pins the check_runner role installs on check01: terraform and tflint from
# ci/toolchain.env (checksummed), the Python tools from ci/requirements.txt.
# Everything lands under $RUNNER_TEMP and is put on PATH for later steps.

set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

set -a
. ci/toolchain.env
set +a

root=$RUNNER_TEMP/toolchain
mkdir -p "$root/bin" "$root/dl"

# fetch <url> <sha256> <archive name>: download, verify, unpack into bin/
fetch() {
  local url=$1 sha=$2 file=$root/dl/$3
  curl -fsSL -o "$file" "$url"
  echo "$sha  $file" | sha256sum --check --status || {
    echo "install-toolchain: checksum mismatch for $url" >&2
    exit 1
  }
  unzip -qo "$file" -d "$root/bin"
}

fetch "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" "$TERRAFORM_SHA256" terraform.zip
fetch "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VERSION}/tflint_linux_amd64.zip" "$TFLINT_SHA256" tflint.zip

python3 -m venv "$root/venv"
"$root/venv/bin/pip" install --quiet -r ci/requirements.txt

echo "$root/bin" >>"$GITHUB_PATH"
echo "$root/venv/bin" >>"$GITHUB_PATH"
