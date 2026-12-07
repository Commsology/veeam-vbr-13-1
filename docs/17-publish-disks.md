# Publish VM disks from a Veeam backup of a ROVS VM

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Mount the disks of a backed-up ROVS VM read-only on a Linux server with the Veeam console, read a file from the mounted disk, and stop publishing.

Time: 30 minutes.

![In the VPC, the backup server publishes the disks of a restore point of vbr-linux02 to the Linux server vbr131-ga-lnx-01 at 10.250.0.182. The disk vbr-linux02-root is mounted read-only, and the file root.txt holds the marker text.](../images/overview/17-publish-disks.drawio.svg)

Diagram: the restore point, the Linux server and the published disk. [Download the editable SVG](../images/overview/17-publish-disks.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Linux server `vbr131-ga-lnx-01` at `<linux-server-ip>`, which receives the disks (Steps 1 and 3).
2. The disk `vbr-linux02-root`, published and mounted read-only on the server (Steps 2 to 5).
3. The file `/var/lib/vbr-marker/root.txt`, which holds `vbr-marker vbr-linux02 root v1` (Step 5).

## What you will learn

- How to add a Linux server that can receive published disks.
- How to publish the disks of one restore point to that server.
- How to read the published disk and stop publishing.

## Terms used in this page

- **Publish disks**: a restore that mounts the disks of a restore point on a server in read-only mode, without copying them.
- **Target server**: the Linux server that receives the mounted disks.
- **Managed server**: a server added to the Veeam backup infrastructure.

## Pass conditions

- The restore session `Disk Publish` for `vbr-linux02` shows the disks mounted on the target server. The log also warned that the Btrfs root partition did not mount through Veeam, and a manual read-only mount (Step 5) opened it.
- `/var/lib/vbr-marker/root.txt` on the published root disk holds `vbr-marker vbr-linux02 root v1`.
- After **Stop Publishing**, no Veeam mount remains on the target server.

## Before you begin

- `<linux-server-ip>` stands for the address of the Linux server: the `VBR_LNX_IP` value in `state/vbr-lnx.env`, which `scripts/08-provision-linux-server.sh` writes.
- A restore point of `vbr-linux02` in job `vbr-eval-linux02` from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- A Linux server in the same VPC as the backup server, reachable on TCP 22 and ports 2500-3300 from the backup server. This guide uses `vbr131-ga-lnx-01`, created by `scripts/08-provision-linux-server.sh`.

## Step 1: Add the Linux server

Run the script that creates the server. It writes the server's address to `state/vbr-lnx.env`.

```bash
source .env
bash scripts/08-provision-linux-server.sh
```

Log in to the new server over SSH with the key you named in `.env`, and create a service user with `sudo` rights and a password. Replace `<password>` with a password of your choice.

```bash
sudo useradd -m veeamsvc
echo 'veeamsvc:<password>' | sudo chpasswd
echo 'veeamsvc ALL=(ALL) NOPASSWD:ALL' | sudo tee /etc/sudoers.d/veeamsvc
sudo chmod 440 /etc/sudoers.d/veeamsvc
```

Veeam did not accept the SSH key pair in either the OpenSSH or the PEM format; the password credential worked. Check that `ssh veeamsvc@<linux-server-ip>` accepts the password. If the server refuses it, password login is off on the image: set `PasswordAuthentication yes` in a file under `/etc/ssh/sshd_config.d/` and restart the `ssh` service.

On the backup server, in PowerShell, add the credential and the server to Veeam. `-ElevateToRoot` lets Veeam run as root through `sudo`.

```powershell
$cred = Add-VBRCredentials -User veeamsvc -Password '<password>' -Description 'Linux server service user'
Add-VBRLinux -Name '<linux-server-ip>' -Credentials $cred -ElevateToRoot
```

Run `Get-VBRServer -Type Linux`. The list shows `<linux-server-ip>` with the type `Linux`. <!-- ev: add-linux -->

## Step 2: Start the Publish Disks wizard

In the Veeam console, open **Home**, select **Backups > Disk**, expand `vbr-eval-linux02`, select `vbr-linux02` and click **Publish Disks** on the ribbon. Select the newest restore point and the disk `vbr-linux02-root`. <!-- ev: publish-launch -->

## Step 3: Choose the target server

On the **Target** page the **Target server** list had no entry for the managed Linux server. Select **Specify a different host**, enter `<linux-server-ip>`, choose the service credential and click **Continue**. Click **Yes** when Veeam shows the SSH key fingerprint. The list then shows `<linux-server-ip> (temporary added host)`. The list was empty even though Veeam already managed `<linux-server-ip>`. No Veeam page describes this behaviour. <!-- ev: publish-target -->

## Step 4: Finish the wizard

Enter a reason, click **Next** and check the **Summary** page. It lists the source VM, the target and the disk. Click **Finish**. <!-- ev: publish-finish -->

## Step 5: Check the mount

The **Restore session** log shows `Disks are mounted to <linux-server-ip>` under `/run/media/Veeam.Mount.FS/`. It also shows a warning that one device failed to mount. On the target server, run:

```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT
sudo mount | grep -i veeam
```

The FAT partition of the VM mounted. The Btrfs root partition did not mount read-write: the Ubuntu 22.04 kernel reported `unsupported optional features (0x8)`. The target server's kernel, not Veeam, refused the mount; whether a host with a newer kernel mounts it read-write through Veeam was not tried. A manual read-only mount succeeded:

```bash
sudo mkdir -p /mnt/pub && sudo mount -o ro /dev/loop4 /mnt/pub
sudo cat /mnt/pub/var/lib/vbr-marker/root.txt
```

The file holds `vbr-marker vbr-linux02 root v1`, the same text as in the original VM. <!-- ev: publish-read -->

## Step 6: Stop publishing

Unmount `/mnt/pub`. In the console select **Instant Recovery** in the **Home** tree, select the `Disk Publish` row, click **Stop Publishing** and click **Yes**. After the stop, `mount | grep -ci veeam` returns `0`, and `/run/media/Veeam.Mount.FS` is empty. <!-- ev: publish-stop -->

## Next steps

Continue with [Export VM disks](18-export-disks.md).

## Where these come from

- [Veeam PowerShell reference for `Add-VBRLinux`](https://helpcenter.veeam.com/docs/vbr/powershell/add-vbrlinux.html)
- [Publishing Disks](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_publish_disk.html)
