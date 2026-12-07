# Runs on a Hyper-V host. Phase 2 of vbr-hv-lin01: once the installer has powered the VM off, removes the installer
# ISO and the CIDATA disk, boots from the OS disk and waits for the heartbeat. Idempotent.
$ErrorActionPreference = 'Stop'
$vm = Get-VM -Name vbr-hv-lin01
if ($vm.State -eq 'Running' -and -not (Get-VMDvdDrive -VM $vm)) { "ALREADY-FINISHED"; return }
if ($vm.State -ne 'Off') { "WAITING installer still running (state $($vm.State))"; return }
Get-VMDvdDrive -VM $vm | Remove-VMDvdDrive
Get-VMHardDiskDrive -VM $vm | ? Path -like '*-cidata.vhdx' | % { $p = $_.Path; Remove-VMHardDiskDrive -VMHardDiskDrive $_; Remove-Item $p }
Set-VMFirmware -VM $vm -FirstBootDevice (Get-VMHardDiskDrive -VM $vm | ? Path -like '*-os.vhdx')
Start-VM -VM $vm
$t = 0
while ((Get-VMIntegrationService -VM $vm -Name Heartbeat).PrimaryStatusDescription -ne 'OK' -and $t -lt 300) { Start-Sleep 10; $t += 10 }
"FINISHED heartbeat=" + (Get-VMIntegrationService -VM $vm -Name Heartbeat).PrimaryStatusDescription
