verified-at: d24d47c

## Layer 1
`scripts/proof.sh --all` green (proof prints sensor-level PASS lines only; scenario evidence below is from running `scripts/tests/app-https.sh` and `scripts/tests/tailnet-services.sh` directly, both rc=0).

```
PASS: app-https fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 36 sensor(s), 0 failed
```

## Coverage
| Scenario | proof | Evidence |
|---|---|---|
| The LAN vhost has no redirect and no HSTS | unit | app-https.sh "Scenario: ..." ok |
| Tailscale01 and loopback are allowed | unit | app-https.sh ok |
| Other LAN peers get 403 | unit | app-https.sh ok |
| A foreign Host header does not bypass the deny | unit | app-https.sh ok |
| The allow list is the trusted-proxy list | unit | app-https.sh ok |
| An empty list allows only loopback | unit | app-https.sh ok |
| A host without the switch renders an open vhost | unit | app-https.sh ok |
| The LAN URLs answer 403 | manual (post-merge, live) | checklist |
| The deploy's smoke checks still pass | manual (post-merge, live) | checklist |
| All five apps open over HTTPS without a warning | manual | checklist |
| No certificate handling of our own | unit | tailnet-services.sh ok |
| A device without Tailscale DNS does not resolve the names | manual | checklist |
| tailscale01 down leaves the apps unreachable except via SSH | manual | checklist |
| The vhost answers to the ts.net name | unit | app-https.sh ok |
| Requests via the Service reach the app as https | unit | app-https.sh ok |
| Other peers cannot set the scheme | unit | app-https.sh ok |
| Saving a form works over HTTPS in every app | manual | checklist |
| The docs describe the lockdown and break-glass | manual (doc review, prose) | checklist |

## Manual checklist
- From the workstation on the LAN, `curl -i http://<LAN IP>/` and `/healthz` for each of the 5 apps, plus once with a foreign Host header: expect 403.
- After merge deploy: deploy.yml green (loopback smoke checks, tailnet-services verify).
- Phone and laptop with Tailscale DNS on open the 5 https URLs: no warning, Let's Encrypt cert.
- Laptop with `--accept-dns=false`: `arcade.<tailnet>.ts.net` does not resolve; runbook says to enable Tailscale DNS.
- Stop tailscale01 briefly: HTTPS names stop, LAN IP gives 403, SSH works.
- Submit a form in each app over HTTPS: saves, no 403.
- Read docs/tailscale-https.md and ansible/roles/nginx/README.md: no "fallback"/home.arpa, switch and allow rule named, break-glass (SSH, subnet-route HTTP) listed.

## Diffstat
16 files changed, 477 insertions(+), 38 deletions(-) (main...flow/lan-http-lockdown)

## Screenshots
none

## Review

Fresh-context reviewer (round 1): no findings.

- Builder-noted: "A foreign Host header does not bypass the deny" stays green with `deny all;` mutated out. Not a finding: the scenario's THEN is one server block, no `default_server` and `nginx_remove_default_site`, which the test pins; the deny line is pinned by "Other LAN peers get 403", "The allow list is the trusted-proxy list" and "An empty list allows only loopback", all three red under the mutation.
- Reviewer note: the test reads `nginx_remove_default_site` from host_vars and does not exercise the removal task (`configure.yml`); the scenario asks for the var, so accepted as is.
