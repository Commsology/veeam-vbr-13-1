# Measure Veeam backup and restore of 100 ROVS VMs

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Back up 100 ROVS VMs in one Veeam job, rescan a cluster of 124 to 224 VMs, restore three VMs at once and read the data mover pod use at 4 and 16 tasks.

Time: 3 hours, most of it waiting for the jobs.

![The Veeam server runs the job vbr-scale-job. Data mover pods in namespace vkp read up to 200 scale VMs in namespace vbr-scale and write to the repository vbr131-ga-nfs-repo.](../images/overview/37-scale-tests.drawio.svg)

Diagram: the job, the data mover pods, the scale VMs and the repository. [Download the editable SVG](../images/overview/37-scale-tests.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The job vbr-scale-job, which backs up 100 VMs (Step 3).
2. The scale VMs, created in steps of 25 (Step 2).

## What you will learn

- How long one Veeam job takes for 100 small VMs, and which Veeam stage is the bottleneck.
- Whether a cluster rescan ends with `Success` when the cluster holds more than 160 VMs.
- How many data mover pods Veeam runs at the same time, which setting controls that number, and how much CPU and memory the pods use.
- How long three VMs take to restore at once to new names.
- Which limits of the cluster a run of 200 VMs approaches.

## Terms used in this page

- **VKP**: Veeam KubeVirt Proxy, the component in the cluster that takes the snapshots and starts the data mover pods.
- **Data mover**: a `dm-backup-*` or `dm-restore-*` pod in namespace `vkp` that moves the data of one VM.
- **Task**: one unit of work that Veeam counts against a limit, here one VM processed by a data mover.
- **Golden PVC**: one volume that holds the VM image once. Every scale VM clones its root disk from it.
- **Scale VM**: a VM in namespace `vbr-scale` named `scale-001` to `scale-200`, created only for this page.
- **CSI clone**: a clone that the storage driver makes inside the Ceph pool. The clone shares blocks with its source until the VM writes to it.

## Pass conditions

- The job `vbr-scale-job` ends with `Success` for 100 of 100 VMs.
- The three rescans with 124, 174 and 224 VMs in the cluster end with `Success`.
- With the server limit at 16, `oc get pods -n vkp` lists 16 `dm-backup-*` pods at once.
- The three restore sessions end with `Success` and the three restored VMs run.
- After the delete script, namespace `vbr-scale` does not exist and `oc get pv` lists no volume of it.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md). The cluster is shared with other tenants, so run the steps only while the three workers are healthy.
- `oc` logged in to the cluster, and `jq`.
- The scripts `scripts/scale-create-vms.sh` and `scripts/scale-delete-vms.sh` from this repository.
- The objects created in this page are in namespace `vbr-scale` and the job `vbr-scale-job`.

## Step 1: Record the cluster capacity

Record what the three workers and the Ceph pool hold before the test, so that every later number has a base:

```bash
oc adm top nodes
oc describe nodes | grep -E "^Name:|Non-terminated|cpu |memory "
oc -n openshift-storage get cephcluster -o jsonpath='{.items[0].status.ceph.capacity}{"\n"}'
```

Each worker allows 63,760m CPU, about 487 GiB memory and 250 pods. Before the test the three workers held requests of 47%, 47% and 48% of CPU, 36%, 14% and 14% of memory, and 189, 115 and 80 pods. The Ceph pool held 328,426,524,672 bytes of 92,178,013,519,872 bytes, which is 0.36%. <!-- ev: sc01-capacity -->

The create script stops when any of these is true: ODF raw use reaches 70%, memory requests on a worker reach 80%, CPU requests on a worker reach 85%, pods on a worker reach 90% of the pod allowance, a node is not `Ready`, or a pod in the cluster is `Evicted`. It exits with code 2 and creates nothing more.

## Step 2: Create the scale VMs in steps of 25

The script clones every root disk from one golden PVC, which it creates once from the container image `quay.io/kubevirt/cirros-container-disk-demo`. Each VM has 1 vCPU, 128 MiB of guest memory and a 1 GiB Block PVC on `ocs-storagecluster-ceph-rbd-virtualization`. Run the script once for each step and read the check that it prints at the end:

```bash
scripts/scale-create-vms.sh 1 25
scripts/scale-create-vms.sh 26 50
```

Continue with `51 75`, `76 100` and so on. The launcher pod of a scale VM requests 100m CPU and 405,760Ki memory. Every step of 25 VMs reached `Running` in 38 to 57 seconds. At 100 VMs the Ceph pool held 0.37% and the workers held CPU requests of 50%, 53% and 54%. <!-- ev: sc02-create -->

