#!/usr/bin/env bash
# Stage 10: create the Hyper-V test VMs on the replica host of the hyper-v lab, through the VBR server.
# - vbr-hv-win01: Windows Server 2025 Datacenter Evaluation, applied from the evaluation ISO onto a VHDX (no installer run).
# - vbr-hv-lin01: Ubuntu 24.04 from the official Server ISO, installed unattended from a CIDATA disk.
# Both have a data disk and marker files, and no network adapter connection (guest networking is not ready in the lab).
# Idempotent. Check with scripts/10-check-hv-vms.sh.
. "$(dirname "$0")/lib/common.sh"
. "$SCRIPT_DIR/lib/hv.sh"
require_cmd openssl
HV_HOST="${HV_HOST:-poc-s2d-bm-repl.poc-s2d-bm.local}"
VM_ROOT="${HV_VM_ROOT:-V:\\Hyper-V}"
ISO_SHARE="${HV_WIN_ISO_SHARE:-\\\\poc-s2d-bm-spik\\C\$\\ClusterStorage\\S2D-CSV\\ISO\\WS2025-eval.iso}"
state_load hv-vms.env
if [[ -z "${HV_GUEST_PASSWORD:-}" ]]; then
  state_put hv-vms.env HV_GUEST_PASSWORD "Hv1-$(openssl rand -hex 8)"
  state_load hv-vms.env
fi

log "Windows: applying the image (copies the ISO the first time; about 15 minutes)"
hv_start "$HV_HOST" new-win "$SCRIPT_DIR/lib/ps/hv/new-windows-test-vm.ps1" \
  GuestPassword="$HV_GUEST_PASSWORD" VmRoot="$VM_ROOT" IsoShare="$ISO_SHARE" ShareUser="$HYPERV_USER" SharePassword="$HYPERV_PASSWORD"
hv_wait "$HV_HOST" new-win 3600 || die "Windows test VM build failed"

log "Linux: downloading the ISO and starting the unattended install"
out=$(hv_run "$HV_HOST" "$SCRIPT_DIR/lib/ps/hv/new-linux-test-vm.ps1" \
  PasswordHash="$(openssl passwd -6 "$HV_GUEST_PASSWORD")" VmRoot="$VM_ROOT"); printf '%s\n' "$out" >&2
if grep -q '^EXISTS' <<<"$out"; then ok "test VMs already exist; run scripts/10-check-hv-vms.sh"; exit 0; fi
# The installer stops once at "Continue with autoinstall? (yes|no)". Answer it, and again later in case it was not
# showing yet; typing into the install log does no harm. The installer powers the VM off when it is done.
st=$(mktemp -t hvst.XXXXXX.ps1); printf '"state: " + (Get-VM vbr-hv-lin01).State\n' > "$st"
for i in $(seq 1 60); do
  hv_run "$HV_HOST" "$st" | grep -q 'state: Off' && break
  (( i % 6 == 4 )) && hv_run "$HV_HOST" "$SCRIPT_DIR/lib/ps/hv/send-keys.ps1" VmName=vbr-hv-lin01 Text=yes >/dev/null
  sleep 30
done
rm -f "$st"
hv_run "$HV_HOST" "$SCRIPT_DIR/lib/ps/hv/finish-linux-test-vm.ps1"
ok "test VMs created; run scripts/10-check-hv-vms.sh"
