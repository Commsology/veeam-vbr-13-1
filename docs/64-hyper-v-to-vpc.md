# Move a Hyper-V VM backup to an IBM Cloud VPC server

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR exported a Hyper-V VM's disk from backup; it became a VPC custom image and a VSI that booted and answered SSH once a DHCP network file was added.

Time: 75 minutes. The export takes under a minute, the qcow2 conversion 6 minutes, the upload 15 seconds, the image import 4 minutes and the network fix 15 minutes.

![Architecture diagram: in my-hyperv-vpc, the Hyper-V host POC-S2D-BM-REPL holds V:\vbr-to-vpc, where VBR exported the OS disk of vbr-hv-lin01 as a 4.9 GB VHDX in 48 seconds and qemu-img converted it to a 1.34 GB qcow2 in 6 minutes. A grey box says the disk is GPT with an EFI system partition and a Linux root and no BIOS boot partition, so it boots only in UEFI. In my-vpc, eu-de-3, the VBR server vbr131-ga-srv-01 runs Start-VBRRestoreVirtualDisks; the qcow2 is uploaded with curl and AWS signature version 4 over the direct endpoint to an Object Storage bucket in 15 seconds, imported as the custom image vbr131-hv-lin01-img (ubuntu-24-04-amd64, 40 GB minimum) in 4 minutes, and a dashed red arrow goes to the VSI vbr131-hv-restored-01 on bx3d-2x10 with secure boot, which boots to a login prompt with no network because the guest has no netplan file. A green arrow labelled snapshot, fix, boot goes to the VSI vbr131-hv-restored-02, booted from a copy of that boot volume with a netplan DHCP file and console=ttyS0 added offline; it has IP 10.251.0.8 and accepts an SSH login as veeam.](../images/overview/hyper-v-to-vpc.drawio.svg)

