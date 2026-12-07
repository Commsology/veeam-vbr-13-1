# Back up ROVS VMs to a Veeam scale-out repository with COS

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-19 -->

A ROVS VM backup on a scale-out repository was copied to IBM Cloud Object Storage within a minute, and a restore read it from Object Storage.

Time: 45 minutes.

![The VM vbr-t59rst01 is backed up by the Veeam server into the scale-out repository vbr131-ga-sobr. Its performance tier is the NFS repository vbr131-ga-nfs-ext2. Its capacity tier is the Object Storage repository vbr131-ga-cos-sobr, which holds a copy of each backup file.](../images/overview/50-scale-out-repository.drawio.svg)

Diagram: the VM, the scale-out repository with its two tiers, and the copy to Object Storage. [Download the editable SVG](../images/overview/50-scale-out-repository.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Object Storage repository and the scale-out repository that uses it (Steps 1 and 2); the copy to it is checked in Step 4.

## What you will learn

- How to build a scale-out repository from an NFS share and an Object Storage bucket.
- How a ROVS VM backup gets copied to the capacity tier.
- How to make a restore read from the capacity tier, and how to confirm that it did.

## Terms used in this page

- **Scale-out backup repository (SOBR)**: a Veeam repository made of other repositories, called extents. A backup job writes to it as one target.
- **Performance tier**: the extents that backup jobs write to. Here, one NFS share on IBM Cloud File Storage for VPC.
- **Capacity tier**: an Object Storage repository attached to the scale-out repository. Veeam copies or moves backup files there.
- **Copy policy**: a capacity tier setting that copies each new backup file to Object Storage as soon as it is created. The file stays on the performance tier too.
- **Maintenance mode**: a state of an extent that takes it out of use, so that it can be serviced.

## Pass conditions

- A ROVS VM backup job writes to the scale-out repository and ends with `Success`.
- The backup file is copied to the capacity tier.
- A restore that reads from the capacity tier ends with `Success`, and the restored VM boots.

## Before you begin

- A backup server with the Veeam Plug-in for KubeVirt and a registered ROVS cluster, as in the earlier pages of this guide.
- A repository on an NFS share that is not used by other jobs. This page uses `vbr131-ga-nfs-ext2`, a 200 GB File Storage share.
- An Object Storage bucket without object lock, and an HMAC key for it. This page uses `vbr131-ga-sobr-36e50f`. `$ak` and `$sk` hold the HMAC access key and secret key.
- A ROVS VM. This page uses `vbr-t59rst01`, a Fedora 45 VM in namespace `vbr-t65hrd`.

## Step 1: Add the bucket as an Object Storage repository

Run in PowerShell 7 on the backup server:

```powershell
$acct = Add-VBRAmazonAccount -AccessKey $ak -SecretKey $sk -Description "COS HMAC for vbr131-ga-sobr-36e50f"
$conn = Connect-VBRAmazonS3CompatibleService -Account $acct -CustomRegionId eu-de -ConnectionType Direct -Force `
  -ServicePoint https://s3.direct.eu-de.cloud-object-storage.appdomain.cloud
$bucket = Get-VBRAmazonS3Bucket -Connection $conn -Name vbr131-ga-sobr-36e50f
$folder = New-VBRAmazonS3Folder -Connection $conn -Bucket $bucket -Name vbr131-ga-sobr
$cos = Add-VBRIBMCloudRepository -Name vbr131-ga-cos-sobr -Connection $conn -AmazonS3Folder $folder
```

The repository was added in 27 seconds. <!-- ev: s01-cos -->

## Step 2: Create the scale-out repository

```powershell
$nfs = Get-VBRBackupRepository -Name vbr131-ga-nfs-ext2
Add-VBRScaleOutBackupRepository -Name vbr131-ga-sobr -PolicyType DataLocality -Extent $nfs `
  -EnableCapacityTier -ObjectStorageRepository $cos -EnableCapacityTierCopyPolicy `
  -EnablePluginBackupOffload -OperationalRestorePeriod 0 -Force
```

- `-EnableCapacityTierCopyPolicy` turns on the copy policy.
- `-EnablePluginBackupOffload` lets backups made by plug-in jobs, such as ROVS VM backups, go to the capacity tier. The cmdlet help says it is on by default for scale-out repositories created in version 11 and later; this page sets it explicitly.
- `-EnableCopyAllPluginBackups` is not needed. Its help text limits it to the plug-ins for SAP HANA and Oracle RMAN.

The repository was created in 49 seconds with `CapacityTierCopyPolicyEnabled` `True` and `PluginBackupsOffloadEnabled` `True`. <!-- ev: s02-sobr -->

A job that wrote to the NFS repository before it became an extent now writes to the scale-out repository. Veeam changed the job's target when the extent was added. <!-- ev: s02-sobr -->

## Step 3: Back up the VM

Point a ROVS VM backup job at `vbr131-ga-sobr`, as in [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md). On the job's **Storage** page, the repository shows the free space of its performance tier.

![The Storage page of job vbr-t62-sobr with the scale-out repository as target](../images/vbr-console/62-job-target-sobr.png)

Start the job from the console: `Start-VBRJob` does not start a KubeVirt plug-in job. The job `vbr-t62-sobr` ran for 1 minute 43 seconds and ended with `Success`. <!-- ev: s03-backup -->

## Step 4: Check the copy to the capacity tier

Veeam started the copy on its own 23 seconds after the job ended. The copy session, `vbr-t59rst01 Backup Offload`, copied 636 MB in 69 seconds and ended with `Success`. <!-- ev: s04-copy -->

The copy session is not listed by `Get-VBRBackupSession` or under **History > Jobs > Backup**. Its log is on the backup server in `C:\ProgramData\Veeam\Backup\SOBR_Offload_vbr131-ga-sobr\Offload_vbr131-ga-sobr__Copy_.log`. The line to look for is:

```text
Job session '...' has been completed, status: 'Success', '636 MB' of '636 MB' bytes, '1' storages in '1' tasks, '1' successful, '0' failed
```

In the console, a **Capacity Tier** node appears under **Home > Backups** and lists the backup with the repository `vbr131-ga-cos-sobr`. <!-- ev: s04-copy -->

![The backup under Backups > Capacity Tier, on vbr131-ga-cos-sobr](../images/vbr-console/62-capacity-tier-node.png)

`Start-VBRCapacityTierSync -Repository <scale-out repository>` starts a copy by hand. Run after the automatic copy, it ended with `Success` and copied 0 B. <!-- ev: s04-copy -->

## Step 5: Restore from the capacity tier

With the copy policy, the restore point is on both tiers. With the performance extent in maintenance mode, the restore read from the capacity tier.

1. Put the NFS extent in maintenance mode:

   ```powershell
   $sobr = Get-VBRBackupRepository -ScaleOut -Name vbr131-ga-sobr
   Enable-VBRRepositoryExtentMaintenanceMode -Extent (Get-VBRRepositoryExtent -Repository $sobr)
   ```

   The extent `Status` is `Maintenance`.

2. In **Home > Backups > Disk**, right-click the VM and select **Restore entire VM > Red Hat OpenShift Virtualization**. Choose **Restore to a new location, or with different settings**, and give the VM a new name, as in [Restore an entire VM to a new name with Veeam on ROVS](09-restore-entire-vm.md).

   The **Point** dialog lists the restore point twice, once for each tier. Both rows show the scale-out repository as the location, so the dialog does not tell the tiers apart. <!-- ev: s05-restore -->

   ![The Restore Points dialog with two rows for the same restore point](../images/vbr-console/62-restore-point-two-copies.png)

   **Restore to the original location** replaces the source VM. With the source VM still in the namespace, the wizard asks `Before VM restore starts, the existing VMs will be removed. Do you want to proceed?`. Answer **No** unless you mean to replace it. <!-- ev: s05-restore -->

3. The restore to `vbr-t62rst01` ended with `Success` after 36 seconds, and the VM ran Fedora 45 with the guest agent connected. <!-- ev: s05-restore -->

   ![The restore session of vbr-t62rst01 with Success](../images/vbr-console/62-restore-from-capacity-tier.png)

4. Confirm the tier in the restore's `Session.log`, under `C:\ProgramData\Veeam\Backup\Endpoint\Restore\<proxy>\<session>\Restore\`:

   ```text
   [CExtendableOibRestorePreparer] Prepare for restore from capacity tier.
   [SOBR] Capacity Tier extent is selected as master: <capacity extent ID>
   ```

   The same folder has an `Agent.Repository.log.vbr131-ga-cos-sobr.log` that connects to `s3.direct.eu-de.cloud-object-storage.appdomain.cloud`. <!-- ev: s05-restore -->

5. Take the extent out of maintenance mode:

   ```powershell
   Disable-VBRRepositoryExtentMaintenanceMode -Extent (Get-VBRRepositoryExtent -Repository $sobr)
   ```

## Limits of this test

- The move policy, which moves inactive backup chains after an operational restore period, was not tried.
- Encryption of the capacity tier was not tried. [Encrypt ROVS VM backups and restore them with Veeam](49-encrypted-backups.md) covers encryption on the performance tier.
- One VM and one full backup were used. Incremental backups on the capacity tier were not tried.

## Next steps

- Clean up: delete the restored VM, remove the backup with **Remove from > Disk**, delete the job, then the scale-out repository, then the Object Storage repository.
- [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md) uses Object Storage as a direct target instead of a capacity tier.

## Where these come from

- [Capacity tier (Veeam help center)](https://helpcenter.veeam.com/docs/vbr/userguide/capacity_tier.html)
- [Solution Architecture (Veeam Plug-in for KubeVirt)](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_architecture.html)
