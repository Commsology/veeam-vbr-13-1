# Send Veeam ONE alarms by email, SNMP and syslog

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

Veeam ONE sent a failed-backup alarm by email, SNMP trap and syslog to receivers on the lab server, and Veeam Intelligence answered a product question.

Time: 45 minutes.

![Architecture diagram: in my-vpc, the backup job vbr-hv-smb was started and stopped and ended Failed. The Veeam ONE alarm Backup job state, with notifications to the default email group, an SNMP trap and a syslog message, sent email to a lab SMTP receiver on 127.0.0.1 port 2525 (test, alarm and resolve emails), an SNMP v1 trap with community public to a lab receiver on UDP 162, and RFC 5424 alarm records and audit events to a lab syslog receiver on UDP 514. Veeam Intelligence in basic mode sent a product question to the Veeam Intelligence service on the internet and answered with links to the Veeam ONE documentation. A ServiceNow instance, for incident creation, was not tested.](../images/overview/veeam-one-notifications.drawio.svg)

Diagram: the notification channels and the receivers that took them. [Download the editable SVG](../images/overview/veeam-one-notifications.drawio.svg). It opens in draw.io.

## Terms used in this page

- **SMTP**: the protocol that sends email to a mail server. Veeam ONE needs one to send alarm emails and scheduled reports.
- **SNMP trap**: a message a system sends to a monitoring server when something happens. Veeam ONE sends SNMP version 1 traps.
- **Syslog**: a standard format for sending log records to a log server. Veeam ONE sends RFC 5424 records over UDP or TCP.
- **Notification policy**: the Veeam ONE rule for when to email: on every alarm, or as a periodic summary.
- **Veeam Intelligence**: the AI assistant in the Veeam ONE Web Client. Basic mode answers product questions; Advanced mode also answers questions about the monitored data.

## Pass conditions

- An alarm reaches an email recipient, an SNMP receiver and a syslog server.
- Each feature that needs an outside service is tested, or recorded as a gap.

## Before you begin

- Veeam ONE with VBR as a data source ([page 68](68-veeam-one-setup.md)).
- A mail server, an SNMP trap receiver and a syslog server. The lab has none, so three small PowerShell receivers run on the VBR server; they are in `tools/lab-receivers/` in this repository. Each runs as a scheduled task for three hours and writes what it receives to a text file.

## Step 1: Start the lab receivers

```powershell
foreach ($n in 'lab-smtp','lab-syslog','lab-snmp') {
  schtasks /Create /TN $n /TR "powershell.exe -NoProfile -ExecutionPolicy Bypass -File E:\Automation\$n.ps1" /SC ONCE /ST 00:00 /RU SYSTEM /RL HIGHEST /F
  schtasks /Run /TN $n
}
```

The mail receiver listens on `127.0.0.1:2525`, the syslog receiver on UDP 514 and the SNMP receiver on UDP 162. <!-- ev: notify-receivers -->

## Step 2: Set the mail server and send a test email

In the Veeam ONE Client, open the main menu and choose **Notifications**. On **Mail Server Settings**, tick **Enable email notifications**, enter the SMTP server and a sender address, and set the port under **Advanced**:

![Mail Server Settings: SMTP server 127.0.0.1, From veeam-one@lab.test; Advanced Mail Server Settings: timeout 30000 ms, port 25 before the change, SSL and authentication off](../images/veeam-one/73-mail-server-advanced.png)

Choose **Send Test Email** and enter a recipient. Veeam ONE reports that the email was sent:

![Send Test Email: Test email has been sent](../images/veeam-one/73-test-email-sent.png)

The receiver logged the message with the subject `Veeam ONE` and the body `This is a test e-mail message sent by Veeam ONE.` <!-- ev: notify-email -->

## Step 3: Set recipients, SNMP and syslog

On **Email Notifications**, add the recipient with the level **Any state**. **Notification Policy** shows the default: email on every alarm for the **Mission Critical** policy, which covers all objects:

![Notification Policy: Mission Critical sends email on every alarm; Other sends periodical summary emails](../images/veeam-one/73-notification-policy.png)

On **SNMP Settings**, add a receiver, choose **Configure** and enter its address, port and community:

![SNMP Receiver Configuration: receiver 127.0.0.1, port 162, community string public](../images/veeam-one/73-snmp-receiver.png)

**ServiceNow** needs an instance URL and credentials, and was left off because the lab has no instance:

![ServiceNow page: Enable ServiceNow integration, instance URL, credentials, incident fields Caller, Assignment group and Close code](../images/veeam-one/73-servicenow.png)

