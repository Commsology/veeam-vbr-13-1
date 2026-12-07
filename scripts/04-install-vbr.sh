#!/usr/bin/env bash
# Install VBR 13.1 GA silently on the VSI, over WinRM.
#
# Uses the ISO's modern silent installer (Setup\Silent\Veeam.Silent.Install.exe
# + an answer file). The installer must run as a local admin (not LocalSystem),
# and takes 10-20 min, so we launch it as an Administrator scheduled task
# (detached from the WinRM session) and poll a status file. Idempotent.
# Status: the line that unregisters the VbrInstall task after the poll was added after the recorded run and has not been run.
. "$(dirname "$0")/lib/common.sh"

require_cmd python3
require_cmd base64
state_load vbr-vsi.env
state_load stage.env
require_env VBR_VSI_PRIVATE_IP
require_env VBR_ADMIN_PASSWORD
require_env VBR_ISO_PATH
[[ "${STAGE_STATE:-}" == "verified" ]] || die "artefacts not collected — run scripts/04-fetch-artifacts.sh verify first"

HOST="${VBR_WINRM_HOST:-$VBR_VSI_PRIVATE_IP}"; USER="Administrator"; PW="$VBR_ADMIN_PASSWORD"
export WINRM_PASSWORD="$PW"          # read by winrm_exec.py; keeps it off argv
PW_PS_ESC="${PW//\'/\'\'}"           # double single-quotes for safe embedding in a PS '...' literal
DIR="$(dirname "$0")"
WINRM=("$REPO_ROOT/.venv/bin/python" "$DIR/lib/winrm_exec.py" "$HOST" "$USER")
run_file() { "${WINRM[@]}" --file "$1"; }
run_cmd()  { "${WINRM[@]}" --cmd "$1"; }

# Clean up temp files (some carry the password) even on interrupt or die.
trap 'rm -f "${mnt:-}" "${answer_local:-}" "${up:-}" "${trig:-}"' EXIT INT TERM

