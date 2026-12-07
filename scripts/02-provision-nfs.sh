#!/usr/bin/env bash
# Provision an IBM Cloud VPC File Share (NFSv4.1): the lab backup repository (GA 13.1). Adapted from the Beta project. Creates: a security group for the mount-target
# VNI (NFS 2049 from the VBR VSI), the file share, and a subnet/VNI mount
# target. Idempotent — safe to re-run. Records everything to state/nfs-repo.env.
#
# Note: VPC File Shares here use security-group access control, so the mount
# target MUST be the subnet/VNI kind — the `--vpc` mount-target form is rejected
# (shares_not_implemented / vpc_controlled_targets_not_supported).
. "$(dirname "$0")/lib/common.sh"

require_cmd ibmcloud
require_cmd jq
state_load cluster-context.env
state_load vbr-vsi.env
require_env VPC_ID
require_env SUBNET_ID
require_env ZONE
require_env RESOURCE_GROUP
CLUSTER_REGION="${REGION:-eu-de}"; CLUSTER_VPC_ID="$VPC_ID"; CLUSTER_SUBNET_ID="$SUBNET_ID"; CLUSTER_SUBNET_ZONE="$ZONE"
require_env VBR_VSI_SG_ID          # remote for the NFS inbound rule

NFS_RG="${NFS_RG:-$RESOURCE_GROUP}"
NFS_SHARE_NAME="${NFS_SHARE_NAME:-vbr131-ga-nfs-repo}"
NFS_SHARE_SIZE_GB="${NFS_SHARE_SIZE_GB:-500}"
NFS_SHARE_PROFILE="${NFS_SHARE_PROFILE:-dp2}"
# Without --iops a dp2 share runs at its 100 IOPS minimum. dp2 bandwidth is IOPS x 256 KB, and one NFS session moves at most 64 KB per I/O.
NFS_SHARE_IOPS="${NFS_SHARE_IOPS:-3000}"
NFS_SHARE_ZONE="${NFS_SHARE_ZONE:-$CLUSTER_SUBNET_ZONE}"
NFS_MT_NAME="${NFS_MT_NAME:-vbr131-ga-nfs-mt}"
NFS_VNI_NAME="${NFS_VNI_NAME:-vbr131-ga-nfs-vni}"
NFS_MT_SG_NAME="${NFS_MT_SG_NAME:-vbr131-ga-nfs-mt-sg}"

ibmcloud target -r "$CLUSTER_REGION" -g "$NFS_RG" >/dev/null

# --- 1. security group for the mount-target VNI -----------------------------
log "ensuring security group $NFS_MT_SG_NAME"
mt_sg_id=$(ibmcloud is security-groups --output json 2>/dev/null \
  | jq -r --arg n "$NFS_MT_SG_NAME" '.[] | select(.name==$n) | .id' | head -1)
if [[ -z "$mt_sg_id" || "$mt_sg_id" == "null" ]]; then
  mt_sg_id=$(ibmcloud is security-group-create "$NFS_MT_SG_NAME" "$CLUSTER_VPC_ID" \
    --resource-group-name "$NFS_RG" --output json | jq -r '.id')
  ok "created security group $NFS_MT_SG_NAME ($mt_sg_id)"
else
  ok "security group exists: $NFS_MT_SG_NAME ($mt_sg_id)"
fi
[[ -n "$mt_sg_id" && "$mt_sg_id" != "null" ]] || die "could not resolve mount-target SG id"

# NFS inbound rule (tcp/2049) from the VBR VSI's security group
if ! ibmcloud is security-group "$mt_sg_id" --output json \
     | jq -e --arg r "$VBR_VSI_SG_ID" '.rules[] | select(.direction=="inbound" and .protocol=="tcp" and .port_min<=2049 and .port_max>=2049 and (.remote.id==$r))' >/dev/null 2>&1; then
  ibmcloud is security-group-rule-add "$mt_sg_id" inbound tcp \
    --port-min 2049 --port-max 2049 --remote "$VBR_VSI_SG_ID" >/dev/null
  ok "added NFS 2049 inbound rule (from $VBR_VSI_SG_ID)"
