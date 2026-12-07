# Copy ROVS VM backups to object-locked Object Storage

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-19 -->

A Veeam backup copy job copied a ROVS VM backup from an NFS repository to an object-locked bucket, and an Entire VM restore from the copy succeeded.

Time: 30 minutes.

![The backup copy job vbr-t59-copy on the Veeam server vbr131-ga-srv-01 copies backups from the repository vbr131-ga-nfs-repo to the repository vbr131-ga-cos-copy, which uses an object lock bucket.](../images/overview/46-backup-copy-to-object-storage.drawio.svg)

Diagram: the copy job, its source repository and its locked target. [Download the editable SVG](../images/overview/46-backup-copy-to-object-storage.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The repository vbr131-ga-cos-copy, added in Step 1.
2. The backup copy job vbr-t59-copy, created in Step 2 and checked in Step 3.

## What you will learn

- How to add an IBM Cloud Object Storage bucket with object lock as a Veeam repository, using PowerShell.
- How to copy ROVS VM backups from the file share repository to that bucket.
- How long the copied objects stay locked, and why that is longer than the immutability period set in Veeam.
- How to restore a VM from the copy under a new name.

## Terms used in this page

- **Backup copy job**: a Veeam job that copies restore points from one repository to another. The source job is unchanged.
- **Periodic copy (pruning)**: the backup copy mode that copies the latest restore point of each VM when the job runs.
- **Object lock**: a bucket setting in IBM Cloud Object Storage that stops objects from being deleted or overwritten until a retain-until date. In **COMPLIANCE** mode no user, including the account owner, can shorten it.
- **Block generation**: a period that Veeam adds to the immutability period of objects in object storage, so that it can extend locks less often. Veeam documents 30 days for an IBM Cloud repository ([Block Generation](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_block_generation.html?ver=13)).
- **HMAC key**: an access key and secret key pair for the S3 API of Object Storage.

## Pass conditions

- The bucket is added as an IBM Cloud repository with immutability on.
- The backup copy job copies the ROVS VM restore point and ends with `Success`.
- The copied objects carry an object lock in `COMPLIANCE` mode.
- An Entire VM restore from the copy to a new name ends with `Success`, and the VM boots.

## Before you begin

- A VBR server that backs up ROVS VMs to a file share repository. This page uses `vbr131-ga-srv-01`, build 13.1.2.57, and the repository `vbr131-ga-nfs-repo`.
- A bucket with object lock turned on, and an HMAC key for it. `scripts/03-provision-cos-locked.sh` creates both. The script names the HMAC key `<instance>-hmac` unless `COS_HMAC_KEY_NAME` is set; set it to create a separate key for this bucket. The script writes the key to `state/cos.env` as `COS_HMAC_ACCESS_KEY` and `COS_HMAC_SECRET_KEY`. This page uses the bucket `vbr131-ga-copy-a657f7bb` in `eu-de`.
- A ROVS VM backup in the file share repository. This page uses the job `vbr-t59-nfs`, which backs up the VM `vbr-t65hrd01`.

## Step 1: Add the bucket as a repository

Run in PowerShell 7 on the VBR server. `$ak` and `$sk` hold `COS_HMAC_ACCESS_KEY` and `COS_HMAC_SECRET_KEY`:

```powershell
Import-Module Veeam.Backup.PowerShell
$acct = Add-VBRAmazonAccount -AccessKey $ak -SecretKey $sk -Description "COS HMAC for vbr131-ga-copy-a657f7bb"
$conn = Connect-VBRAmazonS3CompatibleService -Account $acct -CustomRegionId eu-de -ConnectionType Direct -Force `
  -ServicePoint https://s3.direct.eu-de.cloud-object-storage.appdomain.cloud
$b = Get-VBRAmazonS3Bucket -Connection $conn -Name vbr131-ga-copy-a657f7bb
$f = New-VBRAmazonS3Folder -Connection $conn -Bucket $b -Name vbr131-ga-copy
Add-VBRIBMCloudRepository -Name vbr131-ga-cos-copy -Connection $conn -AmazonS3Folder $f `
  -EnableBackupImmutability -ImmutabilityMode BackupRetention -ImmutabilityPeriod 7
```

The `s3.direct` endpoint is the one IBM gives for access from VPC ([Endpoints and storage locations](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-endpoints)). The repository was added in 29 seconds. `Get-VBRObjectStorageRepository -Name vbr131-ga-cos-copy` shows `Type : IBMCloudStorage`, `BackupImmutabilityEnabled : True` and `ImmutabilityPeriod : 7`. <!-- ev: k01-repo -->

## Step 2: Create the backup copy job

In **Home**, select **Backup Copy > Image-level backup...**. Name the job `vbr-t59-copy` and select **Periodic copy (pruning)**. <!-- ev: k02-copy-job -->

![Name page of the backup copy job wizard with Periodic copy selected](../images/vbr-console/59-copy-name-periodic.png)

On the **Objects** page, click **Add > From jobs...**, search for `vbr-t59-nfs`, select it and click **OK**. On the **Target** page, select `vbr131-ga-cos-copy` in **Backup repository**. The free-space line shows `N/A`. Keep **Retention policy** at `7` days. That is how long the copy job keeps restore points; the 7-day immutability of the repository is set in Step 1. <!-- ev: k02-copy-job -->

![Target page with vbr131-ga-cos-copy selected](../images/vbr-console/59-copy-target-cos.png)

Click **Next** on the **Data Transfer** page. On the **Schedule** page leave **Run the job automatically** clear and click **Apply**. On the **Summary** page, tick **Run the job when I click Finish** and click **Finish**. <!-- ev: k02-copy-job -->

## Step 3: Check the copy

The copy session ended with `Success` after 1 minute 37 seconds. The console lists the copy in **Home > Backups > Object Storage (Copy)**, with the restore point of `vbr-t65hrd01` from the `vbr-t59-nfs` backup. <!-- ev: k03-copy-run -->

![Object Storage (Copy) list with vbr-t59-copy and the VM vbr-t65hrd01](../images/vbr-console/59-object-storage-copy-list.png)

Read the lock on the copied objects with the S3 API, from any machine that reaches the public endpoint. With the same HMAC key in the shell variables `AK` and `SK`:

```bash
E=https://s3.eu-de.cloud-object-storage.appdomain.cloud; B=vbr131-ga-copy-a657f7bb
curl -s --aws-sigv4 "aws:amz:eu-de:s3" --user "$AK:$SK" "$E/$B?object-lock"
curl -s -I --aws-sigv4 "aws:amz:eu-de:s3" --user "$AK:$SK" "$E/$B/<object key>" | grep -i object-lock
```

The bucket reports `ObjectLockEnabled Enabled`. The five objects that were read, among them data blocks and the `BackupInfo` object, each show: <!-- ev: k04-lock -->

```text
x-amz-object-lock-mode: COMPLIANCE
x-amz-object-lock-retain-until-date: 2026-12-26T11:19:21.000Z
```

The copy ran at 11:19 UTC on 2026-11-19, so the objects are locked for 37 days. That matches the 7-day immutability period plus the 30-day block generation period that Veeam documents for IBM Cloud repositories. In COMPLIANCE mode an object cannot be deleted before its retain-until date, and a bucket cannot be deleted until it is empty ([Object Lock](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-ol-overview)). Plan the clean-up of the bucket for that date.

## Step 4: Restore the VM from the copy

In **Home > Backups > Object Storage (Copy)**, expand `vbr-t59-copy` and select `vbr-t65hrd01`. Click **Entire VM > Red Hat OpenShift Virtualization...** and select **Restore to a new location, or with different settings**. Keep the cluster, storage and network of the original VM. On the **Name** page, click **Name...** and set the name to `vbr-t59rst01`. <!-- ev: k05-restore -->

![Summary page of the restore with the new name vbr-t59rst01](../images/vbr-console/59-restore-summary.png)

Enter a reason, tick **Power on target VM after restoring** and click **Finish**. The restore session ended with `Success` after 46 seconds. <!-- ev: k05-restore -->

![Restore session from the copy with status Success](../images/vbr-console/59-restore-success.png)

```bash
oc get vmi vbr-t59rst01 -n vbr-t65hrd -o jsonpath='{.status.phase} {.status.guestOSInfo.prettyName}'
```

The output is `Running Fedora Linux 45 (Cloud Edition)`. <!-- ev: k05-restore -->

## Limits of this test

- Periodic copy only; immediate copy (mirroring) was not run.
- The copy held one restore point.
- Deleting the copy through Veeam was not tried; the lock was read from the object headers.

## Next steps

- Clean up: delete the VM `vbr-t59rst01` and the job `vbr-t59-copy`. The copied objects stay in the bucket until their retain-until date.
- The same VM backed up to a hardened repository on a VSI is on page 45. The first object-locked bucket, used as a primary backup target, is on page 32.

## Where these come from

- [Block Generation](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_block_generation.html?ver=13)
- [Endpoints and storage locations](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-endpoints)
- [Object Lock](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-ol-overview)
