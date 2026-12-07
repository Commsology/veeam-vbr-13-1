# Back up and restore a matrix of ROVS VMs with Veeam

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Back up and restore ROVS VMs with Veeam 13.1 that differ in boot mode, disk count and size, power state, storage class and repository, and see which pass.

Time: 3 hours, most of it waiting for jobs and restores.

![Veeam backs up the matrix VMs in namespace vbr-matrix. The BIOS VMs go to the NFS repository, the 200 GiB VM goes to the object storage repository, and the VMs with Filesystem volumes are refused.](../images/overview/35-vm-matrix.drawio.svg)

Diagram: the matrix VMs, the Veeam server and the two repositories that hold their backups. [Download the editable SVG](../images/overview/35-vm-matrix.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. BIOS VMs, running and stopped, backed up to the NFS repository (Steps 2 and 5).
2. The 200 GiB EFI VM, backed up to the object storage repository (Step 3).
3. The VMs with Filesystem volumes, which the job fails (Step 4).

## What you will learn

- Which VM settings Veeam backs up and restores: BIOS and EFI boot, one and three disks, small and large disks, running and stopped VMs.
- Which repositories hold each backup: NFS for most VMs, IBM Cloud Object Storage for one.
- Which storage classes Veeam refuses, and the message it gives.
- How long each backup and restore took.

## Terms used in this page

- **Matrix**: the set of VMs in this page, each with a different mix of settings.
- **Boot mode**: how the VM firmware starts the guest. BIOS is the legacy firmware. EFI is the newer firmware.
- **Block mode and Filesystem mode**: the two volume modes of a persistent volume claim. A Block volume is a raw disk. A Filesystem volume is a mounted file system that holds the disk image.
- **Marker file**: a small text file written to the guest before the backup. The restored VM must hold the same text.
- **Restore point**: one backup of a VM at one moment. A restore creates a new VM from it.

## Pass conditions

- A job on VMs with Block volumes on `ocs-storagecluster-ceph-rbd-virtualization` ends with `Success` for a running BIOS VM, a stopped BIOS VM with three disks, a running EFI VM with a 200 GiB disk and a stopped Windows VM.
- Each restore ends with `Success`, the restored VM runs in the same boot mode and holds the marker file.
- A job on a VM with a volume in Filesystem mode ends with `Failed` and a message that names the mode.

## Before you begin

- The cluster, the repositories `vbr131-ga-nfs-repo` and `vbr131-ga-cos-ibm-immutable`, and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md) and [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md).
- The VMs `vbr-win01` in namespace `vbr-eval` and `vbr-rbig01` in namespace `vbr-rtest` from [Deploy test VMs that Veeam can back up on ROVS](07-deploying-test-vms.md) and [Check Veeam backup of ROVS VM specs and large disks](24-vm-specs-and-large-disks.md).
- `oc` and `virtctl` logged in to the cluster, and the key `state/vbr-eval-key`.
- The VMs created in this page are in namespace `vbr-matrix` and start with `mx-`. The restored VMs end with `-r`.

## Step 1: Create the matrix VMs

Create the namespace and five Fedora VMs from the files in `examples/`. Each VM clones the root disk from the `fedora` golden image, which is 30 GiB, so a root disk is at least 30 GiB.

```bash
oc create namespace vbr-matrix
export SSH_PUBKEY=$(cat state/vbr-eval-key.pub)
for f in bios-1d bios-3d efi-big cephfs vpcfile; do
  envsubst '${SSH_PUBKEY}' < examples/matrix-$f.yaml | oc apply -f -
done
oc get vm -n vbr-matrix
```

| VM | Boot mode | Disks | Storage class | Power state |
|---|---|---|---|---|
| `mx-bios-1d` | BIOS | one, 30 GiB | `ocs-storagecluster-ceph-rbd-virtualization`, Block | running |
| `mx-bios-3d` | BIOS | three, 30, 5 and 5 GiB | `ocs-storagecluster-ceph-rbd-virtualization`, Block | stopped |
| `mx-efi-big` | EFI | one, 200 GiB | `ocs-storagecluster-ceph-rbd-virtualization`, Block | running |
| `mx-cephfs` | EFI | one, 30 GiB | `ocs-storagecluster-cephfs`, Filesystem | running |
| `mx-vpcfile` | EFI | one, 30 GiB | `ibmc-vpc-file-ocpvirt-1000-iops`, Filesystem | running |

All five VMs showed `Running` within 6 minutes. <!-- ev: m01-create -->

