# Export VM disks from a Veeam backup of a ROVS VM

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Export a disk of a backed-up ROVS VM as VMDK, VHD and VHDX files on a Linux server with the Veeam console, then open each file and read a marker from it.

Time: 45 minutes.

![The Veeam server reads a restore point of vbr-linux02 in the job vbr-eval-linux02 and writes VMDK, VHD and VHDX disk files to three folders on a Linux server.](../images/overview/18-export-disks.drawio.svg)

Diagram: the restore point, the Export Disks wizard and the three disk files on the Linux server. [Download the editable SVG](../images/overview/18-export-disks.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The VMDK file in /home/veeamsvc/export-vmdk (Steps 2 to 4).
2. The VHD file in /home/veeamsvc/export-vhd (Step 5).
3. The VHDX file in /home/veeamsvc/export-vhdx (Step 5).

## What you will learn

- How to start the Export Disks wizard for a ROVS VM.
- How to pick the target server, folder and disk format.
- How to check that an exported file holds the VM's data.

## Terms used in this page

- **Export disks**: a restore that copies the disks of a restore point into virtual disk files in the VMDK, VHD or VHDX format.
- **VMDK**, **VHD**, **VHDX**: virtual disk file formats of VMware and Microsoft products.
- **Secure Restore**: a wizard page that scans the backup for malware before the restore.

## Pass conditions

- Three restore sessions of type `Disk Export` end with `Success`.
- Each exported file opens with `qemu-img` and shows a virtual size of 30 GiB.
- `/var/lib/vbr-marker/root.txt` in each file holds `vbr-marker vbr-linux02 root v1`.

## Before you begin

- `<linux-server-ip>` stands for the address of the Linux server: the `VBR_LNX_IP` value in `state/vbr-lnx.env`, which `scripts/08-provision-linux-server.sh` writes.
- The Linux server from [Publish VM disks](17-publish-disks.md), with three empty folders `/home/veeamsvc/export-vmdk`, `/home/veeamsvc/export-vhd` and `/home/veeamsvc/export-vhdx`. Create them on the server with `mkdir -p /home/veeamsvc/export-vmdk /home/veeamsvc/export-vhd /home/veeamsvc/export-vhdx`..
- A restore point of `vbr-linux02` in job `vbr-eval-linux02`.

## Step 1: Start the Export Disks wizard

In the Veeam console, open **Home**, select **Backups > Disk**, expand `vbr-eval-linux02`, select `vbr-linux02` and click **Export Disks** on the ribbon. Select the newest restore point and click **Next**, then click **Next** on the **Disks** page. <!-- ev: export-launch -->

## Step 2: Choose the target and format

On the **Target** page open the **Server** list. It lists `<linux-server-ip>`, the managed Linux server. Select it, enter `/home/veeamsvc/export-vmdk` in **Path to folder** and keep **VMDK**. The page offers VMDK, VHD and VHDX. VHDX has a **Disk type** list. <!-- ev: export-target -->

## Step 3: Finish the wizard

The **Secure Restore** page offers a Veeam Threat Hunter scan and a YARA rule scan. Leave both off and click **Next**. Enter a reason, click **Next**, check the **Summary** page and click **Finish**. The summary lists the machine, restore point, target host, target path, disk and format. <!-- ev: export-finish -->

## Step 4: Check the session and the file

The **Exporting disk** window shows `Success`. On the target server the folder holds two files for VMDK, a descriptor and a flat file of 30 GiB apparent size, and one file for VHD and for VHDX. Run `scripts/lib/check-exported-disk.sh` on the target server as root with the file name as argument. It loop-mounts the image read-only and prints the marker. <!-- ev: export-vmdk -->

## Step 5: Repeat for VHD and VHDX

Run the wizard twice more with the folders `/home/veeamsvc/export-vhd` and `/home/veeamsvc/export-vhdx` and the formats **VHD** and **VHDX**. Both sessions end with `Success`. `qemu-img info` reports the formats `vpc` and `vhdx`, each with a virtual size of 30 GiB, and the marker file reads `vbr-marker vbr-linux02 root v1` in both. <!-- ev: export-vhd -->

## Next steps

Remove the exported files when you no longer need them. Continue with the next test page.

## Where these come from

- [Exporting Disks](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_vm_disk_export.html)
