verified-at: 9687dc0

## Layer 1 — scripts/proof.sh --all (rc=0, tip 9687dc0)

```
PASS: collection pins
PASS: workflow triggers
PASS: deploy-targets fixtures
PASS: plan-protected fixtures
PASS: workflow-triggers fixtures
PASS: Regression: arcade shares IP with check container
PASS: unique-hosts fixtures
PASS: sqlite-snapshot fixtures
PASS: sqlite-backup fixtures
PASS: tailscale fixtures
PASS: tailnet-services fixtures
PASS: life-manager-proton fixtures
PASS: nginx-reload fixtures
PASS: app-https fixtures
PASS: iac-apply-gate goldens
PASS: check runner role has no deploy credentials
PASS: no Tailscale auth key in the repo
PASS: retired key path
proof: 36 sensor(s), 0 failed
rc=0
```

Note: proof.sh prints one PASS line per fixture script, not per scenario; each unit scenario's `ok: Scenario: <title>` line is swallowed on success. Evidence below = the named check exists in the script and its script's PASS line is green (a failing check sets failed=1).

## Layer 2 — spec coverage

| Scenario | proof | Evidence |
|---|---|---|
| arcade opens over HTTPS after the pilot | manual (live tailnet and browser; ⚠ pilot run with Rue's go) | manual checklist |
| The spike records the five findings | manual (document review before wave 2 is briefed; live evidence) | manual; pilot (spike.md) — document exists in change dir |
| An old client fails before any change | unit | `scripts/tests/tailnet-services.sh` › "Scenario: An old client fails before any change"; `PASS: tailnet-services fixtures` ✓ |
| The pilot override applies only arcade | unit | `scripts/tests/tailnet-services.sh` › "Scenario: The pilot override applies only arcade"; `PASS: tailnet-services fixtures` ✓ |
| The pilot override leaves other declared services untouched | unit | `scripts/tests/tailnet-services.sh` › "Scenario: The pilot override leaves other declared services untouched"; `PASS: tailnet-services fixtures` ✓ |
| An unknown name in the override fails the play | unit | `scripts/tests/tailnet-services.sh` › "Scenario: An unknown name in the override fails the play"; `PASS: tailnet-services fixtures` ✓ |
| No Services on the plan stops the rollout | manual (live tailnet; decided at the pilot) | manual checklist |
| A refused LAN target stops the pilot at the first refusal | manual (live tailnet; decided at the pilot, the orchestrator's pilot log shows one apply attempt) | manual checklist |
| The five services render with their LAN targets | unit | `scripts/tests/tailnet-services.sh` › "Scenario: The five services render with their LAN targets"; `PASS: tailnet-services fixtures` ✓ |
| The role follows the repo's role conventions | unit | `scripts/tests/tailnet-services.sh` › "Scenario: The role follows the repo's role conventions"; `PASS: tailnet-services fixtures` ✓ |
| The services playbook runs only the services role | unit | `scripts/tests/tailnet-services.sh` › "Scenario: The services playbook runs only the services role"; `PASS: tailnet-services fixtures` ✓ |
| The services role never joins or re-authenticates | unit | `scripts/tests/tailnet-services.sh` › "Scenario: The services role never joins or re-authenticates"; `PASS: tailnet-services fixtures` ✓ |
| Services paths select the services playbook | unit | `scripts/tests/deploy-targets.sh` › "Scenario: Services paths select the services playbook"; `PASS: deploy-targets fixtures` ✓ |
| A common change does not deploy tailscale01 | unit | `scripts/tests/deploy-targets.sh` › "Scenario: A common change does not deploy tailscale01"; `PASS: deploy-targets fixtures` ✓ |
| A converged node is not changed | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A converged node is not changed"; `PASS: tailnet-services fixtures` ✓ |
| A differing live config is replaced | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A differing live config is replaced"; `PASS: tailnet-services fixtures` ✓ |
| A service in HTTP mode is switched to HTTPS | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A service in HTTP mode is switched to HTTPS"; `PASS: tailnet-services fixtures` ✓ |
| A service removed from vars is removed live | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A service removed from vars is removed live"; `PASS: tailnet-services fixtures` ✓ |
| tailscaled down fails before any change | unit | `scripts/tests/tailnet-services.sh` › "Scenario: tailscaled down fails before any change"; `PASS: tailnet-services fixtures` ✓ |
| A rejected config fails the play visibly | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A rejected config fails the play visibly"; `PASS: tailnet-services fixtures` ✓ |
| A second deploy run reports no change | manual (post-merge; live node, Done criterion) | manual checklist |
| All configured services present passes the check | unit | `scripts/tests/tailnet-services.sh` › "Scenario: All configured services present passes the check"; `PASS: tailnet-services fixtures` ✓ |
| A service missing after apply fails the play | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A service missing after apply fails the play"; `PASS: tailnet-services fixtures` ✓ |
| Verify fails when a service is not in HTTPS mode | unit | `scripts/tests/tailnet-services.sh` › "Scenario: Verify fails when a service is not in HTTPS mode"; `PASS: tailnet-services fixtures` ✓ |
| Every service's backend answers its health check | unit | `scripts/tests/tailnet-services.sh` › "Scenario: Every service's backend answers its health check"; `PASS: tailnet-services fixtures` ✓ |
| A backend that does not answer /healthz fails the play | unit | `scripts/tests/tailnet-services.sh` › "Scenario: A backend that does not answer /healthz fails the play"; `PASS: tailnet-services fixtures` ✓ |
| The merge's deploy run is green on tailscale01 | manual (post-merge; needs the live runner and node, Done criterion) | manual checklist |
| All five apps open over HTTPS without a warning | manual (post-merge; real devices and browsers, Done criterion) | manual checklist |
| No certificate handling of our own | unit | `scripts/tests/tailnet-services.sh` › "Scenario: No certificate handling of our own"; `PASS: tailnet-services fixtures` ✓ |
| A device without Tailscale DNS does not resolve the names | manual (runbook review at Gate 2 plus one live lookup post-merge) | manual checklist |
| tailscale01 down leaves the LAN fallback working | manual (post-merge; needs the live node) | manual checklist |
| The vhost answers to the ts.net name | unit | `scripts/tests/app-https.sh` › "Scenario: The vhost answers to the ts.net name"; `PASS: app-https fixtures` ✓ |
| Requests via the Service reach the app as https | unit | `scripts/tests/app-https.sh` › "Scenario: Requests via the Service reach the app as https"; `PASS: app-https fixtures` ✓ |
| LAN HTTP requests keep their http origin | unit | `scripts/tests/app-https.sh` › "Scenario: LAN HTTP requests keep their http origin"; `PASS: app-https fixtures` ✓ |
| Saving a form works over HTTPS in every app | manual (post-merge; real browser and live apps, Done criterion) | manual checklist |
| The LAN vhost has no redirect and no HSTS | unit | `scripts/tests/app-https.sh` › "Scenario: The LAN vhost has no redirect and no HSTS"; `PASS: app-https fixtures` ✓ |
| The LAN URLs still open | manual (post-merge; real browser, Done criterion) | manual checklist |
| The runbook covers admin console, pilot and rollout | manual (doc review at Gate 2; prose) | manual checklist |
| The runbook explains the expiry check and client DNS | manual (doc review at Gate 2; prose) | manual checklist |
| The tfvars comment names the services deploy | manual (diff review; a comment, no plan change) | manual checklist |
| AGENTS.md lists the app-https spec | manual (diff review at Gate 2; one line of prose) | manual checklist |
| A merge never runs the operator playbook | unit | `scripts/tests/deploy-targets.sh` › "Scenario: A merge never runs the operator playbook"; `PASS: deploy-targets fixtures` ✓ |
| tailscale01 vars select only the services playbook | unit | `scripts/tests/deploy-targets.sh` › "Scenario: tailscale01 vars select only the services playbook"; `PASS: deploy-targets fixtures` ✓ |
| A created tailscale01 gets only the services playbook | unit | `scripts/tests/deploy-targets.sh` › "Scenario: A created tailscale01 gets only the services playbook"; `PASS: deploy-targets fixtures` ✓ |
| The merge's deploy run touches tailscale01 only for services | manual (post-merge; needs the live runner) | manual checklist |
| Services answer from an off-LAN client | manual (post-merge; real devices on a foreign network, Done criterion) | manual checklist |
| The laptop reaches a guest from a foreign network | manual (post-merge; real device on a foreign network, Done criterion) | manual checklist |
| A stopped router only cuts off-LAN access | manual (post-merge; needs the live node, checked together with the laptop Done criterion) | manual checklist |
| Pi-hole answers queries arriving from the router | manual (post-merge; `dig @192.168.0.225 example.org` from the phone or laptop off-LAN) | manual checklist |
| The router keeps accept-dns off with Services published | manual (diff review; the existing tailscale fixtures still pass) | manual checklist |
| No stale reference remains | manual (doc review at Gate 2; the reviewer runs the rg line) | manual checklist |
| Rollout and rebuild flows are described | manual (doc review at Gate 2; prose) | manual checklist |
| Other docs point to the operator playbook | manual (doc review at Gate 2; prose) | manual checklist |
| The post-merge runbook lists every live step | manual (doc review at Gate 2; prose) | manual checklist |
| The router doc links the HTTPS runbook | manual (doc review at Gate 2; prose) | manual checklist |

All 29 unit scenarios have a named check (each `ok: Scenario: <title>` seen in a direct run of tailnet-services.sh, app-https.sh, deploy-targets.sh, all rc=0); 0 gaps.

## Manual checklist

Post-merge (design.md):
- [ ] ⚠ Merge to `main`: `deploy.yml` selects `tailnet-services.yml` and the 5 app playbooks; all green; `tailnet-services.yml` verify task passed on `tailscale01`.
- [ ] Phone and laptop (Tailscale DNS on): all 5 `https://<name>.<tailnet>.ts.net` open without a certificate warning, issuer Let's Encrypt.
- [ ] A form save works in each of the 5 apps over HTTPS; one over `http://<LAN IP>` too.
- [ ] `http://<LAN IP>` of each app opens from the LAN, no redirect.
- [ ] Rerun `tailnet-services.yml` (workstation or `workflow_dispatch` with playbook `tailnet-services`): `changed=0` for `tailscale01`.
- [ ] Expiry check from a tailnet device per the runbook shows a date ~90 days out.
- [ ] (optional) `tailscale01` stopped: HTTPS names fail, LAN HTTP works; started again.

Other manual scenarios (Gate 2 doc/diff review, no live step): stale-reference rg line, rollout/rebuild flows, other docs point to operator playbook, post-merge runbook, router doc links HTTPS runbook, runbook covers console/pilot/rollout, expiry check and client DNS, tfvars comment, AGENTS.md lists app-https spec, accept-dns stays off, spike records five findings, no-Services-plan and refused-LAN-target (pilot decisions).

Live post-merge only: off-LAN phone opens 4 URLs, laptop reaches guest with accept-routes, stopped router cuts only off-LAN, Pi-hole answers via router (`dig @192.168.0.225 example.org`), merge deploy touches tailscale01 only for services, DNS-off device does not resolve ts.net names (one live lookup).

## Diffstat vs origin/main
```
 39 files changed, 2321 insertions(+), 19 deletions(-)
```

Screenshots: none

## Review

Fresh-context review (round 1, full diff against origin/main) and scoped review (round 2, fix commits 509d697..ea05ac1). Weakened tests: none in either round.

| Finding | Resolution |
|---|---|
| R1 spec/correctness: `tailscale_services_only` cleared declared services outside the selection; a typo (`["arcde"]`) cleared all five with a green play | Fixed a30903f: only live services absent from the declared vars are cleared; an undeclared name fails preflight before any serve call. Scenarios "The pilot override leaves other declared services untouched", "An unknown name in the override fails the play" added. Live check on tailscale01: `["arcade"]` → changed=0, `["arcde"]` → fails naming `arcde` |
| R2a weak test: "Verify fails when a service is not in HTTPS mode" failed in apply, never reached verify | Fixed 9c30ce1: stub `apply_http` leaves HTTP mode after a successful apply; mutation (HTTPS check removed) → red |
| R2b weak tests: five-services and pilot scenarios ran on 127.0.0.x with a port override | Fixed 04d5c8e: real tfvars IPs, default port 80, literal `http://192.168.0.227:80`; mutations (port 8080, wrong host lookup) → red |
| R2c weak test: https scenario didn't evaluate the map or pin `Host` | Fixed 406701e: map evaluated for 192.168.0.230 vs LAN peer, `proxy_set_header Host $host` pinned; mutations → red |
| R3 spec: spike.md lacked the LAN POST result | Recorded 509d697 (LAN same-origin 405, cross-origin 403); HTTPS POST against the app stays on the post-merge checklist |
| K1 (orchestrator) stale `set-config`/`get-config` mechanism text | Fixed ea05ac1 in playbook header, role README, runbook, tasks.md, scope.md; spike.md kept as the pilot record |
| Round 2 weak test: `a grep -A3 … \| grep -q` assertion lost its exit status in a subshell | Fixed bbf11dd: `task_has` helper, all four such pipes replaced; window widened to -A12 (the assertion had only passed by losing its status); mutation → red |
| Round 2 spec mismatch: verify requirement said "no other service is present", contradicting the override scenario | Fixed 9687dc0: requirement and design D1 reworded |

Open: none. Round 3 verification at 9687dc0: proof 36/0, 29 unit ✓, 0 gaps.
