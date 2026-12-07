# Recover ROVS VMs from a backup copy in a second region

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-19 -->

A ROVS VM backup was copied to Object Storage in London (eu-gb) and restored from that copy alone. This covers the data half of disaster recovery.

Time: 30 minutes.

![The Veeam server copies the backup of vbr-t62rst01 from the job vbr-demo-first to the Object Storage bucket vbr131-ga-dr-f681b0 in London (eu-gb), and restores the VM from that copy alone.](../images/overview/52-copy-to-second-region.drawio.svg)

Diagram: the backup, the bucket in the second region and the restored VM. [Download the editable SVG](../images/overview/52-copy-to-second-region.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The bucket and its repository in eu-gb (Steps 1 to 3).
2. The VM restored from the copy only (Step 4).

## What you will learn

- How to keep a copy of ROVS VM backups in a second IBM Cloud region.
- How to restore a VM from that copy only.
- What this proves about disaster recovery, and what it does not.

## Terms used in this page

- **Disaster recovery (DR)**: getting workloads back after a whole site or region is lost. It needs two things: the data, held outside the lost region, and somewhere to run the workloads.
- **Region**: an IBM Cloud geographic area, such as Frankfurt (`eu-de`) or London (`eu-gb`). The cluster and backup server of this guide are in `eu-de`.
- **Backup copy job**: a Veeam job that copies restore points from one repository to another, so that a second copy exists.
- **Direct endpoint**: an Object Storage address on the IBM Cloud private network. The backup server reached the `eu-gb` direct endpoint from its VPC in `eu-de`.

## Pass conditions

- A backup copy job writes a ROVS VM backup to a bucket in a second region and ends with `Success`.
- A restore that reads only from that bucket ends with `Success`, and the restored VM boots.

## Before you begin

- A ROVS VM backup, as on [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md). This page copies the backup of job `vbr-demo-first`, VM `vbr-t62rst01`.
- An Object Storage instance and its HMAC key, as on [Provision NFS and object storage for Veeam backups on ROVS](02-provision-nfs-and-cos.md). One instance holds buckets in any region.

## Step 1: Create a bucket in the second region

```bash
ibmcloud cos bucket-create --bucket vbr131-ga-dr-f681b0 --region eu-gb --class smart
```

`ibmcloud cos bucket-location-get --bucket vbr131-ga-dr-f681b0` reports `Region: eu-gb` and `Class: Smart`. <!-- ev: d01-bucket -->

This page creates the bucket without object lock, so it can be deleted after the test. For a production copy, use a bucket with object lock, as on [Copy ROVS VM backups to object-locked Object Storage](46-backup-copy-to-object-storage.md).

## Step 2: Add the bucket as a repository

Run in PowerShell 7 on the backup server. `$acct` is the Veeam account that holds the HMAC key, as on page 46:

```powershell
$conn = Connect-VBRAmazonS3CompatibleService -Account $acct -CustomRegionId eu-gb -ConnectionType Direct -Force `
  -ServicePoint https://s3.direct.eu-gb.cloud-object-storage.appdomain.cloud
$bucket = Get-VBRAmazonS3Bucket -Connection $conn -Name vbr131-ga-dr-f681b0
$folder = New-VBRAmazonS3Folder -Connection $conn -Bucket $bucket -Name vbr131-ga-dr
Add-VBRIBMCloudRepository -Name vbr131-ga-cos-dr-eugb -Connection $conn -AmazonS3Folder $folder
```

The backup server in `eu-de` reached the `eu-gb` direct endpoint on port 443, and the repository was added in 43 seconds. <!-- ev: d02-repo -->

## Step 3: Copy the backup to the second region

1. In **Home**, select **Backup Copy > Image-level backup**. Name the job and select **Periodic copy (pruning)**.
2. On the **Objects** page, click **Add > From jobs** and select the backup job.
3. On the **Target** page, select the repository in the second region. Keep **Retention policy** at 7 days.

   ![The Target page of the backup copy job with vbr131-ga-cos-dr-eugb selected](../images/vbr-console/84-copy-target-eugb.png)

4. Click **Next** on **Data Transfer**, leave the schedule off, click **Apply**, select **Run the job when I click Finish** and click **Finish**.

The copy job ran for 1 minute 42 seconds and ended with `Success`. The copy is listed under **Home > Backups > Object Storage (Copy)** with the repository `vbr131-ga-cos-dr-eugb`. <!-- ev: d03-copy -->

![Object Storage (Copy) with vbr-t84-dr-copy on vbr131-ga-cos-dr-eugb](../images/vbr-console/84-copy-in-object-storage.png)

## Step 4: Restore from the copy only

1. Create a namespace for the recovered VM: `oc create namespace vbr-t84dr`.
2. In **Home > Backups > Object Storage (Copy)**, expand the copy job, right-click the VM and select **Restore entire VM > Red Hat OpenShift Virtualization**. Choose **Restore to a new location, or with different settings**.
3. On the **Cluster** page, select the VM and click **Cluster**. A namespace created after the last inventory refresh is not listed: click the refresh icon, wait for it to finish, then search for the namespace and select it.

   ![The Cluster page with the target namespace vbr-t84dr](../images/vbr-console/84-restore-namespace.png)

4. Give the VM a new name on the **Name** page, keep the network, select **Power on target VM after restoring** on the **Summary** page and click **Finish**.

   ![The Summary page of the restore from the copy](../images/vbr-console/84-restore-summary.png)

The restore ended with `Success` after 31 seconds. The VM `vbr-t84dr01` was running Fedora 45 within 23 seconds after the session ended. <!-- ev: d04-restore -->

![The restore session with Success](../images/vbr-console/84-restore-success.png)

The restore session log names `vbr131-ga-cos-dr-eugb` as the repository it read, and that repository's agents connect to `s3.direct.eu-gb.cloud-object-storage.appdomain.cloud`. <!-- ev: d04-restore -->

## What this proves

| DR need | Result |
|---|---|
| A copy of the backups outside the primary region | Shown: the copy is in a bucket in London |
| The copy can be restored without the primary repository | Shown: the restore read only the `eu-gb` repository |
| A backup server rebuilt elsewhere can read the copy | Shown separately: [Import ROVS VM backups into a second Veeam server](47-import-on-a-second-server.md) imported a copy bucket on a new server |
| The VMs run in the second region | Not tested: it needs a ROVS cluster and a backup server in the second region |
| Network and name changes for users after failover | Not tested |

Table 1. What this test shows about disaster recovery of ROVS VMs.

## Limits of this test

- The VM was restored into the cluster in `eu-de`, not into a cluster in `eu-gb`.
- The copy bucket had no object lock.
- One VM and one restore point were copied.

## Next steps

- Clean up: delete the restored VM and its namespace, the backup copy job, the repository and the bucket.
- To complete a regional DR test, create a ROVS cluster and a backup server in the second region, import the copy bucket there as on page 47, register the second cluster and restore into it.

## Where these come from

- [Backup copy (Veeam Plug-in for KubeVirt)](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_copy_backup.html)
- [Entire VM restore (Veeam Plug-in for KubeVirt)](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_entire_vm_restore.html)
