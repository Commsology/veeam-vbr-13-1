# Initialise the first raw disk as drive E: (NTFS, label VeeamData). Safe to re-run: does nothing if E: exists.
if (Get-Volume -DriveLetter E -ErrorAction SilentlyContinue) { 'E: already present'; exit 0 }
$d = Get-Disk | Where-Object { $_.PartitionStyle -eq 'RAW' -and $_.Size -gt 10GB } | Select-Object -First 1
if (-not $d) { Write-Error 'no raw disk found'; exit 1 }
Initialize-Disk -Number $d.Number -PartitionStyle GPT | Out-Null
New-Partition -DiskNumber $d.Number -UseMaximumSize -DriveLetter E | Out-Null
Format-Volume -DriveLetter E -FileSystem NTFS -NewFileSystemLabel VeeamData -Confirm:$false | Out-Null
'E: ready, ' + [math]::Round((Get-Volume E).Size/1GB) + ' GB'
