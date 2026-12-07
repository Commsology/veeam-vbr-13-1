# Start (or resume) the VBR ISO download on the VSI as a SYSTEM scheduled task, so it survives the WinRM session and reboots.
# Parameters are baked in by 04-fetch-artifacts.sh: __URL__ and __DEST__.
New-Item -ItemType Directory -Force -Path (Split-Path '__DEST__') | Out-Null
$cmd = "curl.exe -L -C - --retry 20 --retry-delay 10 -sS -o `"__DEST__`" `"__URL__`" ; Set-Content -Path `"__DEST__.status`" -Value `$LASTEXITCODE"
$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ("-NoProfile -NonInteractive -WindowStyle Hidden -Command " + '"' + ($cmd -replace '"','\"') + '"')
$p = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Remove-Item "__DEST__.status" -Force -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName 'VbrIsoDownload' -Action $a -Principal $p -Force | Out-Null
Start-ScheduledTask -TaskName 'VbrIsoDownload'
'STARTED'
