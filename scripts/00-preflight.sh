#!/usr/bin/env bash
# Stage 0: read-only checks of the ROVS cluster. Writes state/cluster-context.env.
# Usage: 00-preflight.sh [--check]   (--check re-validates an existing state file and writes nothing)
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/preflight.sh"

require_cmd ibmcloud; require_cmd oc; require_cmd jq
require_env CLUSTER_NAME

fails=0
fail() { err "$*"; fails=$((fails+1)); }

ctx=$(oc config current-context 2>/dev/null | cut -d/ -f1) || ctx=""
[[ "$ctx" == "$CLUSTER_NAME" ]] || fail "oc context is '${ctx:-none}', expected '$CLUSTER_NAME' (take the FIRST field of the context name)"

ocp=$(oc get clusterversion version -o jsonpath='{.status.desired.version}' 2>/dev/null || true)
if [[ -z "$ocp" ]]; then fail "cannot read the OpenShift version"
elif ocp_version_supported "$ocp"; then ok "OpenShift $ocp is supported by the Veeam plug-in (4.20 to 4.22)"
else fail "OpenShift $ocp is not supported by the Veeam plug-in (needs 4.20, 4.21 or 4.22)"; fi

snaps=$(oc get volumesnapshotclass -o jsonpath='{.items[*].metadata.name}' 2>/dev/null || true)
snap=$(pick_rbd_class "$snaps")
[[ -n "$snap" ]] && ok "VolumeSnapshotClass: $snap" || fail "no ODF RBD VolumeSnapshotClass: the Veeam KubeVirt Proxy needs one"

blk=$(pick_rbd_class "$(oc get sc -o jsonpath='{.items[*].metadata.name}' 2>/dev/null || true)")
[[ -n "$blk" ]] && ok "block storage class: $blk" || fail "no ODF RBD storage class found"

info=$(ibmcloud ks cluster get --cluster "$CLUSTER_NAME" --output json 2>/dev/null || true)
vpc=$(jq -r '.vpcs[0] // .vpcId // empty' <<<"$info"); rg=$(jq -r '.resourceGroupName // empty' <<<"$info")
zone=$(jq -r '.workerZones[0] // empty' <<<"$info")
[[ -n "$vpc" && -n "$rg" && -n "$zone" ]] || fail "cannot read VPC, resource group or zone from 'ibmcloud ks cluster get'"

(( fails == 0 )) || die "$fails preflight check(s) failed"
[[ "${1:-}" == "--check" ]] && { ok "preflight passed"; exit 0; }

state_put cluster-context.env CLUSTER_NAME "$CLUSTER_NAME"
state_put cluster-context.env OCP_VERSION "$ocp"
state_put cluster-context.env VPC_ID "$vpc"
state_put cluster-context.env RESOURCE_GROUP "$rg"
state_put cluster-context.env ZONE "$zone"
state_put cluster-context.env SNAPSHOT_CLASS "$snap"
state_put cluster-context.env BLOCK_STORAGE_CLASS "$blk"
ok "wrote state/cluster-context.env"
