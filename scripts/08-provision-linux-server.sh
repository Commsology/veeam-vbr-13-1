#!/usr/bin/env bash
# Provision a Linux VSI that VBR uses as a managed server: target for Publish Disks,
# Export Disks, Instant Recovery mount and file-level restore helper. Same VPC and subnet as the VBR VSI.
# Idempotent. Uses its own IBMCLOUD_HOME so the shared CLI target is not changed.
. "$(dirname "$0")/lib/common.sh"

state_load cluster-context.env
state_load vbr-vsi.env
require_env VPC_ID; require_env ZONE; require_env SUBNET_ID; require_env RESOURCE_GROUP
: "${IBMCLOUD_HOME:?set IBMCLOUD_HOME to a private copy of ~/.bluemix before running}"
REGION_NAME="${REGION:-eu-de}"
NAME="${VBR_LNX_NAME:-vbr131-ga-lnx-01}"
PROFILE="${VBR_LNX_PROFILE:-bx2-4x16}"
# Ubuntu 22.04 is the default. For a Linux mount server use VBR_LNX_IMAGE_RE='^ibm-rocky-linux-9-.*-minimal-amd64'
# and VBR_LNX_NAME=vbr131-ga-rky-01 VBR_LNX_STATE=vbr-rky.env (the default Linux mount server must run RHEL or Rocky).
IMAGE_RE="${VBR_LNX_IMAGE_RE:-^ibm-ubuntu-22-04-.*-minimal-amd64}"
STATE_FILE="${VBR_LNX_STATE:-vbr-lnx.env}"
KEY_NAME="${VBR_VSI_KEY_NAME}"
SUBNET_CIDR="${VBR_KBV_SOURCE_CIDR:-10.250.0.0/24}"

ibmcloud target -r "$REGION_NAME" -g "$RESOURCE_GROUP" >/dev/null
key_id=$(ibmcloud is keys --output json | jq -r --arg n "$KEY_NAME" '.[]|select(.name==$n)|.id')
[[ -n "$key_id" ]] || die "SSH key $KEY_NAME not found"

sg_name="${NAME}-sg"
sg_id=$(ibmcloud is security-groups --output json | jq -r --arg n "$sg_name" --arg v "$VPC_ID" '.[]|select(.name==$n and .vpc.id==$v)|.id' | head -1)
if [[ -z "$sg_id" ]]; then
  sg_id=$(ibmcloud is security-group-create "$sg_name" "$VPC_ID" --output json | jq -r '.id')
  ibmcloud is security-group-rule-add "$sg_id" inbound tcp --port-min 22 --port-max 22 --remote "$SUBNET_CIDR" --output json >/dev/null
  ibmcloud is security-group-rule-add "$sg_id" inbound tcp --port-min 2500 --port-max 3300 --remote "$SUBNET_CIDR" --output json >/dev/null
  ibmcloud is security-group-rule-add "$sg_id" inbound tcp --port-min 6160 --port-max 6170 --remote "$SUBNET_CIDR" --output json >/dev/null
  ibmcloud is security-group-rule-add "$sg_id" inbound tcp --port-min 3260 --port-max 3260 --remote "$SUBNET_CIDR" --output json >/dev/null
  ibmcloud is security-group-rule-add "$sg_id" outbound all --remote 0.0.0.0/0 --output json >/dev/null
  ok "created security group $sg_name"
fi

img_id=$(ibmcloud is images --visibility public --output json | jq -r --arg re "$IMAGE_RE" '[.[]|select(.name|test($re)) | select(.status=="available")]|sort_by(.created_at)|last|.id')
[[ -n "$img_id" && "$img_id" != null ]] || die "no image matches $IMAGE_RE"

vsi_id=$(ibmcloud is instances --output json | jq -r --arg n "$NAME" '.[]|select(.name==$n)|.id' | head -1)
if [[ -z "$vsi_id" ]]; then
  vsi_id=$(ibmcloud is instance-create "$NAME" "$VPC_ID" "$ZONE" "$PROFILE" "$SUBNET_ID" \
    --image "$img_id" --keys "$key_id" --sgs "$sg_id" \
    --boot-volume "{\"name\":\"${NAME}-boot\",\"volume\":{\"name\":\"${NAME}-boot-vol\",\"capacity\":100,\"profile\":{\"name\":\"general-purpose\"}}}" \
    --output json | jq -r '.id')
  until [[ "$(ibmcloud is instance "$vsi_id" --output json | jq -r '.status')" == running ]]; do sleep 10; done
fi
ip=$(ibmcloud is instance "$vsi_id" --output json | jq -r '.primary_network_interface.primary_ip.address')
state_put "$STATE_FILE" VBR_LNX_ID "$vsi_id"
state_put "$STATE_FILE" VBR_LNX_IP "$ip"
ok "Linux server $NAME running at $ip"

# --- rules that let this server work with the backup server and the NFS repository ---
# The mount server calls the backup server on 443; the NFS repository must accept this server on 2049.
ensure_sg_rule() {
  local target_sg="$1" port="$2" remote_id="$3"
  if ! ibmcloud is security-group "$target_sg" --output json \
       | jq -e --arg r "$remote_id" --argjson p "$port" '.rules[] | select(.direction=="inbound" and .protocol=="tcp" and .port_min<=$p and .port_max>=$p and (.remote.id==$r or .remote.cidr_block==$r))' >/dev/null 2>&1; then
    ibmcloud is security-group-rule-add "$target_sg" inbound tcp --port-min "$port" --port-max "$port" --remote "$remote_id" --output json >/dev/null
    ok "added tcp/$port inbound on $target_sg from $remote_id"
  else
    ok "tcp/$port inbound already present on $target_sg"
  fi
}
state_load nfs-repo.env
require_env VBR_VSI_SG_ID; require_env NFS_MT_SG_ID
ensure_sg_rule "$VBR_VSI_SG_ID" 443 "$SUBNET_CIDR"
ensure_sg_rule "$NFS_MT_SG_ID" 2049 "$sg_id"
