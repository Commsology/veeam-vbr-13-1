# Connect Veeam to Hyper-V hosts and run a first backup

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-26 -->

VBR on a VPC VSI connected to a Hyper-V cluster and a standalone host over a transit gateway, then backed up two Hyper-V VMs with the host as proxy.

Time: 30 minutes if the network path and DNS already work. Plan more if they do not: both failed on the first attempt.

![Architecture diagram: a VBR server VSI in one VPC reaches a Hyper-V failover cluster, a standalone replica host and a domain controller in a second VPC through a transit gateway. The replica host sends backup data to a repository on the VBR server.](../images/overview/hyper-v-lab.drawio.svg)

Diagram: the Hyper-V lab and its path to VBR. [Download the editable SVG](../images/overview/hyper-v-lab.drawio.svg). It opens in draw.io.

## What you will learn

- What VBR needs in DNS and in the network before it can add a Hyper-V cluster across a transit gateway.
- How to add a Hyper-V cluster and a standalone Hyper-V host to VBR.
- How to back up two Hyper-V VMs, and which proxy does the work.
- The two errors that stopped the first attempts, and what fixed each.

## Terms used in this page

- **Failover cluster**: a group of Windows servers (nodes) that run VMs as one unit. This lab has two nodes, with the name `S2D-BM-CLUSTER`.
- **Storage Spaces Direct (S2D)**: Windows storage that pools the local disks of the cluster nodes. The cluster shares it as cluster shared volumes (CSVs), such as `C:\ClusterStorage\S2D-CSV`.
- **Standalone host**: a Hyper-V server that is not in a cluster. Here it is `POC-S2D-BM-REPL`.
- **On-host proxy**: the backup proxy role that runs on the Hyper-V host that owns the VM. The session log shows it as `(onhost)`.
- **NRPT**: the Name Resolution Policy Table, a Windows setting that sends DNS lookups for a named domain to a chosen DNS server.
- **Transit gateway**: an IBM Cloud service that routes traffic between VPCs. This lab uses one named `tgw-de`.
- **Crash consistent**: a backup of a VM taken without asking the guest to flush its data first. The log reports it as `mode: Crash consistent`.

## Pass conditions

- VBR lists the cluster `S2D-BM-CLUSTER` with its two nodes, and the standalone host `POC-S2D-BM-REPL`.
- A repository `vbr131-hv-repo` exists on the VBR server.
- A job with two Hyper-V VMs ends with `Success` for both.
- The session log names the Hyper-V host as the source proxy.

## Before you begin

- A VBR server. This page uses `vbr131-ga-srv-01` at `10.251.0.4` in VPC `my-vpc` (`10.251.0.0/24`, eu-de-3), Windows Server 2022, build 13.1.2.57, with the evaluation licence.
- A Hyper-V lab in an Active Directory domain. This page uses the domain `poc-s2d-bm.local`, with the DNS server at `10.10.1.6`, in VPC `my-hyperv-vpc`. Another team owns the lab.
- Both VPCs attached to one transit gateway. Here it is `tgw-de`.
- The domain administrator credential for the lab.
- Two Hyper-V VMs to back up. This page uses `vbr-hv-win01` and `vbr-hv-lin01` on `POC-S2D-BM-REPL`, created by `scripts/10-deploy-hv-test-vms.sh` and checked by `scripts/10-check-hv-vms.sh`. Their network adapters are not connected, because guest networking in the lab is not ready. A backup reads the VM disks through the host, so it does not need the guest network.
- To run the WinRM helpers of the scripts download from a laptop whose VPN does not reach `10.251.0.0/24`, use the VBR server's floating IP: `export VBR_WINRM_HOST=<vbr-server-floating-ip>`.

## Step 1: Make the lab names resolve on the VBR server

