# Move older VBR backups to IBM Cloud Object Storage

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

A scale-out repository's move policy moved an inactive Hyper-V backup chain to Object Storage, and a VM restored from it with no local copy left.

Time: 30 minutes, including two backup runs of about 3 minutes each.

![Architecture diagram: on the VBR server vbr131-ga-srv-01, the job vbr-hv-sobr backs up vbr-hv-smb-lin01 from the cluster S2D-BM-CLUSTER to the scale-out repository vbr131-hv-sobr. Its performance extent vbr131-hv-perf (E:\Backups\hv-perf) holds the newest full backup. The offload moved the older chain, a full and an incremental, to the capacity tier vbr131-hv-cos-cap in the bucket vbr131-ga-sobr-36e50f, encrypted, in 46 seconds, and deleted the local files. Restore 1 of the moved incremental to poc-s2d-bm-repl took 1.8 MB from Object Storage and 1.6 GB of matching blocks from the local full. Restore 2, with the performance extent in maintenance mode, read 1.74 GB from Object Storage.](../images/overview/sobr-move-capacity-tier.drawio.svg)

Diagram: the move from the performance extent to the capacity tier, and the two restores. [Download the editable SVG](../images/overview/sobr-move-capacity-tier.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Move policy**: a capacity tier setting that moves backup files to Object Storage once they are older than the operational restore window, and deletes them from the performance tier.
- **Operational restore window**: the number of days a backup stays on the performance tier before the move policy can move it. Here it is 0 days.
- **Inactive backup chain**: a full backup and its incrementals once a newer full backup exists. The move policy moves only inactive chains; the chain that new incrementals still depend on stays local.
- **Dehydrated backup file**: the small metadata file VBR keeps on the performance tier in place of a moved file. The data blocks are in Object Storage.
- **Maintenance mode**: a state of a scale-out repository extent in which VBR does not read from it or write to it.

## Pass conditions

- The move policy removes an inactive chain from the performance extent and keeps its restore points available.
- A VM restores from a moved restore point when the performance extent cannot be read.

## Before you begin

- The scale-out repository `vbr131-hv-sobr`, its capacity tier `vbr131-hv-cos-cap` with the copy policy and encryption, and the job `vbr-hv-sobr` for `vbr-hv-smb-lin01`, from [page 67](67-cos-immediate-copy-capacity-encryption.md). The job had one full backup.
- The standalone Hyper-V host `poc-s2d-bm-repl.poc-s2d-bm.local` from [page 55](55-hyper-v-replication.md), as the restore target.

## Step 1: Turn on the move policy

The move policy is set with the rest of the capacity tier settings. The encryption key is passed again; the copy policy keeps its value.

```powershell
$s   = Get-VBRBackupRepository -ScaleOut -Name vbr131-hv-sobr
$cap = Get-VBRObjectStorageRepository -Name vbr131-hv-cos-cap
$key = Get-VBREncryptionKey | ? { "$($_.Id)" -eq "$($s.EncryptionKey)" }
Set-VBRScaleOutBackupRepository -Repository $s -EnableCapacityTier -ObjectStorageRepository $cap `
  -EnableCapacityTierMovePolicy -OperationalRestorePeriod 0 `
  -EnableCapacityTierEncryption -CapacityTierEncryptionKey $key
```

The command returned in 14 seconds. The repository then reads `CapacityTierMovePolicyEnabled: True`, `CapacityTierCopyPolicyEnabled: True` and `OperationalRestorePeriod: 0`. Comparing the key's `Id` to `EncryptionKey` without converting both to strings matches nothing, and the command fails with `Cannot validate argument on parameter 'CapacityTierEncryptionKey'. The argument is null.` <!-- ev: sobr-move-set -->

On the console, **Backup Infrastructure > Scale-out Repositories**, select the repository and click **Edit Scale-out Repository**. The **Capacity Tier** page shows both policies.

![Capacity Tier page: copy backups as soon as they are created, move backup files older than 0 days, encrypt data uploaded to object storage](../images/vbr-console/80-capacity-tier-move-policy.png)

## Step 2: Make the first chain inactive

The move policy moves a chain only after a newer full backup starts a new chain. Run an incremental, then an active full.

```powershell
$j = Get-VBRJob -Name vbr-hv-sobr
Start-VBRJob -Job $j
Start-VBRJob -Job $j -FullBackup
```

The incremental (133 MB) and the active full (1644 MB) both ended with `Success`, at 01:00:29 and 01:04:07 UTC. The performance extent then held the first full, the incremental and the new full. <!-- ev: sobr-move-run -->

## Step 3: Run the offload

```powershell
Start-VBRCapacityTierSync -Repository (Get-VBRBackupRepository -ScaleOut -Name vbr131-hv-sobr)
```

The session `vbr131-hv-sobr Offload` ran for 46 seconds and ended with `Success`. Its log, `C:\ProgramData\Veeam\Backup\SOBR_Offload_vbr131-hv-sobr\`, shows the move of the first chain:

```text
Move backup files older than 0 days
Using move archive policy
Dehydrating storage vbr-hv-smb-lin01...D2026-11-28T085543_1C8F.vbk
Replacing original storage with dehydrated storage
Invoke: Stg.RemoveFile { StgPath = E:\Backups\hv-perf\vbr-hv-sobr\vbr-hv-smb-lin01...D2026-11-28T085543_1C8F.vbk }
Dehydrating storage vbr-hv-smb-lin01...D2026-11-29T185833_A147.vib
Invoke: Stg.RemoveFile { StgPath = E:\Backups\hv-perf\vbr-hv-sobr\vbr-hv-smb-lin01...D2026-11-29T185833_A147.vib }
```

Afterwards the folder `E:\Backups\hv-perf\vbr-hv-sobr` held only the metadata file and the new full. `Get-VBRRestorePoint` still lists all three restore points. Under **Home > Backups > Capacity Tier**, `vbr-hv-smb-lin01` has 3 restore points: the two moved ones and the copy of the new full. <!-- ev: sobr-move-run -->

![Capacity Tier node: vbr-hv-sobr, vbr-hv-smb-lin01 with 3 restore points](../images/vbr-console/80-capacity-tier-node.png)

Every offload of this repository also logs `Legacy Capacity Tier offload logic is enforced by registry key`. No matching value is under the VBR registry key, and the move worked. <!-- ev: sobr-legacy-warning -->

## Step 4: Restore a moved restore point

Restore the moved incremental as a new VM on the standalone host. Without `-NICsEnabled`, the restored VM's network adapter is not connected.

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-sobr) | ? Type -eq Increment
$h  = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-smb-lin01-cap' -VMName vbr-hv-smb-lin01-cap -PowerUp
```

The restore took 87 seconds and ended with `Warning`, for `Cannot find backup files in performance tier`. It then restored from the capacity tier, but took most of the data from the local new full, whose blocks match:

```text
Restoring from capacity tier extents: vbr131-hv-cos-cap
1.8 MB downloaded from capacity tier, 1.6 GB copied from performance tier
Restore completed successfully
```

The restore agent's log names the source of the local blocks: `Replacing references to read-expensive blocks with blocks from '...D2026-11-29T190030_0DDB.vbk'`. The VM ran, with the Hyper-V heartbeat `OK`. <!-- ev: sobr-restore-smart -->

![Restore session log: restoring from capacity tier extents, 1.8 MB downloaded from capacity tier, 1.6 GB copied from performance tier](../images/vbr-console/80-restore-blocks-from-performance-tier.png)

## Step 5: Restore with the performance extent unavailable

Put the performance extent in maintenance mode, so the whole restore point must come from Object Storage, then restore again and take the extent out of maintenance mode.

```powershell
$e = Get-VBRRepositoryExtent -Repository (Get-VBRBackupRepository -ScaleOut -Name vbr131-hv-sobr) | ? Name -eq vbr131-hv-perf
Enable-VBRRepositoryExtentMaintenanceMode -Extent $e
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-smb-lin01-cap2' -VMName vbr-hv-smb-lin01-cap2 -PowerUp
Disable-VBRRepositoryExtentMaintenanceMode -Extent $e
```

The restore took 65 seconds and ended with `Warning`, for the same message. Only the Object Storage agent ran, and it downloaded 1,743,852,151 bytes (1.6 GiB). The capacity tier is encrypted with the key from page 67; the restore did not ask for a password, because the key is stored on the backup server. <!-- ev: sobr-restore-cap -->

![Restore session log: restoring from capacity tier extents, removing the original VM, restore completed successfully](../images/vbr-console/80-restore-capacity-tier-only.png)

The log also shows `Removing the original VM`. Both restores kept the source VM's ID, so the second restore treated the first restored VM, on the same host, as the original and removed it from Hyper-V. Its disk files stayed in `D:\Hyper-V\vbr-hv-smb-lin01-cap`. The source VM, on another host, was not changed. <!-- ev: sobr-restore-vmid -->

## What was found

- **The move policy moved the inactive chain and kept the active one local**: the first full and its incremental left the performance extent; the new full stayed.
- **A restore of a moved point reads matching blocks from the local tier first**: 1.8 MB came from Object Storage and 1.6 GB from the newer local full.
- **With the local extent unavailable, the restore read 1.6 GiB from Object Storage** and the VM started, from the encrypted capacity tier.
- **A restore under a new name keeps the source VM ID**, so a second restore to the same host removes the first restored VM and leaves its files.
- **Every offload logs a warning about legacy offload logic set by a registry key**; the move still worked.

## Limits of this test

- The offload was started by hand; the automatic offload was not waited for.
- No file was checked inside the restored VMs.
- The override policy, which moves backups early when the performance tier is nearly full, was not tested.
- Instant Recovery from the capacity tier was not tested.

## Next steps

- Clean up: on `poc-s2d-bm-repl`, delete the VM `vbr-hv-smb-lin01-cap2` and the folders `D:\Hyper-V\vbr-hv-smb-lin01-cap` and `D:\Hyper-V\vbr-hv-smb-lin01-cap2`. To stop moving backups, clear **Move backups to object storage** on the **Capacity Tier** page. The repository clean-up is on [page 67](67-cos-immediate-copy-capacity-encryption.md).
- Back to [page 50](50-scale-out-repository.md) for the scale-out repository basics.

## Where these come from

- [Scale-Out Backup Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/backup_repository_sobr.html)
- [Capacity Tier](https://helpcenter.veeam.com/docs/vbr/userguide/capacity_tier.html)
