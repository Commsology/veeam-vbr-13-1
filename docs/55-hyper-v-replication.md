# Replicate and fail over Hyper-V VMs with Veeam VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR replicated a clustered Hyper-V VM to a second host, failed over to the replica with a planned failover, and failed back to the original VM.

Time: 45 minutes. The first replication run takes about 2.5 minutes, the planned failover about 5 minutes and the failback about 2 minutes.

![Architecture diagram: the VBR server in my-vpc runs the replica job vbr-hv-repl. The source VM vbr-hv-clu-lin01 runs on cluster node poc-s2d-bm-spik, which is also the on-host proxy. Each run sends changed blocks to the replica vbr-hv-clu-lin01_replica on the Hyper-V host POC-S2D-BM-REPL. A planned failover powers off the source, runs a last incremental pass and powers on the replica. A failback compares the disks, copies the delta back and powers on the original VM.](../images/overview/hyper-v-replication.drawio.svg)

Diagram: the replica job, the planned failover and the failback in this page. [Download the editable SVG](../images/overview/hyper-v-replication.drawio.svg). It opens in draw.io.

## What you will learn

- How to restore a VM as a clustered VM, so that it can be the source of a replica.
- How to create a Hyper-V replica job and read its runs.
- How to run a planned failover and how long the VM is down.
- How to fail back to the original VM and commit the failback.
- Why the first replication run after a failback reads every disk in full and ends with a warning.

## Terms used in this page

- **Replica**: a second copy of a VM on another host. VBR keeps it in step with the source VM by replication runs. The replica VM here is `vbr-hv-clu-lin01_replica`.
- **Replica job**: a VBR job that copies the changes of a source VM to its replica on each run. The job here is `vbr-hv-repl`.
- **Replica restore point**: the state of the replica as of one run. VBR stores it as a Hyper-V checkpoint of the replica VM.
- **Planned failover**: a failover that first brings the replica up to date and powers off the source VM, so that no changes are lost.
- **Failback**: the move from the replica back to the original VM. VBR copies the changes made on the replica to the original VM and powers it on.
- **Commit failback**: the step that finishes a failback. The failback log ends with the instruction to check the new VM and then commit.
- **On-host proxy**: a Hyper-V host that reads the VM data itself and sends it on, so that no separate proxy server is needed. VBR used the cluster node `poc-s2d-bm-spik` as the source proxy.
- **CBT**: changed block tracking, the list of blocks that changed since the last run. On Hyper-V it is built on Hyper-V's resilient change tracking (RCT). VBR reads only the listed blocks.

## Pass conditions

- The replica job `vbr-hv-repl` ends with `Success` and the replica is listed in **Home > Replicas > Ready**.
- The planned failover ends with `Success`, the replica runs with a heartbeat of `OK` and the source VM is `Off`.
- The failback and the commit end with `Success`, and the original VM runs with a heartbeat of `OK`.

## Before you begin

- The VBR server, the Hyper-V cluster, the replica host and the backup of `vbr-hv-lin01` from [page 53](53-hyper-v-hosts-and-first-backup.md). The host `POC-S2D-BM-REPL` and the cluster `S2D-BM-CLUSTER` are managed servers.
- The restore commands of [page 54](54-hyper-v-restores.md). Step 1 uses the same restore with two extra parameters.
- A volume on the replica host for the replica, here `V:\Hyper-V\Replicas`, and a cluster shared volume for the source VM, here `C:\ClusterStorage\S2D-CSV`.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open. In the commands, `$rp` is the restore point of `vbr-hv-lin01`, `$cluster` is the cluster object and `$vm` is the source VM object.

## Step 1: Restore a VM as a clustered VM

A VM on the cluster needs to be a cluster resource. The restore of the `vbr-hv-lin01` backup to the node `poc-s2d-bm-spik` registers the VM with the cluster when `-RegisterAsClusterResource` is `$true`. The VM gets a new name, `vbr-hv-clu-lin01`, and a new VM ID, as in [page 54](54-hyper-v-restores.md), so the original `vbr-hv-lin01` is left alone. The network adapters are off, so the VM cannot clash with the original.

```powershell
Start-VBRHvRestoreVM -RestorePoint $rp -Server (Get-VBRServer -Name poc-s2d-bm-spik) -Path 'C:\ClusterStorage\S2D-CSV\vbr-hv-clu-lin01' -VMName 'vbr-hv-clu-lin01' -PreserveVmID:$false -RegisterAsClusterResource:$true -PowerUp:$true -NICsEnabled:$false -Reason 'Hyper-V test: restore to the cluster as a clustered VM, source for replication'
```

The restore ended with `Success` in 80 seconds (00:18:18 to 00:19:36 UTC). The log shows 8 files (45 GB), `Registering VM as cluster resource` and `Powering on restored VM`. <!-- ev: hv-clu-src -->

