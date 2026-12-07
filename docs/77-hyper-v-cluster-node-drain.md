# Back up clustered Hyper-V VMs across a VBR node drain

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

VBR backed up a clustered Hyper-V VM while its node was drained and while the VM live-migrated mid-backup, then restored it to the other node and over itself.

Time: 60 minutes.

![Architecture diagram: the VBR server vbr131-ga-srv-01 in my-vpc runs the job vbr-hv-clu to the repository vbr131-hv-repo. In the cluster S2D-BM-CLUSTER, with the shared volume C:\ClusterStorage\S2D-CSV, the VM vbr-hv-clu-lin01 moves from node poc-s2d-bm-spik to node s2d-bm-n2 in a 260-second drain and again in an 8-second live migration during a backup read; backup runs 3 and 5 use the on-host proxy of s2d-bm-n2 and end with Success. Restore A creates vbr-hv-clu-lin01-n2 on s2d-bm-n2 with a new VM ID and a new cluster role. Restore B creates vbr-hv-clu-lin01-id on s2d-bm-n2 with the original VM ID, so two VMs share one ID and the original is not removed; it was deleted after the test. Restore C overwrites the original on poc-s2d-bm-spik with the same ID and registers the cluster role again.](../images/overview/hyper-v-cluster-node-drain.drawio.svg)

Diagram: the moves of the VM, the backups and the three restores. [Download the editable SVG](../images/overview/hyper-v-cluster-node-drain.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Node drain**: pausing a failover cluster node so that the cluster live-migrates its clustered roles, such as VMs, to the other nodes.
- **Live migration**: moving a running Hyper-V VM to another host with a pause of about a second.
- **Failback**: moving roles back to a node after it is resumed.
- **On-host proxy**: the Hyper-V host that runs the VM reads its disks for VBR. VBR picks the host that owns the VM when the backup starts.
- **Cluster role**: the cluster's record of a VM, which lets the cluster restart or move it. A VM without one runs only on its host.

## Pass conditions

- A backup of a clustered VM succeeds while its node is drained, and while the VM live-migrates during the read.
- A restore to the other node, a restore over the original and a restore that keeps the original VM ID all end with `Success`, and the result in the cluster is recorded.

## Before you begin

- The cluster `S2D-BM-CLUSTER` with two nodes and the clustered VM `vbr-hv-clu-lin01`, registered in VBR ([page 53](53-hyper-v-hosts-and-first-backup.md)).
- Agreement from whoever runs the cluster: a drain moves every clustered role, not only the test VM.

## Step 1: Back up the clustered VM

```powershell
$vm = Find-VBRHvEntity -Name vbr-hv-clu-lin01
Add-VBRHvBackupJob -Name vbr-hv-clu -Entity $vm -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo)
Start-VBRJob -Job (Get-VBRJob -Name vbr-hv-clu)
```

The VM is found through the cluster, as `S2D-BM-CLUSTER.poc-s2d-bm.local\vbr-hv-clu-lin01`. The full backup took 2 minutes and read the disks through `poc-s2d-bm-spik (onhost)`, the node that owned the VM. <!-- ev: clu-drain -->

## Step 2: Drain the node

Run the drain in a session on a cluster node. Run remotely with `-Cluster`, the command returned in 2 seconds, did nothing, and warned that some failover clustering cmdlets do not work remotely.

```powershell
Suspend-ClusterNode -Name poc-s2d-bm-spik -Drain -Wait
```

The drain took 260 seconds and moved all eight VM roles to `s2d-bm-n2`. `vbr-hv-clu-lin01` moved with a pause of 1.3 seconds. An active full that was running when the drain started had finished before the cluster moved this VM, so the drain did not overlap it. <!-- ev: clu-drain -->

With the node paused, an incremental backup ended with `Success` in 70 seconds, through `s2d-bm-n2 (onhost)`, with changed block tracking. <!-- ev: clu-drain -->

## Step 3: Resume the node

```powershell
Resume-ClusterNode -Name poc-s2d-bm-spik -Failback Immediate
```

After 10 minutes, five of the eight VM roles were back on `poc-s2d-bm-spik`; three stayed on `s2d-bm-n2`. No VM role has preferred owners. `Move-ClusterVirtualMachineRole -Node poc-s2d-bm-spik -MigrationType Live` moved each of the three back in 3 to 4 seconds. <!-- ev: clu-failback -->

## Step 4: Live-migrate the VM during a backup

Start an active full, wait until VBR reads the second disk, and move the VM to the other node.

```powershell
Start-VBRJob -Job (Get-VBRJob -Name vbr-hv-clu) -FullBackup -RunAsync
# when the task log shows "Hard disk 2", on a cluster node:
Move-ClusterVirtualMachineRole -Name vbr-hv-clu-lin01 -Node poc-s2d-bm-spik -MigrationType Live
```

The move took 8 seconds, while `s2d-bm-n2` was reading 6.2 GB of the 40 GB disk. The backup ended with `Success`. VBR read the recovery checkpoint on the shared volume through `s2d-bm-n2` to the end, after the VM had moved to the other node. <!-- ev: clu-livemig -->

![Backup session: VM recovery checkpoint, using source proxy s2d-bm-n2 (onhost)](../images/vbr-console/77-backup-during-migration-proxy.png)

![Same session: Hard disk 1 (40 GB) 6.2 GB read at 113 MB/s, Hard disk 2 (5 GB) 416 MB read, processing finished](../images/vbr-console/77-backup-during-migration-disks.png)

A run started 2 minutes after the last roles moved back failed before reading any data: `Failed to expand object vbr-hv-clu-lin01. Error: Host 'S2D-BM-CLUSTER.poc-s2d-bm.local' either not a cluster or cluster services is unavailable.` The next run, 5 minutes later, worked. <!-- ev: clu-livemig -->

![History of vbr-hv-clu: full, active full, incremental with the node paused, the failed active full and the active full during the live migration](../images/vbr-console/77-cluster-backup-sessions.png)

## Step 5: Restore to the other node

`-PreserveVmID $false` gives the restored VM a new ID, and `-RegisterAsClusterResource` adds it to the cluster.

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-clu) | sort CreationTime | select -Last 1
$n2 = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 's2d-bm-n2' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $n2 -Path 'C:\ClusterStorage\S2D-CSV\vbr-hv-clu-lin01-n2' -VMName vbr-hv-clu-lin01-n2 `
  -PreserveVmID $false -RegisterAsClusterResource -PowerUp -NICsEnabled $false
```

