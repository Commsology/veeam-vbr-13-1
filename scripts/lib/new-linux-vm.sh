#!/usr/bin/env bash
# new-linux-vm.sh <namespace> <vm-name>: create the namespace if missing and a Linux test VM from examples/linux-vm.yaml, then wait until it runs.
set -euo pipefail
. "$(dirname "$0")/common.sh"
state_load cluster-context.env
NS=${1:?namespace}; VM=${2:?vm name}
[[ "$(oc config current-context | cut -d/ -f1)" == "$CLUSTER_NAME" ]] || die "oc context is not $CLUSTER_NAME"
oc get ns "$NS" >/dev/null 2>&1 || oc create ns "$NS"
export SSH_PUBKEY; SSH_PUBKEY=$(cat "$STATE_DIR/vbr-eval-key.pub")
envsubst '${SSH_PUBKEY}' < "$REPO_ROOT/examples/linux-vm.yaml" \
  | sed -e "s/vbr-linux01/$VM/g" -e "s/namespace: vbr-eval/namespace: $NS/" | oc apply -f -
for _ in $(seq 180); do oc get "vmi/$VM" -n "$NS" >/dev/null 2>&1 && break; sleep 5; done
oc wait --for=condition=Ready "vmi/$VM" -n "$NS" --timeout=900s
ok "$VM running in $NS"
