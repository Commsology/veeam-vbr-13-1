#!/usr/bin/env bash
# Phase 1 of a Veeam hardened repository on Rocky Linux 9: build the server and prepare it. It is NOT added to any Veeam server here.
# Creates a VSI, a 200 GB data volume formatted XFS (reflink=1, 4 KiB blocks) and mounted at /mnt/veeam-hrd, a non-root user veeamhrd
# that owns /mnt/veeam-hrd/repo with mode 0700, and a security group for the Veeam ports. Idempotent.
# Reads only state/cluster-context.env. Writes only state/vbr-hrd.env (holds the temporary password for veeamhrd).
# Uses its own IBMCLOUD_HOME so the shared CLI target is not changed.
. "$(dirname "$0")/lib/common.sh"

state_load cluster-context.env
require_env VPC_ID; require_env ZONE; require_env SUBNET_ID; require_env RESOURCE_GROUP
: "${IBMCLOUD_HOME:?set IBMCLOUD_HOME to a private copy of ~/.bluemix before running}"
REGION_NAME="${REGION:-eu-de}"
NAME="${VBR_HRD_NAME:-vbr131-ga-hrd-01}"
PROFILE="${VBR_HRD_PROFILE:-bx2-2x8}"
IMAGE_RE="${VBR_HRD_IMAGE_RE:-^ibm-rocky-linux-9-.*-minimal-amd64}"
DATA_GB="${VBR_HRD_DATA_GB:-200}"
KEY_NAME="${VBR_HRD_KEY_NAME:-vbr131-ga-srv-01-key}"   # the SSH key the other Linux servers use
VBR_IP="${VBR_HRD_VBR_IP:-10.250.0.180}"               # the Veeam server that will own this repository
WORKER_CIDR="${VBR_HRD_WORKER_CIDR:-10.250.0.0/24}"    # the OpenShift workers and the management CIDR the other Linux servers use
REPO_USER=veeamhrd
MOUNT=/mnt/veeam-hrd
STATE_FILE=vbr-hrd.env

ibmcloud target -r "$REGION_NAME" -g "$RESOURCE_GROUP" >/dev/null
key_id=$(ibmcloud is keys --output json | jq -r --arg n "$KEY_NAME" '.[]|select(.name==$n)|.id')
[[ -n "$key_id" ]] || die "SSH key $KEY_NAME not found"

state_load "$STATE_FILE"
if [[ -z "${VBR_HRD_PASSWORD:-}" ]]; then
  state_put "$STATE_FILE" VBR_HRD_PASSWORD "$(openssl rand -base64 24 | tr -d '/+=' | cut -c1-24)"
  state_load "$STATE_FILE"
fi
state_put "$STATE_FILE" VBR_HRD_USER "$REPO_USER"

# --- security group: Veeam ports from the Veeam server, data mover ports from the workers, SSH for the one-time setup ---
sg_name="${NAME}-sg"
sg_id=$(ibmcloud is security-groups --output json | jq -r --arg n "$sg_name" --arg v "$VPC_ID" '.[]|select(.name==$n and .vpc.id==$v)|.id' | head -1)
if [[ -z "$sg_id" ]]; then
  sg_id=$(ibmcloud is security-group-create "$sg_name" "$VPC_ID" --output json | jq -r '.id')
  rule() { ibmcloud is security-group-rule-add "$sg_id" inbound tcp --port-min "$1" --port-max "$2" --remote "$3" --output json >/dev/null; }
  rule 22 22 "$WORKER_CIDR"              # one-time setup and Veeam Data Mover deployment; remove after the server is added
  rule 6160 6160 "$VBR_IP"               # Veeam Installer Service, from the Veeam server only
  rule 6162 6162 "$VBR_IP"               # Veeam Data Mover
  rule 2500 3300 "$VBR_IP"               # data transfer ports
  rule 6162 6162 "$WORKER_CIDR"          # data movers on the workers
  rule 2500 3300 "$WORKER_CIDR"
  ibmcloud is security-group-rule-add "$sg_id" outbound all --remote 0.0.0.0/0 --output json >/dev/null
  ok "created security group $sg_name"
