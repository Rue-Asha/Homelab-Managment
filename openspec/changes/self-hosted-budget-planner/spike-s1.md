# Spike S1 — results (2026-12-20)

## (a) PHP 8.5 on Debian 13 (trixie) — OK
- Template is Debian 13 (`scripts/build-lxc-template.sh`, `terraform/environments/homelab/variables.tf`).
- Sury repo has a trixie suite: https://packages.sury.org/php/dists/trixie/Release. deb822 source: `URIs: https://packages.sury.org/php/`, `Suites: trixie`, `Components: main`, `Signed-By: /usr/share/keyrings/debsuryorg-archive-keyring.gpg` (keyring from https://packages.sury.org/debsuryorg-archive-keyring.deb; pin its sha256, fingerprint unverified). Setup per https://packages.sury.org/php/README.txt.
- `php8.5-*` 8.5.14 available: fpm, cli, common, bcmath, curl, gd, intl, mbstring, sqlite3, xml, zip. No separate opcache package (likely in common, unverified).
- Firefly III v6.7.22 and Data Importer v2.3.12 both require `php >=8.5` (composer.json at the tags).
- Firefly III extensions: bcmath, curl, fileinfo, iconv, intl, json, mbstring, openssl, pdo, session, simplexml, tokenizer, xml, xmlwriter (+ sqlite3 for SQLite). Importer: bcmath, intl, json.
- Unverified: Sury licensing terms (GitHub repo archived, moved to GitLab).

## (b) Release artifacts — OK
- Firefly III: `FireflyIII-v<ver>.tar.gz` + `.sha256` (`<hash> *<file>`) + `.asc`. Importer: `DataImporter-v<ver>.tar.gz` + `.sha256` + `.asc`.
- Both tarballs ship `vendor/`; Firefly ships `public/build/`. Importer built assets: unverified (check in the role unit).
- Firefly health: route `health` → `HealthcheckController@check` returns `OK` 200 (path likely `/health`, confirm). Importer health: not checked.
- Importer: CLI `php artisan importer:auto-import <dir>`; JSON configs in the import dir (`_fallback.json`), dir must be in `IMPORT_DIR_ALLOWLIST`; env `FIREFLY_III_URL`, `FIREFLY_III_ACCESS_TOKEN`; no DB of its own.

## (c) proxmox1 storage check and IP check — OK (Rue's go 2026-12-20, read-only)
SSH target: `Host proxmox1` in `~/.ssh/config` (`root@192.168.0.22`, node key, BatchMode worked). Only the listed read-only commands ran.

- `pvesm status`: `local` (dir, active, 94 GiB, 6.2% used) and `local-lvm` (**lvmthin**, active, 365760512 KiB total, 52669513 used, 313090998 available, 14.4%).
- `cat /etc/pve/storage.cfg`: `dir: local` (path `/var/lib/vz`, content iso,vztmpl,backup,import) and `lvmthin: local-lvm` with `thinpool data`, `vgname pve`, `content rootdir,images`.
- `vgs`: `pve`, 1 PV, 16 LVs, VSize <475.94g, **VFree 16.00g** (unallocated in the VG, not the pool).
- `lvs -a`: thin pool **`data`** (`twi-aotz--`, <348.82g, Data% 14.40, Meta% 0.95, `data_tmeta` <3.56g), `root` 96g, `swap` 8g, thin volumes `vm-100`, `-101`, `-102`, `-103`, `-104`, `-223` (10g), `-224` (12g), `-225` (4g), `-226` (32g), templates `base-1000/1001-disk-0` (32g each). No Firefly LV yet.
- `lsblk -f`: single disk `nvme0n1`, `p3` is the LVM2 member; `pve-root` ext4 on `/` (83.3G free), all guest disks are ext4 thin volumes in `pve-data-tpool`.
- `findmnt /var/backups`: empty, rc=1 (no own mount). `findmnt /`: `/dev/mapper/pve-root` ext4. `df -h /var/backups`: 94G, 5.9G used, 84G avail on `/`.
- `dpkg -l cryptsetup`: not installed (no packages found). `apt-cache policy cryptsetup`: candidate `2:2.7.5-2` from `http://deb.debian.org/debian trixie/main` (the node's own Debian repos).

Results:
- Storage is LVM-thin: VG `pve`, thin pool `data`, storage id `local-lvm`. Pool has ~313 GB (about 334 GiB less the 14.4% used) of room; the pool is thin-provisioned, so the free space that counts is the pool's, not the VG's 16g VFree.
- Chosen LV size: **10G** thin LV in `pve/data` (about 3% of the pool; tune later with `lvextend` plus `cryptsetup resize`). Current allocations: 10+12+4+32+6+4+16+16+16+32+32 g virtual, well within the pool.
- `cryptsetup`: not installed; the `proxmox_luks_volume` role installs it with `ansible.builtin.apt` (`cryptsetup`, 2.7.5 from Debian trixie/main, no extra repo). The node is Debian trixie based.
- Stop rule (2.5): not triggered. LVM-thin with room, so the runtime role, fetch tasks and S17 are unblocked.

### IP for `firefly01` — use `192.168.0.234` (not `.233`)
Workstation (192.168.0.143 on `wlp194s0`). Caveat: the workstation also has `192.168.0.0/24` on `tailscale0` (table 52, subnet route via `.230`), so a plain `ping` goes through tailscale and its silence proves nothing. Checks were repeated with `ping -I wlp194s0` (forces the LAN interface so ARP runs). `arping` needs root and `sudo` asked for a password, so ARP state was read from the kernel neighbour table instead (`ip neigh`).
- `ping -c3 192.168.0.233`: 100% loss (via tailscale0, not meaningful). `ping -I wlp194s0 -c2 192.168.0.233`: 100% loss, but `ip neigh` shows `192.168.0.233 dev wlp194s0 lladdr 62:a8:33:f9:0f:13`, going `STALE` → `DELAY` → `REACHABLE` after the kernel's own ARP probe. So **something answers ARP for `.233`** (ICMP-silent; the MAC is locally administered/randomised, probably a phone or laptop; the same MAC also holds IPv6 neighbour entries). `.233` is in use, so it is not taken.
- `.234`: `ping -I wlp194s0` 100% loss, `ip neigh` `INCOMPLETE` then entry gone, no ARP answer over several probes. Not in the repo (`rg` for 192.168.0.23x finds only .230, .231, .232).
- `.235`, `.236`: `INCOMPLETE` then `FAILED`, silent as well (spare candidates). `.231` also `FAILED` in this run (scope says a device answers there intermittently; stay clear of it).
- `nmap -sn -n 192.168.0.231-236` (no root, via tailscale): only `.232` up (the known Pi-hole or other guest host).
- Router and Pi-hole lease lists: not read. Pi-hole is only reachable with its vault credentials and the router has no read path from the repo; I did not try. The ARP/ping evidence stands alone, so **U4 should treat `.234` as likely free but a DHCP lease or a sleeping device cannot be excluded**; Rue can glance at the router's client list before the first apply.