The file `matrix-bios-1d.yaml` sets `firmware: { bootloader: { bios: {} } }`. A first copy of the VM without that line started in EFI mode, because the `fedora` preference selects EFI. Write a marker file in each VM and read the boot mode:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-matrix vmi/mx-bios-1d 22" \
  veeam@mx-bios-1d 'echo "marker mx mx-bios-1d v1" | sudo tee /var/lib/mx-marker.txt; sync; [ -d /sys/firmware/efi ] && echo boot=EFI || echo boot=BIOS'
```

Repeat the command for `mx-bios-3d`, `mx-efi-big`, `mx-cephfs` and `mx-vpcfile`, and change the VM name in both places. The guests of `mx-bios-1d` and `mx-bios-3d` printed `boot=BIOS`. The other three printed `boot=EFI`. In `mx-bios-3d` the files `/data1/marker.txt` and `/data2/marker.txt` hold `vbr-marker mx-bios-3d data1 v1` and `data2 v1`. <!-- ev: m02-markers -->

Write 2 GiB of random data into `mx-efi-big` and record its checksum, so the restore can be compared byte for byte:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-matrix vmi/mx-efi-big 22" \
  veeam@mx-efi-big 'sudo dd if=/dev/urandom of=/var/lib/mx-big.bin bs=1M count=2048 status=none; sync; sha256sum /var/lib/mx-big.bin'
```

The checksum was `b42892a25a2ea9a7a550f1e0259f91e05cf6d36517ba0f25898c5162edd0bbd3`. <!-- ev: m03-big-data -->

Stop the VM `mx-bios-3d` after its markers are written:

```bash
virtctl stop mx-bios-3d -n vbr-matrix
oc get vm mx-bios-3d -n vbr-matrix
```

The VM showed `Stopped`. <!-- ev: m04-stop -->

## Step 2: Back up the Block VMs to the NFS repository

In **Home**, select **Backup Job > Virtual machine**. Name the job `vbr-m-nfs`, click **Add...**, click **Refresh**, search for `mx-bios`, select both VMs and click **OK**. Keep the repository `vbr131-ga-nfs-repo` on the **Storage** page. The **Summary** page lists the protected resources `mx-bios-1d` and `mx-bios-3d`. Click **Finish**, select the job and click **Start**. <!-- ev: m05-job -->

![The Storage page with the NFS repository](../images/vbr-console/39-m-nfs-storage.png)

![The Summary page of the job vbr-m-nfs](../images/vbr-console/39-m-nfs-summary.png)

The job ran from 7:00:50 AM to 7:08:28 AM and ended with `Success` for both VMs, with no warnings. The console listed the VM size as 70 GB. The job processed 1.6 GB, read 1.6 GB and transferred 1.2 GB at a rate of 6 MB/s. The bottleneck was `Target`. The first snapshots appeared about 3.5 minutes after the start click. <!-- ev: m06-nfs-run -->

![The finished job vbr-m-nfs](../images/vbr-console/39-m-nfs-run.png)

## Step 3: Back up the 200 GiB VM to the object storage repository

Create the job `vbr-m-cos` for `mx-efi-big`. On the **Storage** page select the repository `vbr131-ga-cos-ibm-immutable`. The free-space line shows `N/A` and the retention shows 7 days. Click **Next** twice, check the **Summary** page, click **Finish**, select the job and click **Start**. <!-- ev: m07-cos-job -->

![The Storage page with the object storage repository](../images/vbr-console/39-m-cos-storage.png)

![The Summary page of the job vbr-m-cos](../images/vbr-console/39-m-cos-summary.png)

The job ran from 7:15:16 AM to 7:16:13 AM and ended with `Success`. The disk is 200 GiB and the job processed 2.8 GB, read 2.8 GB and transferred 2.6 GB at 287 MB/s. The bottleneck was `Source`. <!-- ev: m08-cos-run -->

![The finished job vbr-m-cos](../images/vbr-console/39-m-cos-run.png)

## Step 4: Back up VMs on file storage classes

Create the job `vbr-m-ceph` for `mx-cephfs` and the job `vbr-m-vpc` for `mx-vpcfile`, both on `vbr131-ga-nfs-repo`. The wizard accepted both VMs. <!-- ev: m09-file-job -->

![The Summary page of the job vbr-m-ceph](../images/vbr-console/39-m-ceph-summary.png)

Start each job. Both jobs ended with `Failed` 1 second after the start, at 7:22:24 AM and 7:25:47 AM. The console shows `failed to build pod start arguments - backup of VMs with disks in Filesystem mode is n…` and cuts the text there. Read the full text in the log of the VKP pod:

```bash
oc -n vkp logs deploy/vkp --since=10m | grep -i "Filesystem mode" | head -1 | jq -c .error.cause.message
```

The log names the cause: `backup of VMs with disks in Filesystem mode is not supported`. No `dm-backup-*` pod started for `mx-cephfs`. <!-- ev: m10-file-fail -->

