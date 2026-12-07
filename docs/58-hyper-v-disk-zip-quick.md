# Run VeeamZIP, quick backup and disk restore for Hyper-V VMs

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR ran a VeeamZIP and a quick backup of a Hyper-V VM, restored one virtual disk as a VHDX file, and browsed a Linux backup through a helper host.

Time: 60 minutes. Each backup and the disk restore take under 2 minutes. The Linux helper host is a new VSI, which takes about 10 minutes to create.

![Architecture diagram: in my-vpc, the VBR server vbr131-ga-srv-01, the Linux helper host VSI vbr131-ga-rky-01 (Rocky Linux 9.8, 10.251.0.5) and the repository vbr131-hv-repo. In my-hyperv-vpc, the Hyper-V host POC-S2D-BM-REPL with the VMs vbr-hv-lin01 and vbr-hv-win01, and the folder V:\vbr-disk-restore. Green arrow 1 and 2: VeeamZIP in 95 seconds and quick backup in 67 seconds from vbr-hv-lin01 to the repository. Orange arrow 3: disk restore of one disk of vbr-hv-win01 in 14 seconds, from the repository to a 10 GB dynamic VHDX on the host. Purple arrow 4: the repository mounts the Linux VM's disks on the helper host in 21 to 25 seconds. Dashed purple arrow 5: the copy of the listed files to the VBR server failed with Invalid target host.](../images/overview/hyper-v-disk-zip-quick.drawio.svg)

Diagram: what each test moved and where. [Download the editable SVG](../images/overview/hyper-v-disk-zip-quick.drawio.svg). It opens in draw.io.

## Terms used in this page

- **VeeamZIP**: a one-off full backup of a VM to a repository, outside any job. It is not part of a backup chain, and it is kept until it is deleted, or for the period set with `-AutoDelete`.
- **Quick backup**: a one-off incremental backup of one VM in an existing backup job. It adds a restore point to that job's backup chain and processes only the selected VM.
- **Virtual disk restore**: VBR writes one or more of a VM's disks from a restore point as files on a server, without restoring the VM. The console calls the session `Disk Export`.
- **Helper host**: a Linux server that VBR uses to mount the disks of a Linux VM backup, so that the files on them can be listed and restored. VBR connects to it over SSH.
- **Changed block tracking (CBT)**: a record of the blocks that changed in a VM disk since the last backup, so an incremental backup reads only those blocks.

## Pass conditions

- A VeeamZIP of `vbr-hv-lin01` and a quick backup of the same VM in the job `vbr-hv-onhost` both end with `Success`.
- A restore of one disk of `vbr-hv-win01` ends with `Success`, and the restored VHDX file holds the volume and a file that were in the VM at the time of the backup.
- A Linux file restore of `vbr-hv-lin01` through the helper host mounts the restore point and lists files from it.

## Before you begin

- The VBR server, the repository `vbr131-hv-repo` and the Hyper-V host `POC-S2D-BM-REPL` from [page 53](53-hyper-v-hosts-and-first-backup.md), with the job `vbr-hv-onhost` that backs up `vbr-hv-lin01`.
- The job `vbr-hv-app` and its backups of `vbr-hv-win01` from [page 57](57-hyper-v-application-aware.md). The VM's second disk, `vbr-hv-win01-data1.vhdx`, holds the volume `data1` with the file `D:\vbr-index-test\indexed-marker-57.txt`.
- The Windows entry of `POC-S2D-BM-REPL` in VBR from [page 56](56-hyper-v-smb3-offhost.md), which is the target of the disk restore.
- A Linux VSI in the same subnet as the VBR server, for the helper host. This page uses `vbr131-ga-rky-01`, a Rocky Linux 9 VSI at `10.251.0.5`, written `<linux-helper-ip>` in the commands; use the address of your own helper host. Its security group allows SSH (TCP 22) and all TCP from the VBR server's security group. The login user of the IBM Rocky Linux image is `vpcuser`, with the VSI's SSH key and passwordless `sudo`.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open.

## Step 1: Run a VeeamZIP backup

```powershell
$vm = Find-VBRHvEntity -Server (Get-VBRServer -Name 'poc-s2d-bm-repl.poc-s2d-bm.local' -Type HvServer) -Name 'vbr-hv-lin01'
Start-VBRZip -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm -Compression 5 -AutoDelete Never -RunAsync
```

The session `vbr-hv-lin01_2026-11-27T030026` ended with `Success` in 1 minute 35 seconds (09:00:26 to 09:02:01 UTC). The VM is 45 GB with 5.3 GB used. VBR read 5.7 GB and wrote 1.9 GB to the repository. The log shows `Changed block tracking is disabled`, because a VeeamZIP is always a full read, and `Primary bottleneck: Target`. <!-- ev: hv-zip -->

![History, Backup: the VeeamZIP session of vbr-hv-lin01, duration 01:35, processed 6 GB, transferred 1.9 GB, Success](../images/vbr-console/58-hyper-v-veeamzip-session.png)

## Step 2: Run a quick backup

```powershell
Start-VBRQuickBackup -VM $vm -Wait
```

The command returned after 68 seconds. It ran a session of the job `vbr-hv-onhost` named `vbr-hv-onhost (Incremental)`, which ended with `Success` in 1 minute 7 seconds (09:02:51 to 09:03:58 UTC). The log shows `Performing quick backup`, `Changed block tracking is enabled` and `1 VM processed successfully`. VBR read 170 MB and transferred 69 MB. <!-- ev: hv-quick -->

![History, Backup: the quick backup session of the job vbr-hv-onhost, duration 01:06, read 170.1 MB, Success](../images/vbr-console/58-hyper-v-quick-backup-session.png)

A quick backup processes only the named VM, even in a job with several VMs. A quick backup of `vbr-hv-lin01`, now on the cluster node `poc-s2d-bm-spik`, ran in the job `vbr-hv-net`, which also holds `vbr-hv-win01-fb`. The session `vbr-hv-net (Incremental)` ended with `Success` in 2 minutes (13:35:00 to 13:37:03 UTC), with `Performing quick backup` and `1 VM processed successfully`. It read 10.6 GB and transferred 6.2 GB. <!-- ev: hv-quick-multi -->

A VM that is in no job cannot be quick-backed-up. For `vbr-hv-lin01-vmm`, a restored VM in no job, the command fails at once with `Failed to perform quick backup for VM vbr-hv-lin01-vmm. Reason: VM is not added to any job or full backup not found`. <!-- ev: hv-quick-multi -->

## Step 3: Restore one virtual disk as a VHDX file

Pick the latest restore point of `vbr-hv-app` and the disk `vbr-hv-win01-data1.vhdx` in it, then restore that disk to a folder on the Hyper-V host.

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-app) | Sort CreationTime | Select -Last 1
$disk = Get-VBRFilesInRestorePoint -RestorePoint $rp | ? FileName -match 'data1\.vhdx$'
Start-VBRRestoreVirtualDisks -RestorePoint $rp -Server (Get-VBRServer -Type Windows -Name 'poc-s2d-bm-repl.poc-s2d-bm.local') -Path 'V:\vbr-disk-restore' -Files $disk -RestoreDiskType Vhdx -StorageFormat Dynamic -Reason 'Hyper-V test: restore one virtual disk of vbr-hv-win01 as a VHDX file on the replica host'
```

The module has no cmdlet only for Hyper-V disks: `Start-VBRRestoreVirtualDisks` takes the Hyper-V restore point. `-Server` is the Windows entry of the host, not its Hyper-V entry. The session ended with `Success` 14 seconds after the command started. Its log shows `Restoring Disk vbr-hv-win01-data1 (10 GB)` and `Disk export completed`. <!-- ev: hv-disk -->

![Exporting disk window: restore type Disk Export, Restoring Disk vbr-hv-win01-data1 (10 GB), Disk export completed, Success](../images/vbr-console/58-hyper-v-disk-export-log.png)

## Step 4: Check the restored disk on the host

Run on the Hyper-V host.

```powershell
$f = Get-ChildItem V:\vbr-disk-restore -Recurse -Filter *.vhdx | Select -First 1
Get-VHD -Path $f.FullName | Select VhdFormat,VhdType,Size,FileSize
Mount-VHD -Path $f.FullName -ReadOnly
Get-Content D:\vbr-index-test\indexed-marker-57.txt
Dismount-VHD -Path $f.FullName
```

The file is `V:\vbr-disk-restore\vbr-hv-win01_Disk_vbr-hv-win01-data1.vhdx`, a `Dynamic` `VHDX` of 10 GB that takes 164 MB on the host. Mounted read-only, it showed the NTFS volume `data1` as `D:`, and the marker file with its 54 bytes and its original text `page 57 index test`. <!-- ev: hv-disk -->

The same disk can be restored in the older VHD format and fully allocated, then attached to a VM. With `-RestoreDiskType Vhd -StorageFormat Fixed -Path 'D:\vbr-disk-restore-vhd'`, the restore ended with `Success` in 19 seconds (13:37:52 to 13:38:11 UTC). `Get-VHD` reads `VhdFormat: VHD`, `VhdType: Fixed`, 10 GB, and the file takes the full 10 GB. `Add-VMHardDiskDrive -VMName vbr-hv-win01-secure2 -ControllerType SCSI -Path <file>` attached it to the turned-off VM as SCSI 0:2. After the disk was detached again and mounted read-only on the host, it showed the NTFS volume `data1` with the folders `vbr-index-test` and `vbr-malware-test` and the file `marker.txt`. <!-- ev: hv-disk-vhd -->

## Step 5: Add the Linux helper host

Store the helper host's SSH key as a credential, then register the VSI as the helper host. `-ElevateToRoot` makes VBR use `sudo`.

```powershell
$c = Add-VBRCredentials -Type LinuxPubKey -User vpcuser -ElevateToRoot -PrivateKeyPath 'C:\ProgramData\vbr-hv\rky-01.key' -Description 'Hyper-V test: vpcuser key for the Linux mount server vbr131-ga-rky-01'
Remove-Item 'C:\ProgramData\vbr-hv\rky-01.key'
$h = New-VBRLinuxFileRestoreHelperHost -Name <linux-helper-ip> -Credentials $c -Force
```

The type is `LinuxPubKey`. A login as `root` was refused by the VSI, so the user is `vpcuser`. The helper host object returned in 2 seconds with the VSI's SSH fingerprint, an `ssh-rsa 3072` key. The key file is deleted from the VBR server once VBR holds the key. <!-- ev: hv-lflr-helper -->

## Step 6: Mount a Linux backup and list files

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-onhost) | ? Name -eq 'vbr-hv-lin01' | Sort CreationTime | Select -Last 1
$f = Start-VBRLinuxFileRestore -RestorePoint $rp -HelperHost $h -Reason 'Hyper-V test: Linux file restore through a helper host VSI'
$items = Get-VBRLinuxGuestItem -LinuxFlrObject $f -Path '/etc/hostname','/etc/os-release'
$items
```

