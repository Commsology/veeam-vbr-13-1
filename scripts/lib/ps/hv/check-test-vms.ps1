# Runs on a Hyper-V host. Prints one line per check: "PASS ..." or "FAIL ...". Read-only.
# Variables set by hv_run: $GuestPassword (Administrator password of the Windows test VM).
$ErrorActionPreference = 'Continue'
foreach ($name in 'vbr-hv-win01', 'vbr-hv-lin01') {
  $vm = Get-VM -Name $name -ErrorAction SilentlyContinue
  if (-not $vm) { "FAIL $name does not exist"; continue }
  if ($vm.State -eq 'Running') { "PASS $name is running" } else { "FAIL $name is $($vm.State)" }
  $hb = (Get-VMIntegrationService -VM $vm -Name Heartbeat).PrimaryStatusDescription
  if ($hb -eq 'OK') { "PASS $name heartbeat OK" } else { "FAIL $name heartbeat is '$hb'" }
  $data = @(Get-VMHardDiskDrive -VM $vm | ? Path -like '*-data1.vhdx').Count
  if ($data -eq 1) { "PASS $name has its data disk" } else { "FAIL $name has $data data disks, expected 1" }
  # The installer's own live system also answers the heartbeat, so a finished VM must also have no installer media left.
  $media = @(Get-VMDvdDrive -VM $vm | ? Path).Count + @(Get-VMHardDiskDrive -VM $vm | ? Path -like '*-cidata.vhdx').Count
  if ($media -eq 0) { "PASS $name has no installer media" } else { "FAIL $name still has installer media attached" }
}
if (Get-VM -Name vbr-hv-win01 -ErrorAction SilentlyContinue) {
  $cred = New-Object PSCredential('Administrator', (ConvertTo-SecureString $GuestPassword -AsPlainText -Force))
  try {
    $m = Invoke-Command -VMName vbr-hv-win01 -Credential $cred -ErrorAction Stop -ScriptBlock {
      (Get-Content C:\vbr-marker\root.txt -ErrorAction SilentlyContinue) + '|' + (Get-Content D:\marker.txt -ErrorAction SilentlyContinue)
    }
    if ($m -eq 'vbr-marker vbr-hv-win01 root v1|vbr-marker vbr-hv-win01 data1 v1') { "PASS vbr-hv-win01 markers read" } else { "FAIL vbr-hv-win01 markers are '$m'" }
  } catch { "FAIL vbr-hv-win01 PowerShell Direct: $($_.Exception.Message)" }
}
