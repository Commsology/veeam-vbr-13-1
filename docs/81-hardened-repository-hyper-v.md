# Keep Hyper-V backups immutable on a VBR hardened repository

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

A VBR hardened repository on an IBM Cloud VSI refused to delete Hyper-V backups for 7 days, made a fast-clone synthetic full and restored a VM to a new host.

Time: 1 hour of work, plus a wait until the next server day for the synthetic full.

![Architecture diagram: the job vbr-hv-hrd on the VBR server vbr131-ga-srv-01 backs up vbr-hv-smb-lin01 from the cluster S2D-BM-CLUSTER to the repository vbr131-hv-hrd-repo on the VSI vbr131-ga-hrd-01, through the Veeam Data Mover on port 6162. The repository holds a full backup, an incremental and a synthetic full, each with the Linux immutable attribute; the synthetic full used 15 MB of new disk space through XFS fast clone. A delete from VBR was refused until 2026-12-07. On the server, root could not remove a backup file but could clear its immutable attribute. A restore of the incremental to the host POC-S2D-BM-DR01 under the new name vbr-hv-smb-lin01-hrd succeeded in 127 seconds.](../images/overview/hardened-repo-hyper-v.drawio.svg)

Diagram: the backup chain on the hardened repository, the refused delete and the restore to a new location. [Download the editable SVG](../images/overview/hardened-repo-hyper-v.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Hardened repository**: a VBR backup repository on a Linux server where VBR sets the Linux immutable attribute on backup files. VBR does not change or delete those files until the immutability period ends ([Hardened Repository](https://helpcenter.veeam.com/docs/vbr/userguide/hardened_repository.html?ver=13)).
- **Single-use credentials**: an SSH user name and password that VBR uses once, to deploy its Data Mover service on the server. VBR does not save them.
- **Immutable attribute**: a Linux file attribute, shown as `i` by `lsattr`. A file with it cannot be changed, renamed or deleted, even by root, until root clears the attribute with `chattr -i`.
- **Synthetic full backup**: a full backup that VBR builds on the repository from the existing full and incrementals, without reading the VM again.
- **Fast clone**: an XFS feature (reflink) that VBR uses for a synthetic full. The new file points to the blocks already on disk instead of copying them.

## Pass conditions

- VBR refuses to delete a backup from the repository before the immutability period ends.
- A synthetic full on the repository uses fast clone, and the new file is immutable.
- A VM restores from the repository to another host under a new name.

## Before you begin

- The Hyper-V cluster `S2D-BM-CLUSTER`, the VM `vbr-hv-smb-lin01` and the host `POC-S2D-BM-DR01.poc-s2d-bm.local`, added to VBR as on [page 53](53-hyper-v-hosts-and-first-backup.md).
- A Rocky Linux VSI with an XFS data volume, built by `scripts/09-provision-hardened-repo.sh` as on [page 45](45-hardened-repository.md). Before you run it, set `VBR_HRD_VBR_IP=<backup-server-ip>` and `VBR_HRD_WORKER_CIDR=<backup-server-subnet-cidr>` to the private address of the VBR server and the subnet that holds it. The security group must also allow ports 6162 and 2500-3300 from the Hyper-V hosts' subnet (here 10.10.0.0/16), because the Hyper-V hosts act as backup proxies and send data to the repository directly.

## Step 1: Add the server and the hardened repository

On the VBR server, in PowerShell 7, add the Linux server with single-use credentials, then the repository. `$pw` holds the password of `veeamhrd` from `state/vbr-hrd.env`, and `<hardened-repo-ip>` is the address from the same file.

```powershell
Add-VBRLinux -Name <hardened-repo-ip> -Description "Hardened repository (single-use credentials)" `
  -SSHUser veeamhrd -SSHPassword $pw -SSHElevateToRoot -SSHTempCredentials
Add-VBRBackupRepository -Name vbr131-hv-hrd-repo -Server (Get-VBRServer -Name <hardened-repo-ip>) `
  -Folder /mnt/veeam-hrd/repo -Type Hardened -EnableXFSFastClone -EnableBackupImmutability -ImmutabilityPeriod 7
```

Adding the server took 79 seconds, and `(Get-VBRCredentials | ? UserName -like '*veeamhrd*').Count` returns `0`: VBR kept no credentials. The repository was added in 20 seconds with `Type: LinuxHardened`, and `GetImmutabilitySettings()` shows `IsEnabled: True` and `IntervalDays: 7`. <!-- ev: hrd-add -->

Then remove the setup access on the server, as `vpcuser`, so the `veeamhrd` password no longer opens a shell:

```bash
sudo sh -c 'unlink /etc/ssh/sshd_config.d/00-veeam-hrd-setup.conf; systemctl reload sshd; unlink /etc/sudoers.d/veeamhrd'
```

<!-- ev: hrd-harden -->

## Step 2: Back up a Hyper-V VM to the repository twice

Create the job, set a synthetic full day, and run it twice: a full, then an incremental.

```powershell
$j = Add-VBRHvBackupJob -Name vbr-hv-hrd -Entity (Find-VBRHvEntity -Name vbr-hv-smb-lin01) `
  -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-hrd-repo)
Set-VBRJobAdvancedBackupOptions -Job $j -Algorithm Incremental -TransformFullToSynthetic:$true -TransformToSyntheticDays Sunday
Start-VBRJob -Job $j
Start-VBRJob -Job $j
```

Both runs ended with `Success`: the full in 3 minutes 39 seconds, the incremental in 1 minute 18 seconds. On the server, `sudo lsattr -R /mnt/veeam-hrd/repo` shows the `i` attribute on both backup files and not on the metadata file:

```text
----i----------------- /mnt/veeam-hrd/repo/vbr-hv-hrd/vbr-hv-smb-lin01...D2026-11-29T193512_C2FA.vbk
----i----------------- /mnt/veeam-hrd/repo/vbr-hv-hrd/vbr-hv-smb-lin01...D2026-11-29T193852_3B15.vib
---------------------- /mnt/veeam-hrd/repo/vbr-hv-hrd/vbr-hv-smb-lin01_FA1DC.vbm
```

The incremental did not make a synthetic full, although the server's day was Sunday, because the job had already made a full that day. <!-- ev: hrd-chain -->

## Step 3: Try to delete the backup

From VBR, delete the backup from disk:

```powershell
Remove-VBRBackup -Backup (Get-VBRBackup -Name vbr-hv-hrd) -FromDisk -Confirm:$false
```

The session `Backup Deletion Job` ended with `Warning` after 10 seconds. It deleted nothing: `Unable to delete 2 immutable backup files` and `Backup files can be deleted after 12/6/2026 8:10 PM`, server time. The backup is still listed with both restore points, and the files are unchanged on the server. <!-- ev: hrd-delete-refused -->

![Backup Deletion Job session: Warning, Unable to delete 2 immutable backup files, Backup files can be deleted after 12/6/2026 8:10 PM, 0 deleted, 1 warned](../images/vbr-console/81-delete-refused-immutable.png)

On the server, root cannot delete a backup file either. `sudo rm -f` of the full backup fails with `Operation not permitted`. But root can clear the attribute: `sudo chattr -i` on the same file succeeded. The attribute was set back with `chattr +i`. A hardened repository therefore depends on nobody having root access to the server: the IBM Cloud image gives `vpcuser` `sudo`, and anyone who holds the VSI's SSH key and can reach port 22 can remove the protection. <!-- ev: hrd-root -->

## Step 4: Restore the VM to a new location

Restore the incremental to another Hyper-V host, under a new name:

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-hrd) | ? Type -eq Increment
$h  = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'POC-S2D-BM-DR01.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-smb-lin01-hrd' -VMName vbr-hv-smb-lin01-hrd -PowerUp
```

The restore ended with `Success` in 127 seconds. It read 45 GB of disks (4.4 GB used) from `vbr131-hv-hrd-repo` at 80 MB/s, then powered on the VM, which ran with the Hyper-V heartbeat `OK`. Reading from an immutable file needs no change to the lock. <!-- ev: hrd-restore -->

![Restore session: Full VM Restore of vbr-hv-smb-lin01, Success, restoring from vbr131-hv-hrd-repo, 8 files to restore (45 GB)](../images/vbr-console/81-restore-new-location.png)

## Step 5: Make a synthetic full with fast clone

The job makes a synthetic full on the first run of the chosen day that has no full yet. On the next server day, set that day and run the job:

```powershell
$j = Get-VBRJob -Name vbr-hv-hrd
Set-VBRJobAdvancedBackupOptions -Job $j -Algorithm Incremental -TransformFullToSynthetic:$true -TransformToSyntheticDays (Get-Date).DayOfWeek
Start-VBRJob -Job $j
```

The run ended with `Success` in 3 minutes 47 seconds, and its log shows `Synthetic full backup created successfully [fast clone]`. The new full backup is 2,790,432,768 bytes, and carries the `i` attribute. The volume's used space grew from 4126 MB to 4141 MB: fast clone shared the existing blocks instead of writing 2.79 GB again. <!-- ev: hrd-synthetic -->

Finally, delete the port 22 rule from the VSI's security group. VBR reaches the repository through the Data Mover on port 6162 and does not need SSH. <!-- ev: hrd-rescan -->

## What was found

- **VBR refused to delete the backup for 7 days** after the last restore point, and reported the date the files can be deleted.
- **Root on the server could clear the immutable attribute**, so the protection holds only while nobody has root access.
- **A restore to a new host and name worked from the immutable files** in about 2 minutes.
- **The synthetic full used fast clone**: 15 MB of new space for a 2.79 GB file, and the new file was immutable.

## Limits of this test

- `vpcuser`'s `sudo` rights from the IBM Cloud image were left in place.
- Retention removing expired restore points after the lock ends was not waited for.
- No file was checked inside the restored VM.
- Instant Recovery from the hardened repository was not tested.

## Next steps

- Clean up: on `POC-S2D-BM-DR01`, delete the VM `vbr-hv-smb-lin01-hrd` and its folder `D:\Hyper-V\vbr-hv-smb-lin01-hrd`. Delete the job `vbr-hv-hrd`. The backup files stay until 2026-12-07 for the first two and 7 days after the synthetic full for the third. Deleting the VSI in IBM Cloud deletes its data volume and the backups on it, so IBM Cloud IAM decides who can delete them before then.
- The same repository type with ROVS VMs is on [page 45](45-hardened-repository.md).

## Where these come from

- [Hardened Repository](https://helpcenter.veeam.com/docs/vbr/userguide/hardened_repository.html)
- [How Immutability Works](https://helpcenter.veeam.com/docs/vbr/userguide/hardened_repository_immutability.html)
