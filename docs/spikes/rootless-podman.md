# Spike: rootless Podman container jobs on check01

Change `ci-overhaul`, scope S14, tasks 1.1 to 1.5. Question: can a
`check-runner-<slug>` user run a GitHub Actions `container:` job with rootless
Podman behind a per-user docker-compatible socket in the unprivileged LXC
`check01`, with no root, no sudo, no docker group, and the egress firewall
still enforced for traffic from the container?

Only the instance `check-runner-notes-archive` was touched. Every command ran
from the Homelab worktree as an ad-hoc call:

    ANSIBLE_CONFIG=$PWD/ansible/ansible.cfg ansible check01 \
      -i <primary checkout>/ansible/inventory/00-terraform.yml -b -m ansible.builtin.shell -a '<cmd>'

Below, `$A` stands for that prefix.

## Baseline (2026-12-13, before any change)

Read-only, so the revert has a target.

- Debian 13 (trixie), kernel `6.17.2-1-pve`, unprivileged LXC: `/proc/self/uid_map`
  is `0 100000 65536`, so only uids 0 to 65535 exist inside the container.
- `check-runner-notes-archive` is uid/gid 1006, groups only its own.
- `/etc/subuid` and `/etc/subgid` already have a line per user, written by
  `useradd` from `login.defs`, e.g. `check-runner-notes-archive:493216:65536`.
  Every one of those ranges lies above 65535, so none maps to a real uid in this
  container.
- `/var/lib/systemd/linger` is empty.
- Runner `.env`: `LANG=C.UTF-8`, `ACTIONS_RUNNER_HOOK_JOB_STARTED=…/notes-archive-job-started.sh`, `PORT=4178`.
- Unit `check-runner-notes-archive.service` as the role renders it, `NoNewPrivileges=true`, active.
- No `podman`, `uidmap`, `passt`, `slirp4netns`, `docker.io`, `docker-cli`,
  `podman-docker`, `fuse-overlayfs`, `crun` installed.
- No `/dev/fuse`, no `/dev/net/tun` (the LXC has neither passthrough; `nesting` is on).
- nftables `inet egress_firewall` output chain, policy drop: lo, established,
  DNS, TCP 80/443 to non-private addresses.
- No `docker` group; `/etc/sudoers.d` holds `README` and `ansible` (the bootstrap user), nothing for an instance user.
- GitHub: `check01-notes-archive` online, idle; no Notes-Archive run in progress or queued.

## Log

### 1.1 Ad-hoc setup

