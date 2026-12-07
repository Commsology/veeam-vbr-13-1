#!/usr/bin/env bash
# Remove everything the guide created. Prints the plan and deletes nothing unless run with --yes.
# Order: cluster objects, servers, NFS share, security groups, SSH key, COS last.
# Status: the dry run resolved every resource on 2026-11-12, before the cluster context guard and the extra test namespaces were added; both additions were checked with the dry run only. The --yes path has not been run.
. "$(dirname "$0")/lib/common.sh"

YES=0; [[ "${1:-}" == "--yes" ]] && YES=1
: "${IBMCLOUD_HOME:?set IBMCLOUD_HOME to a private copy of ~/.bluemix before running}"
state_load cluster-context.env; state_load vbr-vsi.env; state_load nfs-repo.env; state_load cos.env
require_env RESOURCE_GROUP
require_env CLUSTER_NAME
[[ "$(oc config current-context 2>/dev/null | cut -d/ -f1)" == "$CLUSTER_NAME" ]] || die "oc context is not $CLUSTER_NAME"
REGION_NAME="${REGION:-eu-de}"
ibmcloud target -r "$REGION_NAME" -g "$RESOURCE_GROUP" >/dev/null

run() { if (( YES )); then log "run: $*"; "$@" || warn "failed: $*"; else echo "would run: $*"; fi; }

# 1. cluster objects: the test namespaces and the Veeam plug-in
for ns in vbr-eval vbr-disc vbr-rtest vbr-rtest2 vbr-matrix vbr-limits vbr-scale vbr-t34; do
  oc get ns "$ns" >/dev/null 2>&1 && run oc delete ns "$ns" --wait=false
done
if command -v helm >/dev/null 2>&1 && helm -n vkp list -q 2>/dev/null | grep -q .; then
  for rel in $(helm -n vkp list -q); do run helm -n vkp uninstall "$rel"; done
fi
oc get ns vkp >/dev/null 2>&1 && run oc delete ns vkp --wait=false

# 2. servers: the backup server and the two Linux servers
for name in vbr131-ga-lnx-01 vbr131-ga-rky-01 vbr131-ga-srv-01; do
  id=$(ibmcloud is instances --output json | jq -r --arg n "$name" '.[]|select(.name==$n)|.id' | head -1)
  [[ -n "$id" ]] && run ibmcloud is instance-delete "$id" -f
done
(( YES )) && sleep 60

# 3. NFS repository: mount target, then share
if [[ -n "${NFS_SHARE_ID:-}" ]]; then
  [[ -n "${NFS_MOUNT_TARGET_ID:-}" ]] && run ibmcloud is share-mount-target-delete "$NFS_SHARE_ID" "$NFS_MOUNT_TARGET_ID" -f
  (( YES )) && sleep 60
  run ibmcloud is share-delete "$NFS_SHARE_ID" -f
fi

# 4. security groups and the SSH key
for sg in vbr131-ga-lnx-01-sg vbr131-ga-rky-01-sg vbr131-ga-nfs-mt-sg vbr131-ga-srv-01-sg; do
  id=$(ibmcloud is security-groups --output json | jq -r --arg n "$sg" '.[]|select(.name==$n)|.id' | head -1)
  [[ -n "$id" ]] && run ibmcloud is security-group-delete "$id" -f
done
kid=$(ibmcloud is keys --output json | jq -r --arg n "${VBR_VSI_KEY_NAME:-vbr131-ga-srv-01-key}" '.[]|select(.name==$n)|.id' | head -1)
[[ -n "$kid" ]] && run ibmcloud is key-delete "$kid" -f

# 5. Object Storage last. A bucket with an immutability retention period refuses to delete objects until the
# period ends, so the bucket and instance can stay for days after the rest is gone.
echo "COS: bucket ${COS_BUCKET_NAME:-unset} in ${COS_INSTANCE_NAME:-unset}. Delete its objects and the bucket after the retention period, then the instance:"
echo "  ibmcloud resource service-instance-delete ${COS_INSTANCE_NAME:-<name>} -f --recursive"
(( YES )) || echo "Dry run only. Pass --yes to delete."
