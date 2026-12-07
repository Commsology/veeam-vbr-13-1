#!/usr/bin/env bash
# win-guest-exec.sh '<powershell>' : run PowerShell inside a Windows VM through the QEMU guest agent and print the output.
# Variables: NS (default vbr-eval) and VM (default vbr-win01). Needs oc logged in to the cluster, jq and iconv.
set -euo pipefail
VM=${VM:-vbr-win01}; NS=${NS:-vbr-eval}
POD=$(oc get pod -n "$NS" -l "vm.kubevirt.io/name=$VM" -o name | head -1)
ENC=$(printf '%s' "$1" | iconv -t UTF-16LE | base64 | tr -d '\n')
agent() { oc exec -n "$NS" "$POD" -c compute -- virsh qemu-agent-command "${NS}_${VM}" "$1"; }
PID=$(agent '{"execute":"guest-exec","arguments":{"path":"powershell.exe","arg":["-NoProfile","-EncodedCommand","'"$ENC"'"],"capture-output":true}}' | jq -r '.return.pid')
for _ in $(seq 60); do
  R=$(agent '{"execute":"guest-exec-status","arguments":{"pid":'"$PID"'}}')
  [ "$(echo "$R" | jq -r '.return.exited')" = true ] && break
  sleep 2
done
echo "$R" | jq -r '.return["out-data"] // empty' | base64 -d 2>/dev/null
echo "exit $(echo "$R" | jq -r '.return.exitcode')"
