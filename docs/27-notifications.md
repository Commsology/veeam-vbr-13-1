# Find Veeam notification and job option settings for ROVS

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Open the Veeam Backup & Replication Options dialog and the advanced settings of a ROVS backup job, and read what each notification and option tab offers.

Time: 30 minutes.

![The Veeam console opens the Options dialog and the job wizard on the Veeam server. The pages read the email settings, the event forwarding settings and the advanced settings of a job.](../images/overview/27-notifications.drawio.svg)

Diagram: the console, the server and the settings the steps read. [Download the editable SVG](../images/overview/27-notifications.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are the settings this page reads; the page changes nothing.

1. The email settings, read in Step 2.
2. The event forwarding settings (SNMP and syslog), read in Step 3.
3. The advanced settings of a job, read in Step 5.

## What you will learn

- Which tabs the Options dialog holds and what the email, SNMP and syslog settings ask for.
- Which tabs the advanced settings of a ROVS backup job hold.
- Which job wizard steps a ROVS backup job has.

## Terms used in this page

- **Event forwarding**: the sending of backup server events to an SNMP receiver or a syslog server.
- **SNMP**: Simple Network Management Protocol. A receiver collects traps that the backup server sends.
- **Syslog**: a standard for sending event messages to a log server over UDP, TCP or TLS.
- **Community string**: the shared name that an SNMP receiver accepts with a trap.

## Pass conditions

- The Options dialog opens and each tab in Step 2 to Step 4 shows the fields that the step names.
- The email and event forwarding dialogs close with **Cancel**, and the settings stay as they were.
- The advanced settings of a job show the five tabs that Step 5 names.

## Before you begin

- The console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- No mail server, SNMP receiver or syslog server is needed. The steps cancel every dialog and enter no server name.

## Step 1: Open the Options dialog

Click the menu button at the top left of the console and click **Options**. The dialog shows seven tabs in two rows: **Veeam Intelligence**, **Notifications**, **History**, **I/O Control**, **Security**, **Email Settings** and **Event Forwarding**. Selecting a tab in the top row swaps the two rows. <!-- ev: n01-options -->

![The I/O Control tab of the Options dialog with all seven tab names](../images/vbr-console/35-opt-options.png)

## Step 2: Read the email settings

Select **Email Settings**. The tab shows the first check box, which enables email notifications, cleared and all fields grey. Select the box to enable the fields: <!-- ev: n02-email -->

- **Mail server**, set to `SMTP server (basic authentication)`, with an **Advanced** link.
- **SMTP server**, **From** and **To**.
- **Subject**, set to `[%JobResult%] %JobName% (%ObjectCount% objects) %Issues%`.
- A **Test Message** link.
- **Send daily reports at**, set to `10:00 PM`.
- **Notify on**: **Success**, **Warning**, **Failure** and **Suppress notifications until last job retry**, all selected.
- **Send me a daily AI-powered summary of all backup activities**, grey, with the text `Requires Veeam Intelligence Advanced mode to be enabled.`

![The Email Settings tab with the box selected](../images/vbr-console/35-opt-email-ticked.png)

Click **Cancel** without entering a server. Veeam lists three mail server methods, SMTP basic authentication, Google Gmail OAuth 2.0 and Microsoft 365 OAuth 2.0, in [Configuring Global Email Notification Settings](https://helpcenter.veeam.com/docs/vbr/userguide/general_email_notifications_console.html). The same page states that Implicit TLS over port 465 is not supported.

## Step 3: Read the event forwarding settings

Select **Event Forwarding**. The tab holds two empty lists, **SNMP servers** with the columns **Name** and **Community string**, and **Syslog servers** with the columns **Name** and **Transport**. Each list has **Add**, **Edit** and **Remove**. The syslog list also has **Filters**. <!-- ev: n03-evfwd -->

![The Event Forwarding tab with empty SNMP and syslog lists](../images/vbr-console/35-opt-evfwd.png)

Click **Add** beside **SNMP servers**. The **Add SNMP Receiver** window asks for **Receiver**, a port set to `162`, and **Community string**. Click **Cancel**. <!-- ev: n03-snmp -->

![The Add SNMP Receiver window](../images/vbr-console/35-opt-snmp-add.png)

Click **Add** beside **Syslog servers**. The **Add Syslog Server** window asks for **Server**, a port set to `514`, and **Transport**, set to `UDP`. The **Transport** list holds `UDP`, `TCP` and `TLS`. Click **Cancel**. <!-- ev: n03-syslog -->

![The Add Syslog Server window](../images/vbr-console/35-opt-syslog-add.png)

![The Transport list of the Add Syslog Server window](../images/vbr-console/35-opt-syslog-transport.png)

Veeam describes both dialogs in [Configuring Global SNMP Settings](https://helpcenter.veeam.com/docs/vbr/userguide/general_snmp_settings.html) and [Adding Syslog Servers](https://helpcenter.veeam.com/docs/vbr/userguide/syslog_servers_add.html). It states that SNMP traps go to up to 5 destinations, that SNMP versions 1 and 2 are supported ([SNMP Settings](https://helpcenter.veeam.com/docs/vbr/userguide/snmp_settings.html)), and that the default syslog ports are 514 for TCP and UDP and 6514 for TLS.

## Step 4: Read the other tabs

Select **Notifications**. The tab holds three groups: <!-- ev: n04-notifs -->

- **Backup storage**: a warning at `10` percent free disk space, selected.
- **Production datastores**: a warning at `10` percent free disk space and a skip of VM processing at `5` percent free disk space, both selected.
- **Support expiration**: **Enable notifications about support contract expiration**, selected.

![The Notifications tab](../images/vbr-console/35-opt-notifs.png)

Select **Veeam Intelligence**. The tab offers the modes **Disabled**, **Basic** and **Advanced**, with **Basic** selected, and a grey **Enable full administrative access** box under **Advanced**. <!-- ev: n04-intelligence -->

![The Veeam Intelligence tab](../images/vbr-console/35-opt-intel.png)

The **I/O Control** tab holds **Enable storage latency control**, cleared, with the values `20` ms and `30` ms. Click **Cancel** to close the dialog.

## Step 5: Read the advanced settings of a job

Select a ROVS backup job, click **Edit**, click **Next** until the **Storage** step shows and click **Advanced job settings**. The window holds five tabs: **Backup**, **Maintenance**, **Storage**, **Red Hat OpenShift Virtualization** and **Notifications**. <!-- ev: n05-tabs -->

![The Backup tab with synthetic full selected on Saturday](../images/vbr-console/35-advanced-backup.png)

The **Backup** tab holds the periodic synthetic full and active full settings. The **Maintenance** tab holds **Perform backup files health check (detects and auto-heals corruption)**, cleared, with the text `At 05:00 on Last Saturday of every month`.

![The Maintenance tab](../images/vbr-console/35-advanced-maintenance.png)

The **Storage** tab holds three grey, selected boxes, **Enable inline data deduplication**, **Exclude swap file blocks** and **Exclude deleted file blocks**, a **Compression level** list set to `Optimal (recommended)` and a **Storage optimization** list set to `1MB (recommended)`. Veeam lists the levels `None`, `Dedupe-friendly`, `Optimal`, `High` and `Extreme` in [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html). <!-- ev: n05-storage -->

![The Storage tab](../images/vbr-console/35-advanced-storage.png)

The **Red Hat OpenShift Virtualization** tab holds one box, **Enable Red Hat OpenShift Virtualization Guest Tools quiescence**. [Check Veeam backup chains and guest freeze on ROVS VMs](26-chains-and-quiescence.md) covers it.

![The Red Hat OpenShift Virtualization tab](../images/vbr-console/35-advanced-openshift.png)

The **Notifications** tab holds **Send email notifications to the following recipients**, cleared, a recipient field with the hint `Use a semicolon to separate multiple recipient addresses` and the text `Global email notification settings will be used.` The tab has no SNMP setting. <!-- ev: n05-notifs -->

![The Notifications tab of the job](../images/vbr-console/35-advanced-notifications.png)

Click **Cancel** on the advanced settings and on the wizard, and click **Yes** on the prompt `Exit without applying changes?`. Veeam states that job reports go out only after the global email settings are enabled ([Configuring Job Notification Settings](https://helpcenter.veeam.com/docs/vbr/userguide/job_email_notifications.html)).

## Step 6: Read the steps of the job wizard

The backup job wizard for ROVS VMs has five steps: **Name**, **Virtual Machines**, **Storage**, **Schedule** and **Summary**. No step for guest processing or application items exists. The **Virtual Machines** step has the buttons **Add**, **Remove**, **Exclusions**, **Up** and **Down**, and lists the VMs with the columns **Priority**, **Name**, **Type** and **Size**. <!-- ev: n06-wizard -->

![The Virtual Machines step with Add, Remove, Exclusions, Up and Down](../images/vbr-console/33-job-edit-vms.png)

The **Schedule** step holds **Run the job automatically** with **Daily at this time**, **Monthly at this time** and **Periodically every**, and **Retry failed items processing** with `3` times and `10` minutes.

![The Schedule step](../images/vbr-console/33-job-schedule-page.png)

## Next steps

- Configure a mail server, an SNMP receiver or a syslog server when you have one, and use the **Test Message** link on the **Email Settings** tab.
- Continue with the next page in the series.

## Where these come from

- [Configuring Global Email Notification Settings](https://helpcenter.veeam.com/docs/vbr/userguide/general_email_notifications_console.html)
- [Configuring Global SNMP Settings](https://helpcenter.veeam.com/docs/vbr/userguide/general_snmp_settings.html)
- [Adding Syslog Servers](https://helpcenter.veeam.com/docs/vbr/userguide/syslog_servers_add.html)
- [Configuring Job Notification Settings](https://helpcenter.veeam.com/docs/vbr/userguide/job_email_notifications.html)
- [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html)