On three runs the mount took 21 to 25 seconds. The log shows `Mounting restore point to host: [10.251.0.5]` and `Transmission agent has been started`. The listing returned `/etc/hostname` (13 bytes) and `/etc/os-release` (400 bytes) from the quick backup point of Step 2. <!-- ev: hv-lflr-mount -->

![Restore session window: Guest File Restore (Multi-OS) of vbr-hv-lin01, Mounting restore point to host 10.251.0.5, Transmission agent has been started, Success](../images/vbr-console/58-hyper-v-linux-flr-log.png)

## Step 7: Copy the files out, and why it failed here

```powershell
Copy-VBRLinuxGuestItem -Item $items -LinuxFlrObject $f -Server <target server> -TargetFolder <folder>
Stop-VBRLinuxFileRestore -LinuxFlrObject $f
```

`-Server` is mandatory. With the VBR server as the target, from `Get-VBRLocalhost` or from `Get-VBRServer -Type Windows`, the copy failed at once with `Invalid target host`. Veeam's example of this cmdlet copies to a managed Linux server. <!-- ev: hv-lflr-copy -->

Adding the helper VSI as a managed Linux server with `Add-VBRLinux` failed. VBR first installs its components, and the installation asks for packages from Extra Packages for Enterprise Linux (EPEL): `libmsi1`, `samba-client` and `samba-common-tools` for all components, and `ntfs-3g` for the mount components alone. The VSI has no route to the internet, so `dnf` could not reach the EPEL mirrors. No file was copied out of the backup on this page. <!-- ev: hv-lflr-copy -->

