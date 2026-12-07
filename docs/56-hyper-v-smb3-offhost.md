# Back up Hyper-V VMs on SMB 3 with an off-host proxy in VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR backed up a Hyper-V VM stored on an SMB 3 share, first through its host, then through an off-host proxy, and restored it to the share.

Time: 45 minutes. Each full backup of the 45 GB test VM takes about 3 minutes, and each restore about 3 minutes.

![Architecture diagram: the VBR server in my-vpc runs the backup job vbr-hv-smb and keeps the backups in the repository vbr131-hv-repo. The VM vbr-hv-smb-lin01 runs on cluster node poc-s2d-bm-spik, and its files are on the share \\POC-S2D-BM-FS\VMs of the file server POC-S2D-BM-FS. In run 1 the node reads the VM disks and sends them to the repository. In run 2 the replica host POC-S2D-BM-REPL, the off-host proxy, reads the disks from the share and sends them to the repository. A note says the job failed when no off-host proxy existed and failover to on-host was turned off.](../images/overview/hyper-v-smb3-offhost.drawio.svg)

Diagram: the two ways the job read the VM in this page. [Download the editable SVG](../images/overview/hyper-v-smb3-offhost.drawio.svg). It opens in draw.io.

## What you will learn

- What a file server needs before Hyper-V VMs on its SMB 3 share can be backed up.
- How to add an SMB 3 server to VBR.
- How to back up a VM on the share with the Hyper-V host as the proxy.
- Why the Hyper-V host you want as an off-host proxy is missing from the proxy wizard, and how to make it appear.
- How to make sure a job uses the off-host proxy and never falls back to the host.
- How to restore a VM back to the share.

## Terms used in this page

- **SMB 3**: version 3 of the Server Message Block file-sharing protocol. Hyper-V can keep a VM's configuration and disks on an SMB 3 share instead of a local volume or a cluster shared volume.
- **SMB 3 server**: in VBR, a managed server that holds SMB 3 shares used by Hyper-V. Here it is the file server `POC-S2D-BM-FS` with the share `\\POC-S2D-BM-FS\VMs`.
- **File Server VSS Agent Service**: a Windows Server role service on the file server. It lets the volume shadow copy service (VSS) on a Hyper-V host take shadow copies of the files on a remote SMB 3 share.
- **On-host proxy**: the Hyper-V host that runs the VM reads the VM data itself and sends it to the repository. No extra server is needed, but the host's CPU and network carry the work.
- **Off-host proxy**: a separate Windows server with the Hyper-V role that reads the VM data instead of the VM's host. In VBR it is the proxy type `Hyper-V off-host backup proxy`. Here it is the replica host `POC-S2D-BM-REPL`.
- **Failover to on-host backup**: a job setting. When it is on and no off-host proxy can take the VM, the job uses the on-host proxy instead.
- **Active full**: a run that reads every block of the VM again and writes a new full backup, instead of only the changes.

## Pass conditions

- The SMB 3 server is listed in **Backup Infrastructure > Managed Servers** with the type `Standalone SMB3 server`.
- A run of the job `vbr-hv-smb` with the on-host proxy ends with `Success`, and its log shows `Using source proxy poc-s2d-bm-spik (onhost)`.
- A run with the off-host proxy ends with `Success`, and its log shows `Using backup proxy poc-s2d-bm-repl.poc-s2d-bm.local` for each disk on the share.
- A restore from the backup to the share ends with `Success`, and the restored VM runs with a heartbeat of `OkApplicationsUnknown`.

## Before you begin

- The VBR server, the Hyper-V cluster, the replica host and the backup of `vbr-hv-lin01` from [page 53](53-hyper-v-hosts-and-first-backup.md). The cluster `S2D-BM-CLUSTER` and the host `POC-S2D-BM-REPL` are managed servers.
- A Windows file server in the same domain with an SMB 3 share for VMs. Here it is `POC-S2D-BM-FS` (Windows Server 2025) with the share `VMs` on `F:\VMs`.
- The credentials `POC-S2D-BM\Administrator` stored in VBR, as on page 53.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open. In the commands, `$j` is the job object and `$cred` is the stored credentials object.

