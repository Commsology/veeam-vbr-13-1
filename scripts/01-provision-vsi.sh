#!/usr/bin/env bash
# Provision the Windows Server VSI that hosts VBR (GA 13.1). Adapted from the Beta project.
# - Uses the cluster's resource group and VPC.
# - Names to the convention vbr131-<role>-<nn>. No auto-generated names.
# - NO floating IP: access is over the VPN into the cluster's account.
# - Enables WinRM on first boot via cloud-init user-data.
# - Places the VSI in the cluster's VPC/subnet (reuse only the cluster).
# Idempotent — safe to re-run.
. "$(dirname "$0")/lib/common.sh"

state_load cluster-context.env
require_env VPC_ID
require_env ZONE
require_env RESOURCE_GROUP
CLUSTER_REGION="${REGION:-eu-de}"
CLUSTER_VPC_ID="$VPC_ID"
CLUSTER_SUBNET_ZONE="$ZONE"
VBR_VSI_NAME="${VBR_VSI_NAME:-vbr131-ga-srv-01}"
VBR_VSI_PROFILE="${VBR_VSI_PROFILE:-bx2-8x32}"   # Veeam minimum is 8 vCPU and 16 GB plus 500 MB per concurrent job
# The IBM Windows image lays out about 100 GB however big the boot volume is (tested 2026-11-10: a 200 GB boot volume left C: at 99 GB),
# so the boot volume is 100 GB and Veeam data (ISO, catalog, Instant Recovery cache) goes on a separate data volume, drive E:.
VBR_VSI_BOOT_GB="${VBR_VSI_BOOT_GB:-100}"
VBR_DATA_GB="${VBR_DATA_GB:-300}"
VBR_SG_NAME="${VBR_SG_NAME:-${VBR_VSI_NAME}-sg}"
VBR_KEY_NAME="${VBR_KEY_NAME:-${VBR_VSI_NAME}-key}"
KEY_PATH="$HOME/.ssh/${VBR_KEY_NAME}"
USERDATA="$(dirname "$0")/lib/userdata/enable-winrm.ps1"
# The VKP data movers run on the workers and connect back to the VBR server: allow the worker subnet.
VBR_KBV_SOURCE_CIDR="${VBR_KBV_SOURCE_CIDR:-10.250.0.0/24}"

ibmcloud target -r "$CLUSTER_REGION" -g "$RESOURCE_GROUP" >/dev/null
CLUSTER_SUBNET_ID=$(ibmcloud is subnets --vpc "$CLUSTER_VPC_ID" --output json | jq -r --arg z "$ZONE" '[.[]|select(.zone.name==$z)]|first|.id')
[[ -n "$CLUSTER_SUBNET_ID" && "$CLUSTER_SUBNET_ID" != null ]] || die "no subnet in zone $ZONE of VPC $CLUSTER_VPC_ID"
state_put vbr-vsi.env VBR_RESOURCE_GROUP "$RESOURCE_GROUP"
state_put cluster-context.env SUBNET_ID "$CLUSTER_SUBNET_ID"

# --- 1. SSH key (Windows uses this to encrypt the initial admin password) ----
if [[ ! -f "$KEY_PATH" ]]; then
  log "creating local SSH key at $KEY_PATH"
  ssh-keygen -t rsa -b 4096 -N "" -C "$VBR_KEY_NAME" -f "$KEY_PATH"
fi
if ! ibmcloud is keys --output json | jq -e --arg n "$VBR_KEY_NAME" '.[] | select(.name==$n)' >/dev/null; then
  ibmcloud is key-create "$VBR_KEY_NAME" "$(cat "${KEY_PATH}.pub")" --output json >/dev/null
  ok "uploaded SSH key $VBR_KEY_NAME to IBM Cloud"
else
  ok "SSH key $VBR_KEY_NAME already registered"
fi
key_id=$(ibmcloud is keys --output json | jq -r --arg n "$VBR_KEY_NAME" '.[] | select(.name==$n) | .id')

# --- 2. Security group -------------------------------------------------------
log "ensuring security group $VBR_SG_NAME"
sg_id=$(ibmcloud is security-groups --output json | jq -r --arg n "$VBR_SG_NAME" --arg v "$CLUSTER_VPC_ID" \
  '.[] | select(.name==$n and .vpc.id==$v) | .id' | head -1)
