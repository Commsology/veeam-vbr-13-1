# Check how Veeam backs up ROVS VMs that change during a run

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Back up ROVS VMs that write data, migrate, gain a disk, grow a disk or sit stopped, restore them with Veeam Backup & Replication and check each result.

Time: 2 hours, most of it waiting for jobs and restores.

![The Veeam server backs up test VMs whose names start with vbr-r to the repository vbr131-ga-nfs-repo, then restores them into a different namespace as new VMs.](../images/overview/23-vms-that-change-during-backup.drawio.svg)

Diagram: the test VMs, the Veeam server, the repository and the restored VMs. [Download the editable SVG](../images/overview/23-vms-that-change-during-backup.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The VMs that write, migrate, gain or grow a disk, or stop during a job (Steps 2 and 5 to 8).
2. The VMs restored into the other namespace (Steps 3 and 4).

## What you will learn

- Which writes a restore point holds when a VM keeps writing during the backup.
- Whether a job survives a live migration, a hot-plugged disk, a disk resize and a stopped VM.
- What a restore into a different namespace keeps and what it changes.

## Terms used in this page

- **Restore point**: one backup of a VM at one moment. A restore creates a new VM from it.
- **Marker file**: a small text file written to a VM disk to show which writes a restore point contains.
- **Live migration**: the move of a running VM from one worker node to another without a restart.
- **Hot-plug**: adding a disk to a running VM.
- **MAC address**: the hardware address of a network interface of a VM.
- **Static network data**: a cloud-init network configuration that sets a fixed IP address inside the guest.

## Pass conditions

- A restore point of a VM with a marker written before the job's snapshot holds that marker and does not hold a marker written after the snapshot.
- A restore of each of two VMs into the other namespace ends with `Success`, and both restored VMs run and hold their markers.
- A job that has a live migration, a hot-plugged disk, a resized disk or a stopped VM ends with `Success`, and the restored VM matches the source.
- The MAC address and static network data of the restored VM match the source, or the difference is recorded.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- `oc` and `virtctl` logged in to the cluster, and the key `state/vbr-eval-key` from [Deploy test VMs that Veeam can back up on ROVS](07-deploying-test-vms.md).
- Every VM and namespace in this page starts with `vbr-r`. The tests change only those objects.

## Step 1: Create the test VMs and the job

Create two namespaces and two Linux VMs. `vbr-rlin01` has a fixed MAC address and static network data. `vbr-rlin02` is the plain VM from the earlier pages.

```bash
oc create namespace vbr-rtest
oc create namespace vbr-rtest2
export SSH_PUBKEY=$(cat state/vbr-eval-key.pub)
envsubst '${SSH_PUBKEY}' < examples/rtest-static-mac-vm.yaml | oc apply -f -
envsubst '${SSH_PUBKEY}' < examples/linux-vm.yaml \
  | sed -e 's/vbr-linux01/vbr-rlin02/g' -e 's/namespace: vbr-eval/namespace: vbr-rtest2/' | oc apply -f -
oc get vmi -A | grep vbr-rlin
```

Both VMs show `Running`. <!-- ev: r-create-vms -->

In the console, create the job `vbr-r-main` for `vbr-rlin01` and `vbr-rlin02` on `vbr131-ga-nfs-repo` with the same steps as in the first job page. Click **Refresh** in the **Add Objects** window first, because the console lists a new VM only after a refresh. Leave **Run the job when I click Finish** cleared. <!-- ev: r-job-create -->

![The summary of the new job vbr-r-main with two VMs](../images/vbr-console/31-job-summary.png)

## Step 2: Write a marker before and after the snapshot

Write `before.txt` in both VMs, then start the job. Poll for the snapshot that the job creates, and write `after.txt` in `vbr-rlin01` as soon as it exists.

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rlin01 22" \
  veeam@vbr-rlin01 'echo "marker-A before snapshot $(date -u +%T)" | sudo tee /var/lib/vbr-marker/before.txt; sync'
```

Repeat the command for `vbr-rlin02` in namespace `vbr-rtest2`. Start the job from **Home > Jobs > Backup**. Run `oc get volumesnapshot -n vbr-rtest` every second until a `vkp-csi-snap-*` snapshot appears, then write the second marker:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rlin01 22" \
  veeam@vbr-rlin01 'echo "marker-B after snapshot $(date -u +%T)" | sudo tee /var/lib/vbr-marker/after.txt; sync'
```

The snapshot appeared 36 seconds after the start click, and `after.txt` was written 2 seconds after the snapshot was created. The job ended with `Success` for both VMs. <!-- ev: r01-run -->

![The statistics of the first run of vbr-r-main](../images/vbr-console/31-job-first-run-statistics.png)

## Step 3: Restore each VM into the other namespace

In **Home > Backups > Disk**, expand `vbr-r-main`, select `vbr-rlin01` and click **Entire VM > Red Hat OpenShift Virtualization**. Choose **Restore to a new location, or with different settings**. On the **Cluster** page select the VM, click **Cluster...**, search for `vbr-rtest2`, select the namespace and click **OK**. Name the VM `vbr-rlin01-r`, select **Power on target VM after restoring** and click **Finish**. Restore `vbr-rlin02` the same way into `vbr-rtest` as `vbr-rlin02-r`. <!-- ev: r07-restore -->

![The summary of the restore of vbr-rlin01 into namespace vbr-rtest2](../images/vbr-console/31-restore-to-other-namespace.png)

![The summary of the restore of vbr-rlin02 into namespace vbr-rtest](../images/vbr-console/31-restore-second-vm-other-namespace.png)

Read the markers in the restored VMs:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest2 vmi/vbr-rlin01-r 22" \
  veeam@vbr-rlin01-r 'ls /var/lib/vbr-marker/; sudo tail -n +1 /var/lib/vbr-marker/*.txt'
```

Both restores ended with `Success` and both VMs ran. `vbr-rlin01-r` held `before.txt` and `root.txt` and had no `after.txt`. `vbr-rlin02-r` held `before.txt` and `root.txt`. <!-- ev: r01-restore -->

## Step 4: Compare the MAC address and network data of the restored VM

```bash
oc -n vbr-rtest get vm vbr-rlin01 -o jsonpath='{.spec.template.spec.domain.devices.interfaces[0].macAddress}{"\n"}'
oc -n vbr-rtest2 get vm vbr-rlin01-r -o jsonpath='{.spec.template.spec.domain.devices.interfaces[0].macAddress}{"\n"}'
oc -n vbr-rtest2 get vm vbr-rlin01-r -o jsonpath='{.spec.template.spec.volumes[*].cloudInitNoCloud.networkData}'
```

The source VM has the MAC address `02:00:00:b1:31:01`. The restored VM has `02:85:a7:89:36:46`, so the restore did not keep the fixed MAC address. The restored VM kept the static network data, and the guest showed `10.0.2.2/24` on `enp1s0`. <!-- ev: r08-mac -->

## Step 5: Live-migrate a VM during a backup

Start the job. When a `dm-backup-*` pod runs in namespace `vkp` and a snapshot exists, migrate `vbr-rlin01`:

```bash
virtctl migrate vbr-rlin01 -n vbr-rtest
oc -n vbr-rtest get vmim
```

The migration ran from worker `…-0000021e` to worker `…-000003dc` and completed 1 second after it started. The job ended with `Success` for both VMs and transferred 71.7 MB. <!-- ev: r03-migrate -->

![The result of the job that ran during a live migration](../images/vbr-console/31-live-migration-job-result.png)

## Step 6: Hot-plug a disk after the job exists

Create a 5 GiB blank volume, attach it to the running VM and write a marker on it:

```bash
oc apply -f - <<'YAML'
apiVersion: cdi.kubevirt.io/v1beta1
kind: DataVolume
metadata: { name: vbr-rlin01-hot1, namespace: vbr-rtest }
spec:
  source: { blank: {} }
  storage:
    storageClassName: ocs-storagecluster-ceph-rbd-virtualization
    volumeMode: Block
    accessModes: [ReadWriteMany]
    resources: { requests: { storage: 5Gi } }
YAML
virtctl addvolume vbr-rlin01 -n vbr-rtest --volume-name=vbr-rlin01-hot1 --serial=hot1 --persist
```

The guest showed the disk as `sda` with serial `hot1`, and the VM object listed the volume `vbr-rlin01-hot1`. Format it, mount it on `/hot1`, write `marker.txt`, and run the job again. The job ended with `Success`. In the restore wizard, the **Storage** page of the new restore point listed two disks: `root` at 30.0 GB and `vbr-rlin01-hot1` at 5.00 GB. <!-- ev: r05-hotplug -->

![The Storage page of the restore wizard with the hot-plugged disk](../images/vbr-console/31-hotplug-disk-in-restore-point.png)

A restore of that point created `vbr-rlin01-r6` with the volumes `root`, `cloudinit` and `vbr-rlin01-hot1`. The disk used the `scsi` bus and held `marker.txt` with `marker hot1 v1`. <!-- ev: r05-restore -->

## Step 7: Resize the disks, then back up and restore

Grow the root disk to 40 GiB and the hot-plugged disk to 8 GiB while the VM runs:

```bash
oc -n vbr-rtest patch pvc vbr-rlin01-root -p '{"spec":{"resources":{"requests":{"storage":"40Gi"}}}}'
oc -n vbr-rtest patch pvc vbr-rlin01-hot1 -p '{"spec":{"resources":{"requests":{"storage":"8Gi"}}}}'
oc -n vbr-rtest get pvc vbr-rlin01-root vbr-rlin01-hot1
```

Both PVCs reported the new capacity within 25 seconds. Grow the XFS file system on `/hot1` with `sudo xfs_growfs /hot1`, run the job, and restore the newest point of `vbr-rlin01` into `vbr-rtest2` as `vbr-rlin01-r7`. The job and the restore ended with `Success`. The restored PVCs were `vbr-rlin01-root-4jkthkj5` at 40Gi and `vbr-rlin01-hot1-4q58hlqd` at 8Gi, and the guest showed `vda` at 40G and `sda` at 8G. <!-- ev: r06-resize -->

![The restore session of the resized VM](../images/vbr-console/31-restore-resized-session.png)

## Step 8: Back up and restore a stopped VM

Stop `vbr-rlin02` and run the job:

```bash
virtctl stop vbr-rlin02 -n vbr-rtest2
oc -n vbr-rtest2 get vm vbr-rlin02
```

The VM showed `Stopped`. The job ended with `Success` for both VMs, and `vbr-rlin02` has a restore point from that run. A restore of that point into `vbr-rtest` as `vbr-rlin02-s` ended with `Success`. The restored VM ran and held `before.txt` and `root.txt`. <!-- ev: r02-stopped -->

![The result of the job that ran with vbr-rlin02 stopped](../images/vbr-console/31-stopped-vm-job-result.png)

## Next steps

- Continue with [Check Veeam backup of ROVS VM specs and large disks](24-vm-specs-and-large-disks.md).
- Delete the restored VMs `vbr-rlin01-r`, `vbr-rlin01-r6`, `vbr-rlin01-r7`, `vbr-rlin02-r` and `vbr-rlin02-s` when you no longer need them. Delete the job `vbr-r-main` in the console and the namespaces `vbr-rtest` and `vbr-rtest2` with `oc delete namespace`.

## Where these come from

- [Solution Architecture](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_architecture.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
