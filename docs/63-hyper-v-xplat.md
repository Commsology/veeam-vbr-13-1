# Restore VMs between Hyper-V and vSphere with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR moved a Linux VM from a Hyper-V backup to vSphere and back again, with Instant Recovery and migration; a full VM restore across platforms is refused.

Time: 90 minutes. Each Instant Recovery took 5 to 11 minutes and each migration about 5 minutes, plus the network rules for vPower NFS.

![Architecture diagram: three areas. my-hyperv-vpc with the Hyper-V host POC-S2D-BM-REPL holding the source vbr-hv-lin01 (Ubuntu 24.04, Gen 2) and the restored vbr-xplat-lin01-hv in V:\vbr-xplat. my-vpc with the VBR server vbr131-ga-srv-01 (10.251.0.4), its vPower NFS server with TCP and UDP 111, 1058 and 2049 opened from the ESXi subnets, and the repository vbr131-hv-repo with the Hyper-V backup vbr-hv-onhost and the vSphere backup vbr-xplat-vi. vCenter 10.134.54.3 with ESXi esx000 and the datastore workload_share_GK3Of holding vbr-xplat-lin01 in the folder vbr-xplat-restores and the pool vbr-xplat-pool. Arrow 1: Instant Recovery to vSphere over vPower NFS, then migration, converted and booted in 4.5 minutes, migrated in 5 minutes. Arrow 2: vSphere backup over NBD to the repository. Arrow 3: Instant Recovery to Hyper-V and migration, 11 minutes to boot, heartbeat OK. A red box says a full VM restore across platforms is refused in both directions.](../images/overview/hyper-v-xplat.drawio.svg)

Diagram: the round trip from Hyper-V to vSphere and back. [Download the editable SVG](../images/overview/hyper-v-xplat.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Instant Recovery**: VBR starts a VM straight from its backup file, which a VBR component presents to the hypervisor as storage, and the VM runs while its data is still in the repository.
- **vPower NFS**: the NFS server on the VBR server (the mount server) that presents a backup to an ESXi host as a datastore for Instant Recovery to vSphere.
- **Migration to production**: the step after Instant Recovery that copies the running VM's disks to permanent storage and switches the VM to them. On vSphere VBR runs it as a Quick Migration job.
- **Cross-platform restore**: restoring a backup of a VM from one hypervisor to another. VBR converts the disks and adjusts the guest so that it boots on the new hypervisor.

## Pass conditions

- A backup of a Hyper-V VM runs as a VM on vSphere and is moved to a vSphere datastore.
- A vSphere backup of that VM runs as a VM on Hyper-V and is moved to the host's storage.
- The page records which restore methods VBR accepts across platforms.

## Before you begin

- Replace these placeholders with your own values: `<vcenter-ip>` and `<vcenter-name>` are the address and name of the vCenter Server, `<esxi-host-name>` and `<esxi-ip-1>` to `<esxi-ip-3>` are the names and management addresses of its ESXi hosts, `<esxi-mgmt-subnet>` and `<esxi-storage-subnet>` are the subnets of the hosts' management and storage interfaces, and `<datastore-name>` is the datastore that holds the VMs.
- The VBR server with the Hyper-V host `POC-S2D-BM-REPL` from [page 53](53-hyper-v-hosts-and-first-backup.md) and the backup `vbr-hv-onhost` of `vbr-hv-lin01`.
- The vCenter `<vcenter-ip>` added to VBR, with the ESXi host `<esxi-host-name>` and the datastore `<datastore-name>`.
- A folder for the restored VM. This page creates `/IBMCloud/vm/vbr-xplat-restores` with `govc folder.create`.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open, and `govc` on the workstation.

## Step 1: Try a full VM restore to vSphere

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-onhost) | ? Name -eq 'vbr-hv-lin01' | Sort CreationTime | Select -Last 1
$esx = Get-VBRServer -Type ESXi -Name '<esxi-host-name>'
$ds = Find-VBRViDatastore -Server $esx -Name '<datastore-name>'
$fo = Find-VBRViFolder -Server (Get-VBRServer -Type VC) -Name 'vbr-xplat-restores'
Start-VBRRestoreVM -RestorePoint $rp -Server $esx -Datastore $ds -Folder $fo -VMName 'vbr-xplat-lin01'
```

`Start-VBRRestoreVM` refused the Hyper-V restore point at once with `Unknown restore point type`. The route from Hyper-V to vSphere is Instant Recovery followed by migration. <!-- ev: hv-xplat-full -->

## Step 2: Open vPower NFS from the ESXi hosts

Instant Recovery to vSphere mounts the backup on the ESXi host over NFS from the VBR server. The first attempt failed after 2 minutes with `Failed to add NFS datastore for NFS host '10.251.0.4'. Failed to mount NFS volume (10.251.0.4:/VeeamBackup_vbr131-ga-srv-0)`. <!-- ev: hv-xplat-nfs -->

The VBR server listens on TCP 111, 1058, 2049 and 6161, and its Windows firewall allows them (`Veeam vPower NFS Service (In)`). Its security group did not allow the ESXi hosts. Add TCP and UDP 111, 1058 and 2049 from the subnets of the ESXi management and storage vmkernel interfaces, here `<esxi-mgmt-subnet>` and `<esxi-storage-subnet>`:

```bash
for net in <esxi-mgmt-subnet> <esxi-storage-subnet>; do for proto in tcp udp; do for p in 111 1058 2049; do
  ibmcloud is sg-rulec vbr131-ga-srv-01-sg inbound $proto --port-min $p --port-max $p --remote $net
