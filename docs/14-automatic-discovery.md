# Protect new ROVS VMs with a Veeam namespace backup job
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Create a Veeam backup job that selects a whole namespace, add a VM to the namespace, and check that the next run protects the new VM without a job edit.

Time: 30 minutes.

![In the cluster my-rovs-cluster, the namespace vbr-disc holds the VMs vbr-disc01 and vbr-disc02. The job vbr-eval-disc takes the namespace as its source and writes to the repository vbr131-ga-nfs-repo.](../images/overview/14-automatic-discovery.drawio.svg)

Diagram: the namespace, its two VMs and the job that protects them. [Download the editable SVG](../images/overview/14-automatic-discovery.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. `vbr-disc01`, created in the namespace `vbr-disc` (Step 1).
2. `vbr-disc02`, added in Step 3. The job protects it after a rescan, with no edit to the job (Step 4).
3. The job `vbr-eval-disc`, which takes the namespace as its source (Step 2).

## What you will learn

- How to select a namespace as the source of a job.
- When a new VM becomes part of the job.
- How to make Veeam see a new VM.

## Terms used in this page

- **Container**: a namespace used as a job source. The job protects the VMs in it.
- **Rescan**: a Veeam task that reads the VMs and namespaces of a cluster again.

## Pass conditions

- The job source is the namespace, not single VMs.
- After a rescan, a run of the unchanged job processes both VMs.

## Before you begin

- The cluster added in the Veeam console and the repository `vbr131-ga-nfs-repo`.
- `oc` signed in to the cluster, and the script `scripts/lib/new-linux-vm.sh`.

## Step 1: Create a namespace with one VM

```bash
./scripts/lib/new-linux-vm.sh vbr-disc vbr-disc01
```

## Step 2: Create a job on the namespace

In **Home**, right-click **Jobs** and select **Backup > Virtual machine**. Name the job `vbr-eval-disc`. At the **Virtual Machines** step click **Add**, click **Refresh**, search for `vbr-disc` and select the namespace row (the folder icon), not the VM. Keep the repository `vbr131-ga-nfs-repo`, the retention at 7 days and the schedule off. Tick **Run the job when I click Finish** and click **Finish**. The wizard text explains that containers change as VMs are added. <!-- ev: container-selection -->

## Step 3: Add a VM and run the job

```bash
./scripts/lib/new-linux-vm.sh vbr-disc vbr-disc02
```

Select the job and click **Start**. The session lists `vbr-disc01` only. <!-- ev: discovery-result -->

## Step 4: Rescan the cluster and run again

Open **Inventory**, select the cluster `my-rovs-cluster` and click **Rescan**. The rescan log reports `new VMs: 1`. Select the job and click **Start**. The session lists `vbr-disc01` and `vbr-disc02`, and ends with `Success`.

The job list keeps showing `Objects 1` for this job. <!-- ev: job-list-object-count -->

## Next steps

Delete the job and the namespace `vbr-disc` when you finish the test rounds. Then continue with the next test page.

## Where these come from

- [Step 3. Configure Backup Source Settings (KubeVirt plug-in)](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_vms.html)
