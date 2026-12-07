#!/usr/bin/env bash
# Stage 7: create namespace vbr-eval and the three test VMs (Linux, multi-disk Linux, Windows). Safe to re-run.
. "$(dirname "$0")/lib/common.sh"
state_load cluster-context.env
require_cmd oc; require_cmd virtctl; require_cmd envsubst
require_env WINDOWS_IMAGE_NAMESPACE; require_env WINDOWS_IMAGE_PVC
NS=vbr-eval
EX="$REPO_ROOT/examples"
[[ "$(oc config current-context | cut -d/ -f1)" == "$CLUSTER_NAME" ]] || die "oc context is not $CLUSTER_NAME"
oc get ns "$NS" >/dev/null 2>&1 || oc create ns "$NS"
key="$STATE_DIR/vbr-eval-key"
[[ -f "$key" ]] || ssh-keygen -q -t ed25519 -N '' -C vbr-eval -f "$key"
export SSH_PUBKEY; SSH_PUBKEY=$(cat "$key.pub")
for f in linux-vm multidisk-vm; do envsubst '${SSH_PUBKEY}' < "$EX/$f.yaml" | oc apply -f -; done
# The Windows disk is a standalone DataVolume cloned from a volume in another namespace. It is created by the signed-in admin, so no permission is granted in the source namespace.
# The example file holds placeholder names (my-windows-images, windows-server-2022); the .env values replace them.
sed -e "s/namespace: my-windows-images/namespace: $WINDOWS_IMAGE_NAMESPACE/" -e "s/name: windows-server-2022 /name: $WINDOWS_IMAGE_PVC /" "$EX/windows-vm.yaml" | oc apply -f -
log "waiting for the VMs to run"
for vm in vbr-linux01 vbr-multi01 vbr-win01; do
  for _ in $(seq 180); do oc get "vmi/$vm" -n "$NS" >/dev/null 2>&1 && break; sleep 5; done
  oc wait --for=condition=Ready "vmi/$vm" -n "$NS" --timeout=900s
done
ok "VMs running in $NS"
