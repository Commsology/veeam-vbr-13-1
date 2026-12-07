# Schedule a backup health check with Veeam for ROVS VMs
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Turn on the backup files health check for a ROVS backup job in the Veeam console, set its schedule, and see what a manual job run does with it.

Time: 30 minutes.

![The job vbr-eval-linux02 has a weekly health check. The check reads the backup files of the job in the repository.](../images/overview/15-health-check.drawio.svg)

Diagram: the job, its repository and the health check set on the job. [Download the editable SVG](../images/overview/15-health-check.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The weekly health check, set in Step 2.

## What you will learn

- Where the health check setting is in a ROVS backup job.
- What the default health check schedule is.
- What happened on manual runs on the scheduled day.

## Terms used in this page

- **Health check**: a Veeam check of the backup files in the repository that detects corruption and heals it where it can.
- **Storage-level corruption guard**: the name of the group that holds the health check setting.

## Pass conditions

- The job `vbr-eval-linux02` has the health check turned on with a weekly schedule.
- The job's manual runs on the scheduled day end with `Success`.

## Before you begin

- The job `vbr-eval-linux02` from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).

## Step 1: Open the Maintenance settings

In the Veeam console, open **Home**, select **Jobs** then **Backup**, select `vbr-eval-linux02` and click **Edit**. Click **Next** until the **Storage** step shows. Click **Advanced job settings** and select the **Maintenance** tab. <!-- ev: maintenance-tab -->

The tab shows one group, **Storage-level corruption guard**, with the check box **Perform backup files health check (detects and auto-heals corruption) on**. The box is clear. The default schedule reads `At 05:00 on Last Saturday of every month`.

## Step 2: Turn on the check and set a schedule

Select the check box and click **Configure**. In **Schedule Settings** select **Weekly**, click **Days**, select **Wednesday**, clear **Saturday** and click **OK**. Click **OK** on **Schedule Settings** and on **Advanced Settings**, then click **Finish**. <!-- ev: schedule-set -->

## Step 3: Run the job

Select the job and click **Start**. The session ends with `Success`. <!-- ev: manual-run -->

The session log lists the job start, the queue, the VM size, the processing of `vbr-linux02` and the job end. It has no line for a health check. A scheduled health check runs as its own session named `HealthCheck <job>`, not as a line in the job log: see Step 5 of [Test Veeam retention, health check and GFS on ROVS](28-retention-health-check-gfs.md). <!-- ev: manual-run --> <!-- ev: h03-session -->

## Next steps

Continue with [Set GFS long-term retention in Veeam for ROVS VMs](16-gfs-retention.md).

## Where these come from

- [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html)