VBR looks up each cluster node by its short name. Three settings on the VBR server make the lab names resolve. The first is a `hosts` entry for each lookup that must not depend on the lab DNS, such as the vCenter. The second sends every lookup for the lab domain to the lab DNS server. The third adds the domain to the DNS suffix search list, so that a short name such as `poc-s2d-bm-spik` becomes `poc-s2d-bm-spik.poc-s2d-bm.local`.

Read the result on the VBR server:

```powershell
Get-DnsClientNrptRule | Select-Object Namespace, NameServers
(Get-DnsClientGlobalSetting).SuffixSearchList
Get-Content C:\Windows\System32\drivers\etc\hosts | Select-String -NotMatch '^#'
```

The NRPT rule has the namespaces `.poc-s2d-bm.local` and `poc-s2d-bm.local` and the name server `10.10.1.6`. The search list is `poc-s2d-bm.local`. The `hosts` file maps `10.134.54.3` to `vcsrvnfs-vc.vmwnfs.ibmcloud.priv` and three ESXi hosts to their `vmwnfs.ibmcloud.priv` names. <!-- ev: hv01-dns -->

Without the suffix, adding the cluster failed with `Failed to resolve host name or IP address poc-s2d-bm-spik`. <!-- ev: hv01-dns -->

## Step 2: Open the network path to the cluster IPs

VBR connects to the cluster name first. The cluster has one IP address per node subnet, `10.10.1.50` and `10.10.2.50`. The cluster IPs were not reachable through `tgw-de`. The first attempt to add the cluster failed with:

```text
Failed to connect to cluster ... The RPC server is unavailable
```

The lab owner made two changes in the `my-hyperv-vpc` VPC. They allowed IP spoofing on the node network interfaces, so that a node may answer for the cluster IP. They also added a `/32` route for each cluster IP to its node, in the VPC default routing table and in a transit gateway ingress routing table. <!-- ev: hv02-network -->

On the VBR side, the VBR security group allows TCP 2500-3300, 6160-6170 and 10001-10006 inbound from `10.10.0.0/16`. These are the ports that Veeam's data movers and services use. <!-- ev: hv02-network -->

## Step 3: Add the cluster and the standalone host

In PowerShell 7 on the VBR server, with the module loaded and a connection to the server open:

```powershell
Import-Module Veeam.Backup.PowerShell
Add-VBRHvCluster -Name S2D-BM-CLUSTER.poc-s2d-bm.local -Credentials $domainAdmin
Add-VBRHvHost -Name poc-s2d-bm-repl.poc-s2d-bm.local -Credentials $domainAdmin
```

`$domainAdmin` is a stored VBR credential for the domain administrator. Both commands succeeded. The standalone host was added by its full name. <!-- ev: hv03-add -->

In the console, open **Backup Infrastructure > Managed Servers > Microsoft Hyper-V**. The list shows the cluster, type `Microsoft Hyper-V cluster`, and the host, type `Microsoft Hyper-V server`.

![Managed Servers, Microsoft Hyper-V, listing the standalone host poc-s2d-bm-repl and the cluster S2D-BM-CLUSTER](../images/vbr-console/53-hyper-v-managed-servers.png)

The nodes of the cluster are in **Inventory**. Expand **Microsoft Hyper-V > Hyper-V Clusters > S2D-BM-CLUSTER** to see `poc-s2d-bm-spik` and `s2d-bm-n2`, and **Standalone Hosts** for `poc-s2d-bm-repl`. The cluster's four existing VMs are listed on the right. This page does not back them up. <!-- ev: hv03-add -->

![Inventory tree with the cluster S2D-BM-CLUSTER, its two nodes and the standalone host](../images/vbr-console/53-hyper-v-cluster-nodes.png)

## Step 4: Check the repository

The repository `vbr131-hv-repo` is a Windows repository on the VBR server, at `E:\Backups\hv`. In **Backup Infrastructure > Backup Repositories** it is listed beside the default repository and `vbr131-v2v-b8-repo`. <!-- ev: hv04-repo -->

