# Manage Veeam backup jobs and backups for ROVS VMs

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Create a Veeam backup job for a ROVS VM, then edit, disable, enable, clone and delete it and its backup. Each step states what the console does.

Time: 45 minutes.

![The job vbr-t-mgmt on the Veeam server backs up the VM vbr-rlin01 in the namespace vbr-rtest to the repository vbr131-ga-nfs-repo. The steps edit, run, disable, clone and delete the job and its backup.](../images/overview/25-job-management.drawio.svg)

Diagram: the job, its VM and its repository. [Download the editable SVG](../images/overview/25-job-management.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The job vbr-t-mgmt, created in Step 1 and managed in Steps 2 to 8.

## What you will learn

- Which job actions the console offers for a ROVS job, and when each is available.
- What a clone copies and what it leaves out.
- What happens to the backup files when you delete a job.
- Which backup actions the console offers for a ROVS backup.

## Terms used in this page

- **Job**: a saved backup configuration. It names the VMs, the repository, the retention and the schedule.
- **Clone**: a copy of a job with a new name.
- **Orphaned backup**: a backup whose job was deleted. The backup files stay on the repository.
- **Retention policy**: the number of days of restore points that a job keeps.

## Pass conditions

- The new job runs and ends with `Success`.
- The **Edit**, **Disable**, **Enable**, **Clone** and **Delete** buttons each change the job as the step describes.
- After the job is deleted, its backup is listed under **Disk (Orphaned)**.
- **Delete from disk** removes the backup, and the deletion session ends with `Success`.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- A running Linux VM that has finished a first backup in an earlier page. This page uses `vbr-rlin01` in namespace `vbr-rtest` from [Check how Veeam backs up ROVS VMs that change during a run](23-vms-that-change-during-backup.md).

## Step 1: Create the job

In **Home**, click **Backup Job > Virtual machine**. Name the job `vbr-t-mgmt`. On the **Virtual Machines** step click **Add**, search for `vbr-rlin01`, select the result and click **OK**. Keep `vbr131-ga-nfs-repo` on the **Storage** step, leave **Run the job automatically** cleared, clear **Run the job when I click Finish** and click **Finish**. <!-- ev: m01-create -->

The search for `vbr-rlin01` matched two VMs, `vbr-rlin01` and `vbr-rlin01-r`, and the job was created with both.

![The summary of the new job with two VMs](../images/vbr-console/33-job-new-summary.png)

## Step 2: Edit the job

Select the job in **Home > Jobs > Backup** and click **Edit**. On the **Virtual Machines** step select `vbr-rlin01-r` and click **Remove**. The step lists the remaining VM and the total size changes. <!-- ev: m02-edit -->

![The Virtual Machines step of the edit wizard with Add, Remove, Exclusions, Up and Down](../images/vbr-console/33-job-edit-vms.png)

Click **Next** to reach **Storage**. Change **Retention policy** from `7` to `3`. The retention is counted in days, and the page offers no restore-point count. Click **Finish**. <!-- ev: m02-retention -->

![The Storage step with the retention policy set to 3 days](../images/vbr-console/33-job-edit-retention.png)

The job list showed `1` in the **Objects** column. Opening **Edit** again showed `3` days.

## Step 3: Run the job

Select the job and click **Start**. The session ended with `Success` after 3 minutes 2 seconds and processed 864 MB. <!-- ev: m03-run -->

![The statistics of the first run of vbr-t-mgmt](../images/vbr-console/33-job-first-run.png)

## Step 4: Disable and enable the job

With no schedule, the **Disable** button is grey. In the job, open **Edit**, go to the **Schedule** step, select **Run the job automatically** and keep **Daily at this time** at `10:00 PM`. Click **Finish**. The **Next Run** column shows the next 10:00 PM, and **Disable** is available. <!-- ev: m04-disable-grey -->

![The Schedule step with a daily schedule](../images/vbr-console/33-job-schedule-page.png)

![The Job tab with Disable available for a scheduled job](../images/vbr-console/33-job-scheduled.png)

Click **Disable**. The **Next Run** column shows `<Disabled>` and the job icon carries a red mark. Click **Disable** again. The **Next Run** column shows the 10:00 PM time again. The button keeps the label **Disable** in both states, where [Disabling and Enabling Backup Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_enable_job.html) names an **Enable** button. <!-- ev: m04-toggle -->

![The job list with Next Run set to Disabled](../images/vbr-console/33-job-disabled.png)

![The job list after the second click, with Next Run restored](../images/vbr-console/33-job-enabled.png)

## Step 5: Clone the job

Select the job and click **Clone**. The console creates the job `vbr-t-mgmt_clone1` at once and opens no wizard. The clone has `1` object, the same repository, no last run and `<Disabled>` in the **Next Run** column. Veeam states that it disables the clone of a scheduled job and names clones `<job_name>_clone1`, `_clone2` and so on, as described in [Cloning Backup Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_clone_job.html). <!-- ev: m05-clone -->

![The job list with the original job and its clone](../images/vbr-console/33-job-clone-list.png)

## Step 6: Delete the clone

Select `vbr-t-mgmt_clone1`, click **Delete** and click **Yes** on the prompt `Delete job vbr-t-mgmt_clone1?`. The job list no longer shows the clone. <!-- ev: m06-delete-clone -->

![The prompt that asks to delete the clone](../images/vbr-console/33-clone-delete-confirm.png)

## Step 7: Delete the job and find its backup

Select `vbr-t-mgmt`, click **Delete** and read the prompt:

> Deleting backup job will detach existing backups. Detached backups can be found under the Orphaned node and are still subject to their last known time-based retention (backups with restore point-based retention will be preserved indefinitely). Delete job now?

![The prompt that asks to delete the job](../images/vbr-console/33-job-delete-confirm.png)

Click **Yes**. Veeam lists the backups of a deleted job under **Backups > Disk (Orphaned)** ([Deleting Backup Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_delete_job.html)). In **Home > Backups**, select **Disk** and press **F5**. The backup `vbr-t-mgmt` leaves the **Disk** list and shows under **Disk (Orphaned)**. <!-- ev: m07-orphan -->

![The orphaned backup in the Disk (Orphaned) list](../images/vbr-console/33-bk-orphaned.png)

## Step 8: Read the backup actions and delete the backup

Select the orphaned backup. The **Backup** tab offers **Move Backup** (grey), **Copy Backup**, **Remove from**, **Permissions** and **Properties**. Click **Remove from**. The menu lists one item, **Disk**. No item named **Configuration** appears. <!-- ev: m08-remove-from -->

![The Remove from menu with one item, Disk](../images/vbr-console/33-bk-remove-from.png)

Click **Properties** on a backup to read its files. The `vbr-t-mgmt` backup listed one `.vbk` file of 48.0 GB data size and 578 MB backup size, and `Restore points: 1`. <!-- ev: m08-props -->

![The properties of the backup with one vbk file](../images/vbr-console/33-bk-properties.png)

Veeam names **Remove from > Disk** as the way to delete backup files ([Deleting Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_delete_backup.html)). Click **Remove from > Disk**. The prompt reads `Delete backup vbr-t-mgmt from disk?`. Click **Yes**. <!-- ev: m08-delete -->

![The prompt that asks to delete the backup from disk](../images/vbr-console/33-bk-delete-confirm.png)

A **Backup Deletion Job** session opened. It ended with `Success` after 39 seconds with the message `vbr131-ga-nfs-repo: 1 deleted, 0 skipped, 0 warned, 0 failed`. <!-- ev: m08-session -->

![The Backup Deletion Job session](../images/vbr-console/33-bk-deletion-session.png)

## Next steps

- Continue with [Check Veeam backup chains and guest freeze on ROVS VMs](26-chains-and-quiescence.md).
- Veeam lists the job actions in [Managing Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_manage_jobs.html) and the backup actions in [Managing Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_manage_backup.html).
- Nothing from this page remains: the job, the clone and the backup were deleted.

## Where these come from

- [Managing Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_manage_jobs.html)
- [Cloning Backup Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_clone_job.html)
- [Disabling and Enabling Backup Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_enable_job.html)
- [Deleting Backup Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_delete_job.html)
- [Managing Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_manage_backup.html)
- [Deleting Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_delete_backup.html)
