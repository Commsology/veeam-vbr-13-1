# Import the Veeam Software Appliance to IBM Cloud VPC

<!-- evidence: executed where=my-resource-group date=2026-11-16 -->

IBM Cloud VPC refuses the Hyper-V disk of the Veeam Software Appliance because its virtual size is 256 GiB. This page imports the disk and records the error.

Time: 3 hours, most of it downloading, converting and uploading 16 to 25 GB files.

![The Veeam Hyper-V template is downloaded to a Linux server. The OS disk is converted to qcow2 and uploaded to a Cloud Object Storage bucket in eu-de. The import to a VPC custom image is refused.](../images/overview/41-appliance-as-vsi.drawio.svg)

Diagram: the path of the appliance disk from the Veeam download to the refused custom image import. [Download the editable SVG](../images/overview/41-appliance-as-vsi.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Linux server that downloads and converts the disk (Steps 1 to 3).
2. The COS bucket that holds the file (Step 5).
3. The custom image import, which IBM Cloud VPC refuses because the virtual size is 256 GiB (Step 6).

## What you will learn

- What the Veeam Software Appliance Hyper-V template contains and how large its disks are.
- Which limits an IBM Cloud VPC custom image has, and which one the appliance disk breaks.
- What error IBM Cloud returns and which obstacle stands in the way of shrinking the disk.

## Terms used in this page

- **Veeam Software Appliance**: a Linux-based Veeam Backup & Replication server that Veeam supplies as a preinstalled disk image instead of an installer.
- **Hyper-V template**: the Veeam download that holds the appliance as two `.vhdx` disk files, one for the system and one for the data.
- **VSI**: a virtual server instance, the IBM Cloud VPC name for a virtual machine.
- **Custom image**: a disk image that you import into IBM Cloud VPC and then use to start a VSI.
- **COS**: IBM Cloud Object Storage. VPC reads a custom image from a COS bucket.
- **Virtual size**: the size of the disk that the guest sees, not the size of the file. A `qcow2` or `vhdx` file stores only the blocks that were written.
- **qcow2**: the disk image format of QEMU. VPC accepts `qcow2` and `vhd` files.

## Pass conditions

- The page records the contents, sizes and partition layout of the two appliance disks.
- The OS disk is converted to `qcow2` and uploaded to a COS bucket in `eu-de`.
- The import into IBM Cloud VPC either creates an image or returns an error, and the page records which.
- Every object that the run created is deleted, and a command shows that none is left.

## Before you begin

- An IBM Cloud account with a resource group, a COS instance and an HMAC key for it, and the VPC CLI plug-in. The run used the resource group `my-resource-group` in `eu-de`.
- A Veeam account that can open the Veeam download page. The download file itself needs no login once you have its address.
- A Linux server in the same region with 100 GB of free disk, 4 CPUs and internet access. The run used Rocky Linux 9 with `qemu-img` 10.1.0.
- IBM Cloud VPC lists these requirements for a custom image ([Creating a Linux custom image](https://cloud.ibm.com/docs/vpc?topic=vpc-create-linux-custom-image)):

    - It contains a single file or volume.
    - It is in `qcow2` or `vhd` format.
    - It is cloud-init enabled.
    - Its size does not exceed 250 GB.

<!-- ev: ibm-image-reqs -->

## Step 1: Download the Hyper-V template

The Veeam download page offers the appliance as a bootable ISO, a VMware OVA and a Hyper-V VHDX. The Hyper-V VHDX already holds an installed system, so it needs no installation before conversion.

1. Log in to your Veeam account and open the Veeam Data Platform download page.
2. Select **Hyper-V VHDX** under **Veeam Software Appliance** and click **DOWNLOAD**.

![The Veeam download page with Hyper-V VHDX selected for the Veeam Software Appliance](../images/vbr-console/41-appliance-download-page.png)

The page shows version 13.1.2.57, size 15.5 GB and the SHA-256 value that starts `c46d` and ends `56fe`. The file is `VeeamSoftwareAppliance_13.1.2.57_20261023.zip` and holds 16,659,400,946 bytes. <!-- ev: appliance-download -->

3. Copy the address of the downloaded file from the browser's download list. The file is served from `download2.veeam.com`. A request for its header from a laptop that was not logged in returned `HTTP/2 200`, so the Linux server can download it with `curl`.

   ```
   curl -L -C - -o a.zip https://download2.veeam.com/VBR/v13/VeeamSoftwareAppliance_13.1.2.57_20261023.zip
   ```

4. Check the hash on the Linux server.

   ```
   sha256sum a.zip
   ```

   The output shows `c46dd123f31421a01568d41f1a90222e7b104da15a9ed507184156aa85f456fe`, the value that Veeam lists. <!-- ev: appliance-hash -->

## Step 2: Check the disks

1. Unpack the file and read the disk details.

   ```
   unzip a.zip
   qemu-img info "Virtual Hard Disks/os-disk.vhdx"
   qemu-img info "Virtual Hard Disks/data-disk.vhdx"
   ```

   The zip holds `os-disk.vhdx` (26,210,205,696 bytes) and `data-disk.vhdx` (541,065,216 bytes). Both disks report a virtual size of 256 GiB (274,877,906,944 bytes). The OS disk stores 24.4 GiB and the data disk stores 516 MiB. <!-- ev: appliance-disks -->

   Veeam states that the virtual machine must be Generation 2 because the disks use the UEFI/GPT layout ([Installing Veeam Software Appliance from Microsoft Hyper-V Template](https://helpcenter.veeam.com/docs/vbr/userguide/deployment_linux_hyperv.html)). <!-- ev: veeam-gen2 -->

## Step 3: Convert the OS disk to qcow2

IBM Cloud VPC accepts `qcow2` and `vhd`, not `vhdx`. Convert the OS disk.

```
qemu-img convert -f vhdx -O qcow2 "Virtual Hard Disks/os-disk.vhdx" os-disk.qcow2
qemu-img info os-disk.qcow2
```

The conversion finished within 20 minutes. The `qcow2` file holds 24,594,939,904 bytes (22.9 GiB) and has a virtual size of 256 GiB. <!-- ev: appliance-convert -->

IBM Cloud VPC imports one disk file per image. A second disk is not part of an image. The run converted and imported only the OS disk.

## Step 4: Read the partition layout

Read the partition table of the converted OS disk.

```
modprobe nbd max_part=16
qemu-nbd -r -c /dev/nbd0 os-disk.qcow2
sgdisk -p /dev/nbd0
lsblk -o NAME,SIZE,FSTYPE,TYPE /dev/nbd0
qemu-nbd -d /dev/nbd0
```

The OS disk holds five partitions: a 512 MiB EFI System Partition, a 1 GiB `xfs` partition, a 113.3 GiB LVM partition, a 4 GiB swap partition and a 137.2 GiB LVM partition. The last partition ends at sector 536,868,863 and the last usable sector is 536,870,878, so the partitions use the whole disk. The 137.2 GiB partition holds the volume group `dbvol` with no free space. In it, the volume `dbvol-veeamdata` is a 132.2 GiB `xfs` file system. <!-- ev: appliance-layout -->

## Step 5: Upload the file to COS

Create a bucket in the region where you will create the image, and upload the file. The run used the S3 API with an HMAC key and a multipart upload.

```
python3 up.py
```

The script created the bucket `vbr131-appliance-test-51870` in `eu-de` and uploaded `os-disk.qcow2`. The object holds 24,594,939,904 bytes, the same as the local file. <!-- ev: appliance-upload -->

## Step 6: Import the file as a custom image

Import the file with the generic cloud-init operating system name, because the appliance is not a stock operating system.

```
ibmcloud is image-create vbr131-appliance-test \
  --file cos://eu-de/vbr131-appliance-test-51870/os-disk.qcow2 \
  --os-name generic-operating-system-amd64 \
  --resource-group-name my-resource-group
```

IBM Cloud VPC rejected the request:

```
Error code: invalid_request
Error message: A parameter or field that was specified in the request is invalid. The file from Cloud Object Storage is greater than the maximum supported capacity.
Trace ID: bb7e2b75-6916-49bc-afb0-58a7cae41cc7
```

The response is not an authorization error. The virtual size of 256 GiB is larger than the 250 GB limit in the requirements. <!-- ev: appliance-import-fail -->

The run did not cut the disk down to the limit. The last partition ends at the last usable sector of the disk, and its volume `dbvol-veeamdata` is an `xfs` file system. Shrinking the virtual size with `qemu-img resize --shrink` would cut off the end of that partition. The `xfs_growfs` manual page says that `xfs_growfs` implements shrinking only for the last allocation group of an `xfs` file system, without removing it ([xfs_growfs(8)](https://man7.org/linux/man-pages/man8/xfs_growfs.8.html)). The run did not try to shrink the file system, the volume or the partition. <!-- ev: appliance-no-shrink -->

The run did not reach the start of a VSI. Whether the appliance starts, finds its disks and runs cloud-init in IBM Cloud VPC is not known.

## Step 7: Delete what the run created

1. Delete the object and the bucket.

   ```
   python3 cleanup.py
   ```

   The output shows `bucket gone: True`.

2. Check that no custom image exists.

   ```
   ibmcloud is images --visibility private | grep -ci appliance
   ```

   The output shows `0`.

3. Delete the downloaded and converted files from the Linux server. <!-- ev: appliance-cleanup -->

## Next steps

- [Install Veeam Backup & Replication on a Windows VSI](03-install-veeam-backup.md), the way this guide installs the backup server.
- [Deploy the plug-in](04-deploy-the-plug-in.md) to protect ROVS VMs from that server.

## Where these come from

- [Installing Veeam Software Appliance from Microsoft Hyper-V Template](https://helpcenter.veeam.com/docs/vbr/userguide/deployment_linux_hyperv.html)
- [Requirements](https://cloud.ibm.com/docs/vpc?topic=vpc-about-images)
- [xfs_growfs(8)](https://man7.org/linux/man-pages/man8/xfs_growfs.8.html)
