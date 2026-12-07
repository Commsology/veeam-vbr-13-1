# Restore Hyper-V VMs and files in Veeam Backup & Replication

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-26 -->

VBR restored Hyper-V VMs by Instant Recovery, entire VM restore and file restore. A restore to a new name removed the original VM until the VM ID was changed.

Time: 1 hour. The entire VM restore of a 50 GB VM takes about 4 to 5 minutes, and the other restores take less.

![Architecture diagram: the repository on the VBR server feeds three restore paths to the Hyper-V host POC-S2D-BM-REPL. Instant Recovery publishes disks that run VM vbr-hv-lin01-ir and then migrates them. An entire VM restore copies data to a new VM vbr-hv-win01-rst, and keeping the VM ID removes the original VM. A file restore mounts the backup on the VBR server and copies files out.](../images/overview/hyper-v-restores.drawio.svg)

Diagram: the three restore paths in this page. [Download the editable SVG](../images/overview/hyper-v-restores.drawio.svg). It opens in draw.io.

## What you will learn

- How to start an Instant Recovery of a Hyper-V VM and move its disks to production storage.
- How to restore single files from a Windows VM backup.
- How to restore an entire VM to a new name without losing the original VM.
- What to do when a restore has already removed the original VM.

## Terms used in this page

- **Restore point**: one backup of a VM at one time. The job `vbr-hv-onhost` made the restore points used here at 22:18:56 and 22:18:57 UTC.
- **Instant Recovery**: a restore that starts the VM straight from the backup file. VBR publishes the disks from the repository, so the VM runs before any data is copied.
- **Migration**: the step that copies the disks of an Instant Recovery VM from the repository to production storage while the VM keeps running.
- **File restore**: a restore that mounts the disks of a backup so that you can copy single files out of it. For a Windows VM the VBR server is the mount server.
- **Entire VM restore**: a restore that copies all disks and the VM configuration to a Hyper-V host and registers a VM.
- **VM ID**: the identifier that Hyper-V gives a VM. A restore keeps the VM ID of the backed-up VM by default.

## Pass conditions

- The Instant Recovery VM `vbr-hv-lin01-ir` runs with a heartbeat of `OK`, and the migration session ends with `Success`.
- Both marker files of `vbr-hv-win01` are readable in the file restore, and a copied file has the expected content.
- The entire VM restore with a new VM ID ends with `Success` and the original VM `vbr-hv-win01` stays registered.

## Before you begin

- The VBR server, the Hyper-V host and the job from [page 53](53-hyper-v-hosts-and-first-backup.md): the job `vbr-hv-onhost` has backed up `vbr-hv-win01` and `vbr-hv-lin01` to the repository `vbr131-hv-repo`, and the host `POC-S2D-BM-REPL` is a managed server.
- A volume on the host for the restored VMs. This page uses `V:\Hyper-V`.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open. In the commands, `$rp` is the restore point to restore and `$h` is the Hyper-V host object of `POC-S2D-BM-REPL`.
- Each VM has marker files: `vbr-hv-win01` has `D:\marker.txt` and `C:\vbr-marker\root.txt`, and their text contains `vbr-marker vbr-hv-win01`.

## Step 1: Start an Instant Recovery

The Instant Recovery of `vbr-hv-lin01` used the restore point of 22:18:56 UTC. The restored VM is named `vbr-hv-lin01-ir`, has its network adapters off so that it cannot clash with the original VM, and is powered on.

```powershell
Start-VBRHvInstantRecovery -RestorePoint $rp -Server $h -Path 'V:\Hyper-V\vbr-hv-lin01-ir' -VMName vbr-hv-lin01-ir -PowerUp:$true -NICsEnabled:$false -Reason 'Hyper-V test: Instant Recovery'
```

`-PowerUp` needs an explicit value. Plain `-PowerUp` fails with `Missing an argument for parameter 'PowerUp'`. <!-- ev: hv-ir -->

The call returned after 3 seconds. The session log shows the disks `vbr-hv-lin01-data1.vhdx` and `vbr-hv-lin01-os.vhdx` mounted from the repository, `VM was started successfully` at 23:01:50 UTC and `Waiting for user action` at 23:01:51 UTC. The VM ran with a heartbeat of `OK` 38 seconds after it started. <!-- ev: hv-ir -->

