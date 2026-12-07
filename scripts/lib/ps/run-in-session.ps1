# Runs a script file inside the logged-on Administrator desktop (RDP session) as a one-shot scheduled task, then prints its output file.
# WinRM runs in session 0 and cannot touch the desktop; a task with /IT runs in the interactive session.
param([Parameter(Mandatory)][string]$Script, [string]$ScriptArgs = '', [string]$Result = 'E:\Automation\ui-dump.txt')
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force E:\Automation | Out-Null
Remove-Item $Result -ErrorAction SilentlyContinue
$task = 'VbrUiStep'
$ErrorActionPreference = "Continue"; schtasks /Delete /TN $task /F 2>&1 | Out-Null; $ErrorActionPreference = "Stop"
$cmd = "powershell.exe -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -File $Script $ScriptArgs"
schtasks /Create /TN $task /TR $cmd /SC ONCE /ST 00:00 /RU Administrator /IT /RL HIGHEST /F | Out-Null
schtasks /Run /TN $task | Out-Null
for ($i = 0; $i -lt 900 -and -not (Test-Path $Result); $i++) { Start-Sleep 1 }
schtasks /Delete /TN $task /F | Out-Null
if (Test-Path $Result) { Get-Content $Result } else { if (Test-Path E:\Automation\task.log) { Get-Content E:\Automation\task.log }; throw "no output at $Result" }
