# Copy ROVS VM backups to a second repository with Veeam
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Create a Veeam backup copy job that mirrors backups of a ROVS VM to a second repository, then restore the VM from the copy and check it on the cluster.

Time: 40 minutes.

![The job vbr-eval-linux02 writes backups of vbr-linux02 to the source repository. The backup copy job vbr-eval-copy mirrors each restore point to the Default Backup Repository. A restore from the copy creates vbr-linux02-from-copy.](../images/overview/12-backup-copy.drawio.svg)

Diagram: the source repository, the copy job and the second repository. [Download the editable SVG](../images/overview/12-backup-copy.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The backup copy job, created in Steps 1 and 2.
2. The second repository that holds the copy.
3. The VM restored from the copy in Step 5.

## What you will learn

- How to create a mirroring backup copy job.
- How to find the copy backup in the console.
- How to restore a VM from the copy.

## Terms used in this page

- **Backup copy job**: a job that copies restore points from one repository to another.
- **Mirroring**: a copy mode that copies each restore point as soon as it appears in the source repository.
- **Target repository**: the repository that receives the copy.

## Pass conditions

- The copy session ends with `Success`.
- The copy backup lists the same full file as the source chain.
- A VM restored from the copy runs on the cluster and reports `read_errors=0`.

## Before you begin

- The job `vbr-eval-linux02` from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md), with at least one full backup.
- A second repository. This page uses the Default Backup Repository on the backup server.

## Step 1: Start the backup copy wizard

In **Home**, click **Backup Copy** on the ribbon and select **Image-level backup**. <!-- ev: copy-launch -->

## Step 2: Fill in the wizard

1. **Name:** enter `vbr-eval-copy`. Keep **Immediate copy (mirroring)**.
2. **Objects:** click **Add** and select **From jobs**. Select `vbr-eval-linux02`.
3. **Target:** select the Default Backup Repository. Keep the retention policy at 7 days.
4. **Data Transfer** and **Schedule:** keep the defaults.
5. **Summary:** keep **Enable the job when I click Finish** ticked and click **Finish**. <!-- ev: copy-wizard -->

## Step 3: Create a new restore point and watch the copy

Select the job `vbr-eval-linux02` and click **Start**. When it ends, select **Jobs > Backup Copy**. The job `vbr-eval-copy` copies the new restore point and ends with `Success`. <!-- ev: copy-result -->

## Step 4: Check the copy

In **Home**, select **Backups > Disk (Copy)**, expand `vbr-eval-copy`, select `vbr-linux02` and click **Properties**. The file list holds the full `.vbk` file and the new `.vib` file.

## Step 5: Restore from the copy

Select `vbr-linux02` under **Disk (Copy)**, click **Entire VM** and select **Red Hat OpenShift Virtualization**. Follow the steps in [Restore an entire VM to a new name with Veeam on ROVS](09-restore-entire-vm.md) and use the name `vbr-linux02-from-copy`. Then run:

```bash
oc get vm,vmi -n vbr-eval | grep from-copy
./scripts/lib/guest-health.sh vbr-eval vbr-linux02-from-copy state/vbr-eval-key
```

The VM is `Running` with `READY True`, and the health script prints `read_errors=0` and every counter at 0. <!-- ev: restore-from-copy -->

## Next steps

Delete the restored VM and the copy job when you no longer need them. Then continue with the next test page.

## Where these come from

- [Copying Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_copy_backup.html)
