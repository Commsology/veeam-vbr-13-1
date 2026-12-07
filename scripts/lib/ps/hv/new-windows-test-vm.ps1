# Runs on a Hyper-V host. Creates the Windows Server 2025 test VM vbr-hv-win01 (Generation 2) without an installer run:
# applies the Datacenter Evaluation (Desktop Experience) image from the evaluation ISO straight onto a new 40 GB VHDX,
# makes it bootable, and adds an answer file that skips the first-run screens, sets the Administrator password and,
# on first boot, formats the 10 GB data disk as D: and writes the marker files.
# Idempotent: does nothing if the VM exists.
# Variables set by hv_run: $GuestPassword, $VmRoot, $IsoShare (UNC path of the evaluation ISO), $ShareUser, $SharePassword.
$ErrorActionPreference = 'Stop'
$name = 'vbr-hv-win01'
if (Get-VM -Name $name -ErrorAction SilentlyContinue) { "EXISTS $name"; return }
$tpl = Join-Path (Split-Path $VmRoot) 'vbr-templates'
New-Item -ItemType Directory -Force $tpl | Out-Null
$iso = Join-Path $tpl 'WS2025-eval.iso'
# Explicit credentials, because this may run where its own credentials cannot be passed on to a second server.
$cred = New-Object PSCredential($ShareUser, (ConvertTo-SecureString $SharePassword -AsPlainText -Force))
New-PSDrive -Name isosrc -PSProvider FileSystem -Root (Split-Path $IsoShare) -Credential $cred | Out-Null
$src = Get-Item (Join-Path 'isosrc:\' (Split-Path $IsoShare -Leaf))
if (-not (Test-Path $iso) -or (Get-Item $iso).Length -ne $src.Length) {   # missing, or cut short by an interrupted copy
  Copy-Item $src.FullName "$iso.part"
  Move-Item "$iso.part" $iso -Force
}
Remove-PSDrive isosrc
"ISO $iso ready ($([int]($src.Length/1MB)) MB)"
$dir = Join-Path $VmRoot $name
New-Item -ItemType Directory -Force $dir | Out-Null
$os = Join-Path $dir "$name-os.vhdx"
$data = Join-Path $dir "$name-data1.vhdx"
foreach ($f in $os, $data) {   # disks left by an interrupted run; the VM does not exist, so nothing uses them
  if (Test-Path $f) { Dismount-VHD -Path $f -ErrorAction SilentlyContinue; Remove-Item -LiteralPath $f }
}
New-VHD -Path $data -SizeBytes 10GB -Dynamic | Out-Null
New-VHD -Path $os -SizeBytes 40GB -Dynamic | Out-Null

$img = Mount-DiskImage -ImagePath $iso -PassThru
$isoDrive = ($img | Get-Volume).DriveLetter
$wim = "$($isoDrive):\sources\install.wim"
$index = (Get-WindowsImage -ImagePath $wim | ? ImageName -like '*Datacenter*Desktop*' | select -First 1).ImageIndex
if (-not $index) { throw "no Datacenter (Desktop Experience) image in $wim" }

$disk = Mount-VHD -Path $os -Passthru | Get-Disk
Initialize-Disk -Number $disk.Number -PartitionStyle GPT
$efi = New-Partition -DiskNumber $disk.Number -Size 260MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
Format-Volume -Partition $efi -FileSystem FAT32 -NewFileSystemLabel System -Confirm:$false | Out-Null
$efi | Add-PartitionAccessPath -AssignDriveLetter
New-Partition -DiskNumber $disk.Number -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}' | Out-Null
$win = New-Partition -DiskNumber $disk.Number -UseMaximumSize -AssignDriveLetter
Format-Volume -Partition $win -FileSystem NTFS -NewFileSystemLabel Windows -Confirm:$false | Out-Null
$efiL = (Get-Partition -DiskNumber $disk.Number -PartitionNumber $efi.PartitionNumber).DriveLetter
$winL = $win.DriveLetter
Expand-WindowsImage -ImagePath $wim -Index $index -ApplyPath "$($winL):\" | Out-Null
& bcdboot "$($winL):\Windows" /s "$($efiL):" /f UEFI | Out-Null
if ($LASTEXITCODE -ne 0) { throw "bcdboot failed ($LASTEXITCODE)" }

$unattend = @"
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="specialize">
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <ComputerName>VBR-HV-WIN01</ComputerName>
      <TimeZone>GMT Standard Time</TimeZone>
    </component>
    <component name="Microsoft-Windows-TerminalServices-LocalSessionManager" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <fDenyTSConnections>false</fDenyTSConnections>
    </component>
  </settings>
  <settings pass="oobeSystem">
    <component name="Microsoft-Windows-International-Core" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <InputLocale>en-GB</InputLocale><SystemLocale>en-GB</SystemLocale><UILanguage>en-US</UILanguage><UserLocale>en-GB</UserLocale>
    </component>
    <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
      <OOBE><HideEULAPage>true</HideEULAPage><SkipMachineOOBE>true</SkipMachineOOBE><SkipUserOOBE>true</SkipUserOOBE><ProtectYourPC>3</ProtectYourPC></OOBE>
      <UserAccounts><AdministratorPassword><Value>$([Security.SecurityElement]::Escape($GuestPassword))</Value><PlainText>true</PlainText></AdministratorPassword></UserAccounts>
    </component>
  </settings>
</unattend>
"@
New-Item -ItemType Directory -Force "$($winL):\Windows\Panther" | Out-Null
Set-Content -Path "$($winL):\Windows\Panther\unattend.xml" -Value $unattend -Encoding UTF8
New-Item -ItemType Directory -Force "$($winL):\Windows\Setup\Scripts" | Out-Null
$first = @'
$d = Get-Disk | ? PartitionStyle -eq 'RAW' | select -First 1
if ($d) { Initialize-Disk -Number $d.Number -PartitionStyle GPT; New-Partition -DiskNumber $d.Number -UseMaximumSize -DriveLetter D | Format-Volume -FileSystem NTFS -NewFileSystemLabel data1 -Confirm:$false }
New-Item -ItemType Directory -Force C:\vbr-marker | Out-Null
Set-Content C:\vbr-marker\root.txt 'vbr-marker vbr-hv-win01 root v1' -NoNewline
Set-Content D:\marker.txt 'vbr-marker vbr-hv-win01 data1 v1' -NoNewline
'@
Set-Content -Path "$($winL):\Windows\Setup\Scripts\first-boot.ps1" -Value $first -Encoding ASCII
Set-Content -Path "$($winL):\Windows\Setup\Scripts\SetupComplete.cmd" -Value 'powershell -NoProfile -ExecutionPolicy Bypass -File %WINDIR%\Setup\Scripts\first-boot.ps1' -Encoding ASCII
Dismount-VHD -Path $os
Dismount-DiskImage -ImagePath $iso | Out-Null

$vm = New-VM -Name $name -Generation 2 -MemoryStartupBytes 4GB -VHDPath $os -Path $VmRoot
Set-VM -VM $vm -ProcessorCount 2 -AutomaticCheckpointsEnabled $false -Notes 'vbr_13_1 test VM; safe to delete'
Add-VMHardDiskDrive -VM $vm -Path $data
Get-VMNetworkAdapter -VM $vm | Disconnect-VMNetworkAdapter
Enable-VMIntegrationService -VM $vm -Name 'Guest Service Interface'
Start-VM -VM $vm
"CREATED $name"
