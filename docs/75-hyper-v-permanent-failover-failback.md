# Fail back to a new host and fail over for good with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-29 -->

VBR failed a Hyper-V replica back to a new cluster node as a new VM, and made a second replica the production VM with a permanent failover.

Time: 45 minutes. Each planned failover takes 6 to 9 minutes, the failback 3 minutes and the permanent failover under 1 minute.

![Architecture diagram: the VBR server vbr131-ga-srv-01 in my-vpc runs the job vbr-hv-repl-multi. After the failback commit the job includes vbr-hv-win01-fb and excludes vbr-hv-win01, and so do the jobs vbr-hv-net and vbr-hv-repl-net. After the permanent failover it excludes vbr-hv-lin01. In my-hyperv-vpc, the cluster S2D-BM-CLUSTER holds the original vbr-hv-win01 and vbr-hv-lin01 on node poc-s2d-bm-spik, both powered off by planned failovers, and the new VM vbr-hv-win01-fb on node s2d-bm-n2 in C:\ClusterStorage\S2D-CSV\Failback. The host POC-S2D-BM-REPL holds the replica vbr-hv-win01_multi, Off after the failback, and vbr-hv-lin01_multi, running as production with no replica checkpoints. Orange arrows 1 and 3: planned failovers of 9 and 6 minutes. Green arrow 2: failback from the Windows replica to the new VM in 3 minutes, commit in 54 seconds. Purple arrow 4: permanent failover of the Linux replica in 21 seconds.](../images/overview/hyper-v-permanent-failover-failback.drawio.svg)