With the four packages installed (`samba-client` and `samba-common-tools` from Rocky Linux, `libmsi1` and `ntfs-3g` from EPEL), `Add-VBRLinux` added the VSI as a managed Linux server in 80 seconds. A helper host can then no longer be made from it (`Server '10.251.0.5' already exists in the database`); use it as the mount server instead:

```powershell
$srv = Get-VBRServer -Type Linux | ? Name -eq '<linux-helper-ip>'
$f = Start-VBRLinuxFileRestore -RestorePoint $rp -MountServer $srv
$items = Get-VBRLinuxGuestItem -LinuxFlrObject $f -Path '/etc/hostname','/etc/os-release'
Copy-VBRLinuxGuestItem -Item $items -LinuxFlrObject $f -Server $srv -TargetFolder '/tmp/vbr-flr-copy'
```

The mount took 9 seconds and listed both files (13 and 400 bytes). The copy to the same managed server failed after 2 seconds with `Failed to construct ClientAgentProtocol`, so copying Linux files out through PowerShell is still not shown. <!-- ev: hv-lflr-managed -->

Run without `-Server`, `Copy-VBRLinuxGuestItem` waits for the missing value, so a script left the restore session open until it was stopped two hours later. The console lists that session as `Failed` with `Session became orphaned`.