![Console of the recovered Linux VM, showing systemd units starting during boot](../images/vbr-console/54-instant-recovery-vm-console.png)

The image is the console of `vbr-hv-lin01-ir` while it booted from the published disks, read through the Hyper-V thumbnail interface. <!-- ev: hv-ir -->

## Step 2: Move the disks to production storage

Until you migrate, the VM reads its disks from the backup repository through VBR. The migration copies them to the path you gave in Step 1:

```powershell
Start-VBRHvInstantRecoveryMigration -InstantRecovery $ir
```

`$ir` is the Instant Recovery object that Step 1 created. The call returned at once. The VM stayed `Running` with a heartbeat of `OK`. The session ended with `Success` at 23:03:51 UTC, after `Restore finalized` at 23:03:49 UTC. The disks were then ordinary files on `V:`: the OS disk was 4932 MB and the data disk 420 MB. <!-- ev: hv-ir -->

In **History > Restore**, the Instant Recovery is listed with the session type `Instant VM Recovery`. Select it and click **Statistics** to read the log.

![Restore session log of vbr-hv-lin01-ir: disks preallocated and mounted, snapshot created, VM started and published](../images/vbr-console/54-hyper-v-instant-recovery-session.png)

## Step 3: Restore files from a Windows VM backup

A file restore of a Windows VM mounts the backup on a mount server. In this lab the mount server is the VBR server itself, `vbr131-ga-srv-01`, so no helper appliance is needed. The session log shows `Using vbr131-ga-srv-0 as mount server`. <!-- ev: hv-flr -->

```powershell
Start-VBRWindowsFileRestore -RestorePoint $rp
```

Here `$rp` is the restore point of `vbr-hv-win01`. The mount took 9 seconds. The result has a `MountPoint` property that holds only a folder name, here `vbr-hv-win01_b78fca07`, not a path. The disks of the VM are under `C:\VeeamFLR\<MountPoint>`, one folder for each volume. A first attempt that read `MountPoint` as a full path found nothing. <!-- ev: hv-flr -->

Read the volumes and the marker files from there. `Volume0` held `marker.txt` (the data disk), `Volume1` held the EFI folders, and `Volume2` held the Windows system disk. The files read:

```text
\Volume0\marker.txt:               vbr-marker vbr-hv-win01 data1 v1
\Volume2\vbr-marker\root.txt:      vbr-marker vbr-hv-win01 root v1
```

Copy a file out with an ordinary file copy, then unmount. The copy of `root.txt` to `E:\Restore\flr\root.txt` had the same text. `Stop-VBRWindowsFileRestore` unmounted the backup, and the whole file restore took 40 seconds. <!-- ev: hv-flr -->

![Restore session log of the file restore: mount server vbr131-ga-srv-0, interactive mode](../images/vbr-console/54-hyper-v-file-restore-session.png)

## Step 4: Restore an entire VM to a new name

This restore copies both disks of `vbr-hv-win01` to a new VM named `vbr-hv-win01-rst` on the same host. The first run did not set `-PreserveVmID`:

```powershell
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'V:\Hyper-V\vbr-hv-win01-rst' -VMName vbr-hv-win01-rst -PowerUp:$true -NICsEnabled:$false -Reason 'Hyper-V test: entire VM restore to a new location'
```

The restore ended with `Success` in 315 seconds (23:06:33 to 23:11:47 UTC). Its log has the line `Removing the original VM`, and the original `vbr-hv-win01` was no longer registered in Hyper-V. Its VHDX files stayed on disk. <!-- ev: hv-rst -->

![Log of the entire VM restore showing the line Removing the original VM](../images/vbr-console/54-hyper-v-restore-removing-original.png)

The cause is the VM ID. A restore keeps the VM ID of the backed-up VM by default. Restoring to a new name does not change the ID, so VBR removes the VM that has that ID. <!-- ev: hv-rst -->

## Step 5: Restore with a new VM ID

Set `-PreserveVmID` to `$false` so that the restored VM gets its own ID:

```powershell
Start-VBRHvRestoreVM -RestorePoint $rp -Server $h -Path 'V:\Hyper-V\vbr-hv-win01-rst' -VMName vbr-hv-win01-rst -PreserveVmID:$false -PowerUp:$true -NICsEnabled:$false -Reason 'Hyper-V test: entire VM restore to a new location, new VM ID'
```

The restore ended with `Success` in 241 seconds (23:14:25 to 23:18:25 UTC). The log has no `Removing the original VM` line. After it, the host listed four VMs: `vbr-hv-lin01`, `vbr-hv-lin01-ir`, `vbr-hv-win01` and `vbr-hv-win01-rst`, all `Running`. <!-- ev: hv-rst-id -->

## Step 6: Recover an original VM that a restore removed

After the first restore, the original `vbr-hv-win01` was registered again from its disks with `New-VM`. The VM started with a heartbeat of `OK`. Two things then differed from before: <!-- ev: hv-recover -->

- The data disk (disk 1, 10 GB) came up `Offline` in the guest, because the guest saw it as a new disk. Setting the disk online and giving it the letter `D:` again made `D:\marker.txt` readable, with the text `vbr-marker vbr-hv-win01 data1 v1`. <!-- ev: hv-recover -->
- The backup job `vbr-hv-onhost` tracks a VM by its ID, and the re-registered VM has a new ID, so the job had to be pointed at it. Remove the old object from the job with `Remove-VBRJobObject` and add the VM again with `Add-VBRHvJobObject`. <!-- ev: hv-recover -->

The test VM `vbr-hv-win01-rst` from the first restore was deleted before Step 5.

## Step 7: Read the restore history

In **History > Restore**, each restore is one row. The list shows the two entire VM restores for `vbr-hv-win01`, the two file restore sessions `FLR_[vbr-hv-win01]` (the first one read nothing, see Step 3), and the Instant Recovery of `vbr-hv-lin01-ir`, all with the status `Success`. <!-- ev: hv-rst -->

![History, Restore, listing the entire VM restores, the file restores and the Instant Recovery of vbr-hv-lin01-ir](../images/vbr-console/54-hyper-v-history-restore.png)

## What was found

- **Restoring to a new name on the same host removes the original VM unless you set `-PreserveVmID:$false`.** The restore still ends with `Success`. The only sign is the log line `Removing the original VM`.
- **A recovered VM gets a new disk identity.** The guest set the data disk offline, and the backup job lost track of the VM.
- **A Windows file restore needs no helper appliance when the VBR server is the mount server.** Mounting took 9 seconds.
- **Instant Recovery started a Linux VM 3 seconds after the call returned, and the migration ran with the VM up.**
- An entire VM restore of a 50 GB VM (15 GB used) took 241 to 315 seconds.

## Limits of this test

- File restore of a Linux VM was not run on this page. It needs a helper appliance or a Linux mount server with network access; [page 58](58-hyper-v-disk-zip-quick.md) mounts a Linux backup through a helper host and [page 66](66-hyper-v-guest-network.md) restores a file into a VM.
- The restored VMs had no network adapters connected, so no guest was checked over the network.
- Only VMs on the standalone host were restored, to the same host. A restore to another host is on [page 66](66-hyper-v-guest-network.md), and restores of the cluster's own VMs are on [page 77](77-hyper-v-cluster-node-drain.md).
- Instant Recovery with network mapping is on [page 78](78-hyper-v-instant-recovery-network.md).

## Next steps

- Clean up: delete the VMs `vbr-hv-lin01-ir` and `vbr-hv-win01-rst` in Hyper-V, with their folders under `V:\Hyper-V`, and delete `E:\Restore\flr` on the VBR server.
- Connect the VM network adapters of your own Hyper-V VMs, then try a Linux file restore ([page 58](58-hyper-v-disk-zip-quick.md)) and Instant Recovery with network mapping ([page 78](78-hyper-v-instant-recovery-network.md)).
- Back to [page 53](53-hyper-v-hosts-and-first-backup.md) for the connection of VBR to the lab.

## Where these come from

- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
- [Launch Hyper-V Restore Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vmfile_restore_launch_hv.html)