if [[ -z "$sg_id" ]]; then
  sg_id=$(ibmcloud is security-group-create "$VBR_SG_NAME" "$CLUSTER_VPC_ID" --output json | jq -r '.id')
  ok "created security group $sg_id"
else
  ok "security group exists: $sg_id"
fi

ensure_rule() {
  # port may be a single port ("5985") or a range ("2500-3300"); "0" = no port (e.g. proto all)
  local desc="$1" direction="$2" proto="$3" port="$4" cidr="$5"
  local pmin pmax
  if [[ "$port" == *-* ]]; then pmin="${port%-*}"; pmax="${port#*-}"; else pmin="$port"; pmax="$port"; fi
  local exists
  exists=$(ibmcloud is security-group-rules "$sg_id" --output json \
    | jq -r --arg d "$direction" --arg p "$proto" --argjson pmin "$pmin" --argjson pmax "$pmax" --arg c "$cidr" \
        '.[] | select(.direction==$d and (.protocol==$p or ($p=="all" and .protocol=="icmp_tcp_udp")) and (.port_min // 0)==$pmin and (.port_max // 0)==$pmax and (.remote.cidr_block // "")==$c) | .id' | head -1)
  if [[ -z "$exists" ]]; then
    if [[ "$proto" == "tcp" || "$proto" == "udp" ]]; then
      ibmcloud is security-group-rule-add "$sg_id" "$direction" "$proto" \
        --port-min "$pmin" --port-max "$pmax" --remote "$cidr" --output json >/dev/null
    else
      ibmcloud is security-group-rule-add "$sg_id" "$direction" "$proto" --remote "$cidr" --output json >/dev/null
    fi
    ok "added rule: $desc"
  else
    ok "rule exists: $desc"
  fi
}

ensure_rule "egress-all" outbound all 0 0.0.0.0/0

# WinRM + RDP inbound are scoped to the VPN client CIDR (MGMT_EGRESS_CIDR). The VPN translates addresses: use the address the VSI sees, not the client address
# to the VPN's source range once the VPN into this account is connected.
if [[ -n "${MGMT_EGRESS_CIDR:-}" ]]; then
  ensure_rule "winrm-from-vpn" inbound tcp 5985 "$MGMT_EGRESS_CIDR"
  ensure_rule "rdp-from-vpn"   inbound tcp 3389 "$MGMT_EGRESS_CIDR"
  ensure_rule "icmp-from-vpn"  inbound icmp 0 "$MGMT_EGRESS_CIDR"
else
  warn "MGMT_EGRESS_CIDR not set — no WinRM/RDP inbound rule added yet."
  warn "Set it to the VPN client CIDR and re-run to open management access."
fi

# KubeVirt backup data path: the VKP data-mover (running in the cluster) connects
# back to the VBR server to stream backup data. Without these, the first KubeVirt
# backup fails "failed to connect to VBR server ... port 10006". Scoped to the
# cluster worker network. Ports: 2500-3300 (data transfer), 6160-6170 (services),
# 10001-10006 (backup service / gRPC control).
ensure_rule "veeam-data-from-cluster"     inbound tcp 2500-3300   "$VBR_KBV_SOURCE_CIDR"
ensure_rule "veeam-services-from-cluster" inbound tcp 6160-6170   "$VBR_KBV_SOURCE_CIDR"
ensure_rule "veeam-bksvc-from-cluster"    inbound tcp 10001-10006 "$VBR_KBV_SOURCE_CIDR"

# --- 3. Windows Server 2022 image -------------------------------------------
log "looking up the latest Windows Server 2022 image"
img_id=$(ibmcloud is images --visibility public --output json \
  | jq -r '[.[] | select(.operating_system.family=="Windows Server" and (.name|test("windows-server-2022-full-standard")) and .status=="available")] | sort_by(.created_at) | last | .id')
[[ -n "$img_id" && "$img_id" != "null" ]] || die "no Windows Server 2022 image found in $CLUSTER_REGION"
img_name=$(ibmcloud is image "$img_id" --output json | jq -r '.name')
ok "image $img_name ($img_id)"

# --- 4. VSI (no floating IP) -------------------------------------------------
existing_vsi=$(ibmcloud is instances --output json | jq -r --arg n "$VBR_VSI_NAME" '.[] | select(.name==$n) | .id' | head -1)
if [[ -n "$existing_vsi" ]]; then
  vsi_id="$existing_vsi"
  ok "VSI $VBR_VSI_NAME already exists: $vsi_id"
