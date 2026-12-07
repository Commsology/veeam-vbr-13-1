#!/usr/bin/env bash
# Stage 10 check: the Hyper-V test VMs vbr-hv-win01 and vbr-hv-lin01 run on the replica host with an OS disk and a data disk each,
# their heartbeat is OK, and the Windows markers can be read over PowerShell Direct. Read-only.
. "$(dirname "$0")/lib/common.sh"
. "$SCRIPT_DIR/lib/hv.sh"
state_load hv-vms.env
require_env HV_GUEST_PASSWORD
HV_HOST="${HV_HOST:-poc-s2d-bm-repl.poc-s2d-bm.local}"
out=$(hv_run "$HV_HOST" "$SCRIPT_DIR/lib/ps/hv/check-test-vms.ps1" GuestPassword="$HV_GUEST_PASSWORD") || true
printf '%s\n' "$out" | grep -E '^(PASS|FAIL) ' >&2 || true
fails=$(printf '%s\n' "$out" | grep -c '^FAIL ' || true)
passes=$(printf '%s\n' "$out" | grep -c '^PASS ' || true)
(( fails == 0 && passes == 9 )) || die "Hyper-V test VMs: $fails failed, $passes of 9 passed"
ok "vbr-hv-win01 and vbr-hv-lin01 running on $HV_HOST, markers read"
