# Creates a backup job for one vSphere VM in the NFS repository and starts it, as run on the lab backup server (PowerShell 7).
# Refuses to start while another job runs. The vCenter Server is in the backup infrastructure under its IP.
param([string]$VmName = 'vbr-guide-win01', [string]$JobName = 'vbr-guide-vs-win')
Import-Module Veeam.Backup.PowerShell -WarningAction SilentlyContinue 3>$null
$vc = Get-VBRServer -Name 10.134.54.3
$vm = Find-VBRViEntity -Name $VmName -Server $vc
$vm | % { '{0} | {1} | {2}' -f $_.Name,$_.Type,$_.Path }
$repo = Get-VBRBackupRepository -Name vbr131-ga-nfs-repo
$j = Add-VBRViBackupJob -Name $JobName -Entity $vm -BackupRepository $repo -Description "vbr-guide test of vSphere backup, $VmName"
$busy = Get-VBRJob 3>$null | ? { $_.IsRunning }
if ($busy) { 'BUSY: ' + ($busy.Name -join ','); exit 1 }
$j | Start-VBRJob -RunAsync | % { '{0} {1}' -f $_.JobName,$_.State }
