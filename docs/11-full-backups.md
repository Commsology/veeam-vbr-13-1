# Create full backups on demand with Veeam on ROVS
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Set the full backup options of a Veeam job for ROVS VMs, run an active full backup from the console, and check the new full file in the repository.

Time: 30 minutes.

![The job vbr-eval-linux02 reads the VM vbr-linux02. An active full run writes a new .vbk full file to the repository.](../images/overview/11-full-backups.drawio.svg)

Diagram: the job, its VM and the new full file in the repository. [Download the editable SVG](../images/overview/11-full-backups.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The full file that Step 2 creates and Step 3 reads.

## What you will learn

- Where the synthetic full and active full settings are in a job.
- How to start an active full backup by hand.
- How to see which files a backup chain holds.

## Terms used in this page

- **Active full backup**: a full backup that reads all data from the VM again.
- **Synthetic full backup**: a full backup that Veeam builds from earlier backup files in the repository, without reading the VM.
- **VBK and VIB files**: a `.vbk` file is a full backup. A `.vib` file is an incremental backup.

## Pass conditions

- The job properties list a new `.vbk` file after the active full run.
- The session ends with `Success`.

## Before you begin

- The job `vbr-eval-linux02` from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md), run at least once.
- The Veeam console open on the backup server.

## Step 1: Open the advanced settings

In **Home**, select **Jobs > Backup**, select the job and click **Edit**. Click **Next** twice to reach **Storage** and click **Advanced job settings**. On the **Backup** tab, **Create synthetic full backups periodically** is ticked and set to Saturday. **Create active full backups periodically** is cleared. <!-- ev: advanced-settings --> <!-- ev: synthetic-default -->

A synthetic full schedule is not available when the repository is object storage. <!-- ev: synthetic-not-on-object -->

When the synthetic full day was set to the current day, Wednesday, the job made incremental files and no synthetic full. The first full backup was made earlier, and the job ran twice on that day, once by hand and once from a daily schedule. The repository held one `.vbk` file and three `.vib` files after both runs. The cause is not known. <!-- ev: synthetic-full-result --> <!-- ev: schedule-set -->

In a later test a synthetic full was created at the first scheduled run of its day, on a job whose first full backup was made on an earlier day: see Step 8 of [Test Veeam retention, health check and GFS on ROVS](28-retention-health-check-gfs.md).

Click **Cancel** on the settings window and on the wizard.

## Step 2: Start an active full backup

Select the job and click **Active Full** on the ribbon. Click **Yes** to confirm. The session runs for about four minutes for a 30 GB VM and ends with `Success`. <!-- ev: active-full-result -->

## Step 3: Check the files in the repository

In **Home**, select **Backups > Disk**, expand `vbr-eval-linux02`, select `vbr-linux02` and click **Properties** on the ribbon. The file list holds a new `.vbk` file with the time of the active full run, after the earlier `.vib` files.

PowerShell cannot list these restore points. `Get-VBRRestorePoint` fails with "created by an enterprise application plug-in". <!-- ev: powershell-restore-points -->

## Next steps

Delete the job and its backups when you finish the test rounds. Then continue with the next test page.

## Where these come from

- [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html)
