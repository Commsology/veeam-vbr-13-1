# Runs on a Hyper-V host. Starts a long script as a one-off scheduled task (as SYSTEM), so it keeps running after the
# remote session ends; output goes to C:\ProgramData\vbr-hv\<task>.log and the exit status to <task>.done.
# Variables: $TaskName, $ScriptB64 (the script, UTF-8, base64), $VarsB64 (variable lines to put in front, base64).
$ErrorActionPreference = 'Stop'
$dir = 'C:\ProgramData\vbr-hv'
New-Item -ItemType Directory -Force $dir | Out-Null
$ps1 = Join-Path $dir "$TaskName.ps1"; $log = Join-Path $dir "$TaskName.log"; $done = Join-Path $dir "$TaskName.done"
Remove-Item $log, $done -ErrorAction SilentlyContinue
$vars = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($VarsB64))
$body = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($ScriptB64))
$runner = @"
`$ErrorActionPreference = 'Stop'
`$ProgressPreference = 'SilentlyContinue'
$vars
try {
  & {   # a script block, so an early 'return' in the script ends only the script and the status is still written
$body
  }
  Set-Content '$done' 'OK'
} catch {
  "ERROR: `$(`$_.Exception.Message)" | Out-File -Append '$log'
  Set-Content '$done' 'FAILED'
} finally {
  Remove-Item -LiteralPath '$ps1' -ErrorAction SilentlyContinue   # it holds the variables, which can include passwords
  Unregister-ScheduledTask -TaskName 'vbr-hv-$TaskName' -Confirm:`$false -ErrorAction SilentlyContinue
}
"@
Set-Content -Path $ps1 -Value $runner -Encoding UTF8
$action = New-ScheduledTaskAction -Execute powershell.exe -Argument "-NoProfile -ExecutionPolicy Bypass -Command `"& '$ps1' *>> '$log'`""
Register-ScheduledTask -TaskName "vbr-hv-$TaskName" -Action $action -User SYSTEM -RunLevel Highest -Force | Out-Null
Start-ScheduledTask -TaskName "vbr-hv-$TaskName"
"STARTED $TaskName"
