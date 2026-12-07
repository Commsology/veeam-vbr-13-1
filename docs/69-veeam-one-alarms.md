# Monitor Hyper-V and VBR with Veeam ONE alarms

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

Veeam ONE raised alarms for Hyper-V host events and a failed backup job, and ran a remediation script after an operator approved it.

Time: 50 minutes, most of it waiting for alarms.

![Architecture diagram: in my-hyperv-vpc, the failover cluster S2D-BM-CLUSTER. Stopping the heartbeat service in vbr-hv-win01 made Hyper-V report LostCommunication, but no predefined Veeam ONE alarm covers a Hyper-V heartbeat. A guest restart of vbr-hv-win01 (Hyper-V event 18514) and existing host events (VM resets, an interrupted disk merge, a denied VHDX attachment, failed sign-ins) reach Veeam ONE on the VBR server vbr131-ga-srv-01 in my-vpc. The backup job vbr-hv-smb, started and stopped, ended Failed. Veeam ONE raised "VM guest OS reboot" after 5 minutes 44 seconds and "Backup job state" after 27 seconds. An alarm action of type Run script, By Approval, at severity Error ran E:\Automation\vone-remediate.bat as the Veeam ONE service account after approval.](../images/overview/veeam-one-alarms.drawio.svg)

Diagram: the events, the alarms they raised and the approved script. [Download the editable SVG](../images/overview/veeam-one-alarms.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Alarm**: a Veeam ONE rule that watches an object or an event and records a triggered alarm with a severity: Error, Warning or Information.
- **Alarm template**: the definition of an alarm, with its rules, assignment, notifications and actions. Veeam ONE 13.1 ships 534 of them.
- **Remediation action**: an alarm action that runs when the alarm fires. In Veeam ONE 13.1 the one action type is Run script.
- **By Approval**: an execution type for a remediation action. The script runs only after an operator approves the triggered alarm.
- **Heartbeat**: the integration service in a Hyper-V VM that tells the host the guest operating system is running.

## Pass conditions

- A Hyper-V event and a failed VBR job each raise a Veeam ONE alarm.
- A triggered alarm is resolved with a comment.
- A remediation script runs only after approval.

## Before you begin

- Veeam ONE with VBR and the Hyper-V failover cluster added as data sources ([page 68](68-veeam-one-setup.md)).
- A Windows test VM with PowerShell Direct, here `vbr-hv-win01`, and a backup job you can fail, here `vbr-hv-smb` ([page 56](56-hyper-v-smb3-offhost.md)).

## Step 1: Read the alarms Veeam ONE already raised

In the Veeam ONE Client, open **Virtual Infrastructure**, then the **Alarms** tab. Within 25 minutes of adding the cluster, Veeam ONE read the hosts' event logs and raised alarms for events that had already happened, such as a denied VHDX attachment on a file share and failed sign-ins:

![Virtual Infrastructure alarms: Error on poc-s2d-bm-spik, Warning on vbr-hv-smb-lin01, Errors on s2d-bm-n2 and poc-s2d-bm-spik; details of event 12290, account does not have permission required to open attachment](../images/veeam-one/69-hyperv-alarms.png)

Select the cluster and its **Summary** tab to see host and datastore health and the latest alarms. Both hosts show `Error` because of the failed sign-in alarms:

![Cluster summary for S2D-BM-CLUSTER: Hosts Status 2 in Error, Datastores Status 4 Healthy, Latest Alarms list](../images/veeam-one/69-cluster-summary.png)

A host's **Performance** tab shows run time, memory, network and disk charts from the time the cluster was added:

![Performance overview of poc-s2d-bm-spik: total run time, memory usage, network bytes, disk read and write bytes](../images/veeam-one/69-host-performance.png)

<!-- ev: alarms-existing -->

## Step 2: Stop the heartbeat in a Hyper-V VM

Stop the heartbeat service inside the guest through PowerShell Direct on the host. `$c` is the guest's local administrator credential:

```powershell
$c = Get-Credential 'vbr-hv-win01\Administrator'
Invoke-Command -VMName vbr-hv-win01 -Credential $c -ScriptBlock { Set-Service vmicheartbeat -StartupType Disabled; Stop-Service vmicheartbeat -Force }
(Get-VM vbr-hv-win01).Heartbeat
```

Hyper-V reported `LostCommunication`, and Veeam ONE raised no alarm in the next 9 minutes. The predefined alarm `Heartbeat is missing for VM` applies to vSphere VMs only; its knowledge base names the VMware Tools heartbeat. No predefined alarm covers a Hyper-V heartbeat. Start the service again:

```powershell
Invoke-Command -VMName vbr-hv-win01 -Credential $c -ScriptBlock { Set-Service vmicheartbeat -StartupType Manual; Start-Service vmicheartbeat }
```

<!-- ev: alarms-heartbeat -->

## Step 3: Restart the guest

Restart the guest operating system with `Restart-Computer -Force` inside the VM. Hyper-V writes event 18514, and Veeam ONE raised `VM guest OS reboot` with severity Information 5 minutes 44 seconds later. Select the VM, open **Alarms** and turn on the Information filter to see it:

![Alarms of vbr-hv-win01: Info at 1:30:45 PM, fired by event 18514 Microsoft-Windows-Hyper-V-Worker, vbr-hv-win01 was reset by the guest operating system](../images/veeam-one/69-vm-reboot-alarm.png)

<!-- ev: alarms-reboot -->

## Step 4: Fail a backup job

Start the job and stop it before it ends:

```powershell
$j = Get-VBRJob -Name vbr-hv-smb
Start-VBRJob -Job $j -RunAsync; Start-Sleep 45; Stop-VBRJob -Job $j
```

The session ended `Failed`, and Veeam ONE raised `Backup job state` with severity Error 27 seconds later. Its details carry the job's own error text:

![Veeam Backup & Replication alarms: Error at 1:18:04 PM; details: Job vbr-hv-smb has ended with error, Error: Operation was canceled by user](../images/veeam-one/69-backup-alarm-details.png)

<!-- ev: alarms-job -->

## Step 5: Resolve the alarm through the REST API

```powershell
# $h is the token header from page 68, step 5
$tok = Invoke-RestMethod https://localhost:1239/api/token -Method Post -SkipCertificateCheck -Body @{grant_type='password'; username='VBR131-GA-SRV-0\Administrator'; password=$pw}
$h = @{Authorization = "Bearer $($tok.access_token)"}
$b = @{triggeredAlarmIds=@(17); comment='Job stopped on purpose for the alarm test'; resolveType=1} | ConvertTo-Json
Invoke-RestMethod https://localhost:1239/api/v2.3/alarms/triggeredAlarms/resolve -Method Post -SkipCertificateCheck -Headers $h -ContentType 'application/json' -Body $b
```

The call returns HTTP 200, and the alarm's status changes to `Resolved` with the comment. `Resolve` in the client's **Actions** pane does the same. <!-- ev: alarms-resolve -->

## Step 6: Add a remediation script that waits for approval

Write a script for the alarm to run. This one records the time and the account it runs as:

```bat
@echo off
echo %date% %time% user=%USERNAME% args=%*>> E:\Automation\vone-remediate.log
```

In the Veeam ONE Client, open **Alarm Management**, find `Backup job state` and choose **Edit**. On **Actions**, choose **Add**. **Run script** is the only action type. Set **Execution type** to **By Approval**, **Severity** to **Error**, and the path to the script:

![Alarm Settings for Backup job state, Actions: Run script, By Approval, severity Error, path E:\Automation\vone-remediate.bat](../images/veeam-one/69-alarm-action-run-script.png)

The **Rules** page sets what fires the alarm. For comparison, the `Potential malware in backups` alarm has two rules: `Infected` raises an Error and `Suspicious` a Warning:

![Alarm Settings for Potential malware in backups, Rules: Potential malware activity equals Infected, severity Error; equals Suspicious, severity Warning](../images/veeam-one/69-alarm-rules.png)

<!-- ev: alarms-action -->

## Step 7: Fail the job again and approve the script

Fail `vbr-hv-smb` again as in step 4. The alarm fires again, and **Approve Action** in the **Remediation** section becomes available:

![Backup job state alarm at 1:45:06 PM with Approve Action and Approve All Actions enabled](../images/veeam-one/69-approve-action.png)

Choose **Approve Action**, enter a comment and choose **OK**. The script ran within a second, as the Veeam ONE service account, with no arguments:

```text
Sat 11/28/2026 13:46:58.79 user=Administrator args=
```

The alarm changes to `Acknowledged`, and its details record who approved it:

![Alarm Acknowledged at 1:46:59 PM; details: Run script action approved by VBR131-GA-SRV-0\Administrator, Script executed successfully](../images/veeam-one/69-action-executed.png)

<!-- ev: alarms-action -->

## What was found

- **Hyper-V event alarms work.** Veeam ONE reads the hosts' event logs, including events from before the cluster was added, and raised Hyper-V alarms about 5 to 6 minutes after the event.
- **Backup job alarms follow the session result.** The job-state alarm fired 27 seconds after the job ended.
- **No predefined alarm watches the Hyper-V heartbeat.** `Heartbeat is missing for VM` covers vSphere only.
- **A remediation action is a script.** With By Approval it waits for an operator, and it runs as the Veeam ONE service account with no arguments.
- **The REST API resolves alarms** but does not edit alarm templates.

## Limits of this test

- Email and other notifications for alarms were not tested here; they are on a later page.
- A custom alarm for the Hyper-V heartbeat was not built.
- Remediation with execution type Automatic was not run.

## Next steps

- Clean up: remove the Run script action from `Backup job state`, and delete `E:\Automation\vone-remediate.bat` and its log.
- Next: Veeam ONE reports for backup and Hyper-V.
- Back to [page 68](68-veeam-one-setup.md) for the Veeam ONE install.

## Where these come from

- [About Veeam ONE Monitor](https://helpcenter.veeam.com/docs/one/monitor/about.html)
