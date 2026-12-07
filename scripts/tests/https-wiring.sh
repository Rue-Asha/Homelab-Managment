#!/usr/bin/env bash
# Tests for the HTTPS wiring of the 5 app hosts and its runbook, run by proof.sh.

set -uo pipefail

cd "$(git rev-parse --show-toplevel)" || exit 1

root=$PWD
dir=$(mktemp -d)
trap 'command rm -rf "$dir"' EXIT
export ANSIBLE_CONFIG=$root/ansible/ansible.cfg

failed=0

check() {
  local name=$1
  shift
  if "$@" >"$dir/out" 2>&1; then
    echo "ok: Scenario: $name"
  else
    echo "FAIL: Scenario: $name (exit $?)"
    sed 's/^/  /' "$dir/out"
    failed=1
  fi
}

# host:app:role var prefix:playbook
apps=(
  "life-manager01:life:life_manager:life-manager"
  "rues-arcade01:arcade:rues_arcade:rues-arcade"
  "rues-cooking-hub01:cooking:rues_cooking_hub:rues-cooking-hub"
  "creative-archive01:creative:creative_archive:creative-archive"
  "notes-archive01:notes:notes_archive:notes-archive"
)

hv() { echo "ansible/inventory/host_vars/$1/vars.yml"; }

t_names() {
  local a host app rest
  for a in "${apps[@]}"; do
    IFS=: read -r host app rest <<<"$a"
    grep -qx "nginx_server_name: $app.rue-asha.dedyn.io" "$(hv "$host")" || { echo "$host: nginx_server_name is not $app.rue-asha.dedyn.io"; return 1; }
    ! grep -q 'nginx_server_aliases' "$(hv "$host")" || { echo "$host: still sets nginx_server_aliases"; return 1; }
  done
  ! grep -rn 'home\.arpa' ansible || { echo "home.arpa left under ansible/"; return 1; }
}

t_smoke() {
  local a host app prefix pb vars
  for a in "${apps[@]}"; do
    IFS=: read -r host app prefix pb <<<"$a"
    vars=$(hv "$host")
    grep -q "^${prefix}_smoke_headers:" "$vars" && grep -qx '  Host: "{{ nginx_server_name }}"' "$vars" || { echo "$host: smoke Host header does not follow nginx_server_name"; return 1; }
    grep -qx '  healthz_url: http://127.0.0.1/healthz' "$vars" || { echo "$host: healthz_url changed"; return 1; }
    ansible localhost -c local -m ansible.builtin.template \
      -a "src=$root/ansible/roles/nginx/templates/reverse_proxy.conf.j2 dest=$dir/$host.conf" \
      -e "@$root/ansible/roles/nginx/defaults/main.yml" -e "@$root/$vars" \
      -e "${prefix}_port=3000" >"$dir/render.log" 2>&1 || { cat "$dir/render.log"; return 1; }
    python3 - "$dir/$host.conf" "$app" <<'PY' || { echo "$host: bad rendered vhost"; return 1; }
import re, sys
text = open(sys.argv[1]).read()
name = sys.argv[2] + ".rue-asha.dedyn.io"
s80 = None
for m in re.finditer(r"^server \{\n(.*?)^\}", text, re.S | re.M):
    if re.search(r"^    listen 80\b", m.group(1), re.M):
        s80 = m.group(1)
if s80 is None: sys.exit(":80 server missing")
hz = re.search(r"^    location = /healthz \{\n(.*?)^    \}", s80, re.S | re.M)
if not hz: sys.exit("no location = /healthz on :80")
if "proxy_pass http://127.0.0.1:3000;" not in hz.group(1): sys.exit("/healthz does not proxy")
if "return 301" in hz.group(1): sys.exit("/healthz redirects")
if "return 301 https://%s$request_uri;" % name not in s80: sys.exit("no redirect to " + name)
PY
  done
}

