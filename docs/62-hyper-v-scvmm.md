# Add SCVMM to VBR and back up a Hyper-V VM through it

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR added an SCVMM 2025 server once it could be reached on HTTPS from SCVMM, listed its hosts a second time, and backed up a VM through it as a new chain.

Time: 30 minutes. Adding the SCVMM server took about 4 minutes and the backup 2 minutes.

![Architecture diagram: the VBR server vbr131-ga-srv-01 (10.251.0.4) in my-vpc, with its identity service on HTTPS 443 and a new security group rule for TCP 443 from 10.10.1.9. In my-hyperv-vpc, the SCVMM server POC-S2D-BM-VMM (10.10.1.9, VMM 2025). Blue arrow 1: VBR installs the Veeam Installer Service, the Veeam Data Mover, the Veeam PowerShell Management Service and .NET hosting 10.0.13 over ADMIN$ and port 6160. Red dashed arrow 2: the PowerShell service calls VBR on HTTPS 443. A grey box lists the Hyper-V servers in VBR after the add: POC-S2D-BM-REPL and S2D-BM-CLUSTER directly, and the same cluster and three hosts again under SCVMM with new IDs. The host POC-S2D-BM-REPL holds vbr-hv-lin01, which has one ID directly and another through SCVMM. Green arrow 3: the backup of vbr-hv-lin01 selected through SCVMM to vbr131-hv-repo, a new full chain in 1 minute 41 seconds.](../images/overview/hyper-v-scvmm.drawio.svg)

Diagram: what VBR installs on the SCVMM server, the call back to VBR, and the backup through SCVMM. [Download the editable SVG](../images/overview/hyper-v-scvmm.drawio.svg). It opens in draw.io.

## Terms used in this page

- **SCVMM**: System Center Virtual Machine Manager, Microsoft's management server for Hyper-V hosts and clusters.
- **Veeam PowerShell Management Service**: a Veeam service that VBR installs on the SCVMM server. It runs the SCVMM PowerShell commands for VBR and accepts calls only from a client that the VBR server's identity service has signed in.
- **Identity service**: the part of the VBR server that issues sign-in tokens. Other Veeam components fetch its settings from `https://<VBR server>/.well-known/openid-configuration` on port 443.
- **Backup chain**: a full restore point and the incrementals that depend on it. A job that selects a VM by another ID starts a new chain.

## Pass conditions

- VBR adds the SCVMM server, and lists the hosts and clusters that SCVMM manages.
- A job that selects a VM through the SCVMM server backs it up.
- The page records how the SCVMM entries relate to the hosts that VBR already manages directly.

## Before you begin

- The VBR server from [page 53](53-hyper-v-hosts-and-first-backup.md), with the Hyper-V host `POC-S2D-BM-REPL` and the cluster `S2D-BM-CLUSTER` already added directly.
- The SCVMM server `POC-S2D-BM-VMM` (10.10.1.9, written `<scvmm-server-ip>` in the commands) managing the cluster and the host. On it, `Get-SCVMHost` lists `s2d-bm-n2`, `poc-s2d-bm-spik` and `POC-S2D-BM-REPL`, all `OK`.
- The domain credentials `POC-S2D-BM\Administrator` in VBR.
- From the VBR server, the SCVMM server answers on TCP 8100, 5985, 445 and 135.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open.

## Step 1: Add the SCVMM server

```powershell
$c = Get-VBRCredentials | ? Description -eq 'poc-s2d-bm domain admin'
Add-VBRHvScvmm -Name 'poc-s2d-bm-vmm.poc-s2d-bm.local' -Credentials $c -Description 'Hyper-V test: SCVMM 2025 server POC-S2D-BM-VMM'
```

The command failed after 222 seconds with `Failed to save SCVMM: The request does not have valid authentication credentials.` The SCVMM entry was saved anyway, with no hosts under it. <!-- ev: hv-vmm-add -->

During those 222 seconds VBR installed its components on the SCVMM server over the `ADMIN$` share and port 6160: the Veeam Installer Service, the .NET hosting bundle 10.0.13, the Veeam Data Mover Service and the Veeam PowerShell Management Service. All three services were `Running` afterwards. These are changes to the SCVMM server itself. <!-- ev: hv-vmm-add -->

## Step 2: Find why authentication failed

The log of the new service on the SCVMM server, `C:\ProgramData\Veeam\Backup\Svc.PsInvokerService.log`, shows: <!-- ev: hv-vmm-auth -->

```text
Unable to retrieve document from: 'https://vbr131-ga-srv-0/.well-known/openid-configuration'.
Unable to retrieve document from: 'https://10.251.0.4/.well-known/openid-configuration'.
Failed to get open-id configuration: can't find any address of OIDC server
[PsScvmmGrpcServer] Authorization failed. ... DenyAnonymousAuthorizationRequirement: Requires an authenticated user.
```

The service must reach the VBR server on HTTPS 443 to check the caller's token. From the SCVMM server, ports 443, 9401, 9419, 9392 and 6172 on 10.251.0.4 did not answer. The VBR server's security group allowed only the data ports from 10.10.0.0/16 (2500-3300, 6160-6170, 10001-10006). <!-- ev: hv-vmm-auth -->

## Step 3: Open HTTPS from the SCVMM server and save again

Add one inbound rule to the VBR server's security group, then save the SCVMM entry again:

```bash
ibmcloud is sg-rulec vbr131-ga-srv-01-sg inbound tcp --port-min 443 --port-max 443 --remote <scvmm-server-ip>
```