fi
state_put "$STATE_FILE" VBR_HRD_SG_ID "$sg_id"

img_id=$(ibmcloud is images --visibility public --output json | jq -r --arg re "$IMAGE_RE" '[.[]|select(.name|test($re)) | select(.status=="available")]|sort_by(.created_at)|last|.id')
[[ -n "$img_id" && "$img_id" != null ]] || die "no image matches $IMAGE_RE"

# --- first-boot setup (cloud-init runs this as root) ---
userdata=$(mktemp); trap 'rm -f "$userdata"' EXIT
cat > "$userdata" <<CLOUD
#!/bin/bash
set -euo pipefail
exec > /var/log/veeam-hrd-setup.log 2>&1
# data disk: the one unpartitioned 190 GiB or larger disk without a file system
dev=""
for d in \$(lsblk -dnpo NAME,TYPE | awk '\$2=="disk"{print \$1}'); do
  [[ \$(lsblk -nro NAME "\$d" | wc -l) -eq 1 && -z "\$(blkid -o value -s TYPE "\$d" || true)" && \$(blockdev --getsize64 "\$d") -ge \$((190*1024*1024*1024)) ]] && dev=\$d
done
[[ -n "\$dev" ]]
mkfs.xfs -b size=4096 -m reflink=1,crc=1 -L veeamhrd "\$dev"
mkdir -p ${MOUNT}
echo "UUID=\$(blkid -o value -s UUID "\$dev") ${MOUNT} xfs nosuid,nodev,nofail 0 0" >> /etc/fstab
systemctl daemon-reload
mount ${MOUNT}
# non-root user for the single-use credentials; sudo and password SSH only until the server is added to Veeam
useradd -m -d /home/${REPO_USER} -s /bin/bash ${REPO_USER}
echo '${REPO_USER}:${VBR_HRD_PASSWORD}' | chpasswd
echo '${REPO_USER} ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/${REPO_USER}; chmod 440 /etc/sudoers.d/${REPO_USER}
printf 'PasswordAuthentication yes\n' > /etc/ssh/sshd_config.d/00-veeam-hrd-setup.conf
passwd -l root
# repository folder: owner and group are the Veeam user, mode 0700, no sticky bit
mkdir ${MOUNT}/repo
chown ${REPO_USER}:${REPO_USER} ${MOUNT}/repo
chmod 0700 ${MOUNT}/repo
systemctl reload sshd
touch /var/lib/veeam-hrd-setup.done
CLOUD

vsi_id=$(ibmcloud is instances --output json | jq -r --arg n "$NAME" '.[]|select(.name==$n)|.id' | head -1)
if [[ -z "$vsi_id" ]]; then
  vsi_id=$(ibmcloud is instance-create "$NAME" "$VPC_ID" "$ZONE" "$PROFILE" "$SUBNET_ID" \
    --image "$img_id" --keys "$key_id" --sgs "$sg_id" \
    --boot-volume "{\"name\":\"${NAME}-boot\",\"volume\":{\"name\":\"${NAME}-boot-vol\",\"capacity\":100,\"profile\":{\"name\":\"general-purpose\"}}}" \
    --volume-attach "[{\"name\":\"${NAME}-data\",\"volume\":{\"name\":\"${NAME}-data-vol\",\"capacity\":${DATA_GB},\"profile\":{\"name\":\"general-purpose\"}},\"delete_volume_on_instance_delete\":true}]" \
    --user-data "@$userdata" --output json | jq -r '.id')
  until [[ "$(ibmcloud is instance "$vsi_id" --output json | jq -r '.status')" == running ]]; do sleep 10; done
fi
ip=$(ibmcloud is instance "$vsi_id" --output json | jq -r '.primary_network_interface.primary_ip.address')
state_put "$STATE_FILE" VBR_HRD_ID "$vsi_id"
state_put "$STATE_FILE" VBR_HRD_IP "$ip"
ok "hardened repository server $NAME running at $ip (not added to any Veeam server)"