![History, Restore: the Disk Export session of vbr-hv-win01, and the Guest File Restore sessions of vbr-hv-lin01, one Failed](../images/vbr-console/58-hyper-v-restore-history.png)

## Step 8: Restore a VM from a VeeamZIP

Run a VeeamZIP that VBR deletes after a week, then restore the VM from it to the standalone host under a new name. `Get-VBRBackup` does not list VeeamZIP backups; find the restore point by VM name and take the one whose backup is named after the VeeamZIP session.

```powershell
$vm = Find-VBRHvEntity -Name vbr-hv-lin01 | select -First 1
Start-VBRZip -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm -Compression 5 -AutoDelete In1Week
$rp = Get-VBRRestorePoint -Name vbr-hv-lin01 | ? { $_.GetBackup().Name -like 'vbr-hv-lin01_2026-11-30*' }
$h  = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-lin01-zip2' -VMName vbr-hv-lin01-zip2 -PreserveVmID $false -PowerUp
```

The VeeamZIP ended with `Success` in 2 minutes 34 seconds, and its log shows `Scheduled deletion date: 12/7/2026`. VBR wrote it to `E:\Backups\hv\VeeamZIP\` as a 4,196 MB `.vbk`, in a backup named `vbr-hv-lin01_2026-11-30T003434 - vbr-hv-lin01`. `Get-VBRBackup` returned 11 backups, none of them this one; `Get-VBRRestorePoint -Name vbr-hv-lin01` found it. The restore ended with `Success` in 3 minutes 37 seconds, read `Restoring from vbr131-hv-repo`, and the VM ran with a new VM ID and the heartbeat `OK`. <!-- ev: hv-zip-restore -->

## Step 9: Encrypt a VeeamZIP and restore from it

`Start-VBRZip -EncryptionKey` encrypts the backup file with a VBR encryption key. The key is a password stored on the VBR server; VBR cannot read the backup without it.

```powershell
$key = Get-VBREncryptionKey | ? Description -eq 'VeeamZIP test key'
$vm  = Find-VBRHvEntity -Name vbr-hv-smb-lin01 | select -First 1
Start-VBRZip -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm -Compression 5 -AutoDelete In1Week -EncryptionKey $key
```

The VeeamZIP ended with `Success` in 7 minutes 16 seconds (18:02:49 to 18:10:05 UTC) and logged `Backup file will be encrypted`. VBR wrote a 4,530 MB `.vbk`. The backup reports `IsBackupWithEncryption: True` and `EncryptionState: Decrypted`, because the key is on this server so VBR can open the file. The unencrypted backup of `vbr-hv-smb` reports `EncryptionState: Unencrypted`. <!-- ev: hv-zip-encrypted -->

A restore from the encrypted VeeamZIP needed no password prompt or parameter. It ended with `Success` in 3 minutes 48 seconds (19:10:12 to 19:14:00 UTC), restored the 45.2 GB of eight files, and wrote a VM with its network adapter disconnected, as `-NICsEnabled $false` asked. <!-- ev: hv-zip-encrypted-restore -->

`Remove-VBREncryptionKey` refused to delete the key while the VeeamZIP used it: `Unable to delete passwords that are currently in use`. The VeeamZIP was then removed from the VBR configuration with `Remove-VBRBackup`, which leaves the `.vbk` file on disk, and the key was removed. `Import-VBRBackup -FileName <the .vbk> -Server <the VBR server>` returned nothing, and the backup and its restore point did not come back in the configuration, with the key removed or after the key was added again with its password. `Sync-VBRBackupRepository` did not bring it back either. <!-- ev: hv-zip-key-removed -->

The console's Import Backup wizard did bring the file back. The Backup Import session ended with `Warning` because the backup is encrypted, and the backup appeared under Home > Backups > Disk (Encrypted) as `VeeamZIP`. That node offers only `Specify Password` and `Delete from Disk`, and a restore was not offered. The Specify Password window showed the key description `VeeamZIP test key` as its hint. A wrong password made the Backup Decryption session fail with `Invalid password`. The correct password made it end with `Success` in 10 seconds (11:04:36 to 11:04:46 UTC), and the backup moved to the normal Disk node with its restore point. A restore from that restore point to a new VM on poc-s2d-bm-repl then ended with `Success` in 3 minutes 52 seconds, restoring the same 45.2 GB of eight files. <!-- ev: hv-zip-console-import -->

![Home, Backups, Disk (Encrypted): the imported VeeamZIP is listed, and the ribbon offers only Specify Password and Delete from Disk](../images/vbr-console/58-zip-encrypted-locked.png)

![Specify Password window with the hint VeeamZIP test key](../images/vbr-console/58-zip-specify-password.png)

![Backup Decryption session, Failed: Invalid password](../images/vbr-console/58-zip-invalid-password.png)

![Backup Decryption session, Success: Backup file has been successfully repaired, then the backup import](../images/vbr-console/58-zip-password-accepted.png)

## What was found

- **VeeamZIP and quick backup work for a Hyper-V VM from PowerShell.** The VeeamZIP is a full read with no changed block tracking. The quick backup is an incremental in the VM's job and read 170 MB.
- **A VM restores from a VeeamZIP, but `Get-VBRBackup` does not list VeeamZIP backups.** Find the restore point by VM name instead. `-AutoDelete In1Week` set a deletion date 7 days ahead.
- **One disk of a Hyper-V VM was restored as a VHDX file in 14 seconds, and as a fixed VHD in 19 seconds.** Each restored disk held the volume and the files from the backup, and the VHD attached to a VM.
- **An encrypted VeeamZIP restores without a password while its key is on the VBR server.** The backup reports `EncryptionState: Decrypted`.
- **A quick backup runs only the named VM, in one of its jobs, and needs the VM to be in a job.**
- **A Linux helper host VSI mounts a Linux VM's backup in under 30 seconds and lists its files.**
- **Copying the listed files out did not work in this lab.** A Windows target fails with `Invalid target host`. A Linux target must be a managed Linux server, and its components need EPEL packages that a VSI with no internet access cannot download.

## Limits of this test

- The Linux files were not copied, so a full Linux file restore is not shown. With the packages installed and the VSI managed, the copy failed with `Failed to construct ClientAgentProtocol`, and its cause was not found.
- The restore of Linux files to the original VM (`Start-VBRLinuxGuestItemRestore`) was not run. It connects to the guest over the network, and the test VMs had no guest network on this page. [Page 66](66-hyper-v-guest-network.md) restores a file into a VM over a guest network.
- The first VeeamZIP was kept with `-AutoDelete Never`.
- The encrypted VeeamZIP was restored only with its key on the server. A restore on a server that does not hold the key, which asks for the password, was not run.

## Next steps

- Clean up: delete the VeeamZIP backup `vbr-hv-lin01_2026-11-27T030026` (the second VeeamZIP deletes itself on 7 December 2026), the VM `vbr-hv-lin01-zip2` and its folder on `poc-s2d-bm-repl`, the folders `V:\vbr-disk-restore` and `D:\vbr-disk-restore-vhd` on the host, the credentials `vpcuser` in VBR, and the VSI `vbr131-ga-rky-01` with its security group and the rule on the VBR server's security group that allows it.
- Back to [page 57](57-hyper-v-application-aware.md) for application-aware backup through PowerShell Direct.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