## Step 1: Check the share and the file server

Hyper-V reads and writes the VM files on the share as the host's computer account, not as a user. So each Hyper-V host that runs a VM from the share needs full access to it, both on the share and on the folder.

Run on the file server:

```powershell
Get-SmbShareAccess -Name VMs
(Get-Acl (Get-SmbShare -Name VMs).Path).Access | Select IdentityReference,FileSystemRights
```

The share access lists `Full` for `POC-S2D-BM-SPIK$`, `S2D-BM-N2$`, `POC-S2D-BM-REPL$` and the cluster account `S2D-BM-CLUSTER$`, and the folder has `FullControl` for the same accounts. <!-- ev: hv-smb-share -->

The File Server VSS Agent Service must be installed on the file server:

```powershell
Install-WindowsFeature FS-VSS-Agent
```

The command returned `Success=True`, `RestartNeeded=No` and `ExitCode=NoChangeNeeded`, because the role service was already installed. Its service `fssagent` has the start type `Manual`, so Windows starts it when a shadow copy request comes in. <!-- ev: hv-smb-share -->

## Step 2: Add the SMB 3 server to VBR

VBR must know the file server before it can process VMs whose files are on its shares. Adding it installs Veeam's components on the file server.

```powershell
Add-VBRSmbV3Host -Name 'poc-s2d-bm-fs.poc-s2d-bm.local' -Credentials $cred -Description 'Hyper-V test: SMB 3 file server holding \\POC-S2D-BM-FS\VMs'
```

The command took 177 seconds and ended with this warning:

```text
Disks and volumes info collection completed with warning
[poc-s2d-bm-fs.poc-s2d-bm.local] File shares discovery failed Error: Host SmbServer is not supported by the agent commander.
Host discovery failed
Server has been added with warnings
```

The server was added with the type `SmbServer`. The Veeam services `VeeamDeploySvc`, `VeeamGuestInteraction`, `VeeamHvIntegrationSvc` and `VeeamTransportSvc` were running on the file server afterwards. The backups and restores in the next steps worked despite the warning. <!-- ev: hv-smb-add -->

The console lists the server under **Backup Infrastructure > Managed Servers > SMB3** with the type `Standalone SMB3 server`.

![Managed Servers, SMB3, listing poc-s2d-bm-fs as a Standalone SMB3 server](../images/vbr-console/56-hyper-v-smb3-server.png)

## Step 3: Put a VM on the share

The test VM is a restore of the `vbr-hv-lin01` backup from page 53 to the node `poc-s2d-bm-spik`, with its files on the share. The new name and the new VM ID leave the original VM alone, as explained on [page 54](54-hyper-v-restores.md). The network adapter stays disconnected, so the copy cannot clash with the original on the network.

```powershell
Start-VBRHvRestoreVM -RestorePoint $rp -Server (Get-VBRServer -Name poc-s2d-bm-spik) -Path '\\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01' -VMName 'vbr-hv-smb-lin01' -PreserveVmID:$false -PowerUp:$true -NICsEnabled:$false -Reason 'Hyper-V test: restore to the SMB 3 share, source VM for the SMB 3 backup test' -RunAsync
```