```powershell
Set-VBRHvScvmm -Server (Get-VBRServer -Type Scvmm) -Credentials $c
```

The Windows firewall on the VBR server already allows 443 (`Veeam Reverse Proxy Service (In)`). After the rule, 443 answered from the SCVMM server, and `Set-VBRHvScvmm` finished in 62 seconds with no error. <!-- ev: hv-vmm-add -->

## Step 4: Read the Hyper-V servers in VBR

`Get-VBRServer` then lists the SCVMM server, and under it the cluster `S2D-BM-CLUSTER.poc-s2d-bm.local` with its nodes `s2d-bm-n2.poc-s2d-bm.local` and `poc-s2d-bm-spik.poc-s2d-bm.local`, and the host `POC-S2D-BM-REPL.poc-s2d-bm.local`. Each of these has a new ID. The entries that VBR already had for the same cluster and hosts stay, with their own IDs, so each host is listed twice. <!-- ev: hv-vmm-dup -->

![Backup Infrastructure, Microsoft Hyper-V: the standalone host poc-s2d-bm-repl, the SCVMM server poc-s2d-bm-vmm and the cluster S2D-BM-CLUSTER listed side by side](../images/vbr-console/62-hyper-v-scvmm-managed.png)

The same VM also has two IDs. `Find-VBRHvEntity` for `vbr-hv-lin01` returns `poc-s2d-bm-vmm.poc-s2d-bm.local\All Hosts\POC-S2D-BM-REPL.poc-s2d-bm.local\vbr-hv-lin01` through SCVMM, with an ID built from the SCVMM server and SCVMM's own VM ID, and `poc-s2d-bm-repl.poc-s2d-bm.local\vbr-hv-lin01` through the host, with an ID built from the host and the Hyper-V VM ID. <!-- ev: hv-vmm-dup -->

## Step 5: Back up a VM selected through SCVMM

```powershell
$e = Find-VBRHvEntity -Server (Get-VBRServer -Type Scvmm) -Name 'vbr-hv-lin01'
$j = Add-VBRHvBackupJob -Name vbr-hv-vmm -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $e -Description 'Hyper-V test: backup of vbr-hv-lin01 selected through the SCVMM server'
Start-VBRJob -Job $j
```

The run `vbr-hv-vmm (Full)` ended with `Success` in 1 minute 41 seconds (14:11:52 to 14:13:34 UTC). It used `POC-S2D-BM-REPL.poc-s2d-bm.local (onhost)` as the source proxy, the name of the host entry under SCVMM, and read 5.4 GB of the 45 GB VM. The same VM is already in the job `vbr-hv-onhost` through the direct host entry; the new job started its own full chain. <!-- ev: hv-vmm-backup -->

![vbr-hv-vmm (Full): vbr-hv-lin01, duration 01:41, read 5.4 GB, transferred 1.6 GB, Success](../images/vbr-console/62-hyper-v-scvmm-backup.png)

## Step 6: Run an incremental and restore from it

```powershell
Start-VBRJob -Job (Get-VBRJob -Name vbr-hv-vmm)
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-vmm) | sort CreationTime | select -Last 1
$h  = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-lin01-vmm' -VMName vbr-hv-lin01-vmm -PreserveVmID $false -PowerUp
```

The incremental, 3 days after the full, ended with `Warning`. The job processed the VM under its current name on the host, `vbr-hv-lin01-alt`, so it follows the VM, not its name. Both disks logged `Cannot use CBT: There is no change tracking data available associated with the specified change tracking identifier`, so VBR read 10 GB and wrote a 1,856 MB incremental. Why the change tracking data was gone is not known; the job `vbr-hv-onhost` backs up the same VM through the direct host entry. <!-- ev: hv-vmm-incr -->

The restore from that incremental ended with `Success` in 1 minute 42 seconds, from `vbr131-hv-repo`, and the VM ran with a new VM ID and the heartbeat `OK`. A restore from a backup made through SCVMM needs nothing extra. <!-- ev: hv-vmm-incr -->

## What was found

- **Adding SCVMM installs Veeam components on the SCVMM server**, including .NET 10 and a PowerShell service.
- **That service must reach the VBR server on HTTPS 443.** Without it the add fails with `The request does not have valid authentication credentials`, after the components are already installed.
- **Hosts that VBR already manages directly appear again under SCVMM, with new IDs.** A VM selected through SCVMM is a different object from the same VM selected through its host, so a job on it starts a new full chain.

- **An incremental through SCVMM could not use changed block tracking** 3 days after the full, and read 10 GB. A restore from it worked.

## Limits of this test

- Jobs that use the direct host entries were not moved to the SCVMM entries, and VBR's handling of two jobs on the same VM through both entries at the same time was not tested.
- Removing the direct host entries after adding SCVMM was not tested, because other test jobs use them.
- SCVMM features such as VM placement and SCVMM tags in job selection were not tested.

## Next steps

- Clean up: delete the job `vbr-hv-vmm` and its backup, the VM `vbr-hv-lin01-vmm` and its folder on `poc-s2d-bm-repl`, remove the SCVMM server from VBR, uninstall the three Veeam services and the .NET hosting bundle from `POC-S2D-BM-VMM`, and delete the security group rule for TCP 443 from 10.10.1.9.
- Back to [page 61](61-hyper-v-surebackup.md) for SureBackup.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Adding Microsoft Hyper-V Servers](https://helpcenter.veeam.com/docs/vbr/userguide/add_hyperv_server.html)
