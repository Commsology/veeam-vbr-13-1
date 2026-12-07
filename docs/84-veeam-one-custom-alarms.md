# Add a custom Veeam ONE alarm and automatic remediation

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

A custom Veeam ONE alarm on a Hyper-V VM counter fired and resolved, and a remediation script ran with no approval, receiving the alarm's details as arguments.

Time: 40 minutes, including waits for the alarms.

![Architecture diagram: in the cluster S2D-BM-CLUSTER, the counter Guest Run Time (%) of hv-vmm-01 and the other clustered VMs reaches Veeam ONE 13.1 on the VBR server vbr131-ga-srv-01, where a custom Resource usage alarm (above 1% for 5 minutes) raised a Warning on hv-vmm-01 at 3.0% and resolved 2 minutes 40 seconds later. The job vbr-hv-smb of vbr-hv-smb-lin01 was started and stopped and failed; the alarm Backup job state ran its Automatic action vone-remediate.bat with the arguments %1, %2 and %5, which wrote "Backup job state", "vbr131-ga-srv-0" and the job name to E:\Automation\vone-remediate.log 51 seconds after the failure.](../images/overview/veeam-one-custom-alarms.drawio.svg)

Diagram: the custom alarm and the automatic script. [Download the editable SVG](../images/overview/veeam-one-custom-alarms.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Custom alarm**: an alarm you define in Veeam ONE, with your own rules, assignment and actions, next to the predefined ones.
- **Resource usage rule**: an alarm rule on a performance counter, with a warning and an error threshold that the counter must stay over or under for a time period.
- **Guest Run Time (%)**: the share of processor time the VM's virtual processors spend running guest code, as Hyper-V reports it.
- **Remediation action**: a script that an alarm runs. **By Approval** waits for someone to approve it in the client; **Automatic** runs it when the alarm reaches the action's severity.

## Pass conditions

- A custom alarm on a Hyper-V VM counter fires on a VM and resolves.
- A remediation script runs automatically and receives the alarm details.

## Before you begin

- Veeam ONE connected to VBR and the Hyper-V cluster ([page 68](68-veeam-one-setup.md)).
- The script `E:\Automation\vone-remediate.bat` and the job `vbr-hv-smb` from [page 69](69-veeam-one-alarms.md). The script writes the time, the account and its arguments to `E:\Automation\vone-remediate.log`.

## Step 1: Make the remediation automatic, with arguments

In the Veeam ONE Client, open **Alarm Management**, find `Backup job state`, choose **Edit** and open **Actions**. Set **Execution type** to **Automatic**, and add arguments after the script path:

```text
E:\Automation\vone-remediate.bat "%1" "%2" "%5"
```

![Actions page: Run script, execution type Automatic, severity Error, path ending in remediate.bat "%1" "%2" "%5"](../images/veeam-one/84-action-automatic-with-arguments.png)

The alarm was already in Error from earlier failures, and the script ran right after the change was saved. <!-- ev: vone-auto -->

## Step 2: Fail the job and check the script

Start the job and stop it after 25 seconds, so it fails:

```powershell
Start-VBRJob -Job (Get-VBRJob -Name vbr-hv-smb) -RunAsync
Start-Sleep 25
Stop-VBRJob -Job (Get-VBRJob -Name vbr-hv-smb)
```

The job failed at 04:05:27 UTC, and at 04:06:18 UTC the log got a new line, with no approval:

```text
Sun 11/29/2026 22:06:18.94 user=Administrator args="Backup job state" "vbr131-ga-srv-0" "Job "vbr-hv-smb""
```

`%1` is the alarm name, `%2` the backup server and `%5` the alarm's summary with the job name. The script runs only when the alarm changes state: a failure while the alarm was still in Error ran nothing. <!-- ev: vone-auto -->

## Step 3: Create a custom alarm on a Hyper-V VM counter

The Veeam ONE REST API can read alarms and resolve them, but cannot create them, so use the client. <!-- ev: vone-api -->

Under **Alarm Management > Microsoft Hyper-V > Virtual machine**, click **New**. Name the alarm, then on **Rules** click **Add**. Choose **Resource usage**:

![Add New Rule: trigger types Event-based rule, Rule for specific conditions or state, Existing alarm, Resource usage](../images/veeam-one/84-rule-trigger-types.png)

The Hyper-V VM counters include **Guest Run Time (%)** and **Heartbeat Status (Number)**:

![Counter list: CPU Wait Time, Current Pressure, Demand, Guest Disk Free Space, Guest Run Time, Heartbeat Status, IOPS and others](../images/veeam-one/84-hyper-v-vm-counters.png)

Set **Guest Run Time (%)** to fire when the value exceeds the limit, with warning 1 %, error 90 %, 5 minutes, aggregation **Avg**. A threshold this low fires on a busy test VM; a real alarm uses higher values. On **Assignment**, add **Virtual Infrastructure**, then **Save**.

![Rules page: Usage, Guest Run Time (%), Above, warning 1.0 %, error 90.0 %, 5 min, Avg](../images/veeam-one/84-custom-rule-guest-run-time.png)

<!-- ev: vone-custom -->

## Step 4: Check that it fired

Four minutes after saving, the alarm raised a warning on `hv-vmm-01`, and resolved it 2 minutes 40 seconds later. Select the VM in **Virtual Infrastructure**, open **Alarms**, turn on the resolved filter and choose **Show History**:

![Alarm History for hv-vmm-01: Warning, "Guest Run Time" (3.0%) is above a defined threshold (1.0%); Resolved, all metrics are back to normal](../images/veeam-one/84-custom-alarm-history.png)

The REST API lists the same triggered alarm. It reports the alarm's template with `isEnabled: false`, although the client lists it as enabled and it fired. <!-- ev: vone-custom --> <!-- ev: vone-api -->

## What was found

- **Automatic remediation runs without approval and passes alarm details as arguments.**
- **The script runs on a change of alarm state**, not on every failure.
- **Custom alarms on Hyper-V VM counters work**, and the counter list includes a heartbeat status that no predefined alarm uses.
- **Alarms are created in the client only**; the REST API cannot create them, and it reported this alarm as disabled.

## Limits of this test

- Email through a real mail relay was not tested, because sending mail outside the lab was not approved.
- Business View grouping expressions were not tested.
- No rule on Heartbeat Status was created, because the values it reports were not checked.

## Next steps

- Clean up: delete the custom alarm, and set the `Backup job state` action back to **By Approval** or remove it.
- Back to [page 69](69-veeam-one-alarms.md) for the predefined alarms.

## Where these come from

- [About Veeam ONE Monitor](https://helpcenter.veeam.com/docs/one/monitor/about.html)
