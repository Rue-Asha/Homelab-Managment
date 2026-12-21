# proxmox_luks_volume

Creates the encrypted data volume of one guest on the Proxmox node (`proxmox1`):
a LUKS2 thin LV in the LVM-thin pool, opened as `/dev/mapper/<name>`, ext4,
mounted at the mount point, with one subdir per bind owned by the guest's
mapped root. The subdirs reach the guest as raw `lxc.mount.entry` keys in a
managed block of `/etc/pve/lxc/<ctid>.conf`, the same Terraform exception as
`proxmox_lxc_tun`. The entries carry no `optional`, so while the volume is
locked `pct start` fails and nothing can land on the plaintext rootfs.

Used by `firefly01` (design C1). The play targets the guest and delegates every
task to `proxmox_node_ip`, so it reads `lxc_ctid` and the guest's vault
directly.

**Runs only from the workstation**, never from CI or `deploy.yml` (the node key
is needed):

```
scripts/fetch-inventory.sh
ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_volume.yml   # ⚠ first run LUKS-formats a new LV
ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml   # open, mount, start firefly01
ansible-playbook ansible/playbooks/00_OPERATIONAL/firefly_unlock.yml -e firefly_unlock_action=lock
```

`firefly_volume.yml` is safe to re-run: an existing LUKS LV is only opened and
mounted, never reformatted; an existing LV that is not LUKS fails the run with
nothing written. When the mount-entry block changes, a running container is
rebooted so the binds take effect; a stopped one picks them up on its next
start.

## Variables

| Variable | Default | Meaning |
|---|---|---|
| `proxmox_luks_volume_name` | `<inventory_hostname>-data` | LV name and mapper name. |
| `proxmox_luks_volume_vg` | `pve` | Volume group. |
| `proxmox_luks_volume_thinpool` | `data` | LVM-thin pool in that VG (`local-lvm`). |
| `proxmox_luks_volume_size` | `10G` | Virtual size of the thin LV (`lvcreate -V`). |
| `proxmox_luks_volume_mountpoint` | `/mnt/<name>` | Node mount point. |
| `proxmox_luks_volume_owner` | `100000:100000` | Owner of the bind subdirs (mode `0750`): the guest's root in an unprivileged LXC. |
| `proxmox_luks_volume_binds` | `[]` | `{src: <subdir>, dest: <absolute guest path>}` per bind; `src` is created below the mount point. |
| `proxmox_luks_volume_passphrase` | none | LUKS passphrase, vault only (`host_vars/<guest>/vault.yml`). |
| `proxmox_luks_volume_script` | `/usr/local/sbin/homelab-luks-volume` | Install path of the node script. |
| `proxmox_luks_volume_lxc_conf_dir` | `/etc/pve/lxc` | Where `<ctid>.conf` lives. |

## Node script

```
homelab-luks-volume create <name> <vg> <thinpool> <size> <mountpoint> <owner> <subdir>...
homelab-luks-volume open   <name> <vg> <mountpoint>
homelab-luks-volume close  <name> <mountpoint>
homelab-luks-volume status <name> <vg> <mountpoint>
```

The passphrase is the first line on stdin, never an argument; the script hands
it to `cryptsetup --key-file=-` without the trailing newline, so a passphrase
typed at `cryptsetup open` by hand unlocks the same volume. Exit 0 means done
or already in the wanted state (stdout starts with `changed:` or `ok:`);
anything else prints one `error: …` line on stderr. The playbook tasks that
pass the passphrase use `stdin` and `no_log: true`, and an assert right after
shows the script's error line.

Manual fallback on the node, if the workstation is unavailable:
`cryptsetup open /dev/pve/<name> <name> && mount /dev/mapper/<name> /mnt/<name> && pct start <ctid>`.

## Tests

`scripts/tests/luks-volume.sh` runs the script against stubbed `lvs`,
`lvcreate`, `blkid`, `cryptsetup`, `mkfs.ext4`, `mount`, `umount`, `findmnt`,
`chown` and `pct`, and both playbooks against a local fixture node.
