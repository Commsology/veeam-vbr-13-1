# Verify Hyper-V backups with SureBackup in VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR booted three Hyper-V VMs from backup in a simple virtual lab, passed their heartbeat and file checks in 14 minutes, and refused SureReplica for Hyper-V.

Time: 30 minutes. The lab deploys in about a minute, and the SureBackup run of three VMs takes about 14 minutes.

![Architecture diagram: the VBR server vbr131-ga-srv-01 runs the SureBackup job vbr-hv-sb with the linked jobs vbr-hv-app and vbr-hv-onhost, a heartbeat test and disk content validation, and no ping or script test. The repository vbr131-hv-repo holds the latest restore points. On the Hyper-V host POC-S2D-BM-REPL, the simple virtual lab vbr-hv-lab in V:\vbr-hv-lab, with no proxy appliance, runs vbr-hv-win01, vbr-hv-lin01 and a second vbr-hv-win01 from vbr-hv-onhost, all with heartbeat OK. Green arrow 1: boot three VMs from the repository in about 7 minutes. Purple arrow 2: validate backup files, 100% passed. A red dashed arrow labelled SureReplica job goes to vbr-hv-clu-lin01_replica, refused because replica machines are not supported by Hyper-V virtual labs.](../images/overview/hyper-v-surebackup.drawio.svg)

Diagram: the virtual lab, the three VMs booted from backup, and the refused SureReplica. [Download the editable SVG](../images/overview/hyper-v-surebackup.drawio.svg). It opens in draw.io.

## Terms used in this page

- **SureBackup**: a job that starts VMs straight from their backups in an isolated virtual lab and tests them, to prove that the backups can be restored.
- **Virtual lab**: the isolated place on a Hyper-V host where SureBackup runs the VMs. A simple lab has one host. A proxy appliance, when added, connects the lab to the production network so that VBR can ping the VMs and run test scripts.
- **Heartbeat test**: VBR waits for the Hyper-V integration services heartbeat from the guest, which shows that the OS has booted.
- **Backup file validation**: VBR reads every block of the backup files and checks it against its checksum.
- **SureReplica**: SureBackup run against a replica VM instead of a backup.
- **Application group**: a list of VMs that SureBackup starts first, in order, because the tested VMs depend on them.

## Pass conditions

- A SureBackup job boots the VMs of two Hyper-V backup jobs in a virtual lab, and each VM passes the heartbeat test and the file validation.
- A SureBackup job runs against a Hyper-V replica, or VBR states why it cannot.

## Before you begin

- The VBR server, the Hyper-V host `POC-S2D-BM-REPL` and the jobs `vbr-hv-app` and `vbr-hv-onhost` from [page 53](53-hyper-v-hosts-and-first-backup.md) and [page 57](57-hyper-v-application-aware.md), and the replica `vbr-hv-clu-lin01_replica` from [page 55](55-hyper-v-replication.md).
- Free memory on the host for two test VMs at a time (each test VM was given 4096 MB), and free space on `V:` for their changes.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open.

## Step 1: Create a simple virtual lab

```powershell
Add-VBRHvSimpleVirtualLab -Name vbr-hv-lab -Description 'Hyper-V test: simple virtual lab on POC-S2D-BM-REPL with no proxy appliance' -Server (Get-VBRServer -Type HvServer -Name 'poc-s2d-bm-repl.poc-s2d-bm.local') -Path 'V:\vbr-hv-lab'
```

The older `Add-VSBHvVirtualLab` is refused with `This cmdlet is no longer supported. Use Add-VBRHvSimpleVirtualLab/Add-VBRHvAdvancedVirtualLab instead.` The lab reads `Type: Simple`, `Path: V:\vbr-hv-lab` and `ProxyApplianceEnabled: False`, and **History > SureBackup** lists a `Hyper-V Virtual Lab Deployment` session with `Success`. <!-- ev: hv-sb-lab -->

No proxy appliance is used. An appliance needs an address on the host's production network that the VBR server can reach, and the test VMs have no network adapter connected, so ping tests would fail anyway.

## Step 2: Create the SureBackup job

```powershell
$so = New-VBRSureBackupStartupOptions -AllocatedMemory 100 -EnableVMHeartbeatCheck -MaximumBootTime 900 -ApplicationInitializationTimeout 120 -EnableVMPingCheck:$false
$l1 = New-VBRSureBackupLinkedJob -Job (Get-VBRJob -Name vbr-hv-app) -StartupOptions $so
$l2 = New-VBRSureBackupLinkedJob -Job (Get-VBRJob -Name vbr-hv-onhost) -StartupOptions $so
$vo = New-VBRSureBackupJobVerificationOptions -EnableDiskContentValidation
Add-VBRSureBackupJob -Name vbr-hv-sb -VirtualLab (Get-VBRVirtualLab -Name vbr-hv-lab) -LinkedJob $l1,$l2 -VerificationOptions $vo -MaxConcurrentVMs 2 -Description 'Hyper-V test: SureBackup of vbr-hv-app and vbr-hv-onhost, heartbeat check'
```