## Step 2: Create the replica job

VBR must see the new VM before a job can use it. Rescan the cluster, then create the job. The job copies the VM to the replica host, puts the replica under `V:\Hyper-V\Replicas` and adds `_replica` to its name.

```powershell
Rescan-VBREntity -Entity $cluster -Wait
Add-VBRHvReplicaJob -Name vbr-hv-repl -Entity $vm -Server (Get-VBRServer -Name poc-s2d-bm-repl.poc-s2d-bm.local) -Path 'V:\Hyper-V\Replicas' -Suffix '_replica' -Description 'Hyper-V test: replication from S2D-BM-CLUSTER to POC-S2D-BM-REPL'
```

The job was created with the type `Replica`, and the console lists it as `Hyper-V Replication` in **Home > Jobs**. The command also has the parameters `ReIpRule` and `RepositorySeed`. They were not used. <!-- ev: hv-repl-job -->

![Home, Jobs, listing the Hyper-V Replication job vbr-hv-repl with one object](../images/vbr-console/55-hyper-v-replication-job.png)

## Step 3: Run the job twice

Run the job and wait for the session to end. The first run is a full copy. The second run copies only the changes since the first. Both ended with `Success`. <!-- ev: hv-repl-job -->

- Run 1 took from 00:20:44 to 00:23:14 UTC. The VM size was 45 GB, with 5.2 GB used. The log shows `Using source proxy poc-s2d-bm-spik (onhost)` and `Creating VM recovery checkpoint (mode: Crash consistent)`. The primary bottleneck was `Source`.
- Run 2 took from 00:24:11 to 00:26:17 UTC and had the same bottleneck.

A crash-consistent checkpoint captures the disks as they are at one moment, as if the host had lost power. It does not ask the guest to flush its data first. <!-- ev: hv-repl-job -->

After the runs, **Home > Replicas > Ready** lists the replica `vbr-hv-clu-lin01`, created by the job `vbr-hv-repl`. The replica had two restore points, 00:21:11 and 00:24:35 UTC. <!-- ev: hv-repl-job -->

![Home, Replicas, Ready, listing the replica vbr-hv-clu-lin01 of the job vbr-hv-repl](../images/vbr-console/55-hyper-v-replicas-ready.png)

### Measure the time from a change to its replica restore point

A second job, `vbr-hv-repl-rpo`, replicated the running Windows VM `vbr-hv-win01-smb2`, whose disks are on the SMB 3 share of [page 56](56-hyper-v-smb3-offhost.md), to `poc-s2d-bm-repl`. The first run was a full copy and ended with `Success` in 12 minutes (19:06:02 to 19:18:03 UTC). A file was then written in the guest at 19:38:53 UTC and the job was started at 19:39:20. The VM recovery checkpoint, which is the replica restore point, was taken at 19:39:48, and the run ended with `Success` at 19:41:39. The restore point therefore carried the change 55 seconds after it was made, and the replica was complete 2 minutes 46 seconds after the change. The run itself took 2 minutes 20 seconds. Both hosts were in the same site, so the figures do not describe replication between regions. <!-- ev: hv-repl-rpo -->

## Step 4: Run a planned failover

A planned failover starts from the latest replica restore point. VBR runs one more incremental pass while the source still runs, powers off the source, runs a second incremental pass for the changes made in between, and powers on the replica.

```powershell
Start-VBRReplicaFailover -RestorePoint $replicaPoint -Planned -Reason 'Hyper-V test: planned failover'
```

`$replicaPoint` is the latest replica restore point. The failover ended with `Success` in 290 seconds (00:26:23 to 00:31:11 UTC). <!-- ev: hv-planned-fo -->

The log has these steps:

```text
00:26:26 Starting planned failover. Original VM: vbr-hv-clu-lin01
00:26:26 Performing incremental replication pass (Job: vbr-hv-repl)
00:28:34 Powering off VM vbr-hv-clu-lin01
00:28:40 Performing incremental replication pass (Job: vbr-hv-repl)
00:30:55 Applying failover snapshot
00:31:01 Powering on replica VM
00:31:11 Failover completed successfully
```

The source VM was off from 00:28:34 until the replica was powered on at 00:31:01 UTC. Neither VM ran for about 2.5 minutes, and that is the downtime of this planned failover. <!-- ev: hv-planned-fo -->

Afterwards `vbr-hv-clu-lin01_replica` was `Running` with a heartbeat of `OK` on `POC-S2D-BM-REPL`, and `vbr-hv-clu-lin01` was `Off`. <!-- ev: hv-planned-fo -->

In **History > Restore**, the failover is a session of the type `Planned Failover`. The failback and its commit are the next two sessions, `Failback` and `Commit Failback`. Select the session and click **Statistics** to read the log.

