#!/usr/bin/env bash
# Usage: guest-health.sh <namespace> <vm> <ssh-key>
# Reads every file under /usr in the guest and prints read errors and btrfs error counters.
set -euo pipefail
ns=$1 vm=$2 key=$3
ssh -i "$key" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
  -o ProxyCommand="virtctl port-forward --stdio=true -n $ns vmi/$vm 22" "veeam@$vm" '
errs=$(find /usr -xdev -type f -exec cat {} + 2>&1 >/dev/null | grep -c "Input/output error" || true)
echo "read_errors=$errs"
for f in /sys/fs/btrfs/*/devinfo/*/error_stats; do tr "\n" " " < "$f"; echo; done'