Diagram: the failback to a new location and the permanent failover. [Download the editable SVG](../images/overview/hyper-v-permanent-failover-failback.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Planned failover**: VBR replicates the latest changes while the source runs, powers the source off, replicates once more, then starts the replica. No data written before the power-off is lost.
- **Failback to a new location**: VBR copies the replica's state to a new VM on a host and path that you choose, instead of back to the original VM. The original VM is left as it is.
- **Commit failback**: confirms the failback. VBR removes the failback checkpoint from the replica and updates jobs to protect the new VM.
- **Permanent failover**: makes a replica that is in failover the production VM. VBR removes it from replication, so it can no longer fail back.

## Pass conditions

- A failback of a Windows replica to another cluster node and path creates a running VM there, and the commit ends with `Success`.
- A permanent failover of a Linux replica ends with `Success`, and the replica keeps running.
- Both are shown in the job settings that VBR changes.

## Before you begin

- The job `vbr-hv-repl-multi` and its replicas `vbr-hv-win01_multi` and `vbr-hv-lin01_multi` on `POC-S2D-BM-REPL`, from [page 74](74-hyper-v-replica-seeding.md).
- The cluster node `s2d-bm-n2` registered in VBR, from [page 53](53-hyper-v-hosts-and-first-backup.md).
- PowerShell 7 on the VBR server, with the module `Veeam.Backup.PowerShell` loaded.

## Step 1: Run a planned failover of the Windows VM

```powershell
$r = Get-VBRReplica | ? JobName -eq 'vbr-hv-repl-multi'
$rp = Get-VBRRestorePoint -Backup $r | ? Name -eq 'vbr-hv-win01' | Sort CreationTime | Select -Last 1
Start-VBRHvReplicaFailover -RestorePoint $rp -Planned -Reason '...'
```

The session ran from 07:53:39 to 08:02:41 UTC and ended with `Success`. It ran an incremental replication pass while the VM ran (6 minutes), powered off `vbr-hv-win01`, ran a second pass (2 minutes 28 seconds), applied the failover snapshot and powered on the replica. <!-- ev: hv-pf-win -->

![Restore session vbr-hv-win01, Planned Failover, Success: two incremental replication passes around Powering off VM vbr-hv-win01, then Powering on replica VM](../images/vbr-console/75-hyper-v-planned-failover.png)

## Step 2: Fail back to a new host and path

`-Server`, `-Datastore` and `-VmName` send the failback to a new location. Here the new location is the other cluster node, `s2d-bm-n2`, in a new folder on the cluster shared volume.

```powershell
$srv = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 's2d-bm-n2.poc-s2d-bm.local' }
Start-VBRHvReplicaFailback -RestorePoint $rp -Server $srv -Datastore 'C:\ClusterStorage\S2D-CSV\Failback' -VmName 'vbr-hv-win01-fb' -PowerOn -Reason '...'
```

The command returned after 190 seconds. The session (08:03:17 to 08:06:22 UTC, `Success`):

1. registered the new VM `vbr-hv-win01-fb` on `s2d-bm-n2` and created the folder `C:\ClusterStorage\S2D-CSV\Failback`;
2. created both disks there and synced them from the replica, 10 GB and 40 GB, in under 1 minute;
3. powered off the replica, created a failback snapshot and synced the changes made while the replica ran;
4. powered on `vbr-hv-win01-fb` and ended with `Check the new VM, and finalize failback by clicking Commit Failback`.

On `s2d-bm-n2`, `vbr-hv-win01-fb` was `Running` with the heartbeat `OkApplicationsUnknown` and a new VM ID. It was not added to the cluster as a clustered role. <!-- ev: hv-fb-new -->

![Restore session vbr-hv-win01-fb, Failback, Success: Registering replica VM vbr-hv-win01-fb on host s2d-bm-n2, Creating folder C:\ClusterStorage\S2D-CSV\Failback, Creating disk on target](../images/vbr-console/75-hyper-v-failback-new-location.png)

## Step 3: Commit the failback

```powershell
Start-VBRHvReplicaFailback -RestorePoint $rp -Complete
```

The commit ended with `Success` in 54 seconds (08:08:36 to 08:09:30 UTC). Its log shows `Updating job vbr-hv-repl-multi configuration`, `Updating job vbr-hv-net configuration` and `Updating job vbr-hv-repl-net configuration`. Each of those three jobs then included `vbr-hv-win01-fb` and excluded the original `vbr-hv-win01`. The jobs `vbr-hv-app` and `vbr-hv-onhost`, which hold `vbr-hv-win01` through the standalone host's path, were not changed. <!-- ev: hv-fb-commit -->

The next run of `vbr-hv-repl-multi` replicated `vbr-hv-win01-fb` into the existing replica, as a new restore point. It ended with `Warning`: change block tracking (CBT) had no data for the new VM's disks, so VBR read them in full (6 minutes 4 seconds for 50 GB). <!-- ev: hv-fb-commit -->

## Step 4: Run a planned failover of the Linux VM

```powershell
$rp = Get-VBRRestorePoint -Backup $r | ? Name -eq 'vbr-hv-lin01' | Sort CreationTime | Select -Last 1
Start-VBRHvReplicaFailover -RestorePoint $rp -Planned -Reason '...'
```

The session ran from 08:17:54 to 08:23:40 UTC and ended with `Success`, with the same steps as Step 1. The source `vbr-hv-lin01` was powered off. <!-- ev: hv-perm -->

## Step 5: Make the failover permanent

`-Definite` makes the failover permanent. It runs on a replica that is already in failover.

```powershell
$rp = Get-VBRRestorePoint -Backup $r | ? Name -eq 'vbr-hv-lin01' | Sort CreationTime | Select -Last 1
Start-VBRHvReplicaFailover -RestorePoint $rp -Definite -Reason '...'
```

The command returned after 22 seconds. The log shows `Starting permanent failover`, `Adding original VM vbr-hv-lin01 to exclude list of the replication job` and `Permanent failover completed`.

- `vbr-hv-lin01_multi` kept running on `POC-S2D-BM-REPL` and had no replica checkpoints left.
- VBR no longer listed restore points for `vbr-hv-lin01` in the replica.
- The job `vbr-hv-repl-multi` listed `vbr-hv-lin01` as excluded. <!-- ev: hv-perm -->

![Restore session vbr-hv-lin01, Permanent Failover, Success: Adding original VM vbr-hv-lin01 to exclude list of the replication job](../images/vbr-console/75-hyper-v-permanent-failover.png)

![History, Replica: Permanent Failover and Planned Failover of vbr-hv-lin01, Commit Failback and Failback of vbr-hv-win01-fb, Planned Failover of vbr-hv-win01, all Success](../images/vbr-console/75-hyper-v-replica-history.png)

## What was found

- **Failback to a new location created a new VM on another cluster node in about 3 minutes**, and the original VM was left powered off.
- **The commit moved protection to the new VM in three jobs.** Two jobs that held the same VM through another host's path kept the original VM.
- **The first replication after the failback read the full disks**, because the new VM has no change tracking history.
- **A permanent failover ends replication of that VM.** VBR excludes the source from the job and removes the replica's restore points, so no failback is possible afterwards.

## Limits of this test

- The failback VM was not registered as a cluster role (`-RegisterAsClusterResource` was not used), so it does not move to the other node if `s2d-bm-n2` fails.
- `-PreserveVmID`, failback without `-PowerOn`, and failback with `-QuickRollback` to a new location were not run.
- The guests' applications and network were not checked after the failback or the permanent failover.

## Next steps

- Clean up:
  - power off and delete `vbr-hv-lin01_multi` and `vbr-hv-win01_multi` from `POC-S2D-BM-REPL`;
  - delete the job `vbr-hv-repl-multi` and the VM `vbr-hv-win01-fb`;
  - power the originals `vbr-hv-win01` and `vbr-hv-lin01` on again;
  - put `vbr-hv-win01` back in the jobs `vbr-hv-net` and `vbr-hv-repl-net`.
- Back to [page 74](74-hyper-v-replica-seeding.md) for replica seeding, or to [page 60](60-hyper-v-failover-plan.md) for failover plans.

## Where these come from

- [Permanent Failover](https://helpcenter.veeam.com/docs/vbr/userguide/permanent_failover.html)
- [Performing Permanent Failover](https://helpcenter.veeam.com/docs/vbr/userguide/failover_permanent.html)
- [Failback](https://helpcenter.veeam.com/docs/vbr/userguide/failback.html)