![History, Restore, listing the sessions Planned Failover, Failback and Commit Failback of vbr-hv-clu-lin01, all with the status Success](../images/vbr-console/55-hyper-v-history-failover.png)

![Log of the planned failover: incremental pass, power off of the source, second incremental pass, replica powered on](../images/vbr-console/55-hyper-v-planned-failover-log.png)

## Step 5: Fail back to the original VM

The failback copies the changes made on the replica to the original VM and starts the original again. `-PowerOn` powers on the original VM at the end, and `-QuickRollback` is set.

```powershell
Start-VBRHvReplicaFailback -RestorePoint $replicaPoint -PowerOn -QuickRollback -Reason 'Hyper-V test: failback to the original VM on the cluster'
```

The failback ended with `Success` in 74 seconds (00:32:07 to 00:33:20 UTC). The log shows each disk compared between the replica and the original, then synced. VBR then powered off the replica, created a failback snapshot, synced the delta of both disks and powered on the original VM on `poc-s2d-bm-spik`. The last line is `Check the new VM, and finalize failback by clicking Commit Failback`. <!-- ev: hv-failback -->

Afterwards `vbr-hv-clu-lin01` was `Running` with a heartbeat of `OK` on `POC-S2D-BM-SPIK`, and `vbr-hv-clu-lin01_replica` was `Off`. <!-- ev: hv-failback -->

![Log of the failback: disks compared and synced, replica powered off, original VM powered on, and the line Check the new VM, and finalize failback](../images/vbr-console/55-hyper-v-failback-log.png)

## Step 6: Commit the failback

The commit finishes the failback after you have checked that the original VM works.

```powershell
Start-VBRHvReplicaFailback -RestorePoint $replicaPoint -Complete
```

The commit ended with `Success` in 48 seconds (00:34:09 to 00:34:57 UTC). The log has `No Veeam jobs need to be updated (failback to original location)`, `Applying last snapshot` and `Unlocking VM files`. <!-- ev: hv-failback -->

## Step 7: Read the first run after the failback

The next run of `vbr-hv-repl` started at 00:34:58 UTC and ended with the status `Warning` after 2 minutes 30 seconds. Each of the two disks has this warning in its task log:

```text
Cannot use CBT: There is no change tracking data available associated with the specified change tracking identifier.
```

The run read all 45 GB of the VM, and it transferred 5.3 MB. The hard disks (40 GB and 5 GB) were processed, and the replica restore point was created. <!-- ev: hv-cbt -->

The cause is the failback. It rewrote the disks of the original VM, so the change tracking data that VBR held for them no longer matched. Hyper-V's change tracking started again, and the run had to read every block once. The next run ended with `Success` and read 0.01 GB, with 0.00 GB transferred. <!-- ev: hv-cbt -->

![The replication session after the failback: the task log of vbr-hv-clu-lin01 with the two Cannot use CBT warnings](../images/vbr-console/55-hyper-v-replication-cbt-warning.png)

The **History > Jobs > Replication** list shows all runs of the job: the full run, the incremental runs, and the run with the warning.

![History, Jobs, Replication, listing the full run, the incremental runs and the run with the status Warning](../images/vbr-console/55-hyper-v-history-replication.png)

## Step 8: Fail back to another host, then undo the failback