`Add-VBRSureBackupJob` takes the lab from `Get-VBRVirtualLab`; the object from `Get-VBRHvVirtualLabConfiguration` is refused. <!-- ev: hv-sb-run -->

## Step 3: Run the job

```powershell
Start-VBRSureBackupJob -Job (Get-VBRSureBackupJob -Name vbr-hv-sb) -RunAsync
```

The session ran from 13:11:38 to 13:25:50 UTC and ended with `Success`. It logged `Virtual lab's proxy appliance is not enabled: ping and script tests will be skipped`, then tested three VMs: `vbr-hv-win01` from `vbr-hv-app`, and `vbr-hv-lin01` and `vbr-hv-win01` from `vbr-hv-onhost`. <!-- ev: hv-sb-run -->

For each VM the log shows the same steps: `Mounting VM disks`, `Registering`, `Waiting for OS to boot for up to 900 seconds (stable heartbeat algorithm)`, `Heartbeat is present`, `Results: Heartbeat test passed`, then `Powering off` and `Removing VM from a virtual lab`. After all VMs, the file validation read every backup file: `11/11 files passed` for each Windows point (50 GB) and `8/8 files passed` for the Linux point (45 GB). Each VM's task reads `HeartbeatStatus: Success`, `ValidationTestStatus: Success` and `PingStatus: Disabled`. <!-- ev: hv-sb-run -->

![vbr-hv-sb session: three VMs with Status, Heartbeat and Validation Success, Ping and Script Disabled, and the vbr-hv-win01 log ending with 100% of backup files passed validation](../images/vbr-console/61-hyper-v-surebackup-session.png)

![The same session, vbr-hv-lin01 log: backup point of 3:03:32 AM, 0/0 networks mapped, mounting virtual hard disks, registering](../images/vbr-console/61-hyper-v-surebackup-lin-log.png)

## Step 4: Try SureReplica

A SureBackup job with the replication job `vbr-hv-repl` as its linked job is refused: `Job vbr-hv-repl is not supported.`