The restore took 110 seconds. `vbr-hv-clu-lin01-n2` became a cluster role on `s2d-bm-n2` with a new VM ID, and its heartbeat was `OK`. The original kept running on `poc-s2d-bm-spik`. <!-- ev: clu-restore-node -->

## Step 6: Restore with the original VM ID

The same restore with `-PreserveVmID $true`, under the name `vbr-hv-clu-lin01-id`, without `-RegisterAsClusterResource`, also ended with `Success` in 110 seconds. VBR did not remove the original: the cluster then had two running VMs with the same VM ID, one on each node, and only the original had a cluster role. Remove such a copy at once; here it was turned off and deleted. <!-- ev: clu-restore-id -->

## Step 7: Restore over the original VM

With no `-Server`, VBR restores to the original location and replaces the running VM.

```powershell
Start-VBRHvRestoreVM -RestorePoint $rp -PowerUp
```

The restore took 133 seconds. The log shows `Original VM vbr-hv-clu-lin01 is already registered on host poc-s2d-bm-spik and will be overwritten`, `Removing the original VM` and `Registering VM as cluster resource`. The VM came back with the same VM ID, as a cluster role, on its network, with the heartbeat `OK`. <!-- ev: clu-restore-orig -->

![Restore session log: removing the original VM, restoring both disks, registering VM as cluster resource, powering on restored VM, restore completed successfully](../images/vbr-console/77-restore-over-original.png)

## Step 8: Run the next incremental

After the restore over the original, run the job again:

```powershell
Start-VBRJob -Job (Get-VBRJob -Name vbr-hv-clu)
```

