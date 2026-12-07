#!/usr/bin/env bash
# WinRM helpers. Needs state/vbr-vsi.env and the repo virtualenv (pip install -r requirements.txt).
# winrm_cmd '<powershell>'   run a command on the VBR server
# winrm_file <file.ps1>      run a script file on the VBR server
# Connects to VBR_WINRM_HOST if set (for example a floating IP when the VPN does not reach the server), else VBR_VSI_PRIVATE_IP.
state_load vbr-vsi.env
require_env VBR_VSI_PRIVATE_IP
require_env VBR_ADMIN_PASSWORD
WINRM_HOST="${VBR_WINRM_HOST:-$VBR_VSI_PRIVATE_IP}"
WINRM_PY="${WINRM_PY:-$REPO_ROOT/.venv/bin/python}"
[[ -x "$WINRM_PY" ]] || die "no virtualenv: run 'python3 -m venv .venv && .venv/bin/pip install -r requirements.txt'"
winrm_cmd()  { WINRM_PASSWORD="$VBR_ADMIN_PASSWORD" "$WINRM_PY" "$SCRIPT_DIR/lib/winrm_exec.py" "$WINRM_HOST" Administrator --cmd "$1"; }
winrm_file() { WINRM_PASSWORD="$VBR_ADMIN_PASSWORD" "$WINRM_PY" "$SCRIPT_DIR/lib/winrm_exec.py" "$WINRM_HOST" Administrator --file "$1"; }
# winrm_pwsh_file <file.ps1>  run a script under PowerShell 7 (the Veeam.Backup.PowerShell module needs 7.6 or later in 13.1)
winrm_pwsh_file() { WINRM_PASSWORD="$VBR_ADMIN_PASSWORD" "$WINRM_PY" "$SCRIPT_DIR/lib/winrm_exec.py" "$WINRM_HOST" Administrator --pwsh --file "$1"; }
