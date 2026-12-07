# Check Veeam backup of ROVS VM specs and large disks

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Compare a restored ROVS VM spec, back up a VM with no snapshot class, run a VM with three 100 GiB disks five times, and read data mover use.

Time: 2 hours, most of it waiting for jobs.

![The Veeam server backs up the VM vbr-rlin01-r7 and a VM with three 100 GiB disks to the repository vbr131-ga-nfs-repo. The page compares the restored spec and reads the data mover pods.](../images/overview/24-vm-specs-and-large-disks.drawio.svg)

Diagram: the two VMs, the Veeam server and the repository. [Download the editable SVG](../images/overview/24-vm-specs-and-large-disks.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The VM with three 100 GiB disks, backed up five times (Steps 3 and 4).

## What you will learn

- Which parts of a VM spec a Veeam restore reproduces and which it changes.
- What a job reports for a VM whose storage class has no usable snapshot class.
- Whether a VM with three large disks backs up reliably, and how long it takes.
- How much CPU and memory the data mover pods use.

## Terms used in this page

- **DataVolume**: a CDI object that creates a disk volume by importing or cloning data.
- **Instance type and preference**: KubeVirt objects that set the CPU, memory and guest defaults of a VM. The VM spec names them.
- **VolumeSnapshotClass**: a cluster object that tells the CSI driver how to take a volume snapshot.
- **Data mover**: a `dm-backup-*` or `dm-restore-*` pod in namespace `vkp` that moves the data of one VM.
- **VKP pod**: the `vkp-*` pod in namespace `vkp` that the Veeam console talks to.

## Pass conditions

- A restored VM has the same instance type, preference, DataVolume template and disks as the source, and the differences are recorded.
- A job on a storage class without a snapshot class ends with `Failed` and a message that points at the snapshot class.
- Five runs of a VM with three 100 GiB disks end with `Success`, and the failures are counted.
- The CPU and memory of every running data mover are recorded.

## Before you begin

- The VMs, namespaces and job from [Check how Veeam backs up ROVS VMs that change during a run](23-vms-that-change-during-backup.md). Step 1 reads the VM `vbr-rlin01-r7` that page created.
- `oc` and `virtctl` logged in to the cluster, and the key `state/vbr-eval-key`. Set the key variable that the VM files use, as on page 07: `export SSH_PUBKEY=$(cat state/vbr-eval-key.pub)`.
- Every VM and namespace in this page starts with `vbr-r`. The tests change only those objects.

## Step 1: Compare the spec of a restored VM

Save the specs of the source and the restored VM without the cloud-init user data, and compare them:

```bash
oc -n vbr-rtest get vm vbr-rlin01 -o json \
  | jq '{spec: .spec | del(.template.spec.volumes[]?.cloudInitNoCloud.userData)}' > source.json
oc -n vbr-rtest2 get vm vbr-rlin01-r7 -o json \
  | jq '{spec: .spec | del(.template.spec.volumes[]?.cloudInitNoCloud.userData)}' > restored.json
diff <(jq -S . source.json) <(jq -S . restored.json)
```

The restored VM had the same instance type `u1.medium`, preference `fedora`, boot settings, disks, buses, serials, network and cloud-init network data. Its DataVolume template kept the `sourceRef` to the `fedora` data source. The diff listed only the MAC address, the VM `uuid`, and the volume names `vbr-rlin01-root`, `vbr-rlin01-hot1` and the DataVolume template, which carried the suffixes `-4jkthkj5` and `-4q58hlqd`. The first restore into `vbr-rtest2` kept the original volume names, and later restores into the same namespace added a suffix. <!-- ev: r09-spec -->

## Step 2: Back up a VM on a storage class without a snapshot class

Create a VM whose volume uses the class `ocs-storagecluster-ceph-rbd`. The class has no `vkp.veeam.com/volume-snapshot-class` annotation, while `ocs-storagecluster-ceph-rbd-virtualization` has one.

```bash
envsubst '${SSH_PUBKEY}' < examples/linux-vm.yaml \
  | sed -e 's/vbr-linux01/vbr-rnosc01/g' -e 's/namespace: vbr-eval/namespace: vbr-rtest/' \
        -e 's/storageClassName: ocs-storagecluster-ceph-rbd-virtualization/storageClassName: ocs-storagecluster-ceph-rbd/' \
  | oc apply -f -
oc get sc ocs-storagecluster-ceph-rbd ocs-storagecluster-ceph-rbd-virtualization -o yaml | grep -E "^  name:|vkp.veeam.com"
```

Create the job `vbr-r-sc` for `vbr-rnosc01` in the console and start it. The wizard accepted the VM. <!-- ev: r10-job -->

![The summary of the job for the VM on the class without a snapshot class](../images/vbr-console/32-job-on-unannotated-class.png)

The job failed 1 second after the start. The console showed `vbr-rnosc01 : failed to start backup - failed to build pod start arguments - failed to find CSI drivers re…`, and the window cuts the text there. No `dm-backup-*` pod and no `vkp-csi-snap-*` snapshot appeared. <!-- ev: r10-fail -->

![The failed job in the console](../images/vbr-console/32-job-failed-unannotated-class.png)

Read the full text in the VKP log:

```bash
oc -n vkp logs deploy/vkp --since=20m | grep "failed to find CSI" | head -1 | jq -c .error
```

The log named the cause: `ambiguous VolumeSnapshotClass selection`. It listed two candidate classes for the driver `openshift-storage.rbd.csi.ceph.com`, `cohesity-vsc-ocs-storagecluster-ceph-rbd-virtualization` and `ocs-storagecluster-rbdplugin-snapclass`, and an empty list of classes with the annotation `vkp.veeam.com/is-snapshot-class`. The class `ocs-storagecluster-rbdplugin-snapclass` carried the annotation `k10.kasten.io/is-snapshot-class: "true"` and not the Veeam one. <!-- ev: r10-log -->

## Step 3: Create a VM with three large disks

Create a VM with a root disk and three 100 GiB data disks, and write 512 MiB of random data to each data disk:

```bash
envsubst '${SSH_PUBKEY}' < examples/rtest-large-disks-vm.yaml | oc apply -f -
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rbig01 22" \
  veeam@vbr-rbig01 'for d in data1 data2 data3; do sudo dd if=/dev/urandom of=/$d/seed.bin bs=1M count=512 status=none; done; sync'
```

Check the pool use before you run large jobs:

```bash
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph df
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd dump | grep ratio
```

The pool showed 0.43 percent raw use of 84 TiB, and the ratios were `nearfull_ratio 0.75`, `backfillfull_ratio 0.8` and `full_ratio 0.85`. <!-- ev: r11-pool -->

Create the job `vbr-r-big` for `vbr-rbig01` in the console. The console listed the VM size as 330 GB. <!-- ev: r13-job -->

![The summary of the job vbr-r-big](../images/vbr-console/32-job-three-large-disks.png)

A first attempt wrote 12 GiB of random data to each data disk. After 20 minutes the job had read 6.7 GB at a processing rate of 6 MB/s with the target as the bottleneck, and it was cancelled. <!-- ev: r13-slow -->

This job ran on the repository share at 100 IOPS, which limits a single NFS session to about 6.4 MB/s; see [Provision NFS and object storage for Veeam backups on ROVS](02-provision-nfs-and-cos.md). <!-- ev: share-iops-note -->

![The first attempt, cancelled after 20 minutes](../images/vbr-console/32-large-disks-first-attempt-stopped.png)

## Step 4: Run the job five times

Run the job once. Before each of the next four runs, write 512 MiB of new random data to each data disk:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rbig01 22" \
  veeam@vbr-rbig01 'for d in data1 data2 data3; do sudo dd if=/dev/urandom of=/$d/change$RANDOM.bin bs=1M count=512 status=none; done; sync'
```

All five runs ended with `Success`, so there were no failures in five runs. The runs took between 6 and 7 minutes each. The first run processed 33.9 GB, transferred 2.1 GB and took 7 minutes 53 seconds. The fifth run processed 33.9 GB, transferred 1.5 GB and took 7 minutes 17 seconds. <!-- ev: r13-runs -->

![The first run of vbr-r-big](../images/vbr-console/32-large-disks-run1-result.png)

## Step 5: Read the data mover resources

While a job runs, read the use of the pods, and read the resource settings of the pods:

```bash
oc adm top pods -n vkp --containers
oc -n vkp get pods -o json | jq -c '.items[] | {pod: .metadata.name, res: [.spec.containers[] | {c: .name, resources}]}'
```

One `dm-backup-*` pod ran for each VM in a job. A data mover pod requested 1500m CPU and 500Mi memory, with limits of 3 CPU and 2Gi. The VKP pod requested 50m CPU and 64Mi memory, with limits of 1 CPU and 4Gi. <!-- ev: r15-limits -->

During the five runs of the large VM, 127 samples at 15-second intervals showed a median of 22m CPU and 575Mi memory per data mover. The peaks were 1304m CPU and 800Mi memory. During runs of the two 30 GiB VMs, the data movers used between 2m and 124m CPU and between 85Mi and 530Mi memory. The VKP pod used 1m to 2m CPU and 33Mi to 35Mi memory in all samples. <!-- ev: r15-use -->

## Next steps

- Delete the restored VMs and the job `vbr-r-main` as in [Check how Veeam backs up ROVS VMs that change during a run](23-vms-that-change-during-backup.md).
- Delete the jobs `vbr-r-sc` and `vbr-r-big` in the console and the VMs `vbr-rnosc01` and `vbr-rbig01` with `oc delete vm`. Delete the namespace `vbr-rtest` last.
- [Check how Veeam backup runs through ROVS cluster disruptions](40-backup-during-cluster-disruptions.md) records the plug-in pod restart, a node drain and a full ODF pool that this page left untested.

## Where these come from

- [Solution Architecture](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_architecture.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
