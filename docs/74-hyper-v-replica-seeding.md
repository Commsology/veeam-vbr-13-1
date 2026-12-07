# Seed a Hyper-V replica from a backup with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-29 -->

VBR seeded a two-VM Hyper-V replica job from existing backups, ran it with application-aware processing, and failed one VM over to its older restore point.

Time: 40 minutes. Seeding two VMs of 95 GB in total took about 8 minutes, and the first pass from the live VMs 6 minutes more.

![Architecture diagram: the VBR server vbr131-ga-srv-01 and the backup repository vbr131-hv-repo are in my-vpc. In my-hyperv-vpc, the cluster node poc-s2d-bm-spik runs vbr-hv-win01 (Windows, VSS application-aware checkpoint) and vbr-hv-lin01 (Linux, application-aware over SSH). The Hyper-V host POC-S2D-BM-REPL holds the replicas vbr-hv-win01_multi and vbr-hv-lin01_multi in D:\Hyper-V\Replicas. A blue arrow, step 1, goes from the repository to the replicas: the seed, 4 to 8 minutes per VM. Green arrows, step 2, go from each source VM to its replica: changes only, 5 minutes 55 seconds for Windows and 2 minutes 25 seconds for Linux. An orange arrow, step 3, goes from the VBR server to vbr-hv-lin01_multi: failover to the older 1:30 point in 23 seconds; the first undo failed and the second took 21 seconds.](../images/overview/hyper-v-replica-seeding.drawio.svg)