# Upload a local file to a Windows path over WinRM by writing its base64 in
# small appended chunks, then decoding on the VSI. Avoids the ~8KB command-line
# limit that pywinrm's -EncodedCommand transport imposes on a single big write.
winrm_put() {
  local src="$1" dst="$2" tmp b64 i len
  tmp="${dst}.b64"
  b64=$(base64 < "$src" | tr -d '\n')
  run_cmd "Set-Content -Path '$tmp' -Value '' -NoNewline" >/dev/null || return 1
  i=0; len=${#b64}
  while (( i < len )); do
    run_cmd "Add-Content -Path '$tmp' -Value '${b64:i:2000}' -NoNewline" >/dev/null || return 1
    (( i += 2000 ))
  done
  run_cmd "[IO.File]::WriteAllBytes('$dst', [Convert]::FromBase64String((Get-Content '$tmp' -Raw))); Remove-Item '$tmp' -Force; 'PUT_OK'"
}

# --- 0. Idempotency: already installed? -------------------------------------
existing=$(run_cmd "(Get-Package -Name 'Veeam Backup & Replication Server' -EA SilentlyContinue | Select-Object -First 1 -ExpandProperty Version)" 2>/dev/null | tr -d '\r\n ')
if [[ "$existing" == 13.1* ]]; then
  ok "VBR $existing already installed — nothing to do"
  state_put install.env VBR_BUILD "$existing"
  state_put install.env INSTALL_STATE installed
  exit 0
fi

# --- 1. Mount the ISO, get its drive letter ---------------------------------
iso_ps_esc="${VBR_ISO_PATH//\'/\'\'}"   # safe embedding in a PS '...' literal
mnt=$(mktemp -t vbrmount.XXXXXX.ps1)
cat > "$mnt" <<EOF
\$iso = '$iso_ps_esc'
\$img = Get-DiskImage -ImagePath \$iso
if (-not \$img.Attached) { Mount-DiskImage -ImagePath \$iso | Out-Null; Start-Sleep -Seconds 3; \$img = Get-DiskImage -ImagePath \$iso }
'DRIVE=' + (\$img | Get-Volume).DriveLetter + ':'
EOF
drive=$(run_file "$mnt" | grep '^DRIVE=' | tr -d '\r\n ' | cut -d= -f2)
rm -f "$mnt"
[[ "$drive" =~ ^[A-Z]:$ ]] || die "could not determine ISO drive letter (got '$drive')"
installer="$drive\\Setup\\Silent\\Veeam.Silent.Install.exe"
ok "ISO mounted at $drive; installer $installer"

# --- 2. Build the answer file (substitute the licence path) -----------------
require_env VBR_LICENSE_PATH
tpl="$DIR/lib/answerfiles/vbr-answerfile.xml"
answer_local=$(mktemp -t vbranswer.XXXXXX.xml)
template="$(cat "$tpl")"
printf '%s' "${template//__LICENSE_PATH__/$VBR_LICENSE_PATH}" > "$answer_local"
grep -qF "$VBR_LICENSE_PATH" "$answer_local" || die "licence path substitution failed"
grep -qF "__LICENSE_PATH__" "$answer_local" && die "licence placeholder not substituted"

# --- 3. Upload the wrapper script + answer file to C:\vbr-install ------------
log "uploading installer wrapper and answer file to the VSI"
run_cmd 'New-Item -ItemType Directory -Force -Path C:\vbr-install | Out-Null; "DIR_OK"' | grep -q DIR_OK || die "could not create C:\\vbr-install"
winrm_put "$DIR/lib/ps/install-vbr.ps1" 'C:\vbr-install\install-vbr.ps1' | grep -q PUT_OK || die "failed to upload the installer wrapper"
winrm_put "$answer_local" 'C:\vbr-install\VbrAnswerFile.xml' | grep -q PUT_OK || die "failed to upload the answer file"
rm -f "$answer_local"
ok "wrapper + answer file staged in C:\\vbr-install"

# --- 4. Register + start the install task as Administrator -------------------
log "starting the silent install as an Administrator scheduled task"
arg="-ExecutionPolicy Bypass -NonInteractive -WindowStyle Hidden -File C:\\vbr-install\\install-vbr.ps1 -InstallerPath \"$installer\" -AnswerFile \"C:\\vbr-install\\VbrAnswerFile.xml\" -LogFolder \"C:\\vbr-install\\logs\""
trig=$(mktemp -t vbrtrig.XXXXXX.ps1)
cat > "$trig" <<EOF
Set-Content -Path C:\\vbr-install\\status.txt -Value 'RUNNING'
\$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '$arg'
Register-ScheduledTask -TaskName 'VbrInstall' -Action \$action -User 'Administrator' -Password '$PW_PS_ESC' -RunLevel Highest -Force | Out-Null
Start-ScheduledTask -TaskName 'VbrInstall'
'TRIGGERED'
EOF
run_file "$trig" | grep -q TRIGGERED || { rm -f "$trig"; die "could not start the install task"; }
rm -f "$trig"

# --- 5. Poll the status file ------------------------------------------------
log "installing (this takes 10-20 minutes)..."
status=""
for _ in $(seq 1 300); do            # up to ~50 min
  status=$(run_cmd 'Get-Content C:\vbr-install\status.txt -Raw' 2>/dev/null | tr -d '\r' | tr -d '\n' | sed 's/  */ /g')
  [[ -n "$status" && "$status" != "RUNNING" ]] && break
  sleep 10
done
log "install status: $status"
run_cmd "Unregister-ScheduledTask -TaskName 'VbrInstall' -Confirm:\$false -EA SilentlyContinue" >/dev/null 2>&1 || true

case "$status" in
  "DONE 0"|"DONE 3010") ok "installer completed (exit ${status#DONE })" ;;
  ERROR*)  die "installer wrapper error: $status (see C:\\vbr-install\\logs on the VSI)" ;;
  DONE*)   die "installer failed: $status (see C:\\vbr-install\\logs and C:\\ProgramData\\Veeam\\Setup\\Temp on the VSI)" ;;
  *)       die "install did not finish in time (last status: '$status')" ;;
esac

# --- 6. Verify services + version -------------------------------------------
log "verifying Veeam services and build"
build=$(run_cmd "(Get-Package -Name 'Veeam Backup & Replication Server' -EA SilentlyContinue | Select-Object -First 1 -ExpandProperty Version)" 2>/dev/null | tr -d '\r\n ')
svc=$(run_cmd '(Get-Service VeeamBackupSvc -EA SilentlyContinue).Status' 2>/dev/null | tr -d '\r\n ')
log "build=$build service=$svc"
if [[ "$build" == 13.1* && "$svc" == "Running" ]]; then
  ok "VBR $build installed; Veeam Backup Service running"
  state_put install.env VBR_BUILD "$build"
  state_put install.env INSTALL_STATE installed
else
  die "install not verified (build='$build' service='$svc')"
fi
