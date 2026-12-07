#!/usr/bin/env bash
# Stage 5b: install the Veeam Plug-in for KubeVirt 13.1.0.431 (Windows) on the VBR server, silently.
# Source: https://helpcenter.veeam.com/docs/vbr/userguide/vkp_install_plugin.html. Needs the zip in E:\Install (04-fetch-artifacts.sh).
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/winrm.sh"
PLUGIN_URL="${VEEAM_PLUGIN_URL:-https://download2.veeam.com/VBR/v13/VeeamPluginKubeVirt_13.1.0.431.zip}"
if bash "$SCRIPT_DIR/06-check-plugin.sh" >/dev/null 2>&1; then ok "plug-in already installed"; exit 0; fi
pw_esc="${VBR_ADMIN_PASSWORD//\'/\'\'}"
tmp=$(mktemp -t vbrplugin.XXXXXX.ps1); trap 'rm -f "$tmp"' EXIT
cat > "$tmp" <<PS
\$ErrorActionPreference='Stop'
\$z='E:\Install\VeeamPluginKubeVirt_13.1.0.431.zip'
if(-not (Test-Path \$z)){ curl.exe -L -sS -o \$z '$PLUGIN_URL' }
Expand-Archive -Path \$z -DestinationPath 'E:\Install\kubevirt-plugin' -Force
\$exe=(Get-ChildItem 'E:\Install\kubevirt-plugin' -Recurse -Filter *.exe | Select-Object -First 1).FullName
if(-not \$exe){ 'PLUGIN=failed: no .exe in the zip'; return }
'EXE=' + \$exe
Get-Process 'Veeam.Backup.Shell' -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue
\$tn='kubevirt-plugin-install'
Unregister-ScheduledTask -TaskName \$tn -Confirm:\$false -EA SilentlyContinue
\$a=New-ScheduledTaskAction -Execute \$exe -Argument '/silent /accepteula /acceptthirdpartylicenses /acceptlicensingpolicy /acceptrequiredsoftware'
Register-ScheduledTask -TaskName \$tn -Action \$a -User 'Administrator' -Password '$pw_esc' -RunLevel Highest | Out-Null
Start-ScheduledTask -TaskName \$tn
\$deadline=(Get-Date).AddMinutes(15)
do{ Start-Sleep 8; \$s=(Get-ScheduledTask -TaskName \$tn).State } while(\$s -ne 'Ready' -and (Get-Date) -lt \$deadline)
'RESULT=' + (Get-ScheduledTaskInfo -TaskName \$tn).LastTaskResult
Unregister-ScheduledTask -TaskName \$tn -Confirm:\$false -EA SilentlyContinue
PS
winrm_file "$tmp"
bash "$SCRIPT_DIR/06-check-plugin.sh"
