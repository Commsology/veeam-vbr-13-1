# Mount ROVS VM disks from Veeam on a Linux server

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Publish single disks of a ROVS VM backup to a Linux server, read a file from an ext4 disk with file-level restore, and read why an XFS disk did not mount.

Time: 45 minutes.

![The Veeam server publishes single disks of the backups vbr-rlin01 and vbr-rlin02-s to the Linux mount server. An ext4 disk mounts and a file is copied from it. An XFS disk from a newer Linux guest does not mount.](../images/overview/31-restore-mount-linux.drawio.svg)

Diagram: the backups, the Linux mount server and the two disks published to it. [Download the editable SVG](../images/overview/31-restore-mount-linux.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The published XFS disk vbr-rlin01-hot1 (Steps 1 and 2).
2. The published ext4 disk, from which a file is copied (Steps 3 to 6).

## What you will learn

- How to publish only some disks of a backed-up VM.
- Why an XFS disk from a newer Linux guest failed to mount on an older mount server.
- How to publish an ext4 disk and stop publishing.
- How to browse an ext4 volume and copy a file out of it.

## Terms used in this page

- **Publish disks**: a restore that mounts the disks of a restore point on a server without copying them.
- **Mount server**: the Linux server that mounts the disks of a restore point. This page uses `vbr131-ga-lnx-01` at `<linux-server-ip>`, with the kernel `6.8.0-149-generic`.
- **XFS feature flag**: an option that `mkfs.xfs` writes into the file system. A kernel that does not know a flag refuses to mount the file system.

## Pass conditions

- The publish of the XFS disk `vbr-rlin01-hot1` ends with `Failed`, and the kernel log of the mount server names the unknown feature flags.
- The publish of the ext4 disk of `vbr-rlin02-s` ends with the disks mounted, and `marker.txt` on the mounted disk holds `marker ext4d v1`.
- The file-level restore lists the volume `ext4d`, and the copy of `marker.txt` ends with 1 success and 0 errors.

## Before you begin

- `<linux-server-ip>` stands for the address of the Linux server: the `VBR_LNX_IP` value in `state/vbr-lnx.env`, which `scripts/08-provision-linux-server.sh` writes.
- The mount server added to Veeam as in [Publish VM disks from a Veeam backup of a ROVS VM](17-publish-disks.md).
- A backup of `vbr-rlin01` in `vbr-r-main`. Its disk `vbr-rlin01-hot1` is XFS, created in a Fedora guest that ran the kernel `7.2.11-300.fc45.x86_64`.
- The throwaway VM `vbr-rlin02-s` from [Restore a Veeam backup over the original ROVS VM](29-restore-original-location.md), running, in the job `vbr-t-ret`.

## Step 1: Publish one XFS disk

In **Home > Backups > Disk** expand `vbr-r-main`, select `vbr-rlin01` and click **Publish Disks**. The wizard opens on the **Restore point** page with the newest restore point selected. Click **Next**. The **Disks** page lists `vbr-rlin01-hot1` at 8.00 GB and `vbr-rlin01-root` at 40.0 GB, each with a check box. Select `vbr-rlin01-hot1` only. <!-- ev: m01-disks -->

![The Disks page of Publish Disks with one disk selected](../images/vbr-console/37-publish-disks.png)

Click **Next**. The **Target** page lists `<linux-server-ip> (vbr131-ga-lnx-01)`. Click **Next**, enter a reason, click **Next** and click **Finish**. <!-- ev: m02-target -->

![The Target page with the Linux server](../images/vbr-console/37-publish-target.png)

The restore session `Disk Publish` ended with `Failed` at 1:18:04 AM. Its log shows `Starting the repository data mover` (24 seconds), then `Mounting disks` (6 seconds) with a red mark, and the line `Linux agent mount failed: Failed to mount /run/media/Veeam.Mount.Disks/` followed by the session ID and `vbr-rlin01-hot1`. <!-- ev: m03-failed -->

![The failed Disk Publish session](../images/vbr-console/37-publish-xfs-failed.png)

## Step 2: Read the cause on the mount server

On the mount server run, with `sudo`:

```bash
sudo dmesg | grep -i xfs | tail -5
```

The kernel log reports `XFS (loop3): Superblock has unknown incompatible features (0xc0) enabled.`, `Filesystem cannot be safely mounted by this kernel.` and `SB validate failed with error -22.` In the guest, `xfs_info /hot1` shows `nrext64=1`, `exchange=1` and `parent=1`, which `mkfs.xfs` of the guest wrote. The Veeam mount log names `Invalid argument` for the loopback device with the file system `xfs`, including the retry with the option `nouuid`. <!-- ev: m04-cause -->

Veeam names the file system as the limit: the [File Level Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_flr.html) page states that the disks of the backed-up VM are mounted "to the mount server specified for the recovery operation". The mount server kernel reads the guest file system. <!-- ev: m05-cited -->

## Step 3: Add an ext4 disk to the throwaway VM

Create a blank volume, attach it to `vbr-rlin02-s`, format it with ext4 and write a marker:

```bash
oc apply -f - <<'YAML'
apiVersion: cdi.kubevirt.io/v1beta1
kind: DataVolume
metadata: { name: vbr-rlin02s-ext4, namespace: vbr-rtest }
spec:
  source: { blank: {} }
  storage:
    storageClassName: ocs-storagecluster-ceph-rbd-virtualization
    volumeMode: Block
    accessModes: [ReadWriteMany]
    resources: { requests: { storage: 2Gi } }
YAML
virtctl addvolume vbr-rlin02-s -n vbr-rtest --volume-name=vbr-rlin02s-ext4 --serial=ext4d --persist
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rlin02-s 22" \
  veeam@vbr-rlin02-s 'sudo mkfs.ext4 -q -L ext4d /dev/sda && sudo mkdir -p /ext4d && sudo mount /dev/sda /ext4d && echo "marker ext4d v1" | sudo tee /ext4d/marker.txt && sync'
```

The guest lists `sda` at 2G with the serial `ext4d`, and the last command prints `marker ext4d v1`. Start the job `vbr-t-ret` in **Home > Jobs > Backup**. The job ended with `Success` and reported a VM size of 32 GB, which includes the new disk. <!-- ev: m06-ext4 -->

## Step 4: Publish the ext4 disk

Select `vbr-rlin02-s` under `vbr-t-ret` and click **Publish Disks**. The **Disks** page lists `vbr-rlin02-root-7jfkbv92` at 30.0 GB and `vbr-rlin02s-ext4` at 2.00 GB. Select the second disk, keep the target `<linux-server-ip>`, enter a reason and click **Finish**. <!-- ev: m07-disks -->

![The Disks page with the ext4 disk](../images/vbr-console/37-publish-ext4-disks.png)

The session log ends with `Mounting disks` (7 seconds), `Disks are mounted to <linux-server-ip> in /run/media/Veeam.Mount.FS/` and `Updating configuration database`. On the mount server run:

```bash
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT | grep -v "loop[0-2] "
mount | grep -i veeam
sudo cat /run/media/Veeam.Mount.FS/*/vbr-rlin02s-ext4/marker.txt
```

`loop3` at 2G with the type `ext4` is mounted under `/run/media/Veeam.Mount.FS/` in a folder named `vbr-rlin02s-ext4`. The marker file holds `marker ext4d v1`, and the folder lists `lost+found` and `marker.txt`. <!-- ev: m08-mounted -->

![The Disk Publish session with the ext4 disk mounted](../images/vbr-console/37-publish-ext4-session.png)

## Step 5: Stop publishing

Select **Instant Recovery** at the top of the **Home** tree, select the `Disk Publish` row, which shows `Mounted`, click **Stop Publishing** and click **Yes**. The **Unmount finished** window shows `All VMs were unmounted` with `1/1`, and the log adds `Stopping mount` and `Finalizing restore`. On the mount server `mount | grep -ci veeam` returns `0` and `/run/media/Veeam.Mount.FS` is empty. <!-- ev: m09-stop -->

![The Unmount finished window](../images/vbr-console/37-publish-stop.png)

## Step 6: Copy a file from the ext4 volume

Select `vbr-rlin02-s` under `vbr-t-ret` and click **Restore Guest Files**. The mount server is `<linux-server-ip>`. Select the newest restore point, enter a reason and click **Finish**. The Backup Browser opens with the volumes `efi`, `ext4d` and `fedora`. <!-- ev: f01-volumes -->

![The Backup Browser with the volumes efi, ext4d and fedora](../images/vbr-console/37-flr-volumes.png)

Select `ext4d`. The list shows the folder `lost+found` and the file `marker.txt` at 16.0 B. <!-- ev: f02-files -->

![The files of the volume ext4d](../images/vbr-console/37-flr-ext4-files.png)

Select `marker.txt`, click **Copy to** on the **File** tab, keep the server `<linux-server-ip>` and the folder `/home/veeamsvc/flr`, and click **Restore**. The window shows `Restore completed`, `Success: 1` and `Errors: 0`. On the mount server, `/home/veeamsvc/flr/marker.txt` holds `marker ext4d v1`. <!-- ev: f03-copy -->

![The copy of marker.txt completed](../images/vbr-console/37-flr-ext4-copy.png)

## Next steps

- Close the Backup Browser, which unmounts the disks, and delete `/home/veeamsvc/flr/marker.txt`.
- Detach the ext4 disk from the throwaway VM with `virtctl removevolume vbr-rlin02-s -n vbr-rtest --volume-name=vbr-rlin02s-ext4 --persist` and delete the data volume `vbr-rlin02s-ext4` when you no longer need it.

## Where these come from

- [File-Level Recovery](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_flr.html)
