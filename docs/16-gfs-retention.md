# Set GFS long-term retention in Veeam for ROVS VMs
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Turn on weekly and monthly GFS retention for a Veeam job on ROVS VMs, run an Active Full, and read the restore point types and GFS flags in the console.

Time: 45 minutes.

![The job vbr-eval-linux02 writes an Active Full to the repository. With GFS retention set, the repository keeps one weekly and one monthly restore point beside the daily ones.](../images/overview/16-gfs-retention.drawio.svg)

Diagram: the job and the restore points that GFS retention keeps. [Download the editable SVG](../images/overview/16-gfs-retention.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The GFS settings, set in Step 2 and read in Step 4.

## What you will learn

- Where the GFS settings are in a ROVS backup job.
- Which GFS periods the job offers.
- What the restore point list shows after an Active Full with GFS on.

## Terms used in this page

- **GFS**: grandfather-father-son retention. Veeam keeps selected full backups for weeks, months or years on top of the normal retention.
- **Restore point type**: the `Type` column of the restore point list. `R` marks a regular restore point.
- **GFS flag**: a letter in the `Retention` column of a full restore point: `W` for weekly, `M` for monthly and `Y` for yearly.

## Pass conditions

- The job `vbr-eval-linux02` shows `1 weekly, 1 monthly` under the GFS check box.
- The Active Full ends with `Success`.

## Before you begin

- The job `vbr-eval-linux02` from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).

## Step 1: Open the GFS settings

In the Veeam console, open **Home**, select **Jobs** then **Backup**, select `vbr-eval-linux02` and click **Edit**. Click **Next** until the **Storage** step shows. The **Retention policy** box reads `7` days. Select **Keep certain full backups longer for archival purposes** and click **Configure**. <!-- ev: gfs-dialog -->

The **Configure GFS** window lists three rows: weekly full backups kept for a number of weeks, monthly full backups kept for a number of months, and yearly full backups kept for a number of years. Each row has a check box. The weekly row names the weekday to use. The monthly row names the week of the month. The yearly row names the month.

## Step 2: Set one weekly and one monthly period

Select **Keep weekly full backups for** with `1` week and the weekday `Wednesday`. Select **Keep monthly full backups for** with `1` month and the week `First`. Click **OK**. The Storage step now reads `1 weekly, 1 monthly`. Click **Finish**. <!-- ev: gfs-set -->

## Step 3: Run an Active Full

Select the job and click **Active Full**. Click **Yes** on the prompt. The session ends with `Success`. <!-- ev: gfs-run -->

## Step 4: Read the restore point types

Open **Home**, select **Backups** then **Disk**, expand `vbr-eval-linux02`, select `vbr-linux02` and click **Entire VM**, then **Red Hat OpenShift Virtualization**. Click **Point** and expand the job. <!-- ev: gfs-types -->

The **Type** column reads `Full (R)` for the point of the Active Full and `Increment (R)` for the point of the next run. <!-- ev: gfs-types -->

GFS flags are in the **Retention** column, which is to the right of **Type**: press the right arrow key to reach it. The flags are `W` for weekly, `M` for monthly and `Y` for yearly. In [Test Veeam retention, health check and GFS on ROVS](28-retention-health-check-gfs.md), a job with a periodic full backup schedule showed `WM` in that column on its first full restore point. Veeam states that GFS needs scheduled active full or synthetic full backups; page 28 Step 6 quotes the sentence. <!-- ev: g03-flags --> Click **Cancel** on both windows.

## Next steps

Continue with the next backup test page.

## Where these come from

- [Step 4. Configure Backup Destination Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_destination.html)