done; done; done
```

## Step 3: Run Instant Recovery to vSphere

```powershell
Start-VBRInstantRecovery -RestorePoint $rp -Server $esx -Datastore $ds -Folder $fo -VMName 'vbr-xplat-lin01' -PowerUp -Reason 'Hyper-V test: Instant Recovery of a Hyper-V VM backup to vSphere'
```

The session started at 14:30:07 UTC. The vPower NFS datastore mounted, VBR registered the VM, logged `Converting Linux VM` at 14:31:19 and `Conversion completed, first VM boot may take longer time than usual` at 14:34:37, and powered the VM on at 14:34:44: 4.5 minutes in all. `Get-VBRInstantRecovery` shows `SourcePlatform: EHyperV` and `TargetPlatform: EVmware`. <!-- ev: hv-xplat-ir-vi -->

In vCenter the VM ran on `esx000` with an LSI Logic SAS controller, and its console showed Ubuntu's boot messages. The VM has no network adapter connected, so the boot waits on `systemd-networkd-wait-online`. <!-- ev: hv-xplat-ir-vi -->

A later Instant Recovery to `esx000` failed with `NFC storage connection is unavailable` and `Failed to create NFC download stream`. The ESXi host still listed the vPower NFS datastore `VeeamBackup_vbr131-ga-srv-0 (1)` from an earlier session as mounted but not accessible. After that datastore was removed from the host with `esxcli storage nfs remove`, the same Instant Recovery returned in 4 minutes 33 seconds with `MountState: Mounted`, and VBR mounted the datastore again, this time accessible. <!-- ev: hv-xplat-nfc-stale -->

![Console of vbr-xplat-lin01 on ESXi: Ubuntu systemd boot messages](../images/vbr-console/63-hyper-v-xplat-vsphere-console.png)

![Instant VM Recovery session of vbr-hv-lin01 to esx000: vPower NFS datastore mounted, backup files published, VM registered and snapshot created](../images/vbr-console/63-hyper-v-xplat-ir-log.png)

## Step 4: Migrate the VM to the vSphere datastore

```powershell
$ir = Get-VBRInstantRecovery | ? VMName -eq 'vbr-xplat-lin01'
$pool = Find-VBRViResourcePool -Server (Get-VBRServer -Type VC) -Name 'vbr-xplat-pool'
Start-VBRViInstantRecoveryMigration -InstantRecovery $ir -Server $esx -ResourcePool $pool -Datastore $ds -Folder $fo
Stop-VBRInstantRecovery -InstantRecovery $ir
```

Without `-ResourcePool` the migration failed with `Try to manually set the "ResourcePool" parameter`, and `Find-VBRViResourcePool` does not list the cluster's root pool. This page creates the pool `vbr-xplat-pool` with `govc pool.create`. The Quick Migration job then ended with `Success` in 5 minutes (14:39:48 to 14:44:48 UTC), reading 3 GB of the 45 GB VM. `vbr-xplat-lin01` ran from `<datastore-name>`, and VBR left the Instant Recovery copy as `vbr-xplat-lin01_migrated`, suspended, until `Stop-VBRInstantRecovery` removed it in 45 seconds. <!-- ev: hv-xplat-mig-vi -->

![Quick Migration Job: vbr-xplat-lin01, duration 05:00, processed 45 GB, read 3 GB, Success](../images/vbr-console/63-hyper-v-xplat-quick-migration.png)

## Step 5: Back up the VM on vSphere

```powershell
$vm = Find-VBRViEntity -Server (Get-VBRServer -Type VC) -Name 'vbr-xplat-lin01' | ? Type -eq 'Vm'
$j = Add-VBRViBackupJob -Name vbr-xplat-vi -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm
Start-VBRJob -Job $j
```

The run ended with `Success` in 4.5 minutes (15:07:29 to 15:12:00 UTC), with the VMware Backup Proxy on the VBR server in `nbd` mode. <!-- ev: hv-xplat-vi-backup -->

## Step 6: Run Instant Recovery to Hyper-V

`Start-VBRHvRestoreVM` refused the vSphere restore point with `Platform EVmware is not supported.` Instant Recovery works:

```powershell
$rp2 = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-xplat-vi) | Sort CreationTime | Select -Last 1
$h = Get-VBRServer -Type HvServer | ? Id -eq '<ID of the directly added POC-S2D-BM-REPL entry>'
Start-VBRHvInstantRecovery -RestorePoint $rp2 -Server $h -Path 'V:\vbr-xplat' -VMName 'vbr-xplat-lin01-hv' -PreserveVmID $false -NICsEnabled $false -PowerUp $true -Reason 'Hyper-V test: Instant Recovery of a vSphere VM backup to Hyper-V'
```

After SCVMM was added on [page 62](62-hyper-v-scvmm.md), `Get-VBRServer -Name` returns two entries for this host, so the direct entry is picked by its ID. The command warned `Network "vSwitch-External" selected for appliance`. The session mounted the VHDX files at 15:13:36 UTC, logged the warning `Failed to modify disks` and `Guest OS settings were modified successfully`, and started the VM at 15:24:18: 11 minutes. The VM ran as a generation 2 VM with its two disks on SCSI and the heartbeat `OK`. <!-- ev: hv-xplat-ir-hv -->

## Step 7: Migrate the VM to the host's storage

```powershell
Start-VBRHvInstantRecoveryMigration -InstantRecovery (Get-VBRInstantRecovery | ? VMName -eq 'vbr-xplat-lin01-hv')
```

The session logged both disks restored and `Restore completed successfully` at 15:26:10 UTC, under 2 minutes, and ended with `Warning`, from the disk warning of Step 6. The VM then ran from `V:\vbr-xplat\disk0.vhdx` and `disk1.vhdx` with the heartbeat `OK`, and no Instant Recovery remained. <!-- ev: hv-xplat-mig-hv -->

![History, Restore, Instant Recovery: the sessions of vbr-hv-lin01 to vSphere, one Failed before the NFS rules and one Working](../images/vbr-console/63-hyper-v-xplat-ir-history.png)

## Step 8: Restore a vSphere Windows VM to a clustered node and live-migrate it

The same route worked for a Windows VM. A clone of the vSphere VM `win-2022`, `hv-mig-win01`, was backed up with the job `vbr-xplat-win`, which ended with `Success` (19:17 to 19:20 UTC). Instant Recovery to `poc-s2d-bm-spik`, with `-Path 'C:\ClusterStorage\S2D-CSV\hv-mig' -NICsEnabled $true -PowerUp $true -RegisterAsClusterResource`, mounted the disk and started the VM in about 3 minutes. The log had no `Failed to modify disks` warning. The VM ran as a generation 2 VM with the heartbeat `OkApplicationsUnknown`. <!-- ev: hv-xplat-win-ir -->

![History, Restore, Instant Recovery: two sessions of hv-mig-win01, both Success, above the earlier Linux sessions](../images/vbr-console/63-hv-mig-win01-ir-history.png)

![Restore session hv-mig-win01, Log tab: the disk on C:\ClusterStorage\S2D-CSV\hv-mig mounted, the VM started and published, then the migration restored the disk and finalized](../images/vbr-console/63-hv-mig-win01-ir-log.png)

The recovered VM had its network adapter on no virtual switch. `New-VBRHvInstantRecoveryNetworkMappingRule` takes a source network from `Get-VBRComputerNetworkInfo`, which describes Veeam Agent computers, and the help of `-NetworkMapping` says it applies to Agent computers. The adapter was connected to `vSwitch-External` with `Connect-VMNetworkAdapter`. <!-- ev: hv-xplat-win-ir -->

`Start-VBRHvInstantRecoveryMigration` then moved the disk to the cluster shared volume in 1 minute 39 seconds (19:34:15 to 19:35:54 UTC), and the log shows `VM has been registered in cluster successfully`. `IsClustered` was `True`. `Move-ClusterVirtualMachineRole -Node s2d-bm-n2 -MigrationType Live` took 9 seconds, with a blackout time of 1.3 seconds in the Hyper-V event 20415. <!-- ev: hv-xplat-win-live -->

Registering the VM by hand with `Add-ClusterVirtualMachineRole` failed with `Access is denied`, both over PowerShell remoting and in a task run as SYSTEM on the node. The `-RegisterAsClusterResource` switch of the restore command registered it. <!-- ev: hv-xplat-win-live -->

## What was found

- **VBR moves VMs between Hyper-V and vSphere only through Instant Recovery and migration.** A full VM restore is refused in both directions.
- **Instant Recovery to vSphere needs NFS from the ESXi hosts to the VBR server.** In this lab that is TCP and UDP 111, 1058 and 2049 in the VBR server's security group.
- **A stale vPower NFS datastore on an ESXi host makes the next Instant Recovery fail with an NFC error.** Removing the datastore from the host clears it.
- **The vSphere migration needs a resource pool that VBR can list.** The cluster's root pool is not offered, so a pool was created for the test.
- **The Linux VM booted on both hypervisors after conversion.** On Hyper-V the conversion logged `Failed to modify disks` and the session ended with `Warning`, yet the VM ran with a heartbeat.

## Limits of this test

- The Linux VM had no network. The Windows VM in Step 8 had its adapter connected by hand, because VBR offered no network mapping for it. A login in the guests was not tested.
- The VMware Tools that VBR suggests were not installed in the vSphere copy, so its guest state was read from the console only.
- The cause of `Failed to modify disks` was not looked into.

## Next steps

- Clean up: delete `vbr-xplat-lin01` and the pool `vbr-xplat-pool` and folder `vbr-xplat-restores` in vCenter, the VM `vbr-xplat-lin01-hv` and `V:\vbr-xplat` on the host, the job `vbr-xplat-vi` and its backup, and the 12 NFS rules on the VBR server's security group.
- Back to [page 62](62-hyper-v-scvmm.md) for SCVMM.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