Diagram: the path from the Hyper-V backup to a VPC virtual server, and the network fix that made the guest reachable. [Download the editable SVG](../images/overview/hyper-v-to-vpc.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Virtual disk restore**: VBR writes a VM's disk from a restore point as a file on a Windows server, without restoring the VM. See [page 58](58-hyper-v-disk-zip-quick.md).
- **qcow2**: a disk image format of QEMU, one of the two formats VPC accepts for custom images. The other is VHD.
- **Custom image**: an image you import into VPC from Object Storage to create virtual server instances (VSIs) from.
- **UEFI and BIOS boot**: a disk partitioned with GPT and only an EFI system partition starts only from UEFI firmware. Starting from BIOS firmware also needs a BIOS boot partition.
- **Hyper-V generation 2 VM**: a Hyper-V VM that starts from UEFI firmware. `vbr-hv-lin01` is one.
- **netplan**: the Ubuntu tool that reads YAML files in `/etc/netplan` and configures the network interfaces at boot. With no file, no interface gets an address.

## Pass conditions

- A disk exported from a Hyper-V VM backup becomes a VPC custom image, and a VSI is created from it.
- The VSI's guest boots and answers on the network.

## Before you begin

- The VBR server and the backup `vbr-hv-onhost` of `vbr-hv-lin01` from [page 53](53-hyper-v-hosts-and-first-backup.md), and the Windows entry of `POC-S2D-BM-REPL` from [page 56](56-hyper-v-smb3-offhost.md).
- An Object Storage bucket in `eu-de` with HMAC keys, and the IAM authorization that lets the VPC image service read from Object Storage. This account has it (`is` `image` to `cloud-object-storage`, Reader and Writer).
- `qemu-img` for Windows and `curl` 7.75 or later, which has `--aws-sigv4`. Both the VBR server and the Hyper-V host had curl 8.21.

## Step 1: Export the OS disk

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-onhost) | ? Name -eq 'vbr-hv-lin01' | Sort CreationTime | Select -Last 1
$disk = Get-VBRFilesInRestorePoint -RestorePoint $rp | ? FileName -match 'os\.vhdx$'
Start-VBRRestoreVirtualDisks -RestorePoint $rp -Server (Get-VBRServer -Type Windows -Name 'poc-s2d-bm-repl.poc-s2d-bm.local') -Path 'V:\vbr-to-vpc' -Files $disk -RestoreDiskType Vhdx -StorageFormat Dynamic -Reason 'Hyper-V test: export the OS disk of vbr-hv-lin01 for an IBM Cloud VPC custom image'
```

The VBR server itself is refused as the target (`Unable to export computer disks to the specified server`). To the Hyper-V host the export ended with `Success` in 48 seconds: a 40 GB dynamic VHDX that takes 4.9 GB. <!-- ev: hv-vpc-export -->

## Step 2: Convert the disk to qcow2

Run on the Hyper-V host, where the file is. `qemu-img` and its DLLs were copied there from the VBR server.

```powershell
C:\Tools\qemu\qemu-img.exe convert -p -c -O qcow2 V:\vbr-to-vpc\vbr-hv-lin01_Disk_vbr-hv-lin01-os.vhdx V:\vbr-to-vpc\vbr-hv-lin01-os.qcow2
```

The conversion took 6 minutes. The compressed qcow2 is 1.34 GB, with a virtual size of 40 GB. <!-- ev: hv-vpc-convert -->

## Step 3: Upload the qcow2 to Object Storage

```powershell
curl.exe --aws-sigv4 "aws:amz:eu-de:s3" --user "<HMAC access key>:<HMAC secret key>" -T V:\vbr-to-vpc\vbr-hv-lin01-os.qcow2 "https://s3.direct.eu-de.cloud-object-storage.appdomain.cloud/<bucket>/vbr-hv-lin01-os.qcow2"
```

The upload returned HTTP `200` after 15 seconds. A single PUT carries up to 5 GB, which the compressed image fits. <!-- ev: hv-vpc-convert -->

## Step 4: Import the custom image

```bash
ibmcloud is image-create vbr131-hv-lin01-img --file cos://eu-de/<bucket>/vbr-hv-lin01-os.qcow2 --os-name ubuntu-24-04-amd64 --resource-group-name my-resource-group
```

The image was `available` 4 minutes later, with a minimum provisioned size of 40 GB. <!-- ev: hv-vpc-image -->

## Step 5: Create a VSI and check the guest

```bash
ibmcloud is instance-create vbr131-hv-restored-01 <VPC> eu-de-3 bx3d-2x10 <subnet> --image vbr131-hv-lin01-img --enable-secure-boot true --keys <key> --security-group-ids <security group>
```

The VSI was `running` within a minute, but for 15 minutes TCP 22 did not answer from the VBR server in the same subnet, and the serial console printed nothing. A VSI on `bx2-2x8` without secure boot gave the same result. The VNC console showed the guest at a login prompt, so the guest booted and only its network was missing. <!-- ev: hv-vpc-vsi -->

The guest has no network configuration. The Ubuntu installer wrote an empty `ethernets: {}` network section in `/etc/cloud/cloud.cfg.d/90-installer-network.cfg`, left `/etc/netplan` empty, set the cloud-init data source to `None` and created `/etc/cloud/cloud-init.disabled`. In VPC the virtio network card appears as `enp7s0`, but no netplan file names it, so `systemd-networkd-wait-online` timed out after 2 minutes and no address was requested. Cloud-init is off, so the VSI's metadata cannot supply a network configuration either. <!-- ev: hv-vpc-cause -->

## Step 6: Add a network file to the boot volume and boot it

Take a snapshot of the VSI's boot volume, create a volume from the snapshot, and attach it to any Linux VSI in the same zone:

```bash
ibmcloud is snapshot-create --name vbr131-hv-restored-boot-snap --volume <boot volume of vbr131-hv-restored-01>
ibmcloud is volume-create vbr131-hv-restored-inspect general-purpose eu-de-3 --snapshot <snapshot>
ibmcloud is instance-volume-attachment-add inspect <Linux helper VSI> <volume> --auto-delete false
```

On the Linux VSI, mount the root partition and write a netplan file that gives every `en*` interface an address from DHCP. Add `console=ttyS0` to the kernel command line so that boot messages reach the serial console:

```bash
sudo mount /dev/vdd2 /mnt/r
sudo tee /mnt/r/etc/netplan/50-vpc-dhcp.yaml <<'EOF'
network:
  version: 2
  ethernets:
    all-en:
      match: {name: "en*"}
      dhcp4: true