`$rp` is the latest restore point of `vbr-hv-lin01`. The restore ended with `Success` in 173 seconds (06:34:18 to 06:37:11 UTC). On the node, `Get-VM` shows the VM `Running` with a heartbeat of `OkApplicationsUnknown`, `IsClustered` `False`, and both disks under `\\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01\`. <!-- ev: hv-smb-vm -->

## Step 4: Back up the VM with the on-host proxy

Create a backup job for the VM. The VM is found through the cluster, because its host is a cluster node.

```powershell
$vm = Find-VBRHvEntity -Server (Get-VBRServer -Name 'S2D-BM-CLUSTER.poc-s2d-bm.local') -Name 'vbr-hv-smb-lin01'
$j = Add-VBRHvBackupJob -Name vbr-hv-smb -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm -Description 'Hyper-V test: VM on the SMB 3 share \\POC-S2D-BM-FS\VMs, on-host then off-host proxy'
Start-VBRJob -Job $j -RunAsync
```

A new job has `OffHostBackup` and `FailoverToOnHostBackup` both set to `True`. No off-host proxy existed yet, so the job used the node. <!-- ev: hv-smb-onhost -->

The run ended with `Success` in 3 minutes (06:38:29 to 06:41:30 UTC). The VM log shows `Creating VM recovery checkpoint (mode: Crash consistent)` and `Using source proxy poc-s2d-bm-spik (onhost)`. It read 5.2 GB at 47 MB/s, and the bottleneck was `Source`. <!-- ev: hv-smb-onhost -->

![Statistics of the full run, showing Using source proxy poc-s2d-bm-spik (onhost) in the VM log](../images/vbr-console/56-hyper-v-onhost-full-log.png)

## Step 5: Stop the job from falling back to the host

With failover to on-host turned on, a job that cannot use an off-host proxy uses the host instead, and the run still ends with `Success`. Turn it off, so that every later run either uses the off-host proxy or fails.

```powershell
$o = Get-VBRJobOptions -Job $j
$o.HvSourceOptions.OffHostBackup = $true
$o.HvSourceOptions.FailoverToOnHostBackup = $false
Set-VBRJobOptions -Job $j -Options $o
```

A run with this setting and no off-host proxy failed in 26 seconds (06:42:27 to 06:42:53 UTC) with `Unable to select backup proxy. Failover to on-host mode is disabled, and there are no suitable proxies for off-host backup available.` and `No off-host Hyper-V backup proxies are available`. <!-- ev: hv-smb-noproxy -->

![Statistics of the failed run: Unable to select backup proxy, and no off-host Hyper-V backup proxies are available](../images/vbr-console/56-hyper-v-no-offhost-proxy-failed.png)

## Step 6: Add the Hyper-V host as a Windows server

An off-host proxy must be a Windows server with the Hyper-V role. `POC-S2D-BM-REPL` has the role, but VBR knows it only as a Hyper-V server, and the off-host proxy role refused that entry:

```text
Add-VBRHvProxy: Host is not a windows server. Name: [poc-s2d-bm-repl.poc-s2d-bm.local], DbId: [ec6e09f3-d1f2-4fec-ad01-ae70c8cb3cd8]
```

<!-- ev: hv-smb-proxy -->

The console's wizard behaves the same way. In **Backup Infrastructure > Backup Proxies > Add Proxy**, choose **Hyper-V off-host backup proxy**.

![Add Backup Proxy dialog with the four proxy types, including Hyper-V off-host backup proxy](../images/vbr-console/56-hyper-v-add-proxy-type.png)

The **Choose server** list offers only the backup server. The wizard text says it lists Microsoft Windows servers added to the managed servers. <!-- ev: hv-smb-proxy -->

![New Hyper-V Off-Host Proxy wizard: the Choose server list holds only vbr131-ga-srv-0 (Backup server)](../images/vbr-console/56-hyper-v-offhost-server-list.png)

Add the same host a second time, as a Windows server:

```powershell
Add-VBRWinServer -Name 'poc-s2d-bm-repl.poc-s2d-bm.local' -Credentials $cred -Description 'Hyper-V test: the replica host added again as a Windows server, so it can hold the off-host proxy role'
```

The command was accepted. **Managed Servers** then lists `poc-s2d-bm-repl` twice, once as `Microsoft Windows server` and once as `Microsoft Hyper-V server`. The Hyper-V server entry still serves as the replica target of [page 55](55-hyper-v-replication.md). <!-- ev: hv-smb-proxy -->

![Managed Servers listing poc-s2d-bm-repl as a Microsoft Windows server and as a Microsoft Hyper-V server](../images/vbr-console/56-hyper-v-managed-servers.png)

## Step 7: Add the off-host proxy and assign it to the job

Give the Windows server entry the off-host proxy role, and pin the job to that proxy.

```powershell
$p = Add-VBRHvProxy -Server (Get-VBRServer -Type Windows -Name 'poc-s2d-bm-repl.poc-s2d-bm.local') -MaxTasks 2 -Description 'Hyper-V test: off-host backup proxy for VMs on the SMB 3 share'
Set-VBRJobProxy -Job $j -Proxy $p
```

The proxy was added in 18 seconds with the type `HvOffhost`. **Backup Infrastructure > Backup Proxies** lists it with the type `Hyper-V`. <!-- ev: hv-smb-proxy -->

![Backup Proxies listing poc-s2d-bm-repl with the type Hyper-V next to the two proxies of the backup server](../images/vbr-console/56-hyper-v-offhost-proxy-added.png)

## Step 8: Back up the VM through the off-host proxy

Run the job once for the changes, then once as an active full, so that the full backup can be compared with the on-host full run of step 4.

```powershell
Start-VBRJob -Job $j -RunAsync
Start-VBRJob -Job $j -FullBackup -RunAsync
```

Both runs ended with `Success`. The incremental run took 72 seconds (06:50:47 to 06:52:00 UTC). The active full took 3 minutes 6 seconds (06:53:08 to 06:56:14 UTC), read 5.3 GB at 47 MB/s, and its bottleneck was `Source`. <!-- ev: hv-smb-offhost -->

![Summary of the active full run: duration 03:06, processing rate 47 MB/s, bottleneck Source](../images/vbr-console/56-hyper-v-offhost-full-summary.png)

The VM log of each run shows the proxy that read each file. Every line names the off-host proxy, for example `Using backup proxy poc-s2d-bm-repl.poc-s2d-bm.local for \\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01\vbr-hv-lin01-os.vhdx`. The VM checkpoint was still created on the VM's own host: `Creating VM recovery checkpoint (mode: Crash consistent)`. <!-- ev: hv-smb-offhost -->

![Statistics of the active full run, showing Using backup proxy poc-s2d-bm-repl for the disk on the SMB 3 share](../images/vbr-console/56-hyper-v-offhost-full-log.png)

The full backup took the same time through either proxy: 3:00 on-host and 3:06 off-host, both at 47 MB/s with the bottleneck `Source`. In this lab the speed of reading the share set the pace, not the proxy. **History > Jobs > Backup** lists all four runs. <!-- ev: hv-smb-offhost -->

![History, Jobs, Backup, listing the four runs of vbr-hv-smb: Full, the failed Incremental, Incremental and Active Full](../images/vbr-console/56-hyper-v-history-smb-job.png)

## Step 9: Restore the VM to the share and over the original

Restore the latest point of the new backup to the share, under a new name and with a new VM ID.

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-smb) | Sort CreationTime | Select -Last 1
Start-VBRHvRestoreVM -RestorePoint $rp -Server (Get-VBRServer -Name poc-s2d-bm-spik) -Path '\\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01-rst' -VMName 'vbr-hv-smb-lin01-rst' -PreserveVmID:$false -PowerUp:$true -NICsEnabled:$false -Reason 'Hyper-V test: restore a VM from the SMB 3 backup to the SMB 3 share under a new name' -RunAsync
```

