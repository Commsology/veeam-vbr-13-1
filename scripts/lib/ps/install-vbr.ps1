# Runs ON the VSI as Administrator (via a scheduled task) so the Veeam silent
# installer runs detached from the WinRM session (a 10-20 min install would
# otherwise risk a WinRM timeout) and under a local admin account (Veeam's
# silent install refuses to run as LocalSystem).
# Writes progress to C:\vbr-install\status.txt: RUNNING | DONE <exit> | ERROR <msg>
param(
    [Parameter(Mandatory = $true)][string]$InstallerPath,
    [Parameter(Mandatory = $true)][string]$AnswerFile,
    [string]$LogFolder = "C:\vbr-install\logs"
)
$ErrorActionPreference = "Stop"
$dir = "C:\vbr-install"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
New-Item -ItemType Directory -Force -Path $LogFolder | Out-Null
$out = Join-Path $dir "status.txt"
Set-Content -Path $out -Value "RUNNING"
try {
    $p = Start-Process -FilePath $InstallerPath `
        -ArgumentList @("/AnswerFile", "`"$AnswerFile`"", "/LogFolder", "`"$LogFolder`"", "/SkipNetworkLogonErrors") `
        -Wait -PassThru -NoNewWindow
    Set-Content -Path $out -Value ("DONE " + $p.ExitCode)
}
catch {
    Set-Content -Path $out -Value ("ERROR " + $_.Exception.Message)
}
