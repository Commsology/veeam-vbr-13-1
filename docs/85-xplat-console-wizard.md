# Recover a vSphere backup on Hyper-V with the VBR wizard

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

The VBR console's Instant Recovery wizard started a vSphere VM backup on a Hyper-V host, and the VM then moved to production storage while it ran.

Time: 30 minutes, including a 10-minute wait for the helper appliance.

![Architecture diagram: on the VBR server vbr131-ga-srv-01 in my-vpc, the console wizard "Instant Recovery to Microsoft Hyper-V" starts the vSphere backup vbr-xplat-vi of vbr-xplat-lin01 on the Hyper-V host poc-s2d-bm-repl. The VM's temporary helper adapter on vSwitch-External, untagged, gets no IPv4 address; after a 10.5-minute wait the session logs "Failed to modify disks" and publishes the VM, which boots with heartbeat OK as a Gen 2 VM with SCSI disks and is migrated to production in 45 seconds while running. The Linux VSI vbr131-ga-rky-01 could not be added as a mount server because it lacks the packages libmsi1, samba-client and samba-common-tools.](../images/overview/xplat-console-wizard.drawio.svg)

Diagram: the console Instant Recovery across platforms and the helper appliance step. [Download the editable SVG](../images/overview/xplat-console-wizard.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Cross-platform Instant Recovery**: VBR starts a VM from a backup taken on one hypervisor, here vSphere, on a host of another, here Hyper-V, converting the disks as it mounts them.
- **Helper appliance**: a temporary Linux system VBR boots on the target host to change the restored disks for the new hypervisor. It needs a network path to the backup server.
- **System UUID**: the hardware identifier of the VM, which the wizard can keep or replace.
- **Mount server**: the server that mounts backups for restores, and runs vPower NFS when a VM is started on vSphere from a backup.

## Pass conditions

- The console wizard starts a vSphere backup on a Hyper-V host, and the VM boots.
- The VM is migrated to production storage.

## Before you begin

- The vSphere backup `vbr-xplat-vi` of `vbr-xplat-lin01` and the Hyper-V host `poc-s2d-bm-repl` from [page 63](63-hyper-v-xplat.md).

## Step 1: Choose the restore

In **Home > Backups > Disk**, select the backup `vbr-xplat-vi`. The **Entire VM** menu offers vSphere and cloud targets only, so a full restore to Hyper-V is not offered for a vSphere backup. <!-- ev: xw-menus -->

![Entire VM menu for the vSphere backup: VMware vSphere, Amazon EC2, Microsoft Azure, Google CE](../images/vbr-console/85-entire-vm-menu-vsphere-backup.png)

Click **Instant Recovery > Microsoft Hyper-V**.

![Instant Recovery menu: VMware vSphere and Microsoft Hyper-V](../images/vbr-console/85-instant-recovery-menu.png)

## Step 2: Go through the wizard

1. **Machines**: the wizard lists `vbr-xplat-lin01` with its latest restore point.
2. **Host**: select the VM, click **Host...** and choose `poc-s2d-bm-repl.poc-s2d-bm.local`. The list also shows the cluster, the SCVMM server and the DR host.
3. **Datastore**: the configuration goes to `D:\Hyper-V` and the two disks to `D:\Hyper-V\Virtual Hard Disks`, with **Allocate required disk space before migration** ticked.
4. **Network**: the source VM had no network adapter, so the target shows **Not connected** and the **Network...** link is disabled.
5. **Name**: **System UUID** shows **Preserve**.
6. **Helper Appliance**: the network is `vSwitch-External`, VLAN 0, with IPv4 and IPv6 obtained automatically.
7. **Reason**, then **Summary**: tick **Power on target VM after restoring** and click **Finish**.

<!-- ev: xw-wizard -->

![Host page: vbr-xplat-lin01 to poc-s2d-bm-repl, cluster resource No](../images/vbr-console/85-wizard-host.png)

![Datastore page: configuration files to D:\Hyper-V, disk0-flat.vmdk 40 GB and disk1-flat.vmdk 5 GB to D:\Hyper-V\Virtual Hard Disks](../images/vbr-console/85-wizard-datastore.png)

![Helper Appliance page: network vSwitch-External](../images/vbr-console/85-wizard-helper-appliance.png)

![Helper appliance network settings: production network vSwitch-External, VLAN ID 0, IPv4 and IPv6 obtained automatically](../images/vbr-console/85-wizard-helper-network.png)

## Step 3: Watch the helper appliance step

The session mounted the disks and changed the guest settings within 12 seconds, then waited at `Using the helper appliance to modify disks...`. <!-- ev: xw-helper -->

![Restore session: disks preallocated and mounted, modifying guest OS settings, using the helper appliance to modify disks, after about 3 minutes](../images/vbr-console/85-session-helper-appliance.png)

During the wait, the VM ran on the host with a temporary adapter on `vSwitch-External`, untagged, and had only an IPv6 link-local address, so it had no IPv4 path to the backup server. After 10.5 minutes the session logged `Failed to modify disks` as a warning, took a snapshot, started the VM and published it. <!-- ev: xw-helper -->

The VM booted anyway: a Generation 2 VM with SCSI disks, with the Hyper-V heartbeat `OK`. <!-- ev: xw-helper -->

## Step 4: Migrate the VM to production

The console showed no Instant Recovery node, and the running session offered only **Stop** and **Statistics**. Migrate it in PowerShell:

```powershell
Start-VBRHvInstantRecoveryMigration -InstantRecovery (Get-VBRInstantRecovery | ? VMName -eq vbr-xplat-lin01)
```

The migration took 45 seconds. The VM kept running, its disks became `disk0.vhdx` and `disk1.vhdx`, and its heartbeat stayed `OK`. The session ended with `Warning`, for the helper appliance step. <!-- ev: xw-migrate -->

## What was found

- **The console wizard runs a vSphere backup on Hyper-V**; the Entire VM menu does not offer Hyper-V for a vSphere backup.
- **The helper appliance got no IPv4 address on the default network**, and VBR waited about 10 minutes, logged `Failed to modify disks` and continued. Page 63 shows the same warning.
- **A Linux guest with Hyper-V drivers booted even though the disks were not changed.**
- **Migration to production ran with the VM running.**
- **A Linux server cannot be added without `libmsi1`, `samba-client` and `samba-common-tools`**, because VBR 13.1 installs a Guest Interaction Proxy on it, **and `ntfs-3g`** for the mount components. With all four installed (two from Rocky Linux, two from EPEL), the server was added in 80 seconds. <!-- ev: rky-packages -->

## Limits of this test

- The helper appliance was not given a working network (a VLAN with DHCP), so a successful disk change was not seen.
- vPower NFS on the Linux mount server could not be used. With a Windows VBR server, `Set-VBRBackupRepository` refused the Linux server as mount server for both the Windows repository and the hardened Linux repository (`Select a Windows mount server`). Setting it as the default Linux mount server did not change the NFS datastore that Instant Recovery used, which was still the VBR server's. <!-- ev: rky-vpower-nfs -->
- The wizard's network mapping was not used, because the source VM has no adapter.
- A Windows guest, which depends more on disk changes, was not tried.

## Next steps

- Clean up: stop and delete `vbr-xplat-lin01` on `poc-s2d-bm-repl`, with `disk0.vhdx` and `disk1.vhdx` in `D:\Hyper-V\Virtual Hard Disks`.
- Back to [page 63](63-hyper-v-xplat.md) for the PowerShell moves between Hyper-V and vSphere.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
