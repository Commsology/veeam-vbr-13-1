#!/usr/bin/env bash
# scale-delete-vms.sh [--yes]
# Delete every scale VM, restored VM and volume by deleting the namespace vbr-scale, then
# check that the namespace and its PVs are gone and print the ODF raw use.
# Prints the plan and deletes nothing unless run with --yes. NS must start with vbr-scale.
# Status: the delete ran on 2026-11-13 before the dry-run default and the context guard were added; the dry run was checked after.
. "$(dirname "$0")/lib/common.sh"
state_load cluster-context.env
YES=0; [[ "${1:-}" == "--yes" ]] && YES=1
NS=${NS:-vbr-scale}
[[ "$NS" == vbr-scale* ]] || die "NS must start with vbr-scale, got $NS"
[[ "$(oc config current-context 2>/dev/null | cut -d/ -f1)" == "${CLUSTER_NAME:-}" ]] || die "oc context is not ${CLUSTER_NAME:-unset}"
OC="oc --request-timeout=30s"
$OC get ns "$NS" >/dev/null 2>&1 || { echo "namespace $NS does not exist"; exit 0; }
if (( ! YES )); then
  echo "would run: oc delete namespace $NS --wait=false"
  echo "Dry run only. Pass --yes to delete."
  exit 0
fi
$OC delete namespace "$NS" --wait=false
for t in $(seq 1 120); do
  $OC get ns "$NS" >/dev/null 2>&1 || break
  sleep 10
done
$OC get ns "$NS" >/dev/null 2>&1 && { echo "namespace $NS still exists"; exit 1; }
left=$($OC get pv --no-headers 2>/dev/null | grep -c "$NS/" || true)
echo "namespace $NS deleted; PVs left: $left"
$OC -n openshift-storage get cephcluster -o json |
  jq -r '.items[0].status.ceph.capacity | "ODF raw use: \((.bytesUsed/.bytesTotal*100*100|floor)/100)%"'