The restore ended with `Success` in 163 seconds (06:57:10 to 06:59:53 UTC): 8 files (45 GB), the two disks restored, and `Powering on restored VM`. The session's **Parameters** tab shows the host `poc-s2d-bm-spik` and the path `\\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01-rst`. Afterwards both `vbr-hv-smb-lin01` and `vbr-hv-smb-lin01-rst` were `Running` with a heartbeat of `OkApplicationsUnknown`, each with its disks in its own folder on the share. <!-- ev: hv-smb-restore -->

![Restore session Parameters tab: host poc-s2d-bm-spik, path \\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01-rst, Preserve VM ID False](../images/vbr-console/56-hyper-v-restore-to-share-parameters.png)

![Restore session log: 8 files to restore (45 GB), both disks restored](../images/vbr-console/56-hyper-v-restore-to-share-log.png)

Instant Recovery also works with the share as the target. `Start-VBRHvInstantRecovery -RestorePoint $rp -Server (Get-VBRServer -Name poc-s2d-bm-spik) -Path '\\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01-ir' -VMName vbr-hv-smb-lin01-ir -PowerUp:$true -NICsEnabled:$false` returned after 3 seconds. Fifty seconds later the log showed both disks `preallocated successfully` on the share, `All VHDs were mounted successfully`, `VM was started successfully` and `Waiting for user action... (When ready, start migration of VM data to production storage.)`. On the node the VM was `Running`, with a heartbeat of `OkApplicationsUnknown` and its disks as checkpoint files (`.avhdx`) in the share folder. `Stop-VBRInstantRecovery` returned after 13 seconds; the log shows `VM was removed successfully` and `Preallocated disks were removed successfully`. <!-- ev: hv-smb-ir -->