A failback can write the replica to a new VM on another host instead of the original VM. Undo failback returns the replica to its failed-over state, and undo failover then returns it to a normal replica. This step uses the replica `vbr-hv-win01_net` of `vbr-hv-win01`, from the job `vbr-hv-repl-net` of [page 66](66-hyper-v-guest-network.md), and the host `POC-S2D-BM-DR01` of [page 76](76-hyper-v-dr-second-region.md). `-QuickRollback` and `-PowerOn` are not set, and VBR gives the new VM a new VM ID.

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRReplica -Name vbr-hv-repl-net) | ? Name -eq 'vbr-hv-win01' | Sort CreationTime | Select -Last 1
$dr = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'POC-S2D-BM-DR01.poc-s2d-bm.local' }
Start-VBRHvReplicaFailover -RestorePoint $rp -Reason '...'
Start-VBRHvReplicaFailback -RestorePoint $rp -Server $dr -Datastore 'D:\Hyper-V' -VmName vbr-hv-win01-fb3 -Reason '...'
Stop-VBRHvReplicaFailback -RestorePoint $rp
Stop-VBRReplicaFailover -RestorePoint $rp
```

`-PreserveVmID` is a switch. Passing it a value, as in `-PreserveVmID $false`, fails with `A positional parameter cannot be found that accepts argument 'False'`.

The failover took 34 seconds. The failback ended with `Success` in 3 minutes (11:31:52 to 11:34:52 UTC). VBR registered `vbr-hv-win01-fb3` on `POC-S2D-BM-DR01`, created the folder `D:\Hyper-V` and both disks, then compared each disk with the replica and synced it (40 GB and 10 GB). It powered off the replica, created a failback snapshot, applied the re-IP rule (`Microsoft Hyper-V Network Adapter updated: 10.10.1.34`) and synced the failover delta. The last line is `Check the new VM, and finalize failback by clicking Commit Failback`. <!-- ev: hv-fb-undo -->

The undo of the failback ended with `Success` in 42 seconds. Its log shows `Failback protective snapshot deleted successfully`, the re-IP rule applied back (`10.10.1.34 was changed to 10.10.1.35`) and `Powering on replica VM vbr-hv-win01_net`. The undo of the failover then ended with `Success` in 26 seconds, with `Applying last snapshot` and `Unlocking VM files`. <!-- ev: hv-fb-undo -->

The undo of the failback did not delete the new VM. `vbr-hv-win01-fb3` was still registered on `POC-S2D-BM-DR01`, `Off`, with its two disks (16.5 GB and 164 MB) in `D:\Hyper-V`. <!-- ev: hv-fb-undo -->

## Step 9: Fail over to an older restore point

A replica keeps several restore points as checkpoints of the replica VM. A failover can start the replica from any of them, for example from a point taken before a fault in the guest. The replica of `vbr-hv-win01` from Step 8 has two points; this failover uses the older one.

```powershell
$pts = @(Get-VBRRestorePoint -Backup (Get-VBRReplica -Name vbr-hv-repl-net) | ? Name -eq 'vbr-hv-win01' | Sort CreationTime)
Start-VBRHvReplicaFailover -RestorePoint $pts[-2] -Reason '...'
Stop-VBRReplicaFailover -RestorePoint $pts[-1]
```

The failover ended with `Warning` in 35 seconds (11:42:46 to 11:43:21 UTC). The log starts with `Starting failover for VM vbr-hv-win01 to the state as of 1 day ago`, then shows `Applying failover snapshot`, `Applying re-IP rules` with the status `Warning`, `Powering on replica VM` and `Failover completed successfully`. The server log for the re-IP part reads `Hv ReIp operation finished. StatesCount: [0]`: no adapter address in the older point matched the job's re-IP rule, so no address was changed. <!-- ev: hv-fo-older -->

The undo ended with `Success` in 27 seconds. Both restore points were still listed afterwards. <!-- ev: hv-fo-older -->

## What was found

- **A planned failover has a gap with no running VM.** The source went off at 00:28:34 and the replica came up at 00:31:01 UTC, about 2.5 minutes. The second incremental pass runs during that gap.
- **A failback copies only the delta.** Both disks were compared and synced in 74 seconds for a 45 GB VM.
- **The first run after a failback ends with a warning and reads every disk.** The warning is `Cannot use CBT`. The run still transferred only 5.3 MB, and the run after it read 0.01 GB.
- **A failover to an older restore point applies that point's checkpoint and keeps the newer point.** The re-IP step ends with a warning when the older point holds no address that matches the rule.
- **Undo failback leaves the new VM behind.** After a failback to another host and its undo, the new VM and its disks stayed on the target host, turned off; they have to be deleted by hand.
- **The cluster node read the source VM as an on-host proxy.** The bottleneck was `Source` in runs 1 to 3.

## Limits of this test

- Failover plans, re-IP rules and unplanned failover were not run on this page, because re-IP needs network access to the guest. [Page 60](60-hyper-v-failover-plan.md) runs them.
- A replica seeded from a backup was not run here; [page 74](74-hyper-v-replica-seeding.md) runs it.
- The VM had no network adapter connected, so no guest was checked over the network after the failover or the failback.
- Only one VM, a Linux VM with 45 GB of disks, was replicated, from a cluster node to a standalone host.

## Next steps

- Clean up: delete the replica job `vbr-hv-repl` with its replica `vbr-hv-clu-lin01_replica` and the replica files under `V:\Hyper-V\Replicas`. Delete the VM `vbr-hv-win01-fb3` and its two disks in `D:\Hyper-V` on `POC-S2D-BM-DR01`. Delete the clustered VM `vbr-hv-clu-lin01` and its folder `C:\ClusterStorage\S2D-CSV\vbr-hv-clu-lin01`.
- Connect the VM network adapters, then try a failover plan with a re-IP rule and an unplanned failover on [page 60](60-hyper-v-failover-plan.md).
- Back to [page 54](54-hyper-v-restores.md) for the restores of Hyper-V VMs.

## Where these come from

- [Creating Replication Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/replica_job.html)
- [Replication: considerations and limitations](https://helpcenter.veeam.com/docs/vbr/userguide/replica_limitations.html)