The run ended with `Warning`. Both disks logged `Cannot use CBT: There is no change tracking data available associated with the specified change tracking identifier`, so VBR read all 45 GB through `poc-s2d-bm-spik` and wrote a 10 MB incremental. The VM had been moved by live migration and then replaced by the restore over the original, which gave it new disk files; which of the two removed the change tracking data was not separated. <!-- ev: clu-cbt-next -->

## Step 9: Add a node, then lose one

### Back up and restore on a node added to the cluster

When a node joins the cluster, VBR must install its components on that node before it can back up a VM there. This step uses the third node `POC-S2D-BM-N3`, added after Steps 1 to 8 were run.

A rescan of the cluster in VBR lists the new node as a Hyper-V server, but installs nothing on it. With `vbr-hv-clu-lin01` live-migrated to the new node (12 seconds), the job failed in 19 seconds with `Failed to connect to host POC-S2D-BM-N3: check managed server settings and verify network connectivity`. The network was open: TCP 135, 445 and 5985 answered from the VBR server. Ports 6160 and 6162, used by the Veeam services, were closed, because no Veeam service ran on the node. <!-- ev: clu-node3 -->

Saving the cluster again in VBR, with its existing credential record, installed the components on the new node:

```powershell
$c = Get-VBRServer -Type HvCluster -Name 'S2D-BM-CLUSTER.poc-s2d-bm.local'
$cr = Get-VBRCredentials | ? { $_.Id -eq $c.FindCreds().Id }
Set-VBRHvCluster -Server $c -Credentials $cr
```

The command returned after 2.5 minutes. The new node then ran `VeeamTransportSvc`, `VeeamHvIntegrationSvc`, `VeeamDeploySvc` and `VeeamGuestInteraction`. `Get-VBRPhysicalHost`, whose output `Update-VBRServerComponent` takes, had listed no entry for the new node before this. <!-- ev: clu-node3 -->

The job then ended with `Success` in 2 minutes 23 seconds (14:26:56 to 14:29:19 UTC). The task log shows `Using source proxy POC-S2D-BM-N3 (onhost)` and `Changed block tracking is enabled`, with no CBT warning after the live migration. It read 8.2 GB and transferred 4.8 GB. <!-- ev: clu-node3 -->

A restore to the new node, with the command of Step 5, `-Server` set to `POC-S2D-BM-N3` and the folder `C:\ClusterStorage\S2D-CSV\vbr-hv-clu-lin01-n3`, ended with `Success` in 3 minutes 19 seconds. `vbr-hv-clu-lin01-n3` became a cluster role on `POC-S2D-BM-N3` with a new VM ID, and its heartbeat was `OK`. <!-- ev: clu-node3 -->

### Back up while a node is powered off

This step records a backup after an unplanned node loss. The node `poc-s2d-bm-spik` was powered off through the IBM Cloud API, as a test of losing its zone. The cluster waited out its 240-second resiliency period, then restarted `vbr-hv-clu-lin01` on `POC-S2D-BM-N3`, about 4.5 minutes after the power-off. The cluster's core group, which holds the cluster name and IP address `10.10.2.50`, also moved to `POC-S2D-BM-N3`. <!-- ev: clu-node-down -->

The first run of the job, with the command of Step 1, failed in 1.5 minutes with `Failed to expand object vbr-hv-clu-lin01. Error: Host 'S2D-BM-CLUSTER.poc-s2d-bm.local' either not a cluster or cluster services is unavailable`. From the VBR server, `10.10.2.50` did not answer on TCP 135, 445 or 5985, while the nodes' own addresses did. In this VPC the cluster IP is reached through static routes whose next hop is `s2d-bm-n2`, so traffic for the IP did not reach `POC-S2D-BM-N3`. <!-- ev: clu-node-down -->

After the core group was moved to `s2d-bm-n2`, the route's next hop, the cluster IP answered, and the same job ended with `Success` in 75 seconds, with the node still off. It used `POC-S2D-BM-N3` as on-host proxy, logged `Changed block tracking is enabled` with no CBT warning, and read 99 MB. <!-- ev: clu-node-down -->

