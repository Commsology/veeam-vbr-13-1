# Runs on a Hyper-V host. Phase 1 of the Ubuntu 24.04 test VM vbr-hv-lin01 (Generation 2): downloads the official
# Ubuntu Server ISO (checked against Ubuntu's SHA256SUMS), makes a 40 GB OS disk, a 5 GB data disk and a small FAT
# disk labelled CIDATA that carries the autoinstall answers, and boots the installer. The installer powers the VM
# off when it is done; finish-linux-test-vm.ps1 then removes the installer media and starts the VM.
# The installer asks "Continue with autoinstall?" once; answer it with send-keys.ps1 (Text='yes').
# Idempotent: does nothing if the VM exists. Variables set by hv_run: $PasswordHash (SHA-512 crypt), $VmRoot.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$name = 'vbr-hv-lin01'
if (Get-VM -Name $name -ErrorAction SilentlyContinue) { "EXISTS $name"; return }
$tpl = Join-Path (Split-Path $VmRoot) 'vbr-templates'
New-Item -ItemType Directory -Force $tpl | Out-Null

$rel = 'https://releases.ubuntu.com/noble'
$raw = [Text.Encoding]::ASCII.GetString((Invoke-WebRequest "$rel/SHA256SUMS" -UseBasicParsing).RawContentStream.ToArray())
$sums = $raw -split "`n" | % { $_.Trim() } | ? { $_ -match 'live-server-amd64\.iso$' } | select -First 1
if (-not $sums) { throw "no live-server ISO listed in $rel/SHA256SUMS" }
$sha, $file = $sums -split '\s+\*?', 2
$iso = Join-Path $tpl $file
if (-not (Test-Path $iso) -or (Get-FileHash $iso -Algorithm SHA256).Hash -ne $sha.ToUpper()) {
  Invoke-WebRequest "$rel/$file" -OutFile $iso -UseBasicParsing
  if ((Get-FileHash $iso -Algorithm SHA256).Hash -ne $sha.ToUpper()) { throw "SHA-256 of $file does not match SHA256SUMS" }
}
"ISO $file verified"

$dir = Join-Path $VmRoot $name
New-Item -ItemType Directory -Force $dir | Out-Null
$os = Join-Path $dir "$name-os.vhdx";      New-VHD -Path $os -SizeBytes 40GB -Dynamic | Out-Null
$data = Join-Path $dir "$name-data1.vhdx"; New-VHD -Path $data -SizeBytes 5GB -Dynamic | Out-Null

$seed = Join-Path $dir "$name-cidata.vhdx"
New-VHD -Path $seed -SizeBytes 64MB -Fixed | Out-Null
$d = Mount-VHD -Path $seed -Passthru | Get-Disk
Initialize-Disk -Number $d.Number -PartitionStyle MBR
$p = New-Partition -DiskNumber $d.Number -UseMaximumSize -AssignDriveLetter
Format-Volume -Partition $p -FileSystem FAT32 -NewFileSystemLabel CIDATA -Confirm:$false | Out-Null
$root = "$($p.DriveLetter):\"
Set-Content -Path "$root\meta-data" -Value "instance-id: $name-install" -NoNewline -Encoding ascii
$userData = @'
#cloud-config
autoinstall:
  version: 1
  locale: en_GB.UTF-8
  keyboard: {layout: gb}
  identity: {hostname: vbr-hv-lin01, username: veeam, password: '__HASH__'}
  ssh: {install-server: true, allow-pw: true}
  storage:
    layout: {name: direct, match: {size: largest}}
  late-commands:
    - mkdir -p /target/var/lib/vbr-marker
    - echo 'vbr-marker vbr-hv-lin01 root v1' > /target/var/lib/vbr-marker/root.txt
    - |
      for d in /dev/sd?; do
        if [ "$(lsblk -bdno SIZE $d)" = "5368709120" ]; then
          sgdisk -o -n 1:0:0 $d && sleep 2 && mkfs.ext4 -F -L data1 ${d}1
          mkdir -p /target/data1 && mount ${d}1 /target/data1
          echo 'vbr-marker vbr-hv-lin01 data1 v1' > /target/data1/marker.txt
          echo 'LABEL=data1 /data1 ext4 defaults,nofail 0 2' >> /target/etc/fstab
          umount /target/data1
        fi
      done
    - echo 'veeam ALL=(ALL) NOPASSWD:ALL' > /target/etc/sudoers.d/veeam
  shutdown: poweroff
'@
Set-Content -Path "$root\user-data" -Value (($userData -replace '__HASH__', $PasswordHash) -replace "`r`n", "`n") -NoNewline -Encoding ascii
Dismount-VHD -Path $seed

$vm = New-VM -Name $name -Generation 2 -MemoryStartupBytes 4GB -VHDPath $os -Path $VmRoot
Set-VM -VM $vm -ProcessorCount 2 -AutomaticCheckpointsEnabled $false -Notes 'vbr_13_1 test VM; safe to delete'
Set-VMFirmware -VM $vm -SecureBootTemplate MicrosoftUEFICertificateAuthority
Add-VMHardDiskDrive -VM $vm -Path $data
Add-VMHardDiskDrive -VM $vm -Path $seed
$dvd = Add-VMDvdDrive -VM $vm -Path $iso -Passthru
Set-VMFirmware -VM $vm -FirstBootDevice $dvd
Get-VMNetworkAdapter -VM $vm | Disconnect-VMNetworkAdapter
Start-VM -VM $vm
"INSTALLING $name"