### Restore over the original VM

With no `-Server` and no `-Path`, `Start-VBRHvRestoreVM` replaces the original VM at its original location (see [page 77](77-hyper-v-cluster-node-drain.md) for a VM on the cluster volume). On the share it failed after removing the original.

```powershell
Start-VBRHvRestoreVM -RestorePoint $rp -PowerUp
```

The log has `Original VM vbr-hv-smb-lin01 is already registered on host poc-s2d-bm-spik and will be overwritten` and `Removing the original VM`. VBR then restored the configuration file and started both disks, and the restore ended with `Failed` after 49 seconds (20:13:35 to 20:14:24 UTC): `Host SmbServer is not supported by the agent commander`. It is the same message as the warning in Step 2. VBR holds two entries named `poc-s2d-bm-spik`, one of type `HvServer` and one of type `SmbServer`. The message names the second type. Afterwards `Get-VM` on the node listed no `vbr-hv-smb-lin01`; the VM was gone. <!-- ev: hv-smb-restore-orig -->

`-QuickRollback`, which restores only the changed blocks to the original VM, ended with `Failed` in 13 seconds: `Original VM not found`, then `Unsupported type Standalone SMB3 server of the Hyper-V host poc-s2d-bm-spik`. <!-- ev: hv-smb-restore-orig -->

The same restore was run again with the file server's own SMB 3 entry, `poc-s2d-bm-fs.poc-s2d-bm.local`, removed from VBR with `Remove-VBRServer`. It ended with `Failed` after 45 seconds (12:06:39 to 12:07:24 UTC) with the same message, `Host SmbServer is not supported by the agent commander`, after `Removing the original VM`, and the VM was gone again. The entries of the three cluster nodes of type `SmbServer` were not removed, so the second entry of the node is still not shown to be the cause. Adding the file server again with `Add-VBRSmbV3Host` took 156 seconds and ended with the same warning as in Step 2. <!-- ev: hv-smb-restore-orig-noentry -->

`Remove-VBRServer` refused to remove the `SmbServer` entries of the three nodes: `Unable to remove the selected host because it is linked to the following infrastructure roles or backup activities.` <!-- ev: hv-smb-restore-orig-ok -->

The same restore, run the next day against the VM that the recovery had put back (original VM ID, files in `vbr-hv-smb-lin01-r2`), ended with `Success` in 3 minutes 5 seconds (07:17:58 to 07:21:03 UTC). The log shows `Original VM vbr-hv-smb-lin01 is already registered on host poc-s2d-bm-spik and will be overwritten`, `Removing the original VM`, both disks restored and `Powering on restored VM`. All four `SmbServer` entries were still in VBR. The VM ran again with the same VM ID and its files in `vbr-hv-smb-lin01-r2`. The restore point was an incremental point, not the full point of the failed runs. <!-- ev: hv-smb-restore-orig-ok -->

A restore of a full point over the original on 3 December, with the VM as that restore had left it, also ended with `Success`, in 3 minutes 11 seconds. <!-- ev: hv-smb-restore-orig-full -->

To put the VM back, restore the same point to the share with the original name, naming the `HvServer` entry:

```powershell
$h = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-spik.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path '\\POC-S2D-BM-FS\VMs\vbr-hv-smb-lin01' -VMName 'vbr-hv-smb-lin01' -PreserveVmID:$false -NICsEnabled:$false -PowerUp:$true
```

That restore ended with `Success` in 1 minute 51 seconds (20:16:17 to 20:18:08 UTC), and the VM ran again. It had a new VM ID. The backup job `vbr-hv-smb` then failed in 14 seconds with `Cannot find VM vbr-hv-smb-lin01 on host poc-s2d-bm-spik`, because it still pointed at the old VM ID. After the VM was added to the job again with `Add-VBRHvJobObject`, the job ended with `Success` in 4 minutes 9 seconds, using the proxy `poc-s2d-bm-repl`. The old object stayed in the job's list, and the job did not report it. <!-- ev: hv-smb-restore-orig -->

## Back up a VM on the share without the File Server VSS Agent Service

The File Server VSS Agent Service was removed from the file server (`Uninstall-WindowsFeature FS-VSS-Agent`, which returned `Success=True` and `RestartNeeded=No`), and the job `vbr-hv-smb` was run again. It ended with `Success` in 4 minutes 10 seconds (10:56:25 to 11:00:36 UTC). The job log shows the VM processed successfully, with `Source 99% > Proxy 5% > Network 0% > Target 30%` and the primary bottleneck `Source`. The role service was installed again afterwards (`Success=True`, `RestartNeeded=No`). <!-- ev: hv-smb-no-vss-agent -->

## Measure the load on the Hyper-V host with and without the off-host proxy

Two active full backups of `vbr-hv-smb-lin01` ran back to back, one through the off-host proxy and one on the host (`OffHostBackup` set to `$false`). A counter sampler on the VM's host `poc-s2d-bm-spik` and on the proxy host `poc-s2d-bm-repl` recorded CPU and network traffic every 5 seconds (`Get-Counter`). Both runs ended with `Success`, in 4 minutes 7 seconds off-host and 4 minutes 2 seconds on-host. <!-- ev: hv-smb-load -->

| Run | Host | Average CPU | Average network |
|---|---|---|---|
| Off-host proxy | `poc-s2d-bm-spik` (VM host) | 1.5% | 0.4 MB/s |
| Off-host proxy | `poc-s2d-bm-repl` (proxy) | 1.9% | 52.7 MB/s |
| On-host | `poc-s2d-bm-spik` (VM host) | 3.3% | 53.2 MB/s |
| On-host | `poc-s2d-bm-repl` | 0.3% | 0.0 MB/s |

Table: CPU and network on the two hosts during an active full backup, averaged over the job window.

The data traffic moved from the VM's host to the proxy host. The VM's host read the 8 GB disk at about 53 MB/s when it was the proxy, and 0.4 MB/s when the proxy was `poc-s2d-bm-repl`. The VM's host used 3.3% CPU as the proxy and 1.5% without that role, and the peak was 7.3% against 5.8%. <!-- ev: hv-smb-load -->

## Back up a Windows VM on the share with application-aware processing

A Windows VM on the share has no guest network in this lab, so VBR can only reach it through PowerShell Direct. The job takes the guest credentials and turns application-aware processing on with `IgnoreErrors` set to `$false`, the same settings as in [page 57](57-hyper-v-application-aware.md).

A VM restored from the Windows backup of page 57 to the share, `vbr-hv-win01-smb`, started and had a working heartbeat, and PowerShell Direct from the node ran commands in it. Two runs of its job ended with `Failed` after about 90 seconds each: `Unable to perform application-aware processing because connection to the guest could not be established`. The log chose `POC-S2D-BM-DR01` as guest interaction proxy and failed over to PowerShell Direct, where `Failed to install via PSDirect` ended with `Service started and then stopped` for the guest service `VeeamGuestHelper`. The guest's own log shows that the service started without an error, entered its waiting loop and then logged `Received signal to uninstall the application`, three seconds after it started. VBR told the service to uninstall; the service did not fail. <!-- ev: hv-smb-win-appaware-fail -->