The core group was also moved to `POC-S2D-BM-N3` with the node on, after the route script was reinstalled there. The script moved both `10.10.2.50/32` routes to the next hop `10.10.2.10`, the address of `POC-S2D-BM-N3`, in 22.7 seconds. From the VBR server, `10.10.2.50` then answered on TCP 5985 and 445, and the job ended with `Success` in 3 minutes 19 seconds (11:43:16 to 11:46:35 UTC). The job used `s2d-bm-n2` as on-host proxy, because `vbr-hv-clu-lin01` ran on that node, and wrote a crash-consistent checkpoint. <!-- ev: clu-group-n3 -->

The job was then run while the Hyper-V session drained `s2d-bm-n2`, which moved `vbr-hv-clu-lin01` and the core group to `poc-s2d-bm-spik`. An active full started 14:10:40 UTC, during the drain, and ended with `Failed` after 99 seconds with `Host 'S2D-BM-CLUSTER.poc-s2d-bm.local' either not a cluster or cluster services is unavailable`. A second run at 14:15:55, after the drain, failed the same way. With the group on `poc-s2d-bm-spik`, the cluster IP `10.10.1.50` answered from the VBR server on TCP 135, 445, 5985, 6160 and 6163, and `10.10.2.50` did not, because its IP resource is offline on that node. <!-- ev: clu-drain-dns -->

When the group was back on `s2d-bm-n2` and `10.10.2.50` answered again, a third run still failed with the same message. The DNS client cache of the VBR server held `S2D-BM-CLUSTER.poc-s2d-bm.local` as `10.10.1.50`, while `Resolve-DnsName -DnsOnly` returned `10.10.2.50`. After `Clear-DnsClientCache` on the VBR server, the next run ended with `Success` in 79 seconds (14:54:33 to 14:55:52 UTC), with `poc-s2d-bm-spik` as on-host proxy, because the VM ran on that node. <!-- ev: clu-drain-dns -->

A run at 14:28:52, with the group on `poc-s2d-bm-spik` and `s2d-bm-n2` powered off, failed with a different message, `Failed to find owner host for VM`. The cause was not found. <!-- ev: clu-drain-dns -->

## Start a backup just before a drain of the VM's node

A backup of a VM that ran on `POC-S2D-BM-N3` was started 82 seconds before the Hyper-V session drained that node. The VM was `TestVM-01`, in a new job `vbr-hv-n3drain` that VBR created through the cluster entry. The job started at 13:03:43 UTC. The drain began at 13:05:02 UTC, and live migration moved the four VMs of the node to `s2d-bm-n2`. The job was still building its object list and ended with `Failed` at 13:05:34 UTC. The log shows `Owner host for VM TestVM-01 is unavailable`. No data had been read. <!-- ev: clu-n3-drain -->

A second run at 13:06:39 UTC, with the node still paused and the VM on `s2d-bm-n2`, ended with `Success` in 76 seconds. The log shows `Processing TestVM-01` and `Changed block tracking is enabled`. <!-- ev: clu-n3-drain -->

## Reinstall the components on a rebuilt node, and drain it during a backup

The node `POC-S2D-BM-N3` had been rebuilt from a new operating system image, and the Veeam components that VBR had installed on it were gone. Only the `VeeamDeploySvc` service ran. Port 6162, the data mover port, was closed, and an active full of `vbr-hv-clu-lin01` (a VM that ran on that node) ended with `Failed` after 3 minutes and 18 seconds with `Failed to connect to host POC-S2D-BM-N3: check managed server settings and verify network connectivity`. `Rescan-VBREntity` did not install the components. <!-- ev: clu-n3-components -->

**Edit Server** for the node in **Backup Infrastructure > Managed Servers** opened a Review page that listed `Veeam Data Mover service`, `Hyper-V Integration`, `Guest Interaction Proxy`, `HPE StoreOnce Library` and `Dell Data Domain Library` as `will be installed`. **Apply** installed them in about 90 seconds, with the stored credentials. The services `VeeamTransportSvc`, `VeeamHvIntegrationSvc` and `VeeamGuestInteraction` then ran and the node listened on port 6162. <!-- ev: clu-n3-components -->

![Edit Hyper-V Server, Review page: five components will be installed](../images/vbr-console/77-hv-n3-components-review.png)

