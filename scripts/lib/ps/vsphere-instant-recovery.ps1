# Starts Instant Recovery of the newest restore point of one VM to an ESXi host, as run on the lab backup server (PowerShell 7).
# Refuses to start while a job runs. The VM stays powered off and its NICs stay disconnected unless -PowerOn is given (the adapters stay disconnected either way).
param([string]$VmName = 'vbr-guide-win01', [string]$EsxName = 'esx002.vmwnfs.ibmcloud.priv', [switch]$PowerOn)
Import-Module Veeam.Backup.PowerShell -WarningAction SilentlyContinue 3>$null
$busy = Get-VBRJob 3>$null | ? { $_.IsRunning }
if ($busy) { 'BUSY: ' + ($busy.Name -join ','); exit 1 }
$vc = Get-VBRServer -Name 10.134.54.3
$esx = Get-VBRServer -Name $EsxName
$rp = Get-VBRRestorePoint -Name $VmName | sort CreationTime | select -Last 1
'restore point: {0} {1} {2}' -f $rp.Name,$rp.CreationTime,$rp.Type
$folder = Find-VBRViFolder -Server $vc -Name vbr-guide-test | select -First 1
'folder: ' + $folder.Path
$ds = Find-VBRViDatastore -Server $esx -Name workload_share_GK3Of
'ds: ' + $ds.Name
$up = @{}; if ($PowerOn) { $up.PowerUp = $true }
$s = Start-VBRInstantRecovery @up -RestorePoint $rp -Server $esx -VMName "$VmName-ir" -Folder $folder -Datastore $ds -GenerateNewSystemUUID -Reason "vbr-guide T50 $VmName"
$s | fl * | Out-String -Width 200 | Select -First 40
