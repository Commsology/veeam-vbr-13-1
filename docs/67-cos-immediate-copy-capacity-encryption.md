# Copy VBR backups to IBM Cloud Object Storage, encrypted

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

An immediate backup copy job sent each new Hyper-V restore point to Object Storage within a minute, and a capacity tier copied backups there encrypted.

Time: 60 minutes, including two backup runs of about 10 minutes each.

![Architecture diagram: on the VBR server vbr131-ga-srv-01 in my-vpc, the repository vbr131-hv-repo holds the job vbr-hv-net for vbr-hv-lin01 and vbr-hv-win01; the backup copy job vbr-hv-net-imm in immediate copy (mirroring) mode, created in the console wizard, copies to the bucket vbr131-ga-copy-a657f7bb with Object Lock, folder vbr131-hv-imm, repository vbr131-hv-cos-imm with 1-day immutability: the full copy took 9.5 minutes and new points followed 42 seconds after the backup. Below, the scale-out repository vbr131-hv-sobr with the performance extent vbr131-hv-perf holds the job vbr-hv-sobr for vbr-hv-smb-lin01; its capacity tier, with the copy policy on and encryption with the password key, copied 1.5 GB encrypted to the bucket vbr131-ga-sobr-36e50f, folder vbr131-hv-cap, 19 seconds after the backup.](../images/overview/cos-immediate-capacity.drawio.svg)

