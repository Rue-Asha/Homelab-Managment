# The host catalogue -- this file replaces inventory/hosts.
#
# ipv4 is static and set by hand. vmid is not declared: Proxmox assigns the next
# free container ID and the generated inventory reads it back (lxc_ctid). The
# pre-Terraform setup derived the ID from the fourth octet of the address
# (id: "{{ ansible_host.split('.')[-1] | int }}"), which meant a host could not
# be re-addressed without changing its container ID. A host may still pin a
# `vmid` if one is ever needed; the existing guests keep the IDs they have in
# state.
#
# `groups` are Ansible inventory groups. Every LXC additionally gets
# lxc_container_proxmox and proxmox_guest -- see ansible.tf.

lxc_hosts = {
  # .223 is reused from the retired life-dashboard01.
  "life-manager01" = {
    ipv4    = "192.168.0.223/24"
    groups  = ["life_manager"]
    tags    = ["web", "terraform"]
    cores   = 2
    memory  = 1024
    swap    = 512
    disk_gb = 10
  }

  # Self-hosted GitHub Actions runner for the deploy workflow. Configured by
  # 01_BASE_CONFIGURATION/deploy_runner.yml, never by a deploy. Debian 13
  # because the ansible-core pinned in ci/requirements.txt needs Python 3.12+.
  "runner01" = {
    ipv4    = "192.168.0.224/24"
    groups  = ["github_runner"]
    tags    = ["ci", "terraform"]
    cores   = 2
    memory  = 2048
    swap    = 512
    disk_gb = 12
  }

  # Shared check host, one runner per repo in `check_runner_repos`. Holds no
  # credentials and reaches nothing but the internet. Configured by
  # 01_BASE_CONFIGURATION/check_runner.yml, never by a deploy.
  "check01" = {
    ipv4    = "192.168.0.226/24"
    groups  = ["check_runner"]
    tags    = ["ci", "terraform"]
    cores   = 4
    memory  = 16384
    swap    = 512
    disk_gb = 32
  }

  # Retired in efa9f49 and brought back with the same identity, so the router
  # needs no new address. Configured by 02_SERVICES/pihole.yml.
  "pihole01" = {
    ipv4    = "192.168.0.225/24"
    groups  = ["pihole"]
    tags    = ["dns", "terraform"]
    cores   = 1
    memory  = 512
    swap    = 512
    disk_gb = 4
  }

  # Light SSR + node:sqlite, no game servers or long-lived connections; the
  # games run client-side. Configured by 02_SERVICES/rues-arcade.yml.
  "rues-arcade01" = {
    ipv4    = "192.168.0.227/24"
    groups  = ["rues_arcade"]
    tags    = ["web", "terraform"]
    cores   = 1
    memory  = 768
    swap    = 512
    disk_gb = 6
  }

  # Photos are stored as SQLite BLOBs and Sharp downscales each upload in
  # memory, so it gets more RAM and disk than rues-arcade01. Configured by
  # 02_SERVICES/rues-cooking-hub.yml.
  "rues-cooking-hub01" = {
    ipv4    = "192.168.0.228/24"
    groups  = ["rues_cooking_hub"]
    tags    = ["web", "terraform"]
    cores   = 2
    memory  = 4096
    swap    = 512
    disk_gb = 16
  }

  # Sized like rues-cooking-hub01: Sharp plus WebP BLOBs in SQLite. Configured
  # by 02_SERVICES/creative-archive.yml.
  "creative-archive01" = {
    ipv4    = "192.168.0.229/24"
    groups  = ["creative_archive"]
    tags    = ["web", "terraform"]
    cores   = 2
    memory  = 4096
    swap    = 512
    disk_gb = 16
  }

  # Sized like creative-archive01: Sharp plus images as BLOBs in SQLite.
  # Configured by 02_SERVICES/notes-archive.yml.
  "notes-archive01" = {
    ipv4    = "192.168.0.232/24"
    groups  = ["notes_archive"]
    tags    = ["web", "terraform"]
    cores   = 2
    memory  = 4096
    swap    = 512
    disk_gb = 16
  }

  # Tailscale subnet router for off-LAN access. Needs /dev/net/tun, which only
  # the operator playbook can pass through. A deploy configures only its
  # Tailscale Services (02_SERVICES/tailnet-services.yml); everything else is
  # 01_BASE_CONFIGURATION/tailscale.yml, run by the operator.
  "tailscale01" = {
    ipv4    = "192.168.0.230/24"
    groups  = ["tailscale"]
    tags    = ["vpn", "terraform"]
    cores   = 1
    memory  = 512
    swap    = 512
    disk_gb = 4
  }

  # Firefly III plus its data importer, PHP and SQLite on an encrypted data
  # volume the node unlocks by hand. start_on_boot is false so a node reboot
  # leaves it stopped instead of starting against the locked volume; unlock it
  # with 00_OPERATIONAL/firefly_unlock.yml. Configured by 02_SERVICES/firefly.yml.
  "firefly01" = {
    ipv4          = "192.168.0.234/24"
    groups        = ["firefly"]
    tags          = ["web", "terraform"]
    cores         = 2
    memory        = 2048
    swap          = 512
    disk_gb       = 8
    start_on_boot = false
  }
}

# retropie01 is deliberately absent: the box is not currently provisioned. Its
# absence is now explicit state rather than a comment in inventory/hosts. When
# it returns, add it here with vm_template_name resolved to a template vmid:
#
# vm_hosts = {
#   retropie01 = {
#     # 192.168.0.231 is answered by an unknown LAN device (it forced notes-archive01
#     # onto .232); pick a new address when retropie01 returns.
#     ipv4       = "192.168.0.231/24"
#     groups     = ["retropie"]
#     clone_vmid = 1001   # debian-12-template (1000 = debian-13-template)
#     cores      = 4
#     memory     = 4096
#     disk_gb    = 32
#   }
# }
vm_hosts = {}