![Backup Repositories listing vbr131-hv-repo on vbr131-ga-srv-01](../images/vbr-console/53-hyper-v-repository.png)

## Step 5: Create the job and run it

The job `vbr-hv-onhost` is a Hyper-V backup job for both VMs, with `vbr131-hv-repo` as its repository and guest processing off. The cmdlet that creates it is `Add-VBRHvBackupJob -Entity <VMs> -Name vbr-hv-onhost -BackupRepository <repository>`. In **Home > Jobs** the job is listed with type `Hyper-V Backup` and 2 objects. <!-- ev: hv05-job -->

![Home, Jobs, with vbr-hv-onhost selected and its last run summary below](../images/vbr-console/53-hyper-v-job-in-jobs-list.png)

The first run was a full backup. It started at 22:18:16 UTC and ended with `Success` at 22:23:03 UTC (the console shows its own time zone, UTC-6, so 4:18 PM). <!-- ev: hv06-backup -->

## Step 6: Read the session

Select the job and click **Statistics**. The summary shows a duration of 04:47, 23.1 GB processed, 19.9 GB read and 10.4 GB transferred, with the bottleneck `Target`. Both VMs show `Success`. <!-- ev: hv06-backup -->

![Job statistics: both VMs successful, 90 MB/s, bottleneck Target](../images/vbr-console/53-hyper-v-job-session-summary.png)

Select `vbr-hv-win01` to see its log. These lines matter: <!-- ev: hv06-backup -->

```text
VM size: 50 GB (15.3 GB used)
Creating VM recovery checkpoint (mode: Crash consistent)
Using source proxy poc-s2d-bm-repl.poc-s2d-bm.local (onhost)
```

![Log of vbr-hv-win01 showing the crash consistent checkpoint and the on-host source proxy](../images/vbr-console/53-hyper-v-job-session-proxy.png)

The same lines appear for `vbr-hv-lin01`, with a VM size of 45 GB (5.2 GB used). Veeam read 5.2 GB from `vbr-hv-lin01` and 14.7 GB from `vbr-hv-win01`. The log of `vbr-hv-win01` also shows `Swap file blocks skipped: 255 MB` and `Deleted file blocks skipped: 327 MB`. The load line reads `Source 3% > Proxy 2% > Network 2% > Target 98%`, and the log lists inline malware detection as on.

## What was found

- **Adding a cluster over a transit gateway needs a route for each cluster IP.** The error was `The RPC server is unavailable`. The cause was that the cluster IPs were not reachable through `tgw-de`. IP spoofing on the node interfaces and a `/32` route per cluster IP, in two routing tables, fixed it.
- **VBR needs the lab's DNS suffix.** The error was `Failed to resolve host name or IP address poc-s2d-bm-spik`. VBR looked up the node by its short name. Adding `poc-s2d-bm.local` to the DNS suffix search list fixed it. The NRPT rule alone did not.
- The Hyper-V host ran the proxy role, so backup data went from the host to the repository on the VBR server across the transit gateway, without a separate proxy VM.
- The repository side limited the speed: `Target` was the primary bottleneck for both VMs.

## Limits of this test

- Guest processing and application-aware processing were off.
- No restore from these backups was run.
- Only VMs on the standalone host were backed up. The cluster VMs, CSV backups and a failover during a backup were not tried.
- The file server `POC-S2D-BM-FS` (SMB share) and SCVMM `POC-S2D-BM-VMM` exist in the lab and were not added to VBR.

## Next steps

- Clean up: delete the job `vbr-hv-onhost` and its backup files in `E:\Backups\hv` to free space on the 300 GB volume.
- Connect the VM network adapters when the lab's guest networking is ready, then try guest processing.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Adding Microsoft Hyper-V Servers](https://helpcenter.veeam.com/docs/vbr/userguide/add_hyperv_server.html)
- [Hyper-V Backup Proxy requirements](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_hv_proxy.html)
