# Restore guest files from a Veeam backup of a ROVS VM

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Browse the file system of a backed-up ROVS Linux VM in the Veeam console, find one file and copy it to a Linux server without restoring the VM.

Time: 45 minutes.

![The Veeam server mounts the restore point of vbr-linux02 on a Linux mount server, the Backup Browser lists its volumes, and the file root.txt is copied to the folder /home/veeamsvc/flr on the same server.](../images/overview/19-restore-guest-files.drawio.svg)

Diagram: the restore point, the Linux mount server and the copied file. [Download the editable SVG](../images/overview/19-restore-guest-files.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Linux mount server, chosen in Step 2, that mounts the disks.
2. The copied file root.txt in the folder flr (Steps 5 and 6).

## What you will learn

- Why a Linux mount server is needed for a Linux guest.
- How to browse a restore point and search for a file.
- How to copy a file to a folder on a Linux server.

## Terms used in this page

- **File-level restore**: a restore of single files and folders from a restore point, without restoring the VM.
- **Mount server**: the server that mounts the disks of the restore point so that Veeam can read the file system.
- **Backup Browser**: the Veeam console window that lists the files of a restore point.

## Pass conditions

- The Backup Browser lists the volumes `efi` and `fedora` of `vbr-linux02`.
- The copy session shows `Restore completed` with 1 success and 0 errors.
- `/home/veeamsvc/flr/root.txt` on the Linux server holds `vbr-marker vbr-linux02 root v1`.

## Before you begin

- `<linux-server-ip>` stands for the address of the Linux server: the `VBR_LNX_IP` value in `state/vbr-lnx.env`, which `scripts/08-provision-linux-server.sh` writes.
- The Linux server from [Publish VM disks](17-publish-disks.md) with a kernel that mounts the guest file system. The guest root file system is Btrfs. A Linux 6.8 kernel mounted it; Linux 5.15 did not.
- An empty folder `/home/veeamsvc/flr` owned by the service user on the Linux server. Create it with `mkdir -p /home/veeamsvc/flr` as that user.

## Step 1: Start the File Level Restore wizard

In the Veeam console, open **Home**, select **Backups > Disk**, expand `vbr-eval-linux02`, select `vbr-linux02` and click **Restore Guest Files** on the ribbon. The **Restore point** page shows the VM, its size and the mount server. <!-- ev: flr-launch -->

## Step 2: Choose a Linux mount server

The mount server is `Automatic selection (original machine)`. With this setting, **Next** failed with `Failed to get VirtualMachine`. Click the mount server link and open the **Mount backup to** list. The list offers the original host, **Specify a different Linux host** and `<linux-server-ip>`. Select `<linux-server-ip>` and click **OK**. <!-- ev: flr-mount-server -->

## Step 3: Finish the wizard

Select the newest restore point, click **Next**, enter a reason, click **Next** and click **Finish**. The Backup Browser opens. <!-- ev: flr-finish -->

## Step 4: Check the mounted volumes

With a Linux 5.15 kernel on the mount server the Backup Browser listed only `efi` and showed `Unable to mount the file system on one or more volumes.` with `Invalid argument`. After the mount server ran Linux 6.8, the browser listed `efi` and `fedora`. The `fedora` volume shows the folders `boot`, `home`, `root` and `var`. <!-- ev: flr-volumes -->

## Step 5: Find and copy the file

Expand `fedora`, `var` and `lib`. The folder lists names, sizes, dates, permissions, owner and group. Type `root.txt` in the search box and press Enter. The result is `root.txt`, 31 bytes. Select the file, click **Copy to** on the **File** tab, keep the server `<linux-server-ip>`, enter `/home/veeamsvc/flr` and click **Restore**. The window shows `Restore completed`, `Success: 1` and `Errors: 0`. <!-- ev: flr-copy -->

## Step 6: Check the file on the server

On the Linux server, run:

```bash
sudo ls -la /home/veeamsvc/flr
sudo cat /home/veeamsvc/flr/root.txt
```

The file is 31 bytes, owned by `root`, dated as in the backup, and holds `vbr-marker vbr-linux02 root v1`. Close the Backup Browser to unmount the disks. <!-- ev: flr-check -->

## Next steps

Continue with the next test page.

## Where these come from

- [Performing File-Level Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_guest_flr.html)
