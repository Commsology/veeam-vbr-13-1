# Back up a ROVS VM to immutable IBM Cloud Object Storage

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Back up a ROVS VM with Veeam to a locked IBM Cloud Object Storage bucket, read the objects and retention dates, see Veeam refuse a delete, and restore it.

Time: 60 minutes.

![The job vbr-t-cos on the Veeam server backs up the VM vbr-linux04 to the repository vbr131-ga-cos-ibm-immutable, which stores objects in a bucket with Object Lock. A restore creates the VM vbr-linux04-cos.](../images/overview/32-cos-immutable-backup.drawio.svg)

Diagram: the job, the locked repository it writes to and the restored VM. [Download the editable SVG](../images/overview/32-cos-immutable-backup.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The job vbr-t-cos, created in Step 1 and run three times in Step 2.
2. The VM vbr-linux04-cos, restored from the object storage restore point in Step 7.

## What you will learn

- How to run a full, an incremental and an active full backup to an immutable object storage repository.
- Which objects Veeam writes to the bucket, and which retention date they carry.
- What Veeam does when you delete an immutable backup from disk.
- How to restore a VM from an object storage restore point to a new name.

## Terms used in this page

- **Object Lock**: an IBM Cloud Object Storage setting that stores object versions in a write-once state until a retain-until date passes.
- **COMPLIANCE mode**: the Object Lock mode in which no user can shorten or remove the retention of a locked object version before its retain-until date.
- **Retain-until date**: the date and time before which a locked object version cannot be deleted or changed.
- **Delete marker**: the entry that a delete request without a version ID adds to a versioned bucket. The earlier versions of the object stay in the bucket.
- **Restore point**: one backup of a VM at one time. The backup of a VM in this page has three.
- **Active full**: a backup that reads every disk block again and writes a new full restore point.

## Pass conditions

- The three sessions of the job `vbr-t-cos` end with `Success`, and the backup `vbr-linux04` lists three restore points: two `Full` and one `Increment`.
- The objects of the backup carry the mode `COMPLIANCE` and a retain-until date in January 2027.
- Delete from disk ends with `1 failed`, the log names the immutability date, and the bucket holds the same objects as before.
- The restore of `vbr-linux04` to `vbr-linux04-cos` ends with `Success`, and the VM runs.

## Before you begin

- The repository `vbr131-ga-cos-ibm-immutable`, an S3 compatible repository added in the Veeam console. It uses the bucket `vbr131-ga-repo-3cfdf229` in `eu-de`, with versioning and Object Lock on, and the folder `native`.
- The VM `vbr-linux04` in the namespace `vbr-eval`, a Fedora VM with a 30 GB disk, as in [Deploy test VMs that Veeam can back up on ROVS](07-deploying-test-vms.md), and the console steps of [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- The IBM Cloud CLI with the `cloud-object-storage` plug-in, and the HMAC keys of the bucket in `state/cos.env`. Load the bucket settings that the commands use with `source state/cos.env`. This sets `COS_INSTANCE_CRN`, `COS_BUCKET_NAME` and `COS_REGION`.
- A locked bucket keeps every object Veeam writes until its retain-until date. The objects from this page cannot be deleted before 2027-01-12.

## Step 1: Create a job that writes to the object storage repository

In **Home**, select **Backup Job > Virtual machine**. Name the job `vbr-t-cos`, add the VM `vbr-linux04` and click **Next**. On the **Storage** page the **Backup repository** list offers `Default Backup Repository`, `vbr131-ga-cos-ibm-immutable` and `vbr131-ga-nfs-repo`. Select `vbr131-ga-cos-ibm-immutable`. The free-space line shows `N/A`, and the retention policy shows `7` days. <!-- ev: c01-job -->

![The Storage page with the object storage repository selected](../images/vbr-console/38-job-storage.png)

Click **Next** to leave the schedule off, then **Next** to create the job. The **Summary** page lists the name `vbr-t-cos`, the destination `vbr131-ga-cos-ibm-immutable` and the protected resource `vbr-linux04 (my-rovs-cluster)`. Click **Finish**. <!-- ev: c02-summary -->

![The Summary page of the job](../images/vbr-console/38-job-summary.png)

The repository itself has **Make backups immutable (recommended)** ticked, and the **Minimum immutability period** is set to **entire retention period**. Open **Backup Infrastructure > Backup Repositories**, select the repository, click **Edit Repository** and step to the **Bucket** page to read them. Click **Cancel** and confirm to leave without changes. <!-- ev: c03-repo -->

![The Bucket page of the repository with immutability on](../images/vbr-console/38-repo-bucket.png)

## Step 2: Run three sessions

Select the job in **Home > Jobs > Backup** and click **Start**. Wait for it to end, then click **Start** again. Then click **Active Full**, confirm with **Yes** and wait for the third session. The sessions ended as follows. <!-- ev: c04-sessions -->

| Session | Type | Duration | Transferred |
|---|---|---|---|
| 1 | Full | 1 minute 12 seconds | 680.3 MB |
| 2 | Increment | 51 seconds | 31.8 KB |
| 3 | Active full | 56 seconds | 680.3 MB |

Table 1. Sessions of the job `vbr-t-cos`. Each session processed 980 MB of the 30 GB VM.

![Session 1, the first full backup](../images/vbr-console/38-run1.png)

![Session 2, the increment](../images/vbr-console/38-run2.png)

![Session 3, the active full backup](../images/vbr-console/38-run3.png)

Open **Home > Backups > Object Storage**, select the backup `vbr-t-cos` and click **Properties**. The window lists three restore points of `vbr-linux04`: the files `..._13T080938.vbk` (680 MB), `..._13T081231.vib` (12.2 KB) and `..._13T081532.vbk` (680 MB). Scroll the list to the right: the **Date** column reads `11/13/2026 2:09:15 AM`, `2:12:16 AM` and `2:15:16 AM` with the types `Full`, `Increment` and `Full`, and the **Status** column reads `OK`. The footer reads `Backup size: 1.32 GB` and `Restore points: 3`. <!-- ev: c05-properties -->

![The backup properties with the three restore points](../images/vbr-console/38-properties.png)

![The Date, Type and Status columns of the properties](../images/vbr-console/38-properties-imm.png)

Veeam documents an **Immutable Until** column in this window ([Viewing Backup Properties](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_properties.html)). The window of this backup has no such column. The immutability date is read in the bucket in Step 4. <!-- ev: c06-no-column -->

## Step 3: Read what the sessions wrote to the bucket

List the bucket before and after each session with the IBM Cloud CLI. The commands read only:

```bash
. state/cos.env
ibmcloud cos config crn --crn "$COS_INSTANCE_CRN" --force
ibmcloud cos objects --bucket "$COS_BUCKET_NAME" --region "$COS_REGION" --output json
```

The bucket held 17 objects and 2,204 bytes before the job. Each session added the following. <!-- ev: c07-growth -->

| After | Objects | Bytes |
|---|---|---|
| Session 1 | 974 | 713,497,910 |
| Session 2 | 994 | 713,570,273 |
| Session 3 | 1,945 | 1,427,078,424 |

Table 2. Bucket size after each session.

The increment added 20 objects and 72,363 bytes, and the active full added 951 objects and about 713.5 MB. Each full backup wrote 929 data objects of up to 1,052,742 bytes, about 713.3 MB, and the increment wrote 2. <!-- ev: c08-blocks -->

The objects sit under the folder `Veeam/Backup/native/`. This is the layout after the three sessions, with GUIDs replaced:

| Key under `Veeam/Backup/native/` | Objects | Content |
|---|---|---|
| `Clients/{client}/{backup}/CloudStg/Data/{id}/{id}/<n>_<hash>_<zeros>` | 1,860 | data blocks of the VM disk |
| `Clients/{client}/{backup}/CloudStg/Meta/` and `Meta.Copy.0/` | 21 each | block sets, checkpoints, crypto, sparse map and storage roots |
| `Clients/{client}/{backup}/Metadata/Checkpoint/` and `Checkpoint.Copy.0/` | 9 each | checkpoints |
| `Clients/{client}/{backup}/BackupInfo` | 1 | backup description, 165 bytes |
| `Clients/{client}/Config/ClientInfo.xml` | 1 | client description, 155 bytes |
| `Config/Owner` and `Config/Repository` | 1 each | repository owner and repository description |

Table 3. Objects written for one backup. <!-- ev: c09-layout -->

Veeam documents the same structure: [Object Storage Repository Structure](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_structure.html) names `Clients`, `CloudStg` for data blocks, `MetaData` and `Config`. <!-- ev: c10-cited-structure -->

## Step 4: Read the retention of the objects

Read the retention of a data block, a metadata checkpoint and a restore-point object. These commands read only:

```bash
ibmcloud cos object-retention-get --bucket "$COS_BUCKET_NAME" --key "<key>" --region "$COS_REGION" --output json
ibmcloud cos object-head --bucket "$COS_BUCKET_NAME" --key "<key>" --region "$COS_REGION" --output json
```

The data blocks of sessions 1 and 3, an object written by session 2 and the checkpoint `Metadata/Checkpoint/11` all return `"Mode": "COMPLIANCE"` and `"RetainUntilDate": "2027-01-12T08:09:21Z"`. That is 60 days after the first session. The `Config/Owner` object, which Veeam rewrote at 08:19:09 UTC, returned `2027-01-12T08:19:09Z`. The `object-head` output of a data block shows its size, `1052742`, and a `VersionId`. <!-- ev: c11-retention -->

The repository wizard offered an immutability period of `entire retention period` and the job kept 7 days, so the 60 days in the bucket are not the 7 days of the job. Veeam documents that [Block Generation](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_block_generation.html) adds a period on top of the immutability period and gives the default "30 days — for Amazon S3 object storage, IBM Cloud object storage, Google Cloud object storage and for 11:11 Cloud Object Storage". <!-- ev: c12-cited-blockgen -->

The 60 days are the minimum immutability period of the repository plus the Block Generation period. The repository settings read with PowerShell show `ImmutabilityMode : BackupRetention` and `ImmutabilityPeriod : 30`, so the minimum immutability period is 30 days. Veeam documents that when the minimum immutability period is longer than the job retention, "the actual retention is counted as the minimum immutability period + Block Generation period" ([How Immutability Works](https://helpcenter.veeam.com/docs/vbr/userguide/hiw_immutability_os.html)). The job keeps 7 days, so the objects are locked for 30 + 30 = 60 days. <!-- ev: c14-min-period -->

IBM documents the lock: [Protecting data with Object Lock](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-ol-overview) reads "Objects under COMPLIANCE mode cannot have their retention period reduced or removed before the retain-until-date expires." <!-- ev: c13-cited-ibm -->

## Step 5: Delete the backup from disk

Select the backup `vbr-t-cos` in **Home > Backups > Object Storage**, click **Remove from** on the ribbon and select **Disk**. The menu has no other entry. Veeam asks `Delete backup vbr-t-cos from object storage?`. Click **Yes**. <!-- ev: d01-prompt -->

![The Remove from menu with Disk only](../images/vbr-console/38-remove-menu.png)

![The delete confirmation](../images/vbr-console/38-delete-confirm.png)

The **Backup Deletion Job** window shows `Processing backup 1 out of 1 (100% done)`, then a red line `[vbr-linux04 Backup 1] Failed to delete backup Error: Unable to delete the backup bec...`, then `vbr131-ga-cos-ibm-immutable: 0 deleted, 0 skipped, 0 warned, 1 failed` and `Job finished with error at 11/13/2026 2:57:24 AM`. The job took 17 seconds. <!-- ev: d02-refused -->

![The backup deletion job that failed](../images/vbr-console/38-delete-result.png)

The backup server log holds the whole message: `Unable to delete the backup because it is marked as immutable until 12 January 2027 02:09:21`. The time is the console clock, UTC-6, so it equals the `2027-01-12T08:09:21Z` of the objects. <!-- ev: d03-message -->

Close the window. The backup `vbr-t-cos` is still listed with the restore point count `3`. The bucket held 1,946 objects and 1,427,816,018 bytes before and after the delete. Veeam refused the delete and removed nothing. The **Status** of every restore point stayed `OK`. <!-- ev: d04-unchanged -->

![The backup still listed after the refused delete](../images/vbr-console/38-after-delete.png)

Veeam documents the behaviour: [Immutability for Object Storage Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/immutability_object_storage_repositories.html) lists, among the operations that stop working on immutable data, "Manual data removal", "Removal of data by the retention policy" and "Removal of data using any cloud service provider tools, for example an S3 browser". <!-- ev: d05-cited -->

## Step 6: Delete an object outside Veeam, on a throwaway object only

Never send a delete to an object that Veeam wrote. Use a throwaway object in a folder that Veeam does not use. Upload it and read its lock:

```bash
echo throwaway > tw.txt
ibmcloud cos object-put --bucket "$COS_BUCKET_NAME" --key vbr-t32-throwaway/test.txt --body tw.txt --region "$COS_REGION"
ibmcloud cos object-retention-get --bucket "$COS_BUCKET_NAME" --key vbr-t32-throwaway/test.txt --region "$COS_REGION"
```

The retention read returns `NoSuchObjectLockConfiguration`. The bucket has no default retention, so an object that Veeam did not write is not locked. <!-- ev: o01-unlocked -->

Delete it without a version ID, then list its versions:

```bash
ibmcloud cos object-delete --bucket "$COS_BUCKET_NAME" --key vbr-t32-throwaway/test.txt --force --region "$COS_REGION"
ibmcloud cos object-versions --bucket "$COS_BUCKET_NAME" --prefix vbr-t32-throwaway/ --region "$COS_REGION" --output json
```

The delete returns `"DeleteMarker": true`. The listing shows the original version as not latest, next to the delete marker. The object is still stored. Delete the original version and the marker with `--version-id` to remove them. The listing of the prefix is then empty. <!-- ev: o02-marker -->

## Step 7: Restore the VM from the object storage restore point

Select `vbr-linux04` under `vbr-t-cos` in **Home > Backups > Object Storage**, click **Entire VM > Red Hat OpenShift Virtualization** and click **Next**. Select the newest restore point. On **Restore Mode** select **Restore to a new location, or with different settings**. On **Cluster** choose the namespace `vbr-eval`. On **Name** enter `vbr-linux04-cos`. Click **Next** through **Network** and **Reason**. The **Summary** page shows the restore point `11/13/2026 2:15:16 AM`, the target cluster `my-rovs-cluster`, the target namespace `vbr-eval` and the storage `root -> ocs-storagecluster-ceph-rbd-virtualization`. Select **Power on target VM after restoring** and click **Finish**. <!-- ev: r01-wizard -->

![The Summary page of the restore from object storage](../images/vbr-console/38-restore-summary.png)

The restore session `vbr-linux04` ended with `Success`. It started at 2:24:42 AM and ended at 2:25:08 AM, 26 seconds later. <!-- ev: r02-session -->

Check the VM:

```bash
oc get vm,vmi -n vbr-eval | grep linux04-cos
oc get pvc -n vbr-eval | grep linux04-cos
```

The VM `vbr-linux04-cos` shows `Running` and `True`. The claim `vbr-linux04-root-kljpgvkn` is `Bound`, 30Gi, on `ocs-storagecluster-ceph-rbd-virtualization`. The guest agent reported the operating system `Fedora Linux` and the address `172.23.2.110`. <!-- ev: r03-vm -->

## Next steps

- Delete the VM `vbr-linux04-cos` with `oc delete vm vbr-linux04-cos -n vbr-eval` and its claim `vbr-linux04-root-kljpgvkn` when you no longer need them.
- The job `vbr-t-cos` and its objects stay. Veeam cannot delete the backup before 12 January 2027, and the bucket and its instance stay until the last retain-until date passes.
- Continue with [Protect the Veeam configuration with a backup to object storage](33-config-backup-and-recovery.md).

## Where these come from

- [Object Storage Repository Structure](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_structure.html)
- [Block Generation](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_block_generation.html)
- [Protecting data with Object Lock in IBM Cloud Object Storage](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-ol-overview)
- [Immutability for Object Storage Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/immutability_object_storage_repositories.html)
- [How Immutability Works](https://helpcenter.veeam.com/docs/vbr/userguide/hiw_immutability_os.html)