Veeam documents the limit: [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html) reads "Veeam Plug-in for KubeVirt supports persistent volumes with the Block volume mode only. The Filesystem mode is not supported." <!-- ev: m10b-cited -->

![The failed job vbr-m-ceph](../images/vbr-console/39-m-ceph-failed.png)

![The failed job vbr-m-vpc](../images/vbr-console/39-m-vpc-failed.png)

## Step 5: Back up a stopped Windows VM

Write a marker file in `vbr-win01`, flush it to disk and stop the VM:

```bash
./scripts/lib/win-guest-exec.sh 'New-Item -ItemType Directory -Force C:\vbr-marker | Out-Null; "marker mx win v1 $(Get-Date -Format s)" | Set-Content C:\vbr-marker\mx-win.txt; Write-VolumeCache -DriveLetter C'
virtctl stop vbr-win01 -n vbr-eval
oc get vm vbr-win01 -n vbr-eval
```

The VM `vbr-win01` boots in EFI mode and has one 20 GB GPT disk. It showed `Stopped`. <!-- ev: m11-win-stop -->

Create the job `vbr-m-win` for `vbr-win01` on `vbr131-ga-nfs-repo`. When you search for `vbr-win01` the list also shows `vbr-win01-restored`. Select only `vbr-win01`.

![The Summary page of the job vbr-m-win](../images/vbr-console/39-m-win-summary.png)

Start the job. It ran from 7:30:50 AM to 7:48:50 AM and ended with `Success`. It processed 10 GB, transferred 5.9 GB at 10 MB/s and named `Target` as the bottleneck. <!-- ev: m12-win-run -->

This job ran on the repository share at 100 IOPS, which limits a single NFS session to about 6.4 MB/s; see [Provision NFS and object storage for Veeam backups on ROVS](02-provision-nfs-and-cos.md). <!-- ev: share-iops-note -->

![The finished job vbr-m-win](../images/vbr-console/39-m-win-run.png)

## Step 6: Restore the Linux VMs and check them

In **Home > Backups > Disk**, search for the VM name, select it and click **Entire VM > Red Hat OpenShift Virtualization**. Choose **Restore to a new location, or with different settings**, keep the cluster and storage, set the name, select **Power on target VM after restoring** and click **Finish**. Restore the three VMs:

| Source VM | Repository | Restored as | Namespace |
|---|---|---|---|
| `mx-bios-1d` | NFS | `mx-bios-1d-r` | `vbr-matrix` |
| `mx-bios-3d` | NFS | `mx-bios-3d-r` | `vbr-rtest2` |
| `mx-efi-big` | object storage | `mx-efi-big-r` | `vbr-matrix` |

For `mx-bios-3d-r` open **Cluster...** on the **Cluster** page and select the namespace `vbr-rtest2`. The **Storage** page and the **Summary** page list the disks `root`, `data1` and `data2` on `ocs-storagecluster-ceph-rbd-virtualization`. <!-- ev: m13-restore-linux -->

![The Summary page of the restore of mx-bios-1d](../images/vbr-console/39-m-bios1d-restore-summary.png)

![The Cluster page of the restore of mx-bios-3d](../images/vbr-console/39-m-bios3d-restore-cluster.png)

![The Summary page of the restore of mx-bios-3d](../images/vbr-console/39-m-bios3d-restore-summary.png)

![The Summary page of the restore of mx-efi-big from object storage](../images/vbr-console/39-m-cos-restore-summary.png)

Read the sessions and check each restored VM:

```bash
oc get vm,vmi -n vbr-matrix
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-matrix vmi/mx-bios-1d-r 22" \
  veeam@mx-bios-1d-r 'cat /var/lib/mx-marker.txt; [ -d /sys/firmware/efi ] && echo boot=EFI || echo boot=BIOS'
```

All three restore sessions ended with `Success`. The restore of `mx-bios-1d` ran from 7:56:53 AM to 7:59:29 AM, the restore of `mx-bios-3d` from 8:02:36 AM to 8:05:28 AM and the restore of `mx-efi-big` from 8:06:48 AM to 8:07:29 AM. Each restored VM ran and held its marker file. `mx-bios-1d-r` and `mx-bios-3d-r` printed `boot=BIOS`, and the VM spec of `mx-bios-1d-r` carried `{"bios":{}}`. `mx-bios-3d-r` held the markers of `/data1` and `/data2` and kept the three disks at 30, 5 and 5 GiB. `mx-efi-big-r` printed `boot=EFI`, has a 200 GiB disk and gave the checksum `b42892a2…d0bbd3`, the same as the source. <!-- ev: m14-restore-linux-result -->

## Step 7: Restore the Windows VM

