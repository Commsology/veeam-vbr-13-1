#!/usr/bin/env bash
# Stage 4 check: VBR 13.1.2.57 is installed, its services run and the licence is installed. Read-only.
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/winrm.sh"
fails=0; fail() { err "$*"; fails=$((fails+1)); }
ver=$(winrm_cmd "(Get-Package -Name 'Veeam Backup & Replication Server' -EA SilentlyContinue | Select-Object -First 1 -ExpandProperty Version)" 2>/dev/null | tr -d '\r\n ') || true
[[ "$ver" == 13.1.2.57* ]] || fail "installed version is '${ver:-none}', expected 13.1.2.57"
svc=$(winrm_cmd "(Get-Service VeeamBackupSvc -EA SilentlyContinue).Status" 2>/dev/null | tr -d '\r\n ') || true
[[ "$svc" == Running ]] || fail "VeeamBackupSvc is '${svc:-missing}'"
lic=$(winrm_pwsh_file "$SCRIPT_DIR/lib/ps/get-licence.ps1" 2>&1 | tr -d '\r' | tail -1) || true
[[ "$lic" == Valid* ]] || fail "licence is '${lic:-unreadable}', expected a valid licence"
(( fails == 0 )) || die "$fails VBR check(s) failed"
ok "VBR $ver installed, service running, evaluation licence installed"
