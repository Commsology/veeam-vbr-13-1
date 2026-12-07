# Test Veeam retention, health check and GFS on ROVS

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Set a one-day retention, a backup file health check, a GFS policy and a synthetic full on Veeam jobs for ROVS VMs, then read what each setting does.

Time: 2 hours, most of it waiting for scheduled runs.

![On the Veeam server, the job vbr-t-ret backs up vbr-rlin02-s with a one-day retention and a health check. The job vbr-t-gfs backs up vbr-rlin02-r with a GFS policy and a synthetic full. Both write to vbr131-ga-nfs-repo.](../images/overview/28-retention-health-check-gfs.drawio.svg)

Diagram: the two jobs, their VMs and the shared repository. [Download the editable SVG](../images/overview/28-retention-health-check-gfs.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. Job with a one-day retention and the health check, created in Steps 1 to 3.
2. Job with a GFS policy and a synthetic full, created in Step 6.

## What you will learn

- Which unit the retention policy of a job for ROVS VMs uses, and what a one-day retention does to a chain in the first hour.
- Which maintenance options the **Maintenance** tab offers, and what a scheduled health check session looks like.
- Which restore points get GFS flags, and what the job needs before GFS can apply.
- Whether a synthetic full is created at the first scheduled run on its day.

## Terms used in this page

- **Retention policy**: the period that Veeam keeps restore points in a backup chain. The console sets it in days for jobs for ROVS VMs.
- **Forever forward incremental**: a chain with one full backup file and incremental files after it. Veeam removes the oldest incremental file from the chain once it is past the retention period.
- **GFS**: Grandfather-Father-Son. A long-term retention policy that keeps selected full backups as weekly, monthly and yearly restore points.
- **GFS flag**: a letter on a full restore point: `W` for weekly, `M` for monthly and `Y` for yearly. A flagged full backup stays until its GFS period ends.
- **Health check**: a scheduled session that reads the restore points of a chain, compares their CRC values with the stored values and checks that the data blocks are present.
- **Synthetic full**: a full backup file that Veeam builds from the files already in the chain, with no second read of the whole VM.

## Pass conditions

- The retention field of a job accepts 1 and offers days only.
- The **Maintenance** tab offers the backup file health check, and the health check starts a session at its scheduled time and ends with `Success`.
- A job with a GFS policy and a synthetic full day marks a full restore point with GFS flags.
- A synthetic full appears at the first scheduled run of its day, on a job whose first full backup was made on an earlier day.
- A one-day job keeps all its restore points while it holds 3 or fewer, even after a day.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- Two running Linux VMs: `vbr-rlin02-s` and `vbr-rlin02-r` in the namespace `vbr-rtest`, as in [Check Veeam backup chains and guest freeze on ROVS VMs](26-chains-and-quiescence.md).
- The console clock of the backup server. This page uses the console time of the lab, which was UTC-6, and Thursday as the run day. Replace the times and the weekday with the values of your server.

## Step 1: Create a job with a one-day retention

Create the job `vbr-t-ret` for `vbr-rlin02-s` as in [Manage Veeam backup jobs and backups for ROVS VMs](25-job-management.md). On the **Storage** step, set **Retention policy** to `1`. The field is a number with the unit `days` next to it, and the console offers no other unit. <!-- ev: r01-days -->

![The Storage step with a retention policy of 1 day](../images/vbr-console/36-retention-one-day.png)

The text under the **Keep certain full backups longer for archival purposes** check box reads `Periodic fulls are not enabled in Advanced settings.` because the job has no synthetic or active full backup schedule. <!-- ev: g01-needs-fulls -->

Veeam states the unit: [Retention Policies](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_retention_policies_hiw.html) reads "Restore points in the backup chain are stored only for the allowed period of time (in days)." <!-- ev: r01-days-cited -->

## Step 2: Turn on the backup file health check

Click **Advanced job settings**, open the **Maintenance** tab and select **Perform backup files health check (detects and auto-heals corruption) on**. The default schedule reads `At 05:00 on Last Saturday of every month`. Click **Configure**, select **Weekly**, click **Days**, select `Thursday`, clear `Saturday` and click **OK**. Set the time to a few minutes ahead of the console clock. The lab used `10:25 PM`. Click **OK**. The tab shows `At 22:25 on Thursday`. <!-- ev: h01-config -->

![The Maintenance tab with the health check on Thursday at 22:25](../images/vbr-console/36-health-check-schedule.png)

The tab holds the health check and no other option. It showed no setting for defragmenting or compacting the full backup file, with synthetic full backups on and with them cleared. <!-- ev: h02-no-compact -->

![The Backup tab with synthetic full and active full cleared](../images/vbr-console/36-backup-tab-no-fulls.png)

Veeam recommends that the backup schedule and the health check schedule of a job do not overlap: [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html). <!-- ev: h02-overlap-cited -->

## Step 3: Run the job every 10 minutes

On the **Schedule** step, select **Run the job automatically** and **Periodically every**. Select `Minutes` in the unit list and raise the number to `10`. The number is a spin box, and typing into it did not change the value. Click **Apply** and **Finish**. <!-- ev: s01-minutes -->

![The Schedule step with a run every 10 minutes](../images/vbr-console/36-schedule-minutes.png)

The first session started within a minute of Finish, at 10:10 PM. The next sessions started at 10:20 PM, 10:30 PM and 10:40 PM.

## Step 4: Read the restore points of the one-day job

Select **Home > Backups > Disk**, press **F5**, select `vbr-t-ret`, click **Properties**, select a file and press the right arrow key to reach the **Retention** column. After the runs of 10:10 PM, 10:20 PM, 10:30 PM and 10:40 PM the list shows `Restore points: 4`: one `.vbk` file from the first session and three `.vib` files. The **Retention** column is empty for all four. Nothing was removed or merged. <!-- ev: r02-points -->

![The files of the backup vbr-t-ret](../images/vbr-console/36-ret-files.png)

![The date, retention and type columns of the backup vbr-t-ret](../images/vbr-console/36-ret-points.png)

All four restore points were younger than one day. Veeam states that it removes redundant restore points of a forever forward incremental chain once a day, when they are older than the time limit: [Backup Retention](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_retention_hiw.html). <!-- ev: r02-points-cited -->

A second one-day job, `vbr-t38-ret` with the VM `vbr-t38ret01`, ran twice on 2026-11-18 (11:59:45 and 12:02:44 UTC) and a third time 24 hours later, at 12:02:29 UTC on 2026-11-19. The third session ended with `Success`, and its log has no retention line. `Get-VBRRestorePoint -Name vbr-t38ret01` then listed three restore points: the full of 2026-11-18 11:59:45, and the increments of 2026-11-18 12:02:44 and 2026-11-19 12:02:29. Nothing was removed or merged. <!-- ev: r05-third-run -->

Two documented rules explain this: Veeam keeps at least 3 restore points whatever the number of days, and it keeps restore points for N + 1 days, where N is the retention in days ([Short-Term Retention Policy](https://helpcenter.veeam.com/docs/vbr/userguide/retention_policy.html?ver=13)). With N = 1, a point becomes redundant only after 2 days, and only when the chain holds more than 3 points. <!-- ev: r05-cited -->

A fourth run started on 2026-11-24 at 07:04:03 UTC, when the chain held three points and the oldest was nearly 6 days old. The session ended with `Success` at 07:05:51, and its log again has no retention line. The restore points then read: a full of 2026-11-18 12:02:44, and the increments of 2026-11-19 12:02:29 and 2026-11-24 07:04:06. The full of 2026-11-18 11:59:45 is gone. Veeam merged the oldest increment into the full backup file, so the full now carries the time of that increment, and the chain is back to three points. <!-- ev: r06-fourth-run -->

![The backup files of vbr-t38-ret after the merge](../images/vbr-console/36-t38-ret-files-after-merge.png)

The merge ran inside the job session, not as a separate daily task. The transform log of the backup on the backup server, `Task.Transform.vbr-t38ret01_Backup.log` under `C:\ProgramData\Veeam\Backup\Endpoint\Backup\`, shows `Merging oldest incremental backup into full backup file` from 07:05:43 to 07:05:45 UTC, eight seconds before the session ended. To see that a merge happened, read the restore points or the backup files; the job session log does not show it. <!-- ev: r06-merge-log -->

## Step 5: Read the health check session

At 10:25 PM the session `HealthCheck vbr-t-ret` with the session type `Backup Health...` appeared under **Last 24 Hours > Running** with the status `Working`. Under **Last 24 Hours > Success** it shows the start time `10:25 PM`, the end time `10:27 PM` and the status `Success`. The job session of 10:20 PM had ended at 10:22 PM, and the next job session started at 10:30 PM. <!-- ev: h03-session -->

![The health check session while it runs](../images/vbr-console/36-health-check-running.png)

![The health check session with the status Success](../images/vbr-console/36-health-check-success.png)

Veeam describes the check: [How Health Check Works](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_how_health_check_works.html) reads "On the day scheduled for a health check to run, Veeam Backup & Replication starts a new health check session." <!-- ev: h03-session-cited -->

## Step 6: Create a job with a GFS policy and a synthetic full

Create the job `vbr-t-gfs` for `vbr-rlin02-r`. In **Advanced job settings** keep **Create synthetic full backups periodically on** selected, click **Configure**, click **Days**, select `Thursday` and clear `Saturday`. Click **OK** three times. <!-- ev: y01-synthetic -->

![The Backup tab with synthetic full backups on Thursday](../images/vbr-console/36-synthetic-thursday.png)

On the **Storage** step, select **Keep certain full backups longer for archival purposes** and click **Configure**. Select **Keep weekly full backups for** `1` weeks and set **If multiple full backups exist, use the one from** to `Thursday`. Select **Keep monthly full backups for** `1` months and set **Use weekly full backup from the following week of a month** to `Second`. Click **OK**. The step shows `1 weekly, 1 monthly`. Set the schedule to every 10 minutes as in Step 3 and finish the wizard. <!-- ev: g02-config -->

![The Configure GFS window with weekly and monthly retention](../images/vbr-console/36-gfs-configure.png)

![The Storage step with the GFS summary](../images/vbr-console/36-gfs-storage.png)

Veeam states that GFS needs scheduled full backups: [Configuring GFS Policy Schedules](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_create_gfs.html) reads "After you configure the GFS retention policy settings, schedule active full or synthetic full backups. Otherwise, no new full backups will be automatically produced, and Veeam Backup & Replication will be unable to leverage them for long-term retentions." <!-- ev: g02-config-cited -->

## Step 7: Read the GFS flags

Open **Properties** of `vbr-t-gfs` as in Step 4. After the runs of 10:10 PM, 10:20 PM and 10:30 PM the **Retention** column shows `WM` on the full restore point of 10:10:21 PM and nothing on the two incremental restore points. <!-- ev: g03-flags -->

![The retention column of the backup vbr-t-gfs with the flags WM](../images/vbr-console/36-gfs-flags.png)

![The files of the backup vbr-t-gfs](../images/vbr-console/36-gfs-files-thursday.png)

The first session ran on a Thursday and made the first full backup. The same full backup carries the weekly flag for Thursday and the monthly flag for the second week of November.

## Step 8: Check the synthetic full of the run day

On Thursday, `vbr-t-gfs` ran every 10 minutes with a synthetic full set for Thursday. The session of 10:10 PM made the first full backup. The ten sessions from 10:20 PM to 11:50 PM each added an incremental restore point, and no synthetic full appeared. The list of 12 restore points at 12:05 AM holds one full restore point, the one with the flags `WM`. <!-- ev: y02-thursday -->

![The restore points of the backup vbr-t-gfs after midnight](../images/vbr-console/36-gfs-points-after-midnight.png)

To test a synthetic full on a day after the first full, edit `vbr-t-ret`. Open **Advanced job settings**, select **Create synthetic full backups periodically on**, click **Configure**, click **Days**, select `Friday`, clear `Saturday` and click **OK** three times. Keep the 10-minute schedule and finish the wizard. The edit was made on Thursday at 10:46 PM. <!-- ev: y03-friday -->

![The Backup tab with synthetic full backups on Friday](../images/vbr-console/36-synthetic-friday.png)

The first session on Friday started at 12:00 AM. At 12:05 AM the properties of `vbr-t-ret` listed its 12:00:29 AM restore point as `Increment`. At 12:15 AM the same restore point is listed as `Full` with a backup size of 636 MB, and a new `.vbk` file with the date `2026-11-13` in its name is in the file list. The 13 restore points hold two full restore points, 10:10:20 PM and 12:00:29 AM. The synthetic full was therefore created at the first scheduled run of its day and was finished a few minutes after the session started. <!-- ev: y04-friday-full -->

![The restore points of the backup vbr-t-ret with the synthetic full of 12:00 AM](../images/vbr-console/36-synthetic-friday-points.png)

![The files of the backup vbr-t-ret with the new full file](../images/vbr-console/36-synthetic-friday-files.png)

Veeam describes the same behaviour: [Synthetic Full Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_synthetic_full_backup.html) reads "Veeam Backup & Replication triggers a backup job to create a synthetic full backup even if a regular backup session is not scheduled on this day." <!-- ev: y02-cited --> 

## Next steps

- Select the jobs `vbr-t-ret` and `vbr-t-gfs` in **Home > Jobs > Backup** and click **Disable** on the **Job** tab. Both run every 10 minutes until then.
- Delete the jobs in the console, then their backups under **Backups > Disk** with **Remove from > Disk**.
- Continue with [Find Veeam notification and job option settings for ROVS](27-notifications.md).

## Where these come from

- [Retention Policies](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_retention_policies_hiw.html)
- [Backup Retention](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_retention_hiw.html)
- [How Health Check Works](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_how_health_check_works.html)
- [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html)
- [Configuring GFS Policy Schedules](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_create_gfs.html)
- [Synthetic Full Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_synthetic_full_backup.html)
