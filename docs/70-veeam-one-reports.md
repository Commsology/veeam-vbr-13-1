# Report on VBR and Hyper-V backups with Veeam ONE

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

Veeam ONE reported which Hyper-V VMs met a 24-hour RPO and the week's job history, and saved a scheduled report as a PDF with no mail server.

Time: 25 minutes.

![Architecture diagram: on the VBR server vbr131-ga-srv-01 in my-vpc, the Veeam ONE Reporting service reads the data collected from VBR and the Hyper-V cluster S2D-BM-CLUSTER (2 hosts, 14 VMs). From the Report Catalog in the Web Client, the Protected VMs report showed 3 of 14 VMs within a 24-hour RPO, Job History showed the current week, and Active Checkpoints, in the older report viewer, found no checkpoint older than a week. A PDF export from the preview became ready in the Downloads list, but Edge did not save the file. A schedule for Job History every 24 hours, saving to E:\Reports with no email, ran at creation and wrote a 550 KB, 5-page PDF, then ran the script report-done.bat with the report name and folder.](../images/overview/veeam-one-reports.drawio.svg)

Diagram: the reports run from the catalog and the scheduled report. [Download the editable SVG](../images/overview/veeam-one-reports.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Report Catalog**: the list of report templates in the Veeam ONE Web Client, each with parameters, a preview, export and a schedule.
- **RPO (recovery point objective)**: the longest time allowed since a VM's last restore point. The Protected VMs report counts a VM as protected only if it has a restore point within the RPO.
- **Report schedule**: a saved report that Veeam ONE generates on a timetable and delivers by email, to a folder, or both.
- **Checkpoint**: a Hyper-V point-in-time copy of a VM's disks and state. A checkpoint left in place grows and slows the VM.

## Pass conditions

- A Veeam ONE report lists the Hyper-V VMs that VBR protects.
- A scheduled report is delivered without a mail server.

## Before you begin

- Veeam ONE with VBR and the Hyper-V cluster added as data sources ([page 68](68-veeam-one-setup.md)).
- A folder the Veeam ONE Reporting service can write to, here `E:\Reports` on the VBR server.

## Step 1: Open the Report Catalog

In the Web Client, choose **Report Catalog** under **Compliance**. Each card names the platforms and tags of one report template. Type in **Search** to filter them:

![Report Catalog: Active Checkpoints, Alarms Current State Overview, Alarms Overview, Backup Alarms Overview, Backup Billing, Backup Copy Job, Backup Infrastructure Assessment and Backup Infrastructure Audit](../images/veeam-one/70-report-catalog.png)

<!-- ev: reports-protected -->

## Step 2: Run the Protected VMs report

Search for `Protected VMs` and open the first card. Set **Scope** to **Infrastructure objects**, so the report covers every VM on the Hyper-V cluster rather than only the VMs in VBR jobs, and keep **RPO** at 24 hours:

![Protected VMs report settings: scope Protected infrastructure, Infrastructure objects, VM folders, VMware Cloud Director objects or Business View objects; RPO 24 hours; Preview, Save to and Schedule](../images/veeam-one/70-protected-vms-parameters.png)

Choose **Preview**. The summary counts 14 VMs, 6 protected and 11 unprotected:

![Protected VMs summary: Total VMs 14, Protected VMs 6 (with backup 3, with backup copy 2, with replication 1), Unprotected VMs 11, VMs in multiple jobs 2](../images/veeam-one/70-protected-vms-summary.png)

The two counts add up to more than 14, because "Protected VMs" counts each VM once per job. Open **Report Data** and expand **Protected** to see the rows: three VMs, `vbr-hv-lin01`, `vbr-hv-win01` and `vbr-hv-smb-lin01`, in six VM and job pairs. The other 11 VMs have no restore point within 24 hours:

![Report Data, Protected, Hyper-V: vbr-hv-lin01 in vbr-hv-net and vbr-hv-net-imm, vbr-hv-smb-lin01 in vbr-hv-sobr, vbr-hv-win01 in vbr-hv-net, vbr-hv-net-imm and vbr-hv-repl-net](../images/veeam-one/70-protected-vms-data.png)

<!-- ev: reports-protected -->

## Step 3: Export the report as a PDF

Choose **Download**, then **PDF**, and **Export**. Veeam ONE builds the file on the server and lists it under **Downloads** in the top bar as **Ready to download**:

![Downloads menu: Recent report downloads, Protected VMs_2026_11_28.pdf, Ready to download](../images/veeam-one/70-pdf-ready.png)

Selecting the entry in Edge on the VBR server saved no file to the Downloads folder. Step 5 delivers a PDF to a folder instead. <!-- ev: reports-pdf -->

## Step 4: Run a Hyper-V report and the job history

Open **Active Checkpoints**. It opens in a new tab in an older report viewer, with its own toolbar and page count. With the default age of more than one week, no VM had an active checkpoint:

![Active Checkpoints report: scope Virtual Infrastructure, checkpoints older than 1 week, Top VMs by Active Checkpoint Size and Age, No data available](../images/veeam-one/70-active-checkpoints.png)

The report's age field accepts hours, days, weeks or months, and its minimum is 1 (`The minimum number is 1`). With the age set to 1 hour and **Ignore replica VMs created by Veeam products** cleared, the report listed the checkpoints of the replica VM `vbr-hv-win01_replica`: four rows of 4.00 MB each, created on 11/27/2026 6:47:41 AM, in `S2D-BM-CLUSTER`. <!-- ev: reports-checkpoint-replica -->

![Active Checkpoints details: vbr-hv-win01_replica, Veeam Replica Restore Point, S2D-BM-CLUSTER, 4.00 MB, Powered off](../images/veeam-one/70-active-checkpoints-replicas.png)

A standard checkpoint named `issue157-active-checkpoint` was then created on the running cluster VM `vbr-hv-win01-fb` with `Checkpoint-VM`. About 70 minutes later, with the age at 1 hour and replica VMs ignored, the report listed that checkpoint: delta size 360.00 MB, created 12/1/2026 2:07:19 AM, in `C:\ClusterStorage\S2D-CSV\Failback`, VM state `Powered on`. A checkpoint made at the same time on a VM on `poc-s2d-bm-repl`, a host that is not a Veeam ONE data source, was not listed. <!-- ev: reports-checkpoint-vm -->

![Active Checkpoints summary: Top VMs by Active Checkpoint Size, 360 MB, and by Age, 1 hour](../images/veeam-one/70-active-checkpoints-hour.png)

![Active Checkpoints details: vbr-hv-win01-fb, issue157-active-checkpoint, S2D-BM-CLUSTER, 360.00 MB, Powered on](../images/veeam-one/70-active-checkpoints-details.png)

Open **Job History** and choose **Preview**. For the current week, `vbr-hv-net` had the longest average run time, 0.13 hours, and transferred the most data, 19.23 GB:

![Job History: Top 5 Jobs by Average Duration, vbr-hv-net 0.13 hours; Top 5 Jobs by Transferred Data, vbr-hv-net 19.23 GB](../images/veeam-one/70-job-history.png)

<!-- ev: reports-hyperv -->

## Step 5: Schedule a report to a folder

In the Job History preview, choose **Schedule**. Keep the name and the folder **My reports**, and keep **Periodically every 24 hours**. On **Delivery**, clear **Send by email**; the wizard warns that no SMTP server is set. Keep **Save to a folder** and **Run a script after report generation**, and choose **PDF**:

![Delivery: Send by email with the warning SMTP server settings are not configured; Save to a folder; Run a script after report generation; PDF, A4, Portrait](../images/veeam-one/70-schedule-delivery.png)

Set the target folder to `E:\Reports`. For the script, pass the report name and folder, which the wizard lists as variables:

![Script Options: path E:\Automation\report-done.bat "%ReportName%" "%ReportFolder%"; supported variables %ReportName%, %ReportFolder%, %JobName%](../images/veeam-one/70-schedule-script.png)

Choose **Finish**. The schedule ran at once, and **Scheduling** shows it with status `Success`:

![Scheduling: Success, Job History, Report, E:\Reports, Periodic, created by VBR131-GA-SRV-0\Administrator](../images/veeam-one/70-scheduling-success.png)

<!-- ev: reports-schedule -->

## Step 6: Check the delivered report

```powershell
Get-ChildItem E:\Reports
Get-Content E:\Automation\report-done.log
```

```text
Job History_2026_11_28.pdf  549758
Sat 11/28/2026 14:12:00.54 user=Administrator args=""Job History_2026_11_28.pdf"" "E:\Reports"
```

The PDF has 5 pages, made by the Veeam ONE Reporting service. The script ran in the same second, as the Veeam ONE service account. Veeam ONE already puts quotes around `%ReportName%`, so do not add your own. The first page carries the report parameters, the charts and the start of the job table:

![First page of the Job History PDF: report parameters, Top 5 Jobs by Average Duration and by Transferred Data, Successful Backup Ratio by Day, and Job Details for vbr-hv-app and vbr-hv-net](../images/veeam-one/70-job-history-pdf-page1.png)

<!-- ev: reports-schedule -->

## What was found

- **Reports cover Hyper-V VMs that VBR does not protect** when the scope is the virtual infrastructure rather than the VBR server.
- **"Protected VMs" in the summary counts VM and job pairs.** Read the report data for the number of distinct VMs.
- **A schedule delivers to a folder with no mail server**, and can run a script with the report name and folder.
- **Some templates still open in an older report viewer**, in a separate tab.

## Limits of this test

- Edge did not save the PDF exported from the preview; the scheduled report to a folder was used instead.
- Email delivery needs an SMTP server, which the lab does not have.
- The catalog search found no report named "Immutability"; repository immutability appears in the Threat Center.

## Next steps

- Clean up: delete the schedule `Job History`, the folder `E:\Reports`, and `E:\Automation\report-done.bat` with its log.
- Next: Business View groups for the Hyper-V VMs.
- Back to [page 69](69-veeam-one-alarms.md) for Veeam ONE alarms.

## Where these come from

- [About Veeam ONE Reporter](https://helpcenter.veeam.com/docs/one/reporter/about.html)
