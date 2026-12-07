#!/usr/bin/env bash
# Status: the package names were verified on the lab Rocky 9 server on 2026-11-12. The folder group and mode match what made vPower NFS work on 2026-11-14 (page 38). The user and sudoers lines were not run end to end from this script.
# Run as root on the Rocky Linux 9 server that acts as the default Linux mount server.
# Installs what Scan Backup, Secure Restore and vPower NFS need (bindfs comes from EPEL), creates the service user and mount folder,
# and gives the folder to the group veeam-grp-ircache with mode 2770. Veeam creates that group when the server is added to the
# backup server, so on a server not yet added the script stops at that step: add the server, then run this script again.
# Usage: sudo VEEAM_SVC_PASSWORD='...' ./prepare-rocky-mount-server.sh

MOUNT_GROUP=veeam-grp-ircache

# set_mount_folder_group <dir>: the Veeam services (veeam-usr-mount, veeam-usr-transportsvc, veeam-usr-vpowernfs) are members
# of veeam-grp-ircache, so the folder needs that group and mode 2770. Returns 1 and changes nothing when the group is missing.
set_mount_folder_group() {
  local dir=$1
  if ! getent group "$MOUNT_GROUP" >/dev/null; then
    echo "group $MOUNT_GROUP does not exist yet: add this server to the backup server, then run this script again" >&2
    return 1
  fi
  chgrp "$MOUNT_GROUP" "$dir" && chmod 2770 "$dir"
}

main() {
  set -euo pipefail
  : "${VEEAM_SVC_PASSWORD:?set VEEAM_SVC_PASSWORD}"
  dnf install -y epel-release
  dnf install -y libmsi1 samba-client samba-common-tools bindfs
  id veeamsvc >/dev/null 2>&1 || useradd -m veeamsvc
  echo "veeamsvc:${VEEAM_SVC_PASSWORD}" | chpasswd
  echo 'veeamsvc ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/veeamsvc
  chmod 440 /etc/sudoers.d/veeamsvc
  mkdir -p /var/lib/veeam-mount
  set_mount_folder_group /var/lib/veeam-mount
  echo "ready: $(rpm -q libmsi1 samba-client samba-common-tools bindfs | tr '\n' ' ')"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then main "$@"; fi