The run went to 200 VMs, where the pool held 0.40%, memory requests peaked at 41% on one worker and CPU requests at 59%. One worker held 245 of its 250 pods, which is 98% of the pod allowance. VMs 101 to 200 were deleted after the rescans in Step 4 for that reason. The script in this repository also stops at 90% of the pod allowance. <!-- ev: sc03-limits -->

## Step 3: Back up 100 VMs in one job

In the console, open **Home > Jobs**, click **Backup Job > Virtual machine...**, name the job `vbr-scale-job`, click **Add...**, type `scale-` in the search box, press Ctrl+A in the list and click **OK**. The **Virtual Machines** page lists 100 VMs with a total size of 100 GB. Select the repository `vbr131-ga-nfs-repo`, keep the retention of 7 days, leave the schedule off, leave **Run the job when I click Finish** cleared and click **Finish**. Select the job and click **Start**.

![The 100 scale VMs in the new backup job](../images/vbr-console/41-s01-job-vms.png)

The job started at 12:27:13 PM and finished at 12:56:13 PM, which is 29 minutes. All 100 VMs ended with `Success`, with 0 warnings and 0 errors. The job processed 52 GB, transferred 1.9 GB and reported a processing rate of 31 MB/s. With 4 tasks at a time, that is an average of 70 seconds for each VM (29 minutes times 4 tasks, divided by 100 VMs). <!-- ev: sc04-job -->

![The finished job with 100 VMs at Success](../images/vbr-console/41-s01-job-done.png)

The **Statistics** window ends with the line `Load: Source 99% > Proxy 8% > Network 0% > Target 41%` and the line `Primary bottleneck: Source`. Veeam describes the four stages in [Analyzing Performance Bottlenecks](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_job_bottlenecks.html): Source reads the disk, Proxy processes the data, Network sends it and Target writes it. <!-- ev: sc05-bottleneck -->

![The load and primary bottleneck lines of the job](../images/vbr-console/41-s01-bottleneck.png)

The repository `vbr131-ga-nfs-repo` showed 41 GB used before the job and 43.3 GB after three runs of it. <!-- ev: sc06-space -->

## Step 4: Rescan the cluster with more VMs

In **Backup Infrastructure**, open **Managed Servers > Red Hat OpenShift Virtualization > Red Hat OpenShift Virtualization Servers**, select `my-rovs-cluster` and click **Rescan**. The rescan window lists the number of discovered VMs. The cluster holds 24 VMs that are not scale VMs.

| Scale VMs | Discovered VMs | Rescan result | Rescan time |
|---|---|---|---|
| 100 | 124 | `Success` | 5 s |
| 150 | 174 | `Success` | 9 s |
| 200 | 224 | `Success` | 10 s |

<!-- ev: sc07-rescan -->

![The rescan window with 224 discovered VMs](../images/vbr-console/41-s02-rescan-224.png)

