# Check how Veeam backup runs through ROVS cluster disruptions

<!-- evidence: executed where=my-rovs-cluster date=2026-11-14 -->

Restart the VKP pod, drain a worker node and fill the ODF pool during a Veeam Backup & Replication job for a ROVS VM, and record what each job does.

Time: 3 hours, most of it waiting for jobs and for the pool to fill.

![The Veeam server runs the job vbr-r21-job. The VKP pod in namespace vkp takes a volume snapshot of the VM in namespace vbr-r21. The job writes to the repository vbr131-ga-nfs-repo.](../images/overview/40-backup-during-cluster-disruptions.drawio.svg)

Diagram: the job, the VKP pod, the test VM and the repository that the disruptions affect. [Download the editable SVG](../images/overview/40-backup-during-cluster-disruptions.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The VM that the page backs up through the disruptions (Step 1).
2. The job vbr-r21-job, whose result the page records for each disruption (Steps 1 to 6).

## What you will learn

- What a Veeam job does when the VKP pod restarts while a data mover moves data, and what the next run is.
- What a Veeam job does when a worker node that hosts the VM and the VKP pod is drained, and what the VM does.
- What a drain does when the worker runs a data mover pod but not the VKP pod.
- Whether a ROVS cluster can hold a VM that a DR hub protects, and what a DR hub is.
- What a job reports when the ODF pool is at the near-full ratio.
- Whether a backup and a restore complete when the ODF pools are flagged backfill-full.

## Terms used in this page

- **VKP pod**: the `vkp-*` pod in namespace `vkp`. The Veeam console talks to it, and it starts the data mover pods.
- **Data mover**: a `dm-backup-*` pod in namespace `vkp` that moves the data of one VM.
- **Restore point**: one backup of a VM at one moment.
- **Cordon and drain**: `oc adm cordon` stops new pods from being placed on a node. `oc adm drain` then evicts the pods that run on it. A running VM is live-migrated to another node.
- **DR hub**: the OpenShift cluster that runs Red Hat Advanced Cluster Management (ACM), the ODF Multicluster Orchestrator and the OpenShift DR Hub operator, and that decides where a DR-protected application runs.
- **ODF**: OpenShift Data Foundation, the Ceph-based storage of the cluster.
- **Near-full ratio**: the share of one Ceph disk (OSD) that, once used, makes `ceph health` report a near-full warning.
- **Backfill-full ratio**: the share of one OSD that, once used, stops Ceph from moving data onto that OSD to rebalance or recover. `ceph health` reports `OSD_BACKFILLFULL` and `POOL_BACKFILLFULL`.
- **Volume snapshot**: a point-in-time copy of a volume that the VKP pod takes before a data mover reads the disk.

## Pass conditions

- For each of the two VKP-pod restarts, the page records the session result, the session log and the state of the data mover and VKP pods.
- The first run after the failed runs is recorded as a full or an incremental run, and the repository holds the restore point of that run.
- After the drain, three nodes are `Ready`, the VMs run as before and the ODF health is `HEALTH_OK`.
- For the drain of a worker that runs only the data mover, the page records the drain result with and without `--force`, the job result and the next run.
- The page records whether a DR hub VM can be created in the lab, with the reason.
- With the ODF pool at the near-full warning, a job runs and its result and the pool health are recorded. After the fill data is deleted, the used capacity is compared with the starting value.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- `oc` and `virtctl` logged in to the cluster, `jq`, and the key `state/vbr-eval-key`.
- Access to the ODF toolbox pod `rook-ceph-tools` in namespace `openshift-storage`.
- Every object in this page is in the namespace `vbr-r21` or is the job `vbr-r21-job`. The drain and the VKP pod restart are the only actions on other objects.

## Step 1: Create the test VM and the job

Create the namespace and a Linux VM with a 30 GiB root disk on `ocs-storagecluster-ceph-rbd-virtualization`, then write 3 GiB of random data to it:

```bash
oc create ns vbr-r21
export SSH_PUBKEY="$(cat state/vbr-eval-key.pub)"
envsubst '${SSH_PUBKEY}' < examples/linux-vm.yaml \
  | sed -e 's/vbr-linux01/vbr-r21-vm1/g' -e 's/namespace: vbr-eval/namespace: vbr-r21/' | oc apply -f -
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-r21 vmi/vbr-r21-vm1 22" \
  veeam@vbr-r21-vm1 'sudo dd if=/dev/urandom of=/var/lib/vbr-marker/seed.bin bs=1M count=3072 status=none; sync'
```

In the console, create the job `vbr-r21-job` for `vbr-r21-vm1` with the repository `vbr131-ga-nfs-repo`, as in page 08. Click **Refresh** in the **Add Objects** window first, because a new VM does not show until the console collects the cluster data again. <!-- ev: r21-setup -->

![The summary of the job vbr-r21-job](../images/vbr-console/42-r21-job-summary.png)

Starting the job from PowerShell with `Get-VBRJob -Name vbr-r21-job | Start-VBRJob -RunAsync` returned `Starting`, and the session ended 7 seconds later with `Failed`. The session log read `Failed to create target for the job 'vbr-r21-job', targetType: 'VmbApiPolicyTempJob'`. The REST API of the backup server refused the job as well. `POST /api/v1/jobs/{id}/start` with the id of `vbr-load-1`, another job for ROVS VMs, returned `400` with `Specify job of supported platform type.`, and `GET /api/v1/jobs` did not list any job for ROVS VMs. Every run in this page was therefore started with **Start** in the console. <!-- ev: r21-ps-start --> <!-- ev: r14-rest -->

![The failed session of the PowerShell start](../images/vbr-console/42-r21-start-from-powershell-failed.png)

## Step 2: Restart the VKP pod during a run

List the pods in namespace `vkp`, start the job in the console, wait until a `dm-backup-*` pod runs, and delete the VKP pod:

```bash
oc -n vkp get pods -o wide
oc -n vkp delete pod <vkp pod>
```

The first attempt deleted `vkp-6d4c888544-4tlxl` about 40 seconds after the start. The data mover `dm-backup-mzdbg` had connected to the repository and logged `Starting instance backup session`, and had not yet logged a progress line. The new pod `vkp-6d4c888544-nprdb` was `1/1 Running` 17 seconds after the delete. The job ended `Failed` 3 seconds after the delete, with the log line `vbr-r21-vm1 : Veeam KubeVirt Proxy is unavailable` and the warning `Failed to download logs`. The data mover pod was gone at the first check, 6 seconds after the delete. <!-- ev: r14-run1 -->

The second attempt started a run and waited until the data mover `dm-backup-55fc7` had read 3.7 GB, which is 11 percent of the 30 GiB disk, then deleted `vkp-6d4c888544-nprdb`. The job ended `Failed` 2 seconds after the delete command, with the same log line, the warning `Failed to download logs` and the load line `Source 2% > Proxy 2% > Network 0% > Target 99%`. The data mover kept running after the VKP pod ended. The new pod `vkp-6d4c888544-wgk65` was `1/1 Running` 48 seconds after the delete, and at start it logged `Found orphaned datamover pods, cleaning up`, `Failed to finalize backup on orphaned pod` and `Orphaned backup pod deleted`. The data mover pod was gone 67 seconds after the delete. <!-- ev: r14-run2 -->

The job did not resume and did not retry. Neither failed run left a restore point: the **Restore Points** window of the restore wizard listed one point after the third run, and that point was the third run. <!-- ev: r14-run3 -->

Start the job a third time. It ended `Success` after 11 minutes 49 seconds. It processed 3.9 GB, read 3.9 GB and transferred 3.7 GB (1.1x), so it was a full backup, and the 3.5 GB that the second attempt had sent was not reused. The restore point in the repository was of type `Full (R)`. <!-- ev: r14-run3 -->

![The third run of the job and its result](../images/vbr-console/42-r21-r14-run3-result.png)

![The restore points of the VM after the third run](../images/vbr-console/42-r21-r14-restore-points.png)

Two volume snapshots from the killed runs stayed in the namespace after later runs ended with `Success`:

```bash
oc -n vbr-r21 get volumesnapshot
```

The list held `vkp-csi-snap-76vjsmjqjhxmwk5r` from the second attempt and, after Step 3, `vkp-csi-snap-pxffp7nfzfpnvqqv` from the run that the drain stopped. Both were `READYTOUSE true` 43 and 13 minutes after their creation, after the successful runs that followed. The run of the first attempt left no snapshot. <!-- ev: r14-snaps -->

## Step 3: Drain the worker node that hosts the VM

Record the nodes, the VM states and the ODF health, and read where the VM and the VKP pod run:

```bash
oc get nodes
oc get vm -A --no-headers | awk '{print $4}' | sort | uniq -c
oc -n vbr-r21 get vmi -o wide
oc -n vkp get pods -o wide
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph health
```

The three workers were `Ready`, 24 VMs ran and 1 VM was stopped, and `ceph health` was `HEALTH_OK`. The VM `vbr-r21-vm1` and the pod `vkp-6d4c888544-wgk65` ran on the worker `my-worker-node`, which also ran four OSD pods and one monitor. <!-- ev: r04-before -->

Add 1.5 GiB of new random data to the VM, start the job in the console, and about 50 seconds after the start cordon and drain that worker:

```bash
NODE=my-worker-node
oc adm cordon $NODE
oc adm drain $NODE --ignore-daemonsets --delete-emptydir-data --timeout=20m
```

The drain ended with exit code 0 after 3 minutes 33 seconds. It evicted 135 pods, and the admission webhook of KubeVirt denied the eviction of each VM launcher pod until the VM had migrated, which `oc` retried 436 times. The drain live-migrated 23 VMs: the cluster listed 23 `kubevirt-evacuation-*` migration objects, all `Succeeded`. `vbr-r21-vm1` moved to the worker `...-00000549` and stayed `Ready`. After the drain 24 VMs ran and 1 was stopped, as before. <!-- ev: r04-drain -->

The job ended `Failed` 82 seconds after the start with `vbr-r21-vm1 : Veeam KubeVirt Proxy is unavailable`. The VKP pod was one of the evicted pods: the new pod `vkp-6d4c888544-r5w8b` was created at about 09:17:08 UTC, the job failed at 09:17:11 UTC, and the VM was still on the drained worker at 09:17:23 UTC. The VM had not migrated when the job failed, so this run does not show what a live migration does to a running data mover. The data mover `dm-backup-4jdsg` ran on another worker and was stopped by the new VKP pod about 30 seconds after the VKP pod started, with the same orphan-cleanup log lines as in Step 2. <!-- ev: r04-job -->

While the node was drained, `ceph health` reported `1/3 mons down`, `4 osds down` and `Degraded data redundancy: 39208/117624 objects degraded (33.333%)`. Uncordon the node. All nodes were `Ready` at once and `ceph health` returned to `HEALTH_OK` 69 seconds later. <!-- ev: r04-ceph -->

```bash
oc adm uncordon $NODE
oc get nodes
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph health
```

Start the job again. It ended `Success` after 6 minutes 8 seconds. It processed 5.4 GB and transferred 1.5 GB (3.5x), which is the 1.5 GiB of new data, so it was an incremental run. <!-- ev: r04-next -->

![The next run after the drain](../images/vbr-console/42-r21-r04-next-run-result.png)

## Step 4: Check whether a DR hub VM can be created

A DR hub is the cluster on which ACM, the ODF Multicluster Orchestrator and the OpenShift DR Hub operator are installed. Red Hat's training material says: "Hub cluster is where ACM, ODF Multisite-orchestrator and ODR Hub controllers are installed", and that the `DRPlacementControl` API exists once the hub operator is installed. The OpenShift DR Cluster operator runs on each managed cluster that holds the protected application. [Red Hat: ODF Regional DR with ACM](https://red-hat-storage.github.io/ocs-training/training/ocs4/odf4-multisite-ramen.html) <!-- ev: r12-hub -->

Read what the cluster holds:

```bash
oc get drpolicy,drcluster,multiclusterhub -A
oc get crd | grep -E "drpolicies|drclusters|drplacementcontrols|multiclusterhubs|managedclusters.cluster"
oc get volumereplicationgroups.ramendr.openshift.io -A
oc -n openshift-dr-system get pods
oc get csv -A | grep odr-cluster
```

The cluster is a managed cluster and not a hub. The first command failed with `the server doesn't have a resource type "drpolicy"`, and the second listed no CRD. The cluster ran the pods `ramen-dr-cluster-operator` in `openshift-dr-system` and the ACM agents `klusterlet` and `klusterlet-addon-*`, and the CSV `odr-cluster-operator.v4.21.15-rhodf` was installed. The ConfigMap `ramen-dr-cluster-operator-config` named two S3 profiles, for `my-rovs-cluster` and `my-dr-cluster`, so the cluster is a peer of `my-dr-cluster` and holds no hub. No `VolumeReplicationGroup` existed. <!-- ev: r12-cluster -->

A DR hub VM was not created, because a hub needs the ACM and ODF hub operators, which are new operators, and a hand-made `VolumeReplicationGroup` would start RBD mirroring to the other cluster `my-dr-cluster` and write to its shared S3 bucket. Both are changes beyond `vbr-r21`. The backup and restore of a DR-protected VM is not tested. <!-- ev: r12-result -->

## Step 5: Fill the ODF pool to the near-full ratio

Read the capacity and the ratios before you write anything. The test stops at the first near-full warning and must never go over 88 percent used:

```bash
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph df
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd dump | grep ratio
```

The pool held 319 GiB of 84 TiB raw, which is 0.37 percent, and `ceph health` was `HEALTH_OK`. The ratios were `nearfull_ratio 0.75`, `backfillfull_ratio 0.8` and `full_ratio 0.85`. The cluster sets these ratios lower than the Ceph defaults of 0.85, 0.90 and 0.95, so the near-full warning came before 88 percent and the 88 percent limit was never in reach. <!-- ev: r11-start -->

Create twelve thin 5 Ti volumes on the class `ocs-storagecluster-ceph-rbd` and twelve pods that write zeros to them with `dd`:

```bash
oc apply -f examples/r21-fill.yaml
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd df
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph health detail
```

The pods wrote 2.0 GiB/s of client data. A watch loop read `ceph osd df` and `ceph health detail` every 4 to 10 seconds and deleted the pods when `ceph health` showed `OSD_NEARFULL` or any other check that is not one of the muted `AUTH_INSECURE_*` checks. The pool filled unevenly: while the pool grew, the autoscaler raised the placement groups of the block pool from 32 to 177, and the fullest OSD ran at 3.5 times the use of the emptiest one. The first near-full warning came 1 hour 46 minutes after the start. At that moment the raw use was 40 TiB, which is 47.97 percent, and `osd.11` held 75.46 percent. `ceph health` read `HEALTH_WARN 1 nearfull osd(s); 4 pool(s) nearfull`, and no other check appeared. <!-- ev: r11-peak -->

Add 300 MiB of new data to the VM and start the job in the console. The job ended `Success` after 5 minutes 34 seconds with 0 warnings and 0 errors. It processed 5.7 GB and transferred 309.1 MB (18.8x), so it was an incremental run, and the bottleneck was the source. `osd.11` stayed at 75.5 percent and `ceph health` stayed at the same two near-full warnings during the run. <!-- ev: r11-job -->

![The job that ran while the pool was near full](../images/vbr-console/42-r21-r11-job-near-full.png)

The VKP pod created the volume snapshot `vkp-csi-snap-zvfx2q4p6pp455qm` of the root volume, and it was `READYTOUSE true` while the data mover ran. The run created no clone volume: the namespace held only the root volume `vbr-r21-vm1-root` and the twelve fill volumes. The snapshot was gone after the run, and the two snapshots from Step 2 and Step 3 were still there. <!-- ev: r11-snapshot -->

Delete the fill data and watch the capacity:

```bash
oc -n vbr-r21 delete pod -l app=r21-fill
oc -n vbr-r21 delete pvc fill1 fill2 fill3 fill4 fill5 fill6 fill7 fill8 fill9 fill10 fill11 fill12
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph df
```

The raw use fell from 47.85 percent to 0.42 percent in 14 minutes, and `ceph health` was `HEALTH_OK` at the end. After the namespace was deleted the pool held 343 GiB, which is 0.40 percent. That is 24 GiB more than the 319 GiB before the fill. The block pool was still merging placement groups, 143 against a target of 32, and the RBD trash held 9 images. Other users also write to this pool, so the 24 GiB is not attributed to the test. <!-- ev: r11-after -->

### Back up and restore with the pool at the backfill-full ratio

The backfill-full ratio is 0.8. Reaching it by writing data would need about 66 TiB of raw use on this pool, so this check lowers the ratios below the current use instead. Ceph then marks the OSDs and pools backfill-full, the same flags it sets when the data grows to the ratio. Ceph describes the backfill-full ratio as the use at which "an OSD is considered too full to backfill", and states that only the full ratio blocks new writes ([Monitor Config Reference, Storage Capacity](https://docs.ceph.com/en/latest/rados/configuration/mon-config-ref/)). <!-- ev: r15-ratios-cited -->

Lower the near-full and backfill-full ratios under the use of the fullest OSDs, and leave the full ratio at 0.85:

```bash
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd set-nearfull-ratio 0.010
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd set-backfillfull-ratio 0.012
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph health detail
```

`ceph health` read `HEALTH_WARN 6 backfillfull osd(s); 3 nearfull osd(s); 4 pool(s) backfillfull`, with all four pools, the block pool among them, under `POOL_BACKFILLFULL`. <!-- ev: r15-flags -->

Start the job `vbr-demo-first` for the VM `vbr-t62rst01` in the console. The job ended `Success` after 1 minute 37 seconds. The VKP pod created a volume snapshot of the root volume and a data mover pod, as in a run on a healthy pool. <!-- ev: r15-job -->

![The job vbr-demo-first running while the pools were backfill-full](../images/vbr-console/42-bf-job-backfillfull.png)

Create an empty namespace with `oc create namespace vbr-bf-restore`, then restore `vbr-t62rst01` from the new restore point with **Entire VM > Red Hat OpenShift Virtualization** and **Restore to a new location, or with different settings**, as in [Choose Veeam restore targets for ROVS VM backups](30-restore-targets.md). Select the namespace `vbr-bf-restore` on the **Cluster** page, keep the storage class `ocs-storagecluster-ceph-rbd-virtualization`, and tick **Power on target VM after restoring**. The restore wrote a new 30 GiB volume into the block pool and ended `Success` after 46 seconds. The VM started, and its guest agent connected. `ceph health` showed the same three warnings and no new check. <!-- ev: r15-restore -->

Put the ratios back and delete the namespace:

```bash
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd set-backfillfull-ratio 0.8
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd set-nearfull-ratio 0.75
oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph health
oc delete namespace vbr-bf-restore
```

The ratios read 0.75, 0.8 and 0.85 again, and `ceph health` was `HEALTH_OK`. <!-- ev: r15-revert -->

## Step 6: Drain a worker that runs only the data mover

Step 3 drained the worker that ran the VKP pod. This step drains a worker that runs the VM and the data mover pod, but not the VKP pod. Here the job protected one VM, `vbr-linux02` in the namespace `vbr-eval`, and the VKP pod started one data mover pod, `dm-backup-r7qf8`, on the worker of that VM. <!-- ev: r14-setup -->

Find the workers of the VKP pod and of the VM:

```bash
oc -n vkp get pods -o wide
oc get vmi -A -o wide
```

If the VM runs on the worker of the VKP pod, cordon that worker and the other worker without the VM, start the VM, and uncordon them once it runs, so that the VM starts on the remaining worker. Start the job of the VM in the console. About 30 seconds after the start, cordon and drain the worker of the VM, which you set as `NODE`:

```bash
NODE=<worker of the VM>
oc adm cordon $NODE
oc adm drain $NODE --ignore-daemonsets --delete-emptydir-data --timeout=20m
```

The drain ended with exit code 1 after 6 seconds, with `cannot delete Pods that declare no controller (use --force to override): vkp/dm-backup-r7qf8`. It evicted no pod, and the backup continued. <!-- ev: r14-plain -->

Run the drain again with `--force`:

```bash
oc adm drain $NODE --ignore-daemonsets --delete-emptydir-data --force --timeout=20m
```

The drain evicted `dm-backup-r7qf8` and ended with exit code 0 after about 60 seconds. The VM live-migrated to another worker in 21 seconds and kept running. The job ended `Failed` 77 seconds after the start, with `vbr-linux02 : rpc error: code = Unavailable desc = error reading from server: EOF`. The VKP pod stayed on its worker and did not restart. <!-- ev: r14-force -->

Uncordon the worker with `oc adm uncordon $NODE` and read `ceph health` as in Step 3. It returned to `HEALTH_OK` about 70 seconds after the drain ended. The next run of the job ended `Success` after 1 minute 53 seconds. <!-- ev: r14-next -->

## Next steps

- Delete the job `vbr-r21-job` in the console and its backup under **Home > Backups > Disk**.
- Delete the namespace with `oc delete ns vbr-r21`. The volume snapshots and the fill volumes go with it.
- Delete the VM of Step 6 with `oc delete vm`, and the job of Step 6 and its backup in the console.
- [Check Veeam backup of ROVS VM specs and large disks](24-vm-specs-and-large-disks.md) records the pool use before this test.

## Where these come from

- [OpenShift Regional Disaster Recovery with Advanced Cluster Management](https://red-hat-storage.github.io/ocs-training/training/ocs4/odf4-multisite-ramen.html)
