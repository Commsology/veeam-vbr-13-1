# Restore an entire VM to a new name with Veeam on ROVS
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Restore a backed-up ROVS VM into a new VM in the same namespace with the Veeam console, then check on the cluster that the new VM runs and reads cleanly.

Time: 30 minutes.

![The Veeam server reads the restore point of vbr-linux01 from the repository vbr131-ga-nfs-repo and creates the VM vbr-linux01-restored in the namespace vbr-eval on the ROVS cluster.](../images/overview/09-restore-entire-vm.drawio.svg)

Diagram: the restore point, the Veeam server and the new VM. [Download the editable SVG](../images/overview/09-restore-entire-vm.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The restored VM, created in Step 5 and checked in Step 6.

## What you will learn

- How to start the Entire VM Restore wizard for a ROVS VM.
- How to restore to a new name so the original VM keeps running.
- How to check the restored VM on the cluster.

## Terms used in this page

- **Entire VM restore**: a restore that rebuilds a whole VM, with all its disks, from a restore point.
- **Restore point**: one backup of a VM at one moment.
- **New location restore**: a restore to a different cluster, namespace, name or network than the original.

## Pass conditions

- The restore session ends with `Success`.
- A new VM `vbr-linux01-restored` runs in namespace `vbr-eval`.
- `scripts/lib/guest-health.sh` on the new VM reports `read_errors=0` and all counters 0.

## Before you begin

- A successful run of job `vbr-eval-nfs` from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- The Veeam console open on the backup server.

## Step 1: Launch the restore wizard

In the Veeam console, open the **Home** view and select **Backups**. Expand the backup `vbr-eval-nfs` and select the newest `vbr-linux01` entry. Click **Entire VM** on the ribbon and select **Red Hat OpenShift Virtualization**. <!-- ev: restore-launch -->

The wizard opens on the **Virtual Machines** page with the newest restore point selected. Click **Next**. Veeam validates the source items before the next page opens.

The screenshots on this page show the same wizard for a later restore of the VM `vbr-t59rst01`. The pages and fields are the same.

![The Backup tab of the ribbon with Entire VM open and Red Hat OpenShift Virtualization in its list.](../images/vbr-console/09-entire-vm-menu.png)

![The Virtual Machines page of the Entire VM Restore wizard with one VM, 30.0 GB, and its newest restore point.](../images/vbr-console/09-wizard-vms.png)

## Step 2: Choose the restore mode

At the **Restore Mode** step, select **Restore to a new location, or with different settings** and click **Next**. <!-- ev: restore-mode -->

![The Restore Mode page with Restore to a new location, or with different settings selected.](../images/vbr-console/09-wizard-restore-mode.png)

## Step 3: Check the cluster, storage and namespace

The **Cluster** page lists `my-rovs-cluster` and namespace `vbr-eval` as defaults. The **Storage** page lists the disk on `ocs-storagecluster-ceph-rbd-virtualization`. Click **Next** on both pages. <!-- ev: restore-cluster -->

![The Cluster page with the VM, its namespace and the cluster my-rovs-cluster.](../images/vbr-console/09-wizard-cluster.png)

![The Storage page with the root disk of 30.0 GB on the storage class ocs-storagecluster-ceph-rbd-virtualization.](../images/vbr-console/09-wizard-storage.png)

## Step 4: Name the VM

On the **Name** page, select the VM and click **Name...**. In the **Set name to** box enter `vbr-linux01-restored` and click **OK**. A name has at most 63 characters, from a-z, 0-9 and `-`, and does not start or end with `-`. <!-- ev: restore-name -->

![The Change Name window with a new VM name in Set name to.](../images/vbr-console/09-wizard-name-dialog.png)

## Step 5: Finish the wizard

Click **Next** on the **Network** and **Reason** pages. The **Summary** page shows the original name, new name, restore point, target cluster, target namespace, storage and network mapping. Select **Power on target VM after restoring** and click **Finish**. <!-- ev: restore-finish -->

![The Network page mapping Default Pod Network to Default Pod Network.](../images/vbr-console/09-wizard-network.png)

![The Summary page with the original and new name, restore point, target cluster, namespace, storage and network, and Power on target VM after restoring selected.](../images/vbr-console/09-wizard-summary.png)

![The Restore session window with status Success and the steps from Session started to Session finished.](../images/vbr-console/09-restore-success.png)

## Step 6: Check the restore on the cluster

The **Restore session** window shows `Success`. On the cluster, run:

```bash
oc get vm,vmi -n vbr-eval | grep restored
./scripts/lib/guest-health.sh vbr-eval vbr-linux01-restored state/vbr-eval-key
```

The VM is `Running` with `READY True`. The health script prints `read_errors=0` and every counter at 0. The file `/var/lib/vbr-marker/root.txt` in the restored VM holds `vbr-marker vbr-linux01 root v1`, the same text as in the original VM. <!-- ev: restore-result -->

The same wizard restored the three-disk Linux VM `vbr-multi01` to `vbr-multi01-restored` and the Windows Server 2022 VM `vbr-win01` to `vbr-win01-restored` in the same namespace. Both sessions ended with `Success`, after 3 minutes 21 seconds and 16 minutes 59 seconds. <!-- ev: restore-matrix -->

## Next steps

Delete the restored VM when you no longer need it. Then continue with the next test page.

## Where these come from

- [Step 1. Launch Entire VM Restore Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_launch.html)
- [Step 3. Choose Restore Mode](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_mode.html)
- [Step 4. Specify Target Cluster](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_target_cluster.html)
- [Step 6. Specify VM Name](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_vm_name.html)
- [Step 9. Finish Working with Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_summary.html)