The Veeam pages for the plug-in list limits in [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html). That page names no limit on the number of VMs in a scan. The same page states that Veeam connects to the VKP through HTTP-based routes, and `oc get route -n vkp` shows that this route has no `haproxy.router.openshift.io/timeout` annotation. Red Hat describes the annotation in [How HAProxy router settings affect middleware applications](https://developers.redhat.com/articles/2025/07/02/how-haproxy-router-settings-affect-middleware-applications): it sets a server-side timeout for the route. <!-- ev: sc08-scan-cited -->

## Step 5: Raise the task limit and read data mover use

The second and third runs of the job were incremental backups of the same 100 VMs. A data mover pod runs for each task. The first run used 4 data movers at a time, and 4 is the value of two settings: **Limit maximum concurrent tasks** on the repository and **Max concurrent tasks** on the server `my-rovs-cluster`. Veeam documents the second one in [Step 2. Specify Server Domain Name or IP Address](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_add_server_name.html): it is the maximum number of tasks that Veeam processes at the same time for backup and restore. <!-- ev: sc09-limits-cited -->

![The server settings with 4 concurrent tasks](../images/vbr-console/41-s04-server-tasks-4.png)

Raising the repository value to 16 changed nothing: the second run still showed 4 data mover pods at a time and took 27 minutes 45 seconds. Raising the server value to 16 with **Edit Server** gave 16 pods at a time, and the third run took 14 minutes 47 seconds. Both runs ended with 100 `Success`, transferred 2 MB and ended with `Primary bottleneck: Source`. <!-- ev: sc10-tasks -->

![The server settings with 16 concurrent tasks](../images/vbr-console/41-s04-server-tasks-16.png)

Read the pods and their use while the job runs:

```bash
oc get pods -n vkp
oc adm top pod -n vkp
```

![The job with 16 data movers running](../images/vbr-console/41-s04-16-running.png)

A data mover pod requests 1500m CPU and 500Mi memory and has limits of 3 CPU and 2Gi memory. The table lists the use that `oc adm top pod -n vkp` reported in samples taken every 10 to 15 seconds.

| Tasks | Pod samples | Data mover CPU, median and peak | Data mover memory, median and peak | VKP pod peak |
|---|---|---|---|---|
| 4 | 187 | 27m and 105m | 117Mi and 176Mi | 19m and 46Mi |
| 16 | 464 | 3m and 119m | 81Mi and 119Mi | 24m and 54Mi |

<!-- ev: sc11-datamover -->

With 16 data movers the requests of the pods added about 24 CPU cores and 8,000Mi of memory. The CPU requests of the three workers rose from 47% to 65%, 65% and 66%, and the memory requests peaked at 39%, 18% and 18%. The load line of the third run was `Source 99% > Proxy 15% > Network 0% > Target 66%`. <!-- ev: sc12-requests -->

![The load line of the run with 16 tasks](../images/vbr-console/41-s04-16-bottleneck.png)

## Step 6: Restore three VMs at once

In **Home > Backups > Disk**, select `scale-068` under `vbr-scale-job` and click **Entire VM > Red Hat OpenShift Virtualization**. Click **Add...** twice to add `scale-069` and `scale-070` with the search box of the **Backup Browser**. Click **Next**, select **Restore to a new location, or with different settings** and click **Next** on the **Cluster** and **Storage** pages. On the **Name** page, select the three VMs with Shift+Down, click **Name...**, select **Add suffix** with the value `-restored` and click **OK**. Click **Next** on the **Network** and **Reason** pages, select **Power on target VM after restoring** and click **Finish**.

![The three VMs in the restore wizard](../images/vbr-console/41-s03-vms.png)

![The summary page of the restore of three VMs](../images/vbr-console/41-s03-summary.png)

Veeam started three restore sessions at 2:19 PM and all three ended with `Success` at 2:20 PM. The session of `scale-070` ran from 2:19:43 PM to 2:20:34 PM. Three `dm-restore-*` pods ran at the same time. The VMs `scale-068-restored`, `scale-069-restored` and `scale-070-restored` were all `Running` by 2:21 PM. Veeam documents the behaviour in [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_entire_restore.html): the VMs of one restore session are processed in parallel. <!-- ev: sc13-restore -->

![The three restore sessions at Success](../images/vbr-console/41-s03-sessions.png)

## Step 7: Read the results

| Test | Size | Result | Time | Bottleneck |
|---|---|---|---|---|
| Backup, 4 tasks | 100 VMs | 100 `Success` | 29 min | Source 99% |
| Backup, 4 tasks, incremental | 100 VMs | 100 `Success` | 27 min 45 s | Source 99% |
| Backup, 16 tasks, incremental | 100 VMs | 100 `Success` | 14 min 47 s | Source 99% |
| Cluster rescan | 124, 174, 224 VMs | `Success` | 5 s, 9 s, 10 s | not shown |
| Restore, 3 VMs at once | 3 VMs | 3 `Success` | 51 s for `scale-070` | not shown |

<!-- ev: sc14-summary -->

## Next steps

- Delete every scale VM, restored VM and volume with `scripts/scale-delete-vms.sh --yes`. Without `--yes` the script prints the plan and deletes nothing. It refuses to run unless the `oc` context matches the cluster name and `NS` starts with `vbr-scale`. With `--yes` it deletes namespace `vbr-scale`, waits until it is gone and prints the Ceph raw use. After the script, the pool held 0.36% and the three workers held the same requests and pod counts as in Step 1.
- The job `vbr-scale-job` has no schedule and stays in **Home > Jobs > Backup**. Its backups stay on the repository until their retention of 7 days ends.
- Set **Max concurrent tasks** on the server and the repository back to 4 if you raised them.
- For the other limits of the plug-in, see [Check which ROVS VM settings Veeam backup refuses](36-documented-limits.md).

## Where these come from

- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- [Red Hat, read 2026-11-10](https://developers.redhat.com/articles/2025/07/02/how-haproxy-router-settings-affect-middleware-applications)
- [Step 2. Specify Server Domain Name or IP Address](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_add_server_name.html)