On **Syslog**, tick **Enable syslog**, enter the server, keep UDP port 514, tick the four audit event types and choose **Test syslog integration**:

![Syslog: server 127.0.0.1, facility mail, UDP, port 514; message: A syslog test message has been successfully sent](../images/veeam-one/73-syslog-test.png)

The receiver logged `SysLog Test Message` from `Veeam_ONE_Server`. Choose **Finish**. <!-- ev: notify-settings -->

## Step 4: Add SNMP and syslog to an alarm

Alarms send only the default email until you add other channels. In **Alarm Management**, edit `Backup job state` and open **Notifications**. Add **Send SNMP trap** and **Send Syslog message**, each for **Any state**:

![Alarm Settings, Notifications: Send email to a default group, Send SNMP trap and Send Syslog message, condition Any state](../images/veeam-one/73-alarm-notification-actions.png)

The action list also offers **Send email notification** to other addresses, **Run script** and **Create ServiceNow incident**. <!-- ev: notify-alarm -->

## Step 5: Fail a job and read what arrived

Resolve any open `Backup job state` alarm first. The alarm left in the remediated state by page 69 did not fire again for a new failure. Then start `vbr-hv-smb` and stop it, as on [page 69](69-veeam-one-alarms.md). About a minute after the job ended, all three receivers had the alarm.

The email carries the object, the status change and Veeam ONE's knowledge base text:

![Alarm email: Alarm Triggered, object vbr131-ga-srv-0, source Job vbr-hv-smb, alarm Backup job state, status Error, previous status Reset/resolved, details of the canceled job, KB article summary, cause and resolution](../images/veeam-one/73-alarm-email.png)

The syslog record holds the same facts as fields:

```text
<19>1 2026-11-28T15:42:25.463048-06:00 vbr131-ga-srv-0 vbr131-ga-srv-0 5044 veeamdcs-alarm-5 [origin enterpriseId="31023"] alarm_name="Backup job state" predefined_alarm_id="226" alarm_type="Backup server" object_name="vbr131-ga-srv-0" status_old="Reset/resolved" status_new="Error" alarm_details="Job 'vbr-hv-smb' has ended with error ..."
```

The SNMP v1 trap, with community `public`, carries the alarm type, object, old and new status and the details text. Resolving the alarm sent a resolve email, a syslog record and a trap as well. The syslog server also received Veeam ONE's audit events: sign-ins, saved alarm settings, resolved alarms and every email sent. <!-- ev: notify-alarm -->

## Step 6: Ask Veeam Intelligence

In the Web Client, choose the Veeam Intelligence button in the top bar. Basic mode is on without any setup; **Enable Veeam Intelligence Advanced** would let it answer questions about the monitored data and was not turned on. Ask a product question:

![Veeam Intelligence: question How do I add a Hyper-V failover cluster to Veeam ONE?; answer with seven steps, links to Veeam ONE documentation and the required local Administrator permission](../images/veeam-one/73-veeam-intelligence.png)

The answer matches the steps on page 68 and links to the Veeam ONE documentation. The question goes to Veeam's service over the internet, so this needs outbound internet access from the server. <!-- ev: notify-intelligence -->

## What was found

- **Email, SNMP and syslog all carried the alarm and its resolution**, within about a minute of the job ending.
- **An alarm sends only the default email until other channels are added** on its Notifications tab.
- **A remediated alarm did not fire again**; resolving it brought notifications back for the next failure.
- **Syslog also carries Veeam ONE's audit trail** when the audit event types are ticked.
- **Veeam Intelligence basic mode works with outbound internet access** and needs no setup.

## Limits of this test

- ServiceNow incident creation was not tested; the lab has no ServiceNow instance.
- Veeam Intelligence Advanced was not turned on, because it sends information about the monitored infrastructure to Veeam's service.
- Mail went to a local receiver without TLS or authentication; a real mail server with TLS was not tested.
- Only an SNMP version 1 receiver was configured; other versions in the list were not tried.

## Next steps

- Clean up: turn off email, SNMP and syslog in **Notifications**, remove the SNMP and syslog actions from `Backup job state`, delete the scheduled tasks `lab-smtp`, `lab-syslog` and `lab-snmp`, and delete the three inbox files in `E:\Automation`.
- Back to [page 72](72-veeam-one-threat-center.md) for the Threat Center.

## Where these come from

- [About Veeam ONE Monitor](https://helpcenter.veeam.com/docs/one/monitor/about.html)