else
  log "creating VSI $VBR_VSI_NAME (profile $VBR_VSI_PROFILE, ${VBR_VSI_BOOT_GB}GB boot) in $CLUSTER_SUBNET_ZONE"
  vsi_id=$(ibmcloud is instance-create "$VBR_VSI_NAME" "$CLUSTER_VPC_ID" "$CLUSTER_SUBNET_ZONE" \
    "$VBR_VSI_PROFILE" "$CLUSTER_SUBNET_ID" \
    --image "$img_id" \
    --keys "$key_id" \
    --boot-volume "{\"name\":\"${VBR_VSI_NAME}-boot\",\"volume\":{\"name\":\"${VBR_VSI_NAME}-boot-vol\",\"capacity\":${VBR_VSI_BOOT_GB},\"profile\":{\"name\":\"general-purpose\"}}}" \
    --sgs "$sg_id" \
    --user-data @"$USERDATA" \
    --output json | jq -r '.id')
  ok "created VSI $vsi_id; waiting for the running state..."
  until [[ "$(ibmcloud is instance "$vsi_id" --output json | jq -r '.status')" == "running" ]]; do
    sleep 10
  done
  ok "VSI running"
fi

# --- 4b. Data volume (drive E:) ---------------------------------------------
data_name="${VBR_VSI_NAME}-data"
if ! ibmcloud is instance-volume-attachments "$vsi_id" --output json | jq -e '.[]|select(.type=="data")' >/dev/null; then
  log "creating and attaching ${VBR_DATA_GB} GB data volume $data_name"
  vol_id=$(ibmcloud is volume-create "$data_name" general-purpose "$CLUSTER_SUBNET_ZONE" --capacity "$VBR_DATA_GB" --resource-group-name "$RESOURCE_GROUP" --output json | jq -r '.id')
  until [[ "$(ibmcloud is volume "$vol_id" --output json | jq -r '.status')" == available ]]; do sleep 5; done
  ibmcloud is instance-volume-attachment-add "${data_name}-att" "$vsi_id" --volume "$vol_id" --auto-delete true --output json >/dev/null
  ok "data volume attached"
else
  ok "data volume already attached"
fi
state_put vbr-vsi.env VBR_VSI_BOOT_GB "$VBR_VSI_BOOT_GB"

# --- 5. Private IP (management + egress; no FIP) -----------------------------
priv_ip=$(ibmcloud is instance "$vsi_id" --output json | jq -r '.primary_network_interface.primary_ip.address // .primary_network_interface.primary_ipv4_address')
state_put vbr-vsi.env VBR_VSI_PRIVATE_IP "$priv_ip"
ok "VSI private IP $priv_ip"

# --- 6. Decrypt the initial Administrator password --------------------------
log "decrypting the initial Administrator password (only works the first time)"
admin_pw=$(ibmcloud is instance-initialization-values "$vsi_id" --private-key @"$KEY_PATH" --output json \
  | jq -r '.password.decrypted_password // empty')
if [[ -n "$admin_pw" ]]; then
  state_put vbr-vsi.env VBR_ADMIN_PASSWORD "$admin_pw"
  ok "Administrator password persisted to state/vbr-vsi.env"
else
  warn "could not decrypt the password (already retrieved or key mismatch). Reset via the console if needed."
fi

state_put vbr-vsi.env VBR_VSI_ID "$vsi_id"
state_put vbr-vsi.env VBR_VSI_NAME "$VBR_VSI_NAME"
state_put vbr-vsi.env VBR_VSI_SG_ID "$sg_id"
state_put vbr-vsi.env VBR_VSI_KEY_NAME "$VBR_KEY_NAME"
ok "VSI state in state/vbr-vsi.env"

# --- 7. Initialise the data volume as drive E: (needs WinRM from this host) ---
if nc -z -G 5 "$priv_ip" 5985 2>/dev/null; then
  . "$(dirname "$0")/lib/winrm.sh"
  winrm_file "$(dirname "$0")/lib/ps/init-data-disk.ps1" | tail -1
else
  warn "WinRM not reachable yet: run scripts/lib/ps/init-data-disk.ps1 on the VSI when it is"
fi
echo "Access (via VPN): $priv_ip"
echo "Username:         Administrator"
echo "Password:         see state/vbr-vsi.env (VBR_ADMIN_PASSWORD)"
