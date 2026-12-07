#!/usr/bin/env bash
# Stage 1 check: the VBR server VSI exists and matches the spec. Read-only.
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/winrm.sh"
state_load cluster-context.env
state_load vbr-vsi.env 2>/dev/null || die "state/vbr-vsi.env missing: run 01-provision-vsi.sh first"
require_env VBR_VSI_ID; require_env VBR_VSI_PRIVATE_IP
fails=0; fail() { err "$*"; fails=$((fails+1)); }
inst=$(ibmcloud is instance "$VBR_VSI_ID" --output json)
[[ "$(jq -r .status <<<"$inst")" == running ]]            || fail "VSI is not running"
[[ "$(jq -r .profile.name <<<"$inst")" == bx2-8x32 ]]     || fail "profile is not bx2-8x32"
[[ "$(jq -r .boot_volume_attachment.volume.id <<<"$inst")" != null ]] || fail "no boot volume"
gb=$(ibmcloud is volume "$(jq -r .boot_volume_attachment.volume.id <<<"$inst")" --output json | jq -r .capacity)
[[ "$gb" == "${VBR_VSI_BOOT_GB:-100}" ]]                    || fail "boot volume is ${gb} GB, expected ${VBR_VSI_BOOT_GB:-100}"
data=$(ibmcloud is instance-volume-attachments "$VBR_VSI_ID" --output json | jq '[.[]|select(.type=="data")]|length')
[[ "$data" -ge 1 ]]                                         || fail "no data volume attached (the Windows image uses only about 100 GB of a bigger boot volume)"
fip=$(ibmcloud is instance-network-interface-floating-ips "$VBR_VSI_ID" "$(jq -r .primary_network_interface.id <<<"$inst")" --output json | jq 'length')
[[ "$fip" == 0 ]]                                           || fail "VSI has a floating IP"
e=$(winrm_cmd "(Get-Volume -DriveLetter E -EA SilentlyContinue).Size/1GB" 2>/dev/null | tr -d '\r\n ' | cut -d. -f1)
[[ "${e:-0}" -ge 290 ]]                                     || fail "drive E: is ${e:-missing} GB, expected a formatted data volume of about 300 GB"
h="${VBR_WINRM_HOST:-$VBR_VSI_PRIVATE_IP}"; { nc -z -G 5 "$h" 5985 || nc -z -w 5 "$h" 5985; } 2>/dev/null || fail "WinRM (5985) not reachable on $h from this host"
(( fails == 0 )) || die "$fails VSI check(s) failed"
ok "VSI matches the spec and WinRM answers"
