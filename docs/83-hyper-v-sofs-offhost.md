# Back up Hyper-V VMs on a Scale-Out File Server with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

VBR added a Hyper-V cluster's Scale-Out File Server as an SMB3 cluster and backed up a VM on its share through its host and through an off-host proxy.

Time: 60 minutes. Adding the off-host proxy's server takes about 3 minutes, and each full backup of the 45 GB test VM takes 3 to 5 minutes.

![Architecture diagram: in the cluster S2D-BM-CLUSTER with three nodes, the Scale-Out File Server role vbr-sofs serves the continuously available share \\vbr-sofs\vbr-vms from C:\ClusterStorage\S2D-CSV\Shares\vbr-vms. VBR lists the role as the SMB3 cluster vbr-sofs.poc-s2d-bm.local. A red note says that a cluster node writing to its own cluster's share got Access is denied. Blue arrow 1: a restore puts vbr-hv-sofs-lin01 on the host POC-S2D-BM-REPL, outside the cluster, with its files on the share, in 3 minutes 15 seconds. Green arrow 2: run 1 of the job vbr-hv-sofs on the VBR server vbr131-ga-srv-01 reads the VM through its own host, in 2 minutes 38 seconds at 162 MB/s, bottleneck Target. Orange arrow 3: run 2 reads the VHDX files from the share through the off-host proxy on POC-S2D-BM-DR01, in 4 minutes 31 seconds at 78 MB/s, bottleneck Source, and writes to the repository vbr131-hv-repo.](../images/overview/hyper-v-sofs-offhost.drawio.svg)

Diagram: the file server role, the VM on its share and the two backup paths. [Download the editable SVG](../images/overview/hyper-v-sofs-offhost.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Scale-Out File Server (SOFS)**: a failover cluster role that serves the same SMB share from every node at once, for application data such as Hyper-V VM files.
- **Continuously available share**: an SMB 3 share that keeps open file handles when the node serving them fails, so a VM running from the share keeps running.
- **Distributed network name**: the name of a Scale-Out File Server role. It registers the IP addresses of the cluster nodes, so the role needs no IP address of its own.
- **SMB3 cluster**: VBR's name for a failover cluster that serves Hyper-V VM files over SMB 3. VBR reads the VM files through the cluster's nodes.
- **Off-host backup proxy**: a separate Hyper-V server that reads a VM's disk files for VBR, so the host that runs the VM does not do the read.

## Pass conditions

- VBR registers the Scale-Out File Server role as an SMB3 cluster.
- A VM with its files on the role's share is backed up through its own host, and through an off-host proxy with no fallback to the host.
- The two runs record their duration, speed and bottleneck.

## Before you begin

- The cluster `S2D-BM-CLUSTER`, with the Hyper-V cluster registered in VBR, as on [page 53](53-hyper-v-hosts-and-first-backup.md). Its cluster account `S2D-BM-CLUSTER$` must be able to create a computer object in Active Directory.
- A Hyper-V host outside the cluster for the VM, here `POC-S2D-BM-REPL`, because Microsoft does not support a cluster's own nodes running VMs from its Scale-Out File Server, and a second Hyper-V host for the off-host proxy, here `POC-S2D-BM-DR01`, both in the same domain and managed by VBR.
- A backup of a Linux VM to restore onto the share, here the latest restore point of the job `vbr-hv-clu` from [page 77](77-hyper-v-cluster-node-drain.md).
- On the cluster node, a PowerShell session that is signed in on the node itself (a console, RDP, or a scheduled task with stored credentials). Step 1 checks every node over WMI, and a session reached through a second remote hop is refused.

## Step 1: Add the Scale-Out File Server role and the share

Run on one cluster node. The role gives the share one name for the whole cluster, and the share is continuously available so that VMs keep their open files when a node fails.

```powershell
Add-ClusterScaleOutFileServerRole -Name vbr-sofs
New-Item -ItemType Directory -Path C:\ClusterStorage\S2D-CSV\Shares\vbr-vms
$acc = 'POC-S2D-BM\POC-S2D-BM-SPIK$','POC-S2D-BM\s2d-bm-n2$','POC-S2D-BM\POC-S2D-BM-N3$','POC-S2D-BM\S2D-BM-CLUSTER$','POC-S2D-BM\Domain Admins'
New-SmbShare -Name vbr-vms -Path C:\ClusterStorage\S2D-CSV\Shares\vbr-vms -ScopeName vbr-sofs -ContinuouslyAvailable $true -FullAccess $acc
Set-SmbPathAcl -ShareName vbr-vms -ScopeName vbr-sofs
```

The role was created in 9 seconds. The cluster group `vbr-sofs` was `Online`, with the resources `Scale-Out File Server (\\vbr-sofs)` and `vbr-sofs` of the type `Distributed Network Name`. `Get-SmbShare` shows `ContinuouslyAvailable: True`. <!-- ev: sofs-role -->

Run from a remote session that came through another server, `Add-ClusterScaleOutFileServerRole` failed with `Access is denied`. Its verbose output shows a WMI call to each node that checks the file server feature, and that call is the one refused. <!-- ev: sofs-role -->

Then give the computer accounts of the hosts outside the cluster full access, because their Hyper-V service and Veeam agents use the share as the computer:

```powershell
Grant-SmbShareAccess -Name vbr-vms -ScopeName vbr-sofs -AccountName 'POC-S2D-BM\POC-S2D-BM-REPL$','POC-S2D-BM\POC-S2D-BM-DR01$' -AccessRight Full -Force
Set-SmbPathAcl -ShareName vbr-vms -ScopeName vbr-sofs
```

<!-- ev: sofs-role -->

## Step 2: Add the role to VBR as an SMB3 cluster

On the VBR server, in PowerShell 7, use the credential record that VBR already holds for the Hyper-V cluster, so no password is typed:

```powershell
$c = Get-VBRServer -Type HvCluster -Name 'S2D-BM-CLUSTER.poc-s2d-bm.local'
$cr = Get-VBRCredentials | ? { $_.Id -eq $c.FindCreds().Id }
Add-VBRSmbV3Cluster -Name 'vbr-sofs.poc-s2d-bm.local' -Credentials $cr -Description 'SOFS role vbr-sofs on S2D-BM-CLUSTER'
```

The command returned after 29 seconds with the warning `Server has been added with warnings`. `Get-VBRServer` then lists `vbr-sofs.poc-s2d-bm.local` with the type `SmbCluster` (`SMB3 cluster`), and each of the three nodes as a `Standalone SMB3 server`. <!-- ev: sofs-vbr -->

## Step 3: Put a VM on the share

Restore the backup to a host outside the cluster, with the VM's files on the share:

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-clu) | Sort CreationTime | Select -Last 1
$h = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path '\\vbr-sofs\vbr-vms\vbr-hv-sofs-lin01' -VMName vbr-hv-sofs-lin01 -PreserveVmID $false -PowerUp -NICsEnabled $false
```

The restore ended with `Success` in 3 minutes 15 seconds (15:23:10 to 15:26:25 UTC). It restored 8 files (45 GB), the 40 GB disk at 78 MB/s, and started the VM. <!-- ev: sofs-vm -->

A cluster node cannot be the VM's host here. The same restore to `poc-s2d-bm-spik`, as a clustered VM, failed in 25 seconds with `Unable to restore VM configuration Error: Access is denied` at `FileSystem.DirectoryCreate`. A test from that node as `NT AUTHORITY\SYSTEM` was also refused, although its computer account had full access to the share and the folder. From `POC-S2D-BM-REPL`, the same test created the folder. <!-- ev: sofs-vm -->

Microsoft does not support this loopback use: Hyper-V or SQL Server that store data on a Scale-Out File Server share must run on computers that are not members of the file server cluster ([Plan for Storage in Scale-Out File Server](https://learn.microsoft.com/en-us/previous-versions/windows/it-pro/windows-server-2012-R2-and-2012/jj134181(v=ws.11))). The only same-cluster exception is the Infrastructure Scale-Out File Server role of Windows Server 2019 and later, created with `-Infrastructure`, which this page does not use ([Scale-Out File Server overview](https://learn.microsoft.com/en-us/windows-server/failover-clustering/sofs-overview)).

## Step 4: Back up the VM through its own host

Create the job and turn off-host processing off, so the VM's host reads the disks:

```powershell
$vm = Find-VBRHvEntity -Server $h -Name vbr-hv-sofs-lin01
$j = Add-VBRHvBackupJob -Name vbr-hv-sofs -Entity $vm -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo)
$o = $j.GetOptions(); $o.HvSourceOptions.OffHostBackup = $false; Set-VBRJobOptions -Job $j -Options $o
Start-VBRJob -Job $j
```

The first run ended with `Success` in 2 minutes 38 seconds (15:27:12 to 15:29:50 UTC). The log shows `Using source proxy poc-s2d-bm-repl.poc-s2d-bm.local (onhost)`, a read of 13.5 GB at 162 MB/s, and `Primary bottleneck: Target`. <!-- ev: sofs-onhost -->

## Step 5: Add the off-host proxy

An off-host proxy must be a Windows server entry in VBR, as on [page 56](56-hyper-v-smb3-offhost.md). Add the second host as a Windows server, then give it the proxy role:

```powershell
$w = Add-VBRWinServer -Name 'POC-S2D-BM-DR01.poc-s2d-bm.local' -Credentials $cr
$p = Add-VBRHvProxy -Server $w -MaxTasks 2
```

Adding the server took 188 seconds, with the warning `Failed to discover available updates for POC-S2D-BM-DR01.poc-s2d-bm.local`. The proxy was added in 55 seconds with the type `HvOffhost`. <!-- ev: sofs-offhost -->

## Step 6: Back up the VM through the off-host proxy

Turn off-host processing on, stop the job from falling back to the host, pin the job to the proxy, and run an active full:

```powershell
$o = $j.GetOptions(); $o.HvSourceOptions.OffHostBackup = $true; $o.HvSourceOptions.FailoverToOnHostBackup = $false
Set-VBRJobOptions -Job $j -Options $o
Set-VBRJobProxy -Job $j -Proxy $p
Start-VBRJob -Job $j -FullBackup
```

The run ended with `Success` in 4 minutes 31 seconds (15:35:07 to 15:39:38 UTC). The VM checkpoint was still created on the VM's host, then every file line names the proxy, for example `Using backup proxy POC-S2D-BM-DR01.poc-s2d-bm.local for \\vbr-sofs\vbr-vms\vbr-hv-sofs-lin01\vbr-hv-lin01-os.vhdx`. It read the same 13.5 GB at 78 MB/s, with `Primary bottleneck: Source`. <!-- ev: sofs-offhost -->

The proxy is in another region (eu-es) and reads the share across the transit gateway. In this run the source read was busy 99% of the time; in the on-host run the repository was the limit. <!-- ev: sofs-offhost -->

## What was found

- **VBR registers a Scale-Out File Server role as an SMB3 cluster** with the cluster's existing credential record, and lists each node under it.
- **The cluster's own nodes could not write to the role's share,** so the VM ran on a host outside the cluster. Microsoft does not support Hyper-V hosts using a Scale-Out File Server of their own cluster, except through the Infrastructure role.
- **An off-host proxy read every VM file from the share,** with the checkpoint still taken on the VM's host.
- **The off-host proxy in another region took 1.7 times as long as the on-host read,** with the source read as its bottleneck.

## Limits of this test

- Only one VM, on a Linux guest with no network, was backed up, and only one run of each kind.
- The off-host proxy was in another region; a proxy in the same zone as the cluster was not tested.
- CPU and network load on the VM's host were not measured, only VBR's bottleneck figures.
- A node failure while a VM runs from the continuously available share was not tested.

## Next steps

- Clean up: delete the job `vbr-hv-sofs` and its backups, the VM `vbr-hv-sofs-lin01` on `POC-S2D-BM-REPL` and its folder on the share, the proxy and the Windows server entry `POC-S2D-BM-DR01.poc-s2d-bm.local`, the SMB3 cluster `vbr-sofs.poc-s2d-bm.local` in VBR, then the share `vbr-vms`, the folder `C:\ClusterStorage\S2D-CSV\Shares` and the role `vbr-sofs` on the cluster, and its computer object in Active Directory.
- Back to [page 56](56-hyper-v-smb3-offhost.md) for a VM on a standalone SMB 3 file server.

## Where these come from

- [Adding Microsoft SMB3 Servers](https://helpcenter.veeam.com/docs/vbr/userguide/smb.html)
- [Hyper-V Backup Proxy requirements](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_hv_proxy.html)