EOF
sudo chmod 600 /mnt/r/etc/netplan/50-vpc-dhcp.yaml
sudo sed -i 's/^GRUB_CMDLINE_LINUX=""/GRUB_CMDLINE_LINUX="console=tty0 console=ttyS0,115200n8"/' /mnt/r/etc/default/grub
for d in dev proc sys; do sudo mount --bind /$d /mnt/r/$d; done
sudo chroot /mnt/r update-grub
for d in sys proc dev; do sudo umount /mnt/r/$d; done; sudo umount /mnt/r
```

Detach the volume and create a VSI that boots from it:

```bash
ibmcloud is instance-volume-attachment-detach <Linux helper VSI> <attachment> -f
ibmcloud is instance-create vbr131-hv-restored-02 <VPC> eu-de-3 bx3d-2x10 <subnet> --enable-secure-boot true --security-group-ids <security group> --boot-volume '{"name":"vbr131-hv-restored-inspect","volume":{"id":"<volume>"},"delete_volume_on_instance_delete":true}'
```

A snapshot of the fixed volume is refused while the volume is not attached to a running VSI (`snapshots_source_volume_not_attached`), so the VSI boots from the volume itself. <!-- ev: hv-vpc-fix -->

The new VSI was `running` 30 seconds after the create command. 20 seconds later TCP 22 answered with `SSH-2.0-OpenSSH_9.6p1 Ubuntu-3ubuntu13.13`, and an SSH login as `veeam`, the account of the original Hyper-V VM, returned:

```text
vbr-hv-lin01
enp7s0           UP             10.251.0.8/26 metric 100
vbr-marker vbr-hv-lin01 root v1
BOOT_IMAGE=/boot/vmlinuz-6.8.0-71-generic root=UUID=cc3eed4d-b4f7-4719-b0fc-8768238107e9 ro console=tty0 console=ttyS0,115200n8
```

The marker file written into the VM before its backup is present. The data disk's marker is absent, because only the OS disk was exported. <!-- ev: hv-vpc-fix -->

## What was found

- **VBR exports a Hyper-V VM's disk to a Windows server in under a minute, and the file becomes a running VPC VSI with `qemu-img`, an upload and an image import.** VBR has no restore target for IBM Cloud VPC.
- **The export target cannot be the VBR server.** It must be another Windows server that VBR manages.
- **The guest booted in VPC on the first try but had no network.** The Ubuntu installer had left no netplan file and had turned cloud-init off, so the virtio interface got no address. A DHCP netplan file added offline to a copy of the boot volume made the guest reachable over SSH, with the original account and files.
- **The disk from a generation 2 VM boots in UEFI**, on `bx3d-2x10` with secure boot.

## Limits of this test

- The data disk was not exported or attached.
- The guest's network was fixed after the export. A guest prepared before its backup, with a DHCP netplan file and cloud-init on, was not tested.
- A generation 1 (BIOS) Hyper-V VM, a Windows VM, and the Cloudbase migration tool were not tested.

## Next steps

- Clean up: delete the VSIs `vbr131-hv-restored-01` and `vbr131-hv-restored-02` (its boot volume goes with it), the snapshot `vbr131-hv-restored-boot-snap` and the image `vbr131-hv-lin01-img`, and `V:\vbr-to-vpc` and `C:\Tools\qemu` on the host. The qcow2 object in the bucket is already deleted; its old version stays until the bucket's lifecycle removes it.
- Back to [page 63](63-hyper-v-xplat.md) for restores between Hyper-V and vSphere.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
- [IBM Cloud VPC, bare metal server images](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-image)