Diagram: the two routes from local repositories to Object Storage. [Download the editable SVG](../images/overview/cos-immediate-capacity.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Immediate copy (mirroring)**: a backup copy job mode that copies every restore point as soon as the source job creates it. The other mode, periodic copy, copies the latest point on a schedule.
- **Capacity tier**: an Object Storage repository attached to a scale-out repository. With the copy policy, every new backup file is copied there as soon as it is created.
- **Capacity tier encryption**: VBR encrypts the data it uploads to the capacity tier with a password key, whether or not the backup job itself encrypts.
- **Object Lock**: an Object Storage bucket setting that keeps objects from being deleted or changed for a set time. VBR uses it for immutable backups.

## Pass conditions

- A backup copy job in immediate mode copies a Hyper-V job's new restore points to Object Storage without being started by hand.
- A scale-out repository's capacity tier copies a new backup to Object Storage with encryption on.

## Before you begin

- The VBR server, the repository `vbr131-hv-repo` and the job `vbr-hv-net` from [page 66](66-hyper-v-guest-network.md).
- An IBM Cloud Object Storage instance with HMAC credentials and two buckets in `eu-de`. Here `vbr131-ga-copy-a657f7bb` has Object Lock and `vbr131-ga-sobr-36e50f` does not; both are from [page 46](46-backup-copy-to-object-storage.md) and [page 50](50-scale-out-repository.md), with new folders.

## Step 1: Add the Object Storage repositories

```powershell
$ak = '<HMAC access key>'
$sk = '<HMAC secret key>'
$acct = Add-VBRAmazonAccount -AccessKey $ak -SecretKey $sk -Description 'COS HMAC for VBR 13.1 tests'
$conn = Connect-VBRAmazonS3CompatibleService -Account $acct -CustomRegionId eu-de -ConnectionType Direct -Force -ServicePoint https://s3.direct.eu-de.cloud-object-storage.appdomain.cloud
$f = New-VBRAmazonS3Folder -Connection $conn -Bucket (Get-VBRAmazonS3Bucket -Connection $conn -Name vbr131-ga-copy-a657f7bb) -Name vbr131-hv-imm
Add-VBRIBMCloudRepository -Name vbr131-hv-cos-imm -Connection $conn -AmazonS3Folder $f -EnableBackupImmutability -ImmutabilityMode BackupRetention -ImmutabilityPeriod 1
```

On the Object Lock bucket, the repository is refused without immutability: `Enable backup immutability because the S3 Object Lock feature is enabled on the selected bucket.` The second repository, `vbr131-hv-cos-cap` in folder `vbr131-hv-cap` of `vbr131-ga-sobr-36e50f`, was added the same way without immutability, in 23 seconds. <!-- ev: cos-repos -->

## Step 2: Create the immediate backup copy job

`Add-VBRBackupCopyJob` does not accept an Object Storage repository as the target: `Cannot convert the "vbr131-hv-cos-imm" value of type "Veeam.Backup.PowerShell.Infos.VBRIBMCloudRepository" to type "Veeam.Backup.Core.CBackupRepository".` Create the job in the console instead. <!-- ev: cos-imm-job -->

On **Home**, click **Backup Copy > Image-level backup**. Name the job `vbr-hv-net-imm` and keep **Immediate copy (mirroring)**.

![Name page of the New Backup Copy Job wizard with Immediate copy (mirroring) selected](../images/vbr-console/67-imm-name.png)

On **Objects**, click **Add > From jobs** and select `vbr-hv-net`. On **Target**, select `vbr131-hv-cos-imm`. The free space shows `N/A`.

![Target page with the repository vbr131-hv-cos-imm and 7 days of retention](../images/vbr-console/67-imm-target-cos.png)

Keep the defaults on **Data Transfer** and **Schedule** (**Any time (continuously)**), click **Apply**, keep **Enable the job when I click Finish** and click **Finish**.

## Step 3: Check the copies

The job started on its own when it was enabled, and copied the latest restore points of both VMs: 7.9 GB and 17.9 GB in 9 minutes 22 seconds, through the VBR server as the gateway to the repository. Then a backup of `vbr-hv-net` ended at 15:44:39 UTC, and at 15:45:21 UTC the copy job started an incremental session for the two new points, which ended with `Success` at 15:49:46 UTC. <!-- ev: cos-imm-run -->

![Backup copy job vbr-hv-net-imm: processed 7.7 GB, transferred 4.9 GB, Success](../images/vbr-console/67-imm-job-success.png)

The copy is listed under **Home > Backups > Object Storage (Copy)**.

![Object Storage (Copy) node with vbr-hv-net-imm](../images/vbr-console/67-object-storage-copy.png)

One finding from the source job: while the replica of `vbr-hv-win01` was failed over on [page 66](66-hyper-v-guest-network.md), its backup failed with `Cannot process the VM because the target VM state is failover.` The backup worked after the failover was undone. <!-- ev: cos-imm-run -->

## Step 4: Create a scale-out repository with an encrypted capacity tier

```powershell
$capPassword = ConvertTo-SecureString '<password>' -AsPlainText -Force
$key = Add-VBREncryptionKey -Password $capPassword -Description 'Capacity tier key for vbr131-hv-sobr'
$perf = Add-VBRBackupRepository -Name vbr131-hv-perf -Type WinLocal -Server (Get-VBRLocalhost) -Folder 'E:\Backups\hv-perf'
Add-VBRScaleOutBackupRepository -Name vbr131-hv-sobr -PolicyType DataLocality -Extent $perf -EnableCapacityTier -ObjectStorageRepository (Get-VBRObjectStorageRepository -Name vbr131-hv-cos-cap) -EnableCapacityTierCopyPolicy -EnableCapacityTierEncryption -CapacityTierEncryptionKey $key
```

The scale-out repository was created in 27 seconds. It reads `CapacityTierCopyPolicyEnabled: True` and `EncryptionEnabled: True`, and the console shows the same settings. <!-- ev: cos-cap-setup -->

![Capacity Tier page: copy backups to object storage as soon as they are created, and encrypt data uploaded to object storage with the capacity tier key](../images/vbr-console/67-capacity-tier-encryption.png)

## Step 5: Back up to the scale-out repository

```powershell
$vm = Find-VBRHvEntity -Name vbr-hv-lin01 | select -First 1
Add-VBRHvBackupJob -Name vbr-hv-sobr -Entity $vm -BackupRepository (Get-VBRBackupRepository -ScaleOut -Name vbr131-hv-sobr)
Start-VBRJob -Job (Get-VBRJob -Name vbr-hv-sobr)
```

The backup of `vbr-hv-smb-lin01` ended with `Success` at 14:58:56 UTC. The copy to the capacity tier started 19 seconds later and is not listed by `Get-VBRBackupSession`. Its log, `C:\ProgramData\Veeam\Backup\SOBR_Offload_vbr131-hv-sobr\Offload_vbr131-hv-sobr__Copy_.log`, shows the encryption step and the result:

```text
Begin: Preparing encryption for capacity tier vbr131-hv-sobr
Create user key wrapper UserKeyEncryption BackupKey: (with salt) [CryptoKey (Id='53fea9e7-e287-499e-833c-6dc57e46c801', ... KeyType='Passw...
Job session '2366ae2a-8f7c-4ee5-8207-8cb5db2d5429' has been completed, status: 'Success', '1.5 GB' of '1.5 GB' bytes, '1' storages in '1' tasks, '1' successful, '0' failed
```

<!-- ev: cos-cap-run -->

The backup is listed under **Home > Backups > Capacity Tier**.

![Capacity Tier node with vbr-hv-sobr](../images/vbr-console/67-capacity-tier-node.png)

## Step 6: Restore a VM from the immutable copy

Restore the newest copy of `vbr-hv-lin01` from the Object Storage repository to the standalone host, under a new name:

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-net-imm) | ? Name -eq 'vbr-hv-lin01' | sort CreationTime | select -Last 1
$h  = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-lin01-cosimm' -VMName vbr-hv-lin01-cosimm -PreserveVmID $false -PowerUp
```

The restore of the incremental copy from 28 November ended with `Success` in 81 seconds. The log shows `Restoring from vbr131-hv-cos-imm` and `Using mount server vbr131-ga-srv-0 (Windows) as a gateway for repository vbr131-hv-cos-imm`: the VBR server read the objects from the bucket and sent the disks to the host, 5.5 GB at 244 MB/s. The VM ran with a new VM ID and the heartbeat `OK`. <!-- ev: cos-imm-restore -->

## What was found

- **Immediate copy to Object Storage works for Hyper-V jobs**: new restore points were copied 42 seconds after the backup ended, with no schedule.
- **A VM restored from the immutable copy in Object Storage in 81 seconds**, with the VBR server as the gateway to the bucket.
- **The PowerShell cmdlet cannot create a backup copy job to Object Storage**; the console wizard can.
- **A bucket with Object Lock needs immutability on the repository**; VBR refuses it otherwise.
- **Capacity tier encryption uses a password key** and is applied when the data is uploaded, 19 seconds after the backup here.
- **A VM whose replica is failed over cannot be backed up** until the failover is undone or made permanent.

## Limits of this test

- A restore from a capacity tier copy is on [page 50](50-scale-out-repository.md) and [page 80](80-sobr-move-capacity-tier.md).
- The encrypted objects in the bucket were not read back to show that they are unreadable without the key.
- Capacity tier encryption with a KMS key was not tested, because no supported KMS server was available ([page 65](65-kms-key-protect.md)).

## Next steps

- Clean up: delete the VM `vbr-hv-lin01-cosimm` and its folder on `poc-s2d-bm-repl`. Delete the jobs `vbr-hv-net-imm` and `vbr-hv-sobr` and their backups, the scale-out repository `vbr131-hv-sobr`, the repositories `vbr131-hv-perf`, `vbr131-hv-cos-imm` and `vbr131-hv-cos-cap`, the encryption key and the Amazon account entry. Objects under Object Lock stay for 1 day after their retention ends.
- Back to [page 66](66-hyper-v-guest-network.md) for Hyper-V tests over a guest network.

## Where these come from

- [Capacity Tier](https://helpcenter.veeam.com/docs/vbr/userguide/capacity_tier.html)
- [Encryption for Capacity Tier](https://helpcenter.veeam.com/docs/vbr/userguide/encryption_for_capacity_tier.html)
- [Immutability for Capacity Tier](https://helpcenter.veeam.com/docs/vbr/userguide/immutability_capacity_tier.html)