t_order() {
  python3 - "${apps[@]}" <<'PY'
import sys, yaml
for a in sys.argv[1:]:
    pb = a.split(":")[3]
    roles = yaml.safe_load(open("ansible/playbooks/02_SERVICES/%s.yml" % pb))[0]["roles"]
    names = [r if isinstance(r, str) else r["role"] for r in roles]
    for n in ("nodejs", "acme_cert", "nginx"):
        if n not in names: sys.exit("%s: role %s missing" % (pb, n))
    if not names.index("nodejs") < names.index("acme_cert") < names.index("nginx"):
        sys.exit("%s: acme_cert is not between nodejs and nginx" % pb)
    r = roles[names.index("acme_cert")]
    if r.get("when") != "nginx_tls_enabled | default(false) | bool":
        sys.exit("%s: acme_cert is not gated on nginx_tls_enabled" % pb)
PY
}

t_optin() {
  local a host rest
  for a in "${apps[@]}"; do
    IFS=: read -r host rest <<<"$a"
    grep -qx 'nginx_tls_enabled: true' "$(hv "$host")" || { echo "$host: nginx_tls_enabled is not true"; return 1; }
  done
  grep -qx 'nginx_tls_enabled: false' ansible/roles/nginx/defaults/main.yml
}

doc=docs/https-certs.md

t_runbook() {
  [ -f "$doc" ] || { echo "$doc missing"; return 1; }
  local h
  for h in 'deSEC' 'Vault' 'Router DHCP' 'Tailscale Split DNS' 'Staging' 'Renewal' 'Rollback' 'After merge'; do
    grep -qiE "^#+ .*$h" "$doc" || { echo "no section for: $h"; return 1; }
  done
  grep -qE '^#+ .*Before merge' "$doc" || { echo "no Before merge block"; return 1; }
  local b
  b=$(sed -n '/^#\+ .*Before merge/,/^#\+ [^B]/p' "$doc")
  for h in 'deSEC' 'vault' 'Pi-hole'; do
    grep -qi "$h" <<<"$b" || { echo "Before merge block does not mark: $h"; return 1; }
  done
  for h in 'acme_cert_desec_token' 'nginx_tls_enabled: false' 'systemctl list-timers certbot.timer' 'certbot renew --dry-run' 'journalctl' 'acme-staging-v02' 'group_vars/proxmox_guest/vault.yml'; do
    grep -qF -- "$h" "$doc" || { echo "runbook lacks: $h"; return 1; }
  done
  local s p
  s=$(grep -n 'acme-staging-v02' "$doc" | head -1 | cut -d: -f1)
  p=$(grep -n 'acme-v02.api' "$doc" | head -1 | cut -d: -f1)
  [ -z "$p" ] || [ "$s" -lt "$p" ] || { echo "staging does not come before prod"; return 1; }
}

t_warning() {
  local w d
  w=$(grep -nE 'dns\.hosts' "$doc" | grep -iE 'replac|hand' | head -1 | cut -d: -f1)
  [ -n "$w" ] || { echo "no dns.hosts hand-made records warning"; return 1; }
  grep -qiE 'inventory' <<<"$(sed -n "${w},$((w+6))p" "$doc")" || { echo "warning does not mention the inventory-derived list"; return 1; }
  d=$(grep -nE '^#+ .*(Staging|Deploy|Roll ?out)' "$doc" | head -1 | cut -d: -f1)
  [ -n "$d" ] && [ "$w" -lt "$d" ] || { echo "warning is not before the first deploy step"; return 1; }
}

t_links() {
  local f
  for f in ansible/roles/nginx/README.md docs/pihole.md docs/tailscale-subnet-router.md; do
    grep -q 'https-certs.md' "$f" || { echo "$f does not link https-certs.md"; return 1; }
  done
  for f in nginx_tls_enabled nginx_tls_certificate nginx_tls_certificate_key nginx_tls_min_validity_seconds; do
    grep -q "$f" ansible/roles/nginx/README.md || { echo "nginx README lacks $f"; return 1; }
  done
}

check "App hosts carry their dedyn.io name" t_names
check "Smoke Host header follows the new name" t_smoke
check "Cert role runs before nginx" t_order
check "The 5 app hosts opt in" t_optin
check "Runbook covers every step" t_runbook
check "Runbook warns that dns.hosts replaces hand-made records" t_warning
check "Related docs link the runbook" t_links

exit "$failed"
