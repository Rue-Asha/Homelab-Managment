verified-at: 6c658a0

## Layer 1 (scripts/proof.sh --all, green)

```
PASS: nginx-tls fixtures
PASS: pihole-dns-hosts fixtures
PASS: https-wiring fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 37 sensor(s), 0 failed
```

The four test scripts were also run directly (`ANSIBLE_CONFIG=ansible/ansible.cfg`), all rc 0, 31 `ok: Scenario:` lines (30 spec scenarios plus a second live-paths variant of the TLS vhost scenario).

## Layer 2: coverage

All 30 unit scenarios (re-verified at 6c658a0 after the test-strengthening commits) appear as `ok: Scenario: <title>` in the captured output of their script (acme-cert.sh, nginx-tls.sh, https-wiring.sh, pihole-dns-hosts.sh as named in each proof line). 7 scenarios are manual. No gaps.

| Scenario | proof | Evidence |
|---|---|---|
| Client comes from apt only | unit | acme-cert.sh ✓ |
| Default invocation issues against production | unit | acme-cert.sh ✓ |
| Token never reaches the log | unit | acme-cert.sh ✓ |
| Valid cert is not re-issued | unit | acme-cert.sh ✓ |
| Propagation delay is waited out | unit | acme-cert.sh ✓ |
| Missing token fails clearly and leaves nginx on HTTP | unit | acme-cert.sh ✓ |
| Staging directory for a trial, switch re-issues | unit | acme-cert.sh ✓ |
| Timer enabled and nginx reloaded only on success | unit | acme-cert.sh ✓ |
| IP-only access redirects to the https name | unit | nginx-tls.sh ✓ |
| TLS vhost renders with the cert and modern protocols | unit | nginx-tls.sh ✓ |
| nginx -t failure stops the reload | unit | nginx-tls.sh ✓ |
| Stock default site removed with TLS on | unit | nginx-tls.sh ✓ |
| /healthz on :80 is not redirected | unit | nginx-tls.sh ✓ |
| Unknown Host on :80 redirects to the host's name | unit | nginx-tls.sh ✓ |
| No HSTS | unit | nginx-tls.sh ✓ |
| Expiry check runs with 14 days | unit | nginx-tls.sh ✓ |
| Cert expiring soon or missing fails the check | unit | nginx-tls.sh ✓ |
| TLS off renders today's config | unit | nginx-tls.sh ✓ |
| App hosts carry their dedyn.io name | unit | https-wiring.sh ✓ |
| Smoke Host header follows the new name | unit | https-wiring.sh ✓ |
| Cert role runs before nginx | unit | https-wiring.sh ✓ |
| The 5 app hosts opt in | unit | https-wiring.sh ✓ |
| Runbook covers every step | unit | https-wiring.sh ✓ |
| Runbook warns that dns.hosts replaces hand-made records | unit | https-wiring.sh ✓ |
| Related docs link the runbook | unit | https-wiring.sh ✓ |
| All 5 app names resolve to their LAN IPs | unit | pihole-dns-hosts.sh ✓ |
| Converged Pi-hole is not touched again | unit | pihole-dns-hosts.sh ✓ |
| A changed record is set | unit | pihole-dns-hosts.sh ✓ |
| Default invocation keeps dns.hosts empty | unit | pihole-dns-hosts.sh ✓ |
| pihole doc names the records | unit | pihole-dns-hosts.sh ✓ |
| Invalid token fails before nginx changes | manual (post-merge, live deSEC API) | checklist |
| Challenge records are cleaned up | manual (post-merge, live deSEC zone) | checklist |
| Site opens over https without a warning | manual (post-merge, browser) | checklist |
| Timer present and dry-run renewal succeeds | manual (post-merge, live host) | checklist |
| Failed renewal keeps the old cert | manual (post-merge, live services) | checklist |
| Deploy verify is green on the live hosts | manual (post-merge, deploy log) | checklist |
| Names resolve on the live Pi-hole | manual (post-merge, live Pi-hole) | checklist |

## Manual checklist

No `run:` command exists (static IaC repo, no app to launch); steps are from docs/https-certs.md.

Before merge (Rue):
- [ ] deSEC account, domain rue-asha.dedyn.io, API token (restricted to _acme-challenge TXT if policy allows).
- [ ] Token vaulted as `acme_cert_desec_token` in group_vars/proxmox_guest/vault.yml, committed to the branch.
- [ ] Router DHCP DNS and Tailscale Split DNS point at Pi-hole (192.168.0.225), or accept names not resolving yet.

After merge:
- [ ] Deploy workflow log: expiry check green on all 5 app runs.
- [ ] https://life.rue-asha.dedyn.io (and 4 others) open without warning on LAN and Tailscale, issuer Let's Encrypt, a Life-Manager form action works.
- [ ] `dig +short life.rue-asha.dedyn.io @192.168.0.225` (and 4 others) returns the LAN IP.
- [ ] `http://192.168.0.223/` answers 301 to the https name.
- [ ] `systemctl list-timers certbot.timer` and `certbot renew --dry-run` on each app LXC.
- [ ] No `_acme-challenge` TXT left in the deSEC zone.
- [ ] Invalid token (optional): nginx keeps serving the previous config; failed renewal: old cert kept, `journalctl -u certbot` shows failure.

## Diffstat

```
 scripts/tests/acme-cert.sh                         | 360 +++++++++++++++++++++
 scripts/tests/nginx-tls.sh                         | 217 +++++++++++++
 .../changes/https-certs/specs/app-https/spec.md    | 183 +++++++++++
 scripts/tests/https-wiring.sh                      | 153 +++++++++
 docs/https-certs.md                                | 134 ++++++++
...
 61 files changed, 2110 insertions(+), 14 deletions(-)
```

No screenshots (no UI).

## Review

Fresh-context review (round 1, tip aaa4c9e): no weakened tests, no spec mismatches, no correctness bugs. Three minor weak-test findings, all fixed in tests only (code was correct), each shown red under a temporary break:

| Finding | Resolution |
|---|---|
| "Staging directory for a trial, switch re-issues" injected `acme_cert_current_server` instead of parsing the renewal conf | `acme-cert.sh` now evaluates the real `set_fact` expression from `certificate.yml` against a staging renewal conf and the no-lineage case (4b3858f) |
| "TLS vhost renders with the cert and modern protocols" never used the role-default cert paths | `nginx-tls.sh` adds a render without the path overrides, asserting the live fullchain/privkey paths, byte-equal to the unchanged `tls.conf` golden (4b2d878) |
| "Missing token fails clearly and leaves nginx on HTTP" checked only the role half | scenario now also checks `acme_cert` runs before `nginx` in every playbook using it (6c658a0) |

Round 2 re-verified tip 6c658a0 (c4754ee): proof green (37 sensors), 30/30 unit scenarios plus one extra live-paths variant, 7 manual, no gaps.