else
  ok "NFS 2049 inbound rule already present"
fi
state_put nfs-repo.env NFS_MT_SG_ID "$mt_sg_id"

# --- 2. the file share -------------------------------------------------------
log "ensuring file share $NFS_SHARE_NAME (${NFS_SHARE_SIZE_GB}GB, $NFS_SHARE_PROFILE, ${NFS_SHARE_IOPS} IOPS, $NFS_SHARE_ZONE)"
share_id=$(ibmcloud is shares --output json 2>/dev/null \
  | jq -r --arg n "$NFS_SHARE_NAME" '.[] | select(.name==$n) | .id' | head -1)
if [[ -z "$share_id" || "$share_id" == "null" ]]; then
  share_id=$(ibmcloud is share-create --name "$NFS_SHARE_NAME" --zone "$NFS_SHARE_ZONE" \
    --profile "$NFS_SHARE_PROFILE" --size "$NFS_SHARE_SIZE_GB" --iops "$NFS_SHARE_IOPS" \
    --resource-group-name "$NFS_RG" --output json | jq -r '.id')
  ok "created file share ($share_id)"
else
  ok "file share exists ($share_id)"
fi
[[ -n "$share_id" && "$share_id" != "null" ]] || die "could not resolve file share id"

log "waiting for share to become stable"
for _ in $(seq 1 30); do
  st=$(ibmcloud is share "$share_id" --output json | jq -r '.lifecycle_state')
  [[ "$st" == "stable" ]] && break
  sleep 8
done
[[ "$st" == "stable" ]] || die "share did not reach 'stable' (last: $st)"
state_put nfs-repo.env NFS_SHARE_ID "$share_id"
state_put nfs-repo.env NFS_SHARE_NAME "$NFS_SHARE_NAME"
state_put nfs-repo.env NFS_SHARE_SIZE_GB "$NFS_SHARE_SIZE_GB"
state_put nfs-repo.env NFS_SHARE_IOPS "$NFS_SHARE_IOPS"
state_put nfs-repo.env NFS_SHARE_ZONE "$NFS_SHARE_ZONE"
state_put nfs-repo.env NFS_SHARE_PROFILE "$NFS_SHARE_PROFILE"

# --- 3. subnet/VNI mount target ---------------------------------------------
log "ensuring mount target $NFS_MT_NAME"
mt_id=$(ibmcloud is share-mount-targets "$share_id" --output json 2>/dev/null \
  | jq -r --arg n "$NFS_MT_NAME" '.[] | select(.name==$n) | .id' | head -1)
if [[ -z "$mt_id" || "$mt_id" == "null" ]]; then
  mt_id=$(ibmcloud is share-mount-target-create "$share_id" \
    --name "$NFS_MT_NAME" --transit-encryption none --access-protocol nfs4 \
    --subnet "$CLUSTER_SUBNET_ID" --vni-name "$NFS_VNI_NAME" --vni-auto-delete true \
    --vni-sgs "$mt_sg_id" --output json | jq -r '.id')
  ok "created mount target ($mt_id)"
else
  ok "mount target exists ($mt_id)"
fi
[[ -n "$mt_id" && "$mt_id" != "null" ]] || die "could not resolve mount target id"

log "waiting for mount target + mount path"
for _ in $(seq 1 30); do
  j=$(ibmcloud is share-mount-target "$share_id" "$mt_id" --output json)
  st=$(jq -r '.lifecycle_state' <<<"$j")
  mp=$(jq -r '.mount_path // empty' <<<"$j")
  [[ "$st" == "stable" && -n "$mp" ]] && break
  sleep 8
done
[[ -n "$mp" ]] || die "mount target has no mount_path (last state: $st)"
vni_ip="${mp%%:*}"
state_put nfs-repo.env NFS_MOUNT_TARGET_ID "$mt_id"
state_put nfs-repo.env NFS_MOUNT_TARGET_VNI_IP "$vni_ip"
state_put nfs-repo.env NFS_MOUNT_PATH "$mp"

ok "file share ready: $mp (state/nfs-repo.env). Next: register it in VBR (Task 6)"