A third run of the same job, with no change to the VM or the job, ended with `Success` in 8 minutes 31 seconds (18:14:56 to 18:23:27 UTC). The log again chose `POC-S2D-BM-DR01` as guest interaction proxy (`Different subnet`), reported `Failed to inject guest runtime components via GIP` and `Failed to connect to guest agent via GIP`, and failed over to PowerShell Direct, which succeeded. The job then created the application-aware recovery checkpoint and truncated the transaction logs. <!-- ev: hv-smb-win-appaware-third -->

A second Windows VM, restored from the SQL Server backup of [page 79](79-hyper-v-sql-server.md) to the share as `vbr-hv-win01-smb2`, was backed up by the same kind of job. The run ended with `Success` in 13 minutes 47 seconds (16:22:16 to 16:36:03 UTC). The log shows `Using guest interaction proxy poc-s2d-bm-repl.poc-s2d-bm.local (Same subnet)`, the failover to PowerShell Direct, `Creating VM recovery checkpoint (mode: Veeam application-aware processing)` and `Truncating SQL server transaction logs`. The disks were read by the off-host proxy `poc-s2d-bm-repl` straight from `\\POC-S2D-BM-FS\VMs\vbr-hv-win01-smb2`. <!-- ev: hv-smb-win-appaware -->

## What was found

- **A Hyper-V host that VBR already manages as a Hyper-V server cannot hold the off-host proxy role until it is also added as a Windows server.** `Add-VBRHvProxy` rejected the Hyper-V server entry, and the wizard did not list it.
- **With failover to on-host turned off, a job without an off-host proxy fails instead of using the host.** This is the setting that proves an off-host test really used the proxy.
- **The off-host proxy read the disks straight from the SMB 3 share.** Each disk line names the proxy and the share path.
- **The off-host proxy did not speed up this backup.** Both full runs took about 3 minutes at 47 MB/s, limited by the source.
- **Instant Recovery ran a VM with its files on the share in under a minute,** and stopping it removed the VM and its disks.
- **Application-aware processing of a Windows VM on the share failed twice and then succeeded without any change.** The cause of the two failures was not found. The guest interaction proxy `POC-S2D-BM-DR01` was used in all three runs, so the proxy choice alone does not explain them.
- **A restore over the original VM on the share failed twice after it had removed the original, and then succeeded.** The failures named the `SmbServer` entry. A later restore of a full point over the original also succeeded, so the restore point type is not the cause. The cause was not found: the success used the same entries, and differed in the restore point type and in the history of the VM. After a recovery with the original VM ID the backup job needed no change.
- **Adding the SMB 3 server ended with a warning** (`Host SmbServer is not supported by the agent commander`), but backups and restores of VMs on its share worked.

## Limits of this test

- The `SmbServer` entries of the nodes could not be removed while VBR held them linked to infrastructure roles or backup activities, so a restore without them was not run. The message did not name the links.
- One Linux VM with 45 GB of disks, of which 5.4 GB is used. Larger or busier VMs can give different times.
- The VM was not clustered, and the share was not continuously available. [Page 83](83-hyper-v-sofs-offhost.md) tests a continuously available share on a Scale-Out File Server.
- The backups were crash-consistent, because the VM had no network for guest processing.
- The off-host proxy is the replica host, which also runs other VMs. A dedicated proxy server was not tested.

## Next steps

- Clean up: delete the job `vbr-hv-smb` and its backups, remove the off-host proxy role and the Windows server entry of `POC-S2D-BM-REPL`, delete the VMs `vbr-hv-smb-lin01` and `vbr-hv-smb-lin01-rst` and their folders on the share, and remove the SMB 3 server `poc-s2d-bm-fs` from VBR.
- Back to [page 55](55-hyper-v-replication.md) for the replication of Hyper-V VMs.

## Where these come from

- [Hyper-V Backup Proxy requirements](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_hv_proxy.html)
- [Launch New Hyper-V Off-Host Backup Proxy Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/hv_proxy_launch.html)
- [Adding Microsoft SMB3 Servers](https://helpcenter.veeam.com/docs/vbr/userguide/smb.html)
