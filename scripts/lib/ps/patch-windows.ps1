# Runs LOCALLY on the VSI as SYSTEM (via a scheduled task), NOT over WinRM.
# The Windows Update installer returns E_ACCESSDENIED under a WinRM network
# logon, so the orchestrator (04a) schedules this to run as SYSTEM instead.
# Writes one terminal status token to C:\vbr-patch\status.txt:
#   RUNNING | NO_UPDATES | INSTALLED <n> | REBOOT_REQUIRED <n> | ERROR <msg>
$ErrorActionPreference = "Stop"
$dir = "C:\vbr-patch"
New-Item -ItemType Directory -Force -Path $dir | Out-Null
$out = Join-Path $dir "status.txt"
$log = Join-Path $dir "patch.log"
Set-Content -Path $out -Value "RUNNING"
function Log($m) { Add-Content -Path $log -Value ("{0} {1}" -f (Get-Date -Format s), $m) }

try {
    $session  = New-Object -ComObject Microsoft.Update.Session
    $searcher = $session.CreateUpdateSearcher()
    $result   = $searcher.Search("IsInstalled=0 and Type='Software' and IsHidden=0")
    Log ("found " + $result.Updates.Count)

    if ($result.Updates.Count -eq 0) { Set-Content -Path $out -Value "NO_UPDATES"; return }

    $coll = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $result.Updates) {
        if (-not $u.EulaAccepted) { $u.AcceptEula() }
        $coll.Add($u) | Out-Null
        Log ("queued: " + $u.Title)
    }

    $downloader = $session.CreateUpdateDownloader()
    $downloader.Updates = $coll
    $downloader.Download() | Out-Null

    $toInstall = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $result.Updates) { if ($u.IsDownloaded) { $toInstall.Add($u) | Out-Null } }

    $installer = $session.CreateUpdateInstaller()
    $installer.Updates = $toInstall
    $r = $installer.Install()
    Log ("install resultCode=" + $r.ResultCode + " reboot=" + $r.RebootRequired)

    if ($r.RebootRequired) { Set-Content -Path $out -Value ("REBOOT_REQUIRED " + $toInstall.Count) }
    else                   { Set-Content -Path $out -Value ("INSTALLED " + $toInstall.Count) }
}
catch {
    Log ("ERROR " + $_.Exception.Message)
    Set-Content -Path $out -Value ("ERROR " + $_.Exception.Message)
}