![Edit Hyper-V Server, Apply page: all required packages have been successfully installed](../images/vbr-console/77-hv-n3-components-apply.png)

The next four runs ended with `Failed` within 30 seconds, with `Unable to allocate processing resources. Error: On-host proxy [POC-S2D-BM-N3] requires upgrade before it can be used.` The installed file versions were 13.1.2.57 on the node and on `s2d-bm-n2`. Applying the components again through the cluster entry, and a rescan of the cluster, did not clear the message. After `VeeamBackupSvc` was restarted on the backup server, the next run processed the VM. <!-- ev: clu-n3-upgrade -->

With the VM on `POC-S2D-BM-N3`, an active full ran from 14:15:29 to 14:18:01 UTC. Data moved from 14:16:40 UTC. The node was drained from 14:17:23 to 14:17:40 UTC, and the VM live-migrated to `s2d-bm-n2` during the transfer. The job ended with `Success` in 2 minutes 32 seconds and read 13.5 GB, the same as the run of 14:12 UTC without a drain (13.5 GB, 2 minutes 37 seconds). The log names `Using source proxy POC-S2D-BM-N3 (onhost)` and shows no warning. <!-- ev: clu-n3-drain-transfer -->

The restore point made by that run (14:16 UTC) was restored to `poc-s2d-bm-repl` with `-PreserveVmID $false -NICsEnabled $false -PowerUp`. The restore ended with `Success` in 3 minutes 28 seconds (00:58:33 to 01:02:01 console time, 06:58 to 07:02 UTC), restored 45 GB in 8 files, and the VM started with the heartbeat `OkApplicationsUnknown`. <!-- ev: clu-n3-drain-restore -->

## Power off a VM during a backup

An active full of `vbr-hv-clu` started at 07:54:54 UTC with the VM `vbr-hv-clu-lin01` on `POC-S2D-BM-N3`. At 07:56:47 UTC, `Stop-VM -TurnOff -Force` powered the VM off on that node. The job read 14.2 GB, as in the earlier runs, and ended with `Success` at 07:57:37 UTC, 2 minutes 30 seconds after it started. The log shows no warning. The cluster role went to `Offline` and `Start-ClusterGroup` started it again; the heartbeat was `OkApplicationsUnknown`. An incremental run 2 minutes later ended with `Success` in 1 minute 12 seconds, read 67 MB and reported `Changed block tracking is enabled`. <!-- ev: clu-poweroff -->

## What was found

- **Backups of a clustered VM followed it across a node drain**: VBR used the on-host proxy of the node that owned the VM.
- **A live migration during the read did not fail the backup.**
- **Immediate failback returned only some roles** when no preferred owners were set; the rest were moved by hand.
- **A restore that keeps the VM ID onto another node does not remove the original**, and leaves two VMs with one ID in the cluster.
- **A restore over the original re-registers the cluster role.**
- **The first incremental after the live migration and the restore over the original could not use changed block tracking** and read the whole VM.
- **A node added to the cluster cannot be used for backups until VBR installs its components.** A rescan does not install them; saving the cluster with its credentials does. After that, the new node read the VM as on-host proxy and took a restore.
- **After an unplanned node loss, backups worked only once the cluster IP was reachable again.** VBR reaches the cluster through its name, and a VPC route that points at one node does not follow the core group to another node. Changed block tracking survived the crash restart.
- **One backup failed to find the cluster** shortly after roles moved; the retry worked.

## Limits of this test

- One unplanned node loss (power-off) was tested, with no backup running at the time. A network loss and a power-off during a backup were not tested. Steps 1 to 8 ran with two nodes, Step 9 with three.
- Whether a live migration alone, without a restore, keeps changed block tracking was not separated.
- No guest was logged on to after the restores.

## Next steps

- Clean up: delete the cluster roles `vbr-hv-clu-lin01-n2` and `vbr-hv-clu-lin01-n3` and their folders, and the job `vbr-hv-clu` with its backups.
- Back to [page 56](56-hyper-v-smb3-offhost.md) for VMs on an SMB 3 share.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Hyper-V backup job](https://helpcenter.veeam.com/docs/vbr/userguide/backup_job_hv.html)