1. Packages (`apt-get autoremove -s` removed nothing before the install, so a
   purge of exactly this list is a clean revert):

       $A 'DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends podman uidmap passt docker-cli'

   rc 0. Newly installed (25): `conmon crun dirmngr docker-cli gnupg gnupg-l10n
   golang-github-containers-common golang-github-containers-image gpg gpg-agent
   gpgconf gpgsm libassuan9 libgcrypt20 libgpg-error0 libgpgme11t64 libksba8
   libnpth0t64 libsubid5 libyajl2 netavark passt pinentry-curses podman uidmap`.
   podman 5.4.2, docker CLI 26.1.5. `uidmap` brings setuid-root
   `/usr/bin/newuidmap` and `/usr/bin/newgidmap`; the runner unit's
   `NoNewPrivileges=true` keeps a job from using them directly, which is why
   the design has the user's own systemd manager run the Podman socket.

   From here on the commands ran as small shell scripts through
   `ansible check01 -b -m ansible.builtin.script -a <file>` (an inline `-a`
   with `{{ }}` trips Ansible's templating); the lines quoted are the scripts'
   commands. `asu` means `runuser -u check-runner-notes-archive -- env XDG_RUNTIME_DIR=/run/user/1006`.

2. Linger and the user socket:

       loginctl enable-linger check-runner-notes-archive
       systemctl --user -M check-runner-notes-archive@ enable --now podman.socket

   `user@1006.service` active, `podman.socket` active, socket
   `/run/user/1006/podman/podman.sock` (`srw-rw----`, owned by the instance
   user). Enabling writes the symlink
   `~check-runner-notes-archive/.config/systemd/user/sockets.target.wants/podman.socket`.

3. First try with the `useradd` range: `asu podman unshare cat /proc/self/uid_map`
   fails with `newuidmap 565801 0 1006 1 1 493216 65536: write to uid_map failed:
   Operation not permitted`. Expected: 493216 is not a uid in this LXC (it only
   owns 0 to 65535 of the node's range).

4. subuid/subgid inside the LXC's range. `usermod --del-subuids … --add-subuids …`
   refuses while the runner runs (`user … is currently used by process 565735`),
   so the one line was edited after backing up both files:

       cp -p /etc/subuid /root/spike-subuid.orig; cp -p /etc/subgid /root/spike-subgid.orig
       sed -i 's/^check-runner-notes-archive:493216:65536$/check-runner-notes-archive:53248:4096/' /etc/subuid /etc/subgid
       asu podman system migrate

   `podman unshare cat /proc/self/uid_map` now reads `0 1006 1` / `1 53248 4096`.
   `podman info`: network backend `netavark`, rootless network command `pasta`,
   storage driver `overlay` (native, no fuse-overlayfs), runtime `crun`, cgroup
   manager `systemd`, cgroups v2. 4096 was picked so six check instances fit
   below 65534 (e.g. 32768 + n·4096); a full 65536 range per user is impossible
   in this LXC.

5. Runner environment and restart. `gh run list -R Rue-Asha/Notes-Archive
   --status in_progress` and `--status queued` were empty, the runner idle.

       cp -p ~check-runner-notes-archive/actions-runner/.env /root/spike-env.orig
       echo 'DOCKER_HOST=unix:///run/user/1006/podman/podman.sock' >> ~check-runner-notes-archive/actions-runner/.env
       systemctl restart check-runner-notes-archive

   Active again at 00:06:42 CET, main PID `Uid 1006`, `NoNewPrivs: 1`;
   `check01-notes-archive` online on GitHub. (A verification script hung in
   `less`: `systemctl show` pages when the `script` module gives it a tty. Use
   `SYSTEMD_PAGER=cat`.)

### 1.2 The container as the instance user

The image pull, through the socket, under `NoNewPrivileges`:

    systemd-run --uid=check-runner-notes-archive --gid=check-runner-notes-archive -p NoNewPrivileges=yes \
      --wait --pipe --quiet -E DOCKER_HOST=unix:///run/user/1006/podman/podman.sock \
      -E HOME=/home/check-runner-notes-archive docker pull -q mcr.microsoft.com/playwright:v1.64.1-noble

rc 0 with the 4096-id range (the image owns no file above it); the root
filesystem went from 13 to 16 GB used of 32.

Then the same `systemd-run` prefix with
`docker run --rm --ipc=host --init [--network host] mcr.microsoft.com/playwright:v1.64.1-noble sh -c '<steps>'`,
steps `node -v; id; curl -k --max-time 5 https://192.168.0.22:8006; curl -fsS https://github.com; sleep 12`,
and `ps -eo user,uid,pid,cmd --forest` on the host while it slept:

- `--init` first failed: `lookup init binary: exec: "catatonit": executable file
  not found`. `catatonit` is only a Recommends of `podman`, so it was added:
  `apt-get install -y --no-install-recommends catatonit` (26th package).
- The default network fails. Through the socket the CLI only says `unable to
  upgrade to tcp, received 500`; `podman run` directly as the user shows the
  cause: `pasta failed with exit code 1: Failed to open() /dev/net/tun: No such
  file or directory`. A user-defined network (`podman network create`, what the
  runner does for every `container:` job) fails the same way; `--network
  slirp4netns` would need the same `/dev/net/tun` (and the package);
  `--network none` works.
- `--network host` works. `node -v` = `v26.13.0` (not 24 as the ci-fleet
  spec assumes), `id` = `uid=0(root)` inside, LAN curl `rc=28` (connection
  timed out after 5 s), github.com `200`. On the host every process of the
  container (`conmon`, `/run/podman-init`, `sh`, `sleep`) and the `docker`
  client run as `check-runner-notes-archive` (uid 1006); only the
  `systemd-run` wrapper started by the spike itself is root. Container uid 0
  is host uid 1006, container uids 1 to 4096 are host 53248 to 57343.
- Runner unit after the change: main PID `Uid 1006`, `NoNewPrivs: 1`; no
  `docker` group exists; `/etc/sudoers.d` unchanged (`README`, `ansible`).
- Escalation, as the instance user under `systemd-run … -p NoNewPrivileges=yes`:
  `sudo -n true` exits 1 (`The "no new privileges" flag is set`); without NNP
  (`runuser`) it exits 1 (`a password is required`). `id` shows only group 1006.

### 1.3 A real `container:` job

Throwaway `.github/workflows/spike-podman.yml` on branch `spike/rootless-podman`
of a scratch clone of Notes-Archive (`origin/main` 59464a2), pushed, draft PR
https://github.com/Rue-Asha/Notes-Archive/pull/15. Two jobs on
`[self-hosted, homelab-check]`, image `mcr.microsoft.com/playwright:v1.64.1-noble`,
steps `node -v`, `npx --yes playwright@1.64.1 --version`, `! curl -k --max-time 5
https://192.168.0.22:8006`, `curl -fsS https://github.com`, `id`:

- `container` with `options: --ipc=host --init` (the planned shape);
- `container-host-network` with `options: --ipc=host --init --network host`
  (after `container`, `if: !cancelled()`), to see whether the runner tolerates
  host networking, the one mode that works without `/dev/net/tun`.

Run https://github.com/Rue-Asha/Notes-Archive/actions/runs/49038897403:
failure in both jobs, in "Initialize containers", before any step ran.

- `container` (job 150840293759): `docker version` (API 1.41 both sides),
  `docker network create … github_network_…` and `docker pull` succeed; the
  runner's `docker create` always adds `-v "/var/run/docker.sock":"/var/run/docker.sock"`,
  and Podman, finding no such path on the host, answers `making volume
  mountpoint for volume /var/run/docker.sock: mkdir /var/run/docker.sock:
  permission denied`. Past that it would still hit the network: the job
  container is attached to the runner's user-defined network, which 1.2 showed
  fails on `/dev/net/tun`.
- `container-host-network` (job 150840354631): the runner always passes its own
  `--network github_network_…`, so `--network host` in `options` ends in
  `docker: conflicting options: cannot attach both user-defined and
  non-user-defined network-modes`. Host networking, the only mode that works
  here, cannot be selected from a workflow.

The same PR's regular `ci` run (https://github.com/Rue-Asha/Notes-Archive/actions/runs/49038897715)
ran `checks / build-and-test` on the same instance with `DOCKER_HOST` set. It
failed only in `scripts/workflows.test.ts` "Workflow actions are pinned to
commit SHAs", which lists the workflow files exactly and found the extra
`spike-podman.yml`; every other test passed. The runner itself was unaffected.

Draft PR #15 closed (`PATCH /repos/Rue-Asha/Notes-Archive/pulls/15 state=closed`),
branch deleted (`DELETE /repos/Rue-Asha/Notes-Archive/git/refs/heads/spike/rootless-podman`);
`gh api repos/Rue-Asha/Notes-Archive/branches` no longer lists it.

## Verdict: no

Rootless Podman itself works for the instance user in this LXC, but a GitHub
Actions `container:` job cannot run on check01 as it is provisioned. The three
security checks, against the check-runner scenarios:

| Scenario | Result |
|---|---|
| A container job runs as the instance user | Fails. The `container:` job never starts (above). A hand-run `docker run --network host` through the socket does run entirely under uid 1006 and the 53248 to 57343 range, nothing as host root. |
| The container cannot escape the firewall | Holds where a container runs at all: with `--network host` the LAN curl times out (rc 28) and github.com answers 200. Not testable for the runner's own network, which does not come up. |
| The instance still cannot escalate | Holds: `sudo -n true` fails with and without NNP, no `docker` group, runner unit `NoNewPrivs: 1`, `NoNewPrivileges=true` unchanged. |

What a yes would have needed, all outside this spike's scope and none tried:

1. `/dev/net/tun` in the LXC, so `pasta` can build the runner's network. That
   is a Proxmox-node change (`lxc.mount.entry` plus a cgroup device rule, as
   `roles/proxmox_lxc_tun` does for the Tailscale guest), and whether the
   egress rules still hold for `pasta`-forwarded traffic would need its own test.
2. Something at `/var/run/docker.sock` on the host for the runner's hard-coded
   bind mount: one host path shared by every instance, so either an inert
   placeholder or each job seeing one fixed user's socket.
3. Per-user subuid ranges carved out of the LXC's 65536 ids (4096 each worked
   for this image), replacing the `useradd` ranges, which map to nothing here.

Alternatives that skip 1 and 2 (runner container hooks, a `docker` wrapper that
rewrites `--network`) put custom code in every job's path; not worth it against
the fallback. So the design D9 fallback applies: no container, exact Node pin,
`npx playwright install chromium` stays, the Debian 13 / Ubuntu 24.04
difference is accepted and documented.

Side finding for whoever picks the container up again: `node -v` in
`mcr.microsoft.com/playwright:v1.64.1-noble` prints `v26.13.0`, not Node 24.

## 1.5 Revert on check01

Notes-Archive had no run in progress or queued. One script, as root:

    runuser -u check-runner-notes-archive -- env XDG_RUNTIME_DIR=/run/user/1006 podman system reset -f
    systemctl --user -M check-runner-notes-archive@ disable --now podman.socket podman.service
    loginctl disable-linger check-runner-notes-archive
    rm -rf ~check-runner-notes-archive/.local/share/containers ~check-runner-notes-archive/.config/systemd
    cat /root/spike-subuid.orig > /etc/subuid; cat /root/spike-subgid.orig > /etc/subgid
    cat /root/spike-env.orig > ~check-runner-notes-archive/actions-runner/.env
    systemctl restart check-runner-notes-archive
    apt-get purge -y <the 26 packages: the 25 from step 1 plus catatonit>
    rm -f /root/spike-* /tmp/spike-apt.log /tmp/spike-purge.log

then `rm -rf ~check-runner-notes-archive/.config/containers` (left by the
reset). Checked afterwards:

- `dpkg.log` shows exactly those 26 packages removed, `apt-get autoremove -s`
  removes nothing, `/etc/containers` is gone, no `docker` group.
- `/etc/subuid` and `/etc/subgid` read `check-runner-notes-archive:493216:65536` again.
- `/var/lib/systemd/linger` empty, `user@1006.service` inactive, `/run/user/1006` gone.
- Runner `.env` back to the three role-rendered lines; unit active, main PID
  `Uid 1006`, `NoNewPrivs: 1`.
- Left in place: `~check-runner-notes-archive/.config/GitHub/ActionsService`,
  which the runner itself wrote on restart (the spike created `.config`, the
  runner's file now lives in it).
- `gh api repos/Rue-Asha/Notes-Archive/actions/runners`: `check01-notes-archive` online, idle.
