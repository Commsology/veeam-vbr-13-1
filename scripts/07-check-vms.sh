#!/usr/bin/env bash
# Stage 7 check: the three test VMs run in vbr-eval, their disks are Block volumes on the annotated class, and the markers can be read. Read-only.
. "$(dirname "$0")/lib/common.sh"
state_load cluster-context.env
NS=vbr-eval
fails=0; fail() { err "$*"; fails=$((fails+1)); }
[[ "$(oc config current-context | cut -d/ -f1)" == "$CLUSTER_NAME" ]] || die "oc context is not $CLUSTER_NAME"
for vm in vbr-linux01 vbr-multi01 vbr-win01; do
  phase=$(oc get vmi "$vm" -n "$NS" -o jsonpath='{.status.phase}' 2>/dev/null || true)
  [[ "$phase" == Running ]] || fail "$vm: VMI phase is '${phase:-absent}', expected Running"
  agent=$(oc get vmi "$vm" -n "$NS" -o jsonpath='{.status.conditions[?(@.type=="AgentConnected")].status}' 2>/dev/null || true)
  [[ "$agent" == True ]] || fail "$vm: guest agent is not connected"
done
bad=$(oc get pvc -n "$NS" -o json | jq -r '.items[]|select(.spec.volumeMode!="Block" or .spec.storageClassName!="'"$BLOCK_STORAGE_CLASS"'")|.metadata.name')
[[ -z "$bad" ]] || fail "PVCs not Block on $BLOCK_STORAGE_CLASS: $bad"
for vm in vbr-linux01 vbr-multi01 vbr-win01; do
  fw=$(oc get vmi "$vm" -n "$NS" -o jsonpath='{.spec.domain.firmware.bootloader.efi.secureBoot}{"/"}{.spec.domain.firmware.bootloader.efi.persistent}{"/"}{.spec.domain.devices.tpm.persistent}' 2>/dev/null || true)
  [[ "$fw" != *true* ]] || fail "$vm: secure boot, EFI persistence or TPM persistence is on ($fw); Veeam cannot back it up"
done
npvc=$(oc get pvc -n "$NS" --no-headers 2>/dev/null | wc -l | tr -d ' ')
[[ "$npvc" == 5 ]] || fail "expected 5 PVCs (1 + 3 + 1), found $npvc"
key="$STATE_DIR/vbr-eval-key"
read_marker() { ssh -i "$key" -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=20 -o ProxyCommand="virtctl port-forward --stdio=true -n $NS vmi/$1 22 2>/dev/null" "veeam@$1" "cat $2" 2>/dev/null; }
[[ "$(read_marker vbr-linux01 /var/lib/vbr-marker/root.txt)" == "vbr-marker vbr-linux01 root v1" ]] || fail "vbr-linux01 root marker missing"
for d in data1 data2; do
  [[ "$(read_marker vbr-multi01 /$d/marker.txt)" == "vbr-marker vbr-multi01 $d v1" ]] || fail "vbr-multi01 $d marker missing"
done
(( fails == 0 )) || die "$fails VM check(s) failed"
ok "three VMs running, five Block PVCs, markers read"