Restore the newest point of `vbr-win01` from the job `vbr-m-win` as `vbr-win01-mx` in namespace `vbr-eval` with the same wizard. The restore point is the one from 7:30:51 AM.

![The Summary page of the restore of vbr-win01](../images/vbr-console/39-m-win-restore-summary.png)

Check the restored VM with the guest agent:

```bash
oc get vm,vmi -n vbr-eval | grep win01-mx
VM=vbr-win01-mx ./scripts/lib/win-guest-exec.sh 'hostname; Get-Content C:\vbr-marker\mx-win.txt; Get-Disk | % { "$($_.Number) $($_.Size/1GB) GB $($_.PartitionStyle)" }; (Get-ComputerInfo).BiosFirmwareType'
```

The restore session ended with `Success` after 32 minutes 9 seconds, from 8:12:05 AM to 8:44:14 AM. The restore of `vbr-rbig01` in Step 8 ran at the same time. The VM `vbr-win01-mx` ran. The guest printed the host name `WIN-726RCJCEULK`, the marker `marker mx win v1 2026-11-13T05:16:07`, `0 20 GB GPT` and `Uefi`. <!-- ev: m15-win-restore -->

## Step 8: Restore the VM with three large disks

Restore the newest point of `vbr-rbig01` from the job `vbr-r-big` as `vbr-rbig01-r` in namespace `vbr-rtest`. The **Summary** page lists the disks `root`, `data1`, `data2` and `data3` on `ocs-storagecluster-ceph-rbd-virtualization`.

![The Summary page of the restore of vbr-rbig01](../images/vbr-console/39-m-big3-restore-summary.png)

Compare the checksums of the seed files:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rbig01-r 22" \
  veeam@vbr-rbig01-r 'sudo sha256sum /data1/seed.bin /data2/seed.bin /data3/seed.bin; lsblk -dn -o NAME,SIZE,SERIAL'
```

The restore session ended with `Success` after 35 minutes 59 seconds, from 8:18:34 AM to 8:54:33 AM. The VM `vbr-rbig01-r` ran in EFI mode and kept the disks `vda` at 30G and `vdb`, `vdc` and `vdd` at 100G with the serials `data1`, `data2` and `data3`. The three checksums matched the source: `d0182f7d…67e6ae`, `c493932a…3f2` and `ced3ffeb…cd5`. The four marker files held their text. The root volume of the restored VM is `vbr-rbig01-root-6tk8f4rk`, because the original `vbr-rbig01-root` still exists in the namespace. <!-- ev: m16-big-restore -->

## Step 9: Read the results

Backups:

| VM | Repository | Result | Duration | Data processed |
|---|---|---|---|---|
| `mx-bios-1d`, running, BIOS, one disk | NFS | `Success` | 7 min 38 s, shared with `mx-bios-3d` | 1.6 GB, both VMs |
| `mx-bios-3d`, stopped, BIOS, three disks | NFS | `Success` | 7 min 38 s, shared with `mx-bios-1d` | 1.6 GB, both VMs |
| `mx-efi-big`, running, EFI, 200 GiB | object storage | `Success` | 56 s | 2.8 GB |
| `vbr-win01`, stopped, EFI, Windows | NFS | `Success` | 18 min | 10 GB |
| `mx-cephfs`, `mx-vpcfile`, Filesystem mode | NFS | `Failed` | 1 s | none |

Restores:

| Restored VM | Duration | Boot mode | Data check | Result |
|---|---|---|---|---|
| `mx-bios-1d-r` | 2 min 36 s | BIOS | marker | `Success` |
| `mx-bios-3d-r`, other namespace | 2 min 52 s | BIOS | three markers | `Success` |
| `mx-efi-big-r` | 41 s | EFI | checksum | `Success` |
| `vbr-win01-mx` | 32 min 9 s | EFI | marker | `Success` |
| `vbr-rbig01-r` | 35 min 59 s | EFI | three checksums | `Success` |

<!-- ev: m17-results -->

## Next steps

- Delete the throwaway objects when you no longer need them: the VMs and restored VMs in `vbr-matrix` and the restored VMs `mx-bios-3d-r`, `vbr-win01-mx` and `vbr-rbig01-r` with `oc delete vm`, the namespace `vbr-matrix` with `oc delete namespace`, and the jobs `vbr-m-nfs`, `vbr-m-cos`, `vbr-m-ceph`, `vbr-m-vpc` and `vbr-m-win` in **Home > Jobs > Backup**. The backup `vbr-m-cos` stays in the locked bucket until its retention ends.
- To restore into a chosen namespace, see [Choose Veeam restore targets for ROVS VM backups](30-restore-targets.md).

## Where these come from

- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