Diagram: the seed from the backup repository, the first replication pass and the failover to the older point. [Download the editable SVG](../images/overview/hyper-v-replica-seeding.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Replica seeding**: the first run of a replica job builds each replica from a backup in a repository, instead of reading the full VM over the network from the source host. Later runs send only changes.
- **Restore point of a replica**: a Hyper-V checkpoint on the replica VM, named `Veeam Replica Restore Point [<time>]`. A replica job keeps one per run, up to its retention.
- **Application-aware processing**: VBR connects to the guest before it takes the checkpoint. In Windows it uses the Volume Shadow Copy Service (VSS) so that applications write their data to disk first. In Linux it connects over SSH.
- **Undo failover**: VBR powers the replica off and returns it to the state it had before the failover. The source VM is not changed.

## Pass conditions

- A replica job with two VMs and seeding from a repository builds both replicas, and its log shows a `[seed]` task for each VM.
- The next pass of the same run uses application-aware processing for the Windows and the Linux VM.
- A failover to the older of two restore points starts the replica in that state, and an undo returns the replica to `Off`.

## Before you begin

- The VBR server and the Hyper-V hosts from [page 53](53-hyper-v-hosts-and-first-backup.md).
- Backups of `vbr-hv-win01` and `vbr-hv-lin01` in the repository `vbr131-hv-repo`, from the jobs on [page 66](66-hyper-v-guest-network.md).
- The guest credentials `vbr-hv-win01\Administrator` and `veeam` in VBR, from [page 57](57-hyper-v-application-aware.md) and [page 66](66-hyper-v-guest-network.md).
- PowerShell 7 on the VBR server, with the module `Veeam.Backup.PowerShell` loaded.

## Step 1: Create the replica job with seeding

The two source VMs run on the cluster node `poc-s2d-bm-spik`. The target is the standalone host `POC-S2D-BM-REPL`. `-RepositorySeed` turns seeding on and names the repository that holds the backups.

```powershell
$clu = Get-VBRServer -Type HvCluster | Select -First 1
$vms = @('vbr-hv-win01','vbr-hv-lin01') | % { Find-VBRHvEntity -Server $clu -Name $_ }
$tgt = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
$seed = Get-VBRBackupRepository -Name vbr131-hv-repo
$j = Add-VBRHvReplicaJob -Name vbr-hv-repl-multi -Entity $vms -Server $tgt -Path 'D:\Hyper-V\Replicas' -Suffix '_multi' -RepositorySeed $seed -Description '...'
```

`Find-VBRHvEntity` takes one name at a time, so each VM is found separately. The VBR server lists the host `POC-S2D-BM-REPL` twice, with two spellings, so `Get-VBRServer -Name` returned two objects and `Add-VBRHvReplicaJob` refused them (`Cannot convert 'System.Object[]' to the type 'Veeam.Backup.Core.Common.CHost'`). The case-sensitive match `-ceq` picks one. The job then showed `InitialSeeding: True`. <!-- ev: hv-seed-job -->

## Step 2: Turn on application-aware processing for both guests

```powershell
$v = Get-VBRJobVSSOptions -Job $j
$v.Enabled = $true; $v.IgnoreErrors = $false
$v.WinCredsId = (Get-VBRCredentials | ? Name -eq 'vbr-hv-win01\Administrator').Id
$v.LinCredsId = (Get-VBRCredentials | ? Name -eq 'veeam').Id
$v.VssSnapshotOptions.Enabled = $true; $v.VssSnapshotOptions.ApplicationProcessingEnabled = $true; $v.VssSnapshotOptions.IgnoreErrors = $false
Set-VBRJobVssOptions -Job $j -Options $v
```

The job then read `Enabled: True`, `AreWinCredsSet: True`, `AreLinCredsSet: True`. `IgnoreErrors` is `$false`, so a guest processing error fails the run instead of falling back to a crash-consistent checkpoint. <!-- ev: hv-seed-job -->

## Step 3: Run the job

```powershell
Start-VBRJob -Job $j
```

The run had four tasks: one `[seed]` task and one normal task for each VM.

1. The seed tasks built each replica from the backup in `vbr131-hv-repo` and created the restore point `1:30:02 AM` (console time). `vbr-hv-lin01` (45 GB) took 3 minutes 52 seconds and `vbr-hv-win01` (50 GB) 8 minutes 19 seconds. The bottleneck was `Network`.
2. The normal tasks then read the running VMs. Each log shows `Creating VM recovery checkpoint (mode: Veeam application-aware processing)`, `Calculating digests` for each disk, and the restore point `1:38:29 AM`. The Windows task shows `Inventorying guest system` and `Transaction logs will not be truncated`. The Linux task shows `Connecting to guest OS using SSH`.

The run ended with `Success` in 14 minutes 54 seconds (07:29:37 to 07:44:31 UTC). It processed 134.5 GB, read 40.2 GB and transferred 24.8 GB. <!-- ev: hv-seed-run -->

![vbr-hv-repl-multi (Full) at 73%: vbr-hv-win01 [seed] and vbr-hv-lin01 [seed] Success, vbr-hv-lin01 Success, vbr-hv-win01 in progress](../images/vbr-console/74-hyper-v-seed-running.png)

![The same session at 100%: 4 of 4 VMs, Success 4, duration 14:54](../images/vbr-console/74-hyper-v-seed-done.png)

Each replica on `POC-S2D-BM-REPL` then had two checkpoints, `Veeam Replica Restore Point [11/29/2026 1:30:02 AM]` and `[11/29/2026 1:38:29 AM]`. <!-- ev: hv-seed-points -->

## Step 4: Fail over to the older restore point

`Start-VBRHvReplicaFailover` takes the restore point to start from. Here it is the older of the two, the seed point.

```powershell
$r = Get-VBRReplica | ? JobName -eq 'vbr-hv-repl-multi'
$rp = Get-VBRRestorePoint -Backup $r | ? Name -eq 'vbr-hv-lin01' | Sort CreationTime | Select -First 1
Start-VBRHvReplicaFailover -RestorePoint $rp -Reason '...'
```

The command returned after 24 seconds. The log shows `Starting failover for VM vbr-hv-lin01 to the state as of less than a day ago (1:30 AM Sunday 11/29/2026)`, `Applying failover snapshot`, `Powering on replica VM` and `Failover completed successfully`. On the host, `vbr-hv-lin01_multi` was `Running` with the heartbeat `OkApplicationsUnknown`. <!-- ev: hv-older-fo -->

![Restore session vbr-hv-lin01, Failover, Success: Starting failover to the state as of 1:30 AM, Applying failover snapshot, Powering on replica VM](../images/vbr-console/74-hyper-v-older-point-failover.png)

The replica's network adapter was connected to the host's external switch `vSwitch-External`. The job has no re-IP rule, so the replica starts with the IP settings of the source, which was still running. Step 5 undoes the failover at once so that the two VMs do not run side by side. <!-- ev: hv-older-fo -->

## Step 5: Undo the failover

```powershell
Stop-VBRReplicaFailover -RestorePoint $rp -Confirm:$false
```

The first undo failed after 2 minutes 7 seconds with `Failed to power off replica VM Error: ... Failed to call wmi method 'RequestStateChange'. Wmi error: '32775'`. The replica was `Off` when it was checked after the failure. The same command run again ended with `Success` in 21 seconds: `Applying last snapshot`, `Unlocking VM files`. Both checkpoints were still on the replica. <!-- ev: hv-older-undo -->

![Restore session vbr-hv-lin01, Undo Failover, Failed: Failed to power off replica VM, Failed to execute undo failover action](../images/vbr-console/74-hyper-v-undo-failed.png)

![History, Replica: Undo Failover Success at 1:49 AM after Undo Failover Failed at 1:47 AM, and the Failover of vbr-hv-lin01 at 1:45 AM](../images/vbr-console/74-hyper-v-replica-history.png)

## What was found

- **Seeding built two Hyper-V replicas from backups in one run.** The seed tasks wrote each replica from the repository. The first pass from the live VMs then compared disks by digest and sent the changes.
- **Application-aware processing worked in a replica job for a Windows and a Linux guest in the same job.**
- **A failover can start any restore point, not only the latest.** The seed point counted as a restore point.
- **The first undo of a failover failed** because Hyper-V refused to power the replica off, about 1 minute after it had started. A second undo worked.

## Limits of this test

- The logs do not name which backup (job and time) the seed used. Both `vbr-hv-onhost` and `vbr-hv-net` hold backups of these VMs in `vbr131-hv-repo`.
- Why Hyper-V refused the power-off (WMI error 32775) was not checked. The replica had been running for about 1 minute.
- Seeding from a backup copied to removable media and moved to a second site was not run. The repository and the target host are in the same region.
- The data inside the replica after the failover to the older point was not compared with the source.

## Next steps

- Clean up: the job `vbr-hv-repl-multi` and its replicas are used again on [page 75](75-hyper-v-permanent-failover-failback.md). Delete them after that page.
- Go on to [page 75](75-hyper-v-permanent-failover-failback.md) for permanent failover and failback to a new location.

## Where these come from

- [Replica Seeding and Mapping](https://helpcenter.veeam.com/docs/vbr/userguide/replica_seeding.html)
- [Creating Replica Seeds](https://helpcenter.veeam.com/docs/vbr/userguide/replica_create_seed.html)