An application group with the replica's restore point is created, but a SureBackup job that uses it is refused:

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRReplica | ? JobName -eq 'vbr-hv-repl') | Sort CreationTime | Select -Last 1
$ag = Add-VBRApplicationGroup -Name vbr-hv-ag-replica -VM (New-VBRSureBackupVM -RestorePoint $rp -StartupOptions $so)
Add-VBRSureBackupJob -Name vbr-hv-surereplica -VirtualLab (Get-VBRVirtualLab -Name vbr-hv-lab) -ApplicationGroup $ag
```

The error is `Replica machines and machines from storage snapshots are not supported by Hyper-V virtual labs.` SureReplica does not run on Hyper-V in VBR 13.1. <!-- ev: hv-surereplica -->

![History, SureBackup: the vbr-hv-sb session and the Hyper-V Virtual Lab Deployment session, both Success](../images/vbr-console/61-hyper-v-surebackup-history.png)

## Step 5: Turn on the malware and YARA scans

A SureBackup job can also scan each restore point for malware before it boots the VM: with the antivirus engine, and with a YARA rule. This job uses the backup of `vbr-hv-win01` from `vbr-hv-app`, which holds the test files and the YARA rule of [page 59](59-hyper-v-copy-malware.md), and the virtual lab `vbr-hv-lab-net` of [page 66](66-hyper-v-guest-network.md).

```powershell
$l1 = New-VBRSureBackupLinkedJob -Job (Get-VBRJob -Name vbr-hv-app) -StartupOptions $so
$vo = New-VBRSureBackupJobVerificationOptions -EnableMalwareScan -EnableYARAScan -YARAScanRule 'vbr-hv-test59.yara'
$j = Add-VBRSureBackupJob -Name vbr-hv-sb-mal -VirtualLab (Get-VBRVirtualLab -Name vbr-hv-lab-net) -LinkedJob $l1 -VerificationOptions $vo -MaxConcurrentVMs 1
Start-VBRSureBackupJob -Job $j -RunAsync
```

The session ran from 12:23:46 to 12:43:12 UTC and ended with `Failed`. The antivirus scan took about 14 minutes and logged `No threats detected` for every volume. The YARA scan then logged `[D:] YARA scan has encountered a match` and `Found a YARA rule match`, and stopped the other volumes early. The VM still booted in the lab: the log has `Heartbeat is present`. The task reads `HeartbeatStatus: Success`, `VirusScanStatus: Success` and `YaraScanStatus: Failed`. <!-- ev: hv-sb-malware -->

A YARA match fails the SureBackup task, but VBR still runs the boot test. The antivirus scan found nothing because of the same Windows Defender block as on page 59.

After the Defender process exclusion for the Threat Hunter service from page 59, the job was run again. The session ran from 18:11:14 to 18:16:50 UTC (5 minutes 36 seconds, against 19 minutes 26 seconds before) and ended with `Failed`. The task reads `HeartbeatStatus: Success`, `VirusScanStatus: Failed` and `YaraScanStatus: Failed`. The antivirus scan now logged `[D:] Threat has been detected` 10 seconds after it started, and stopped the other volumes early. The YARA scan then ran and matched, and the VM still booted. <!-- ev: hv-sb-malware-excl -->

## Step 6: Verify a VM that cannot boot

A SureBackup job reports a backup as bad when the VM does not boot. To see this, back up a VM whose disk holds no operating system. The test VM `vbr-hv-noboot` has a 2 GB empty disk and no network adapter. The job `vbr-hv-sb-noboot` uses a boot time of 120 seconds.

```powershell
$so = New-VBRSureBackupStartupOptions -AllocatedMemory 100 -EnableVMHeartbeatCheck -MaximumBootTime 120 -ApplicationInitializationTimeout 60 -EnableVMPingCheck:$false
$l  = New-VBRSureBackupLinkedJob -Job (Get-VBRJob -Name vbr-hv-noboot) -StartupOptions $so
$vo = New-VBRSureBackupJobVerificationOptions -EnableDiskContentValidation
Add-VBRSureBackupJob -Name vbr-hv-sb-noboot -VirtualLab (Get-VBRVirtualLab -Name vbr-hv-lab-net) -LinkedJob $l -VerificationOptions $vo -MaxConcurrentVMs 1
Start-VBRSureBackupJob -Job (Get-VBRSureBackupJob -Name vbr-hv-sb-noboot)
```

The session ran from 20:02:43 to 20:08:29 UTC and ended with `Failed`. For each of the VM's two restore points, the log shows `Waiting for OS to boot for up to 120 seconds (stable heartbeat algorithm)...` and, 2 minutes later, `Failed to stabilize virtual machine 'vbr-hv-noboot'`. Each task reads `HeartbeatStatus: NotRunning` and `Result: Failed`. `ValidationTestStatus` reads `Success`, because the backup files are intact: the backup is valid, but the VM in it does not start. <!-- ev: hv-sb-noboot -->

## What was found

- **SureBackup of Hyper-V backups works in a simple virtual lab with no proxy appliance.** Three VMs booted from backup, passed the heartbeat test, and their backup files passed validation, in 14 minutes.
- **Without a proxy appliance, only the heartbeat test and file validation run.** Ping and script tests are skipped, with a warning.
- **SureBackup runs the antivirus and YARA scans before the boot test, and a detection by either scan fails the job.** The VM still booted and passed the heartbeat test. With the Defender process exclusion, the antivirus scan found the test file, and the job took 5.5 minutes instead of 19.
- **A VM that does not boot fails the SureBackup task after the boot time.** The heartbeat status reads `NotRunning`, while the file validation still passes.
- **SureReplica is not available for Hyper-V.** VBR refuses a replica both as a linked job and in an application group.

## Limits of this test

- No proxy appliance, so ping tests, test scripts and application tests did not run.
- The advanced (multi-host) virtual lab was not tested.
- The first scan run in Step 5 had Windows Defender active on the mount server and no exclusion, so its antivirus result is not a valid test of Veeam Threat Hunter. The second run, with the process exclusion, is.

## Next steps

- Clean up: delete the SureBackup jobs `vbr-hv-sb` and `vbr-hv-sb-mal`, the application group `vbr-hv-ag-replica` and the virtual lab `vbr-hv-lab`, then check that `V:\vbr-hv-lab` is empty on the host.
- Back to [page 60](60-hyper-v-failover-plan.md) for failover plans and re-IP.

## Where these come from

- [SureBackup](https://helpcenter.veeam.com/docs/vbr/userguide/surebackup_recovery_verification.html)
- [How SureBackup Works](https://helpcenter.veeam.com/docs/vbr/userguide/surebackup_hiw.html)
- [Creating SureBackup Job](https://helpcenter.veeam.com/docs/vbr/userguide/create_surebackup_job.html)
