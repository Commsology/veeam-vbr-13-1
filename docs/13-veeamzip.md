# Back up a ROVS VM with VeeamZIP without a backup job
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Create a one-off full backup of a ROVS VM with VeeamZIP in the Veeam console, then restore it to a new VM and check the result on the cluster.

Time: 30 minutes.

![VeeamZIP writes a one-off full backup of the VM vbr-linux03 to the Default Backup Repository. A restore from it creates the VM vbr-linux03-from-zip.](../images/overview/13-veeamzip.drawio.svg)

Diagram: the VM, the one-off backup and the restored VM. [Download the editable SVG](../images/overview/13-veeamzip.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The one-off backup, made in Steps 1 and 2.
2. The VM restored from it in Step 4.

## What you will learn

- How to back up a VM without creating a job.
- Where VeeamZIP backups appear in the console.
- How to restore a VM from a VeeamZIP backup.

## Terms used in this page

- **VeeamZIP**: a Veeam feature that creates a full backup of one or more VMs without a backup job.
- **Disk (Exported)**: the console node that lists VeeamZIP and exported backups.

## Pass conditions

- The VeeamZIP session ends with `Success`.
- The backup shows under **Backups > Disk (Exported)**.
- A VM restored from it runs and reports `read_errors=0`.

## Before you begin

- A running ROVS VM that is in no backup job. This page uses `vbr-linux03`.
- The cluster added in the Veeam console.

## Step 1: Start VeeamZIP

Open the **Inventory** view and expand **Virtual Infrastructure > Red Hat OpenShift Virtualization**. Select the cluster `my-rovs-cluster`. The working area lists the VMs of all namespaces. Select `vbr-linux03` and click **VeeamZIP** on the ribbon. <!-- ev: zip-procedure --> <!-- ev: inventory-cluster-node -->

## Step 2: Choose the destination

In the **VeeamZIP** window, keep **Backup repository** and select the Default Backup Repository. Click **OK**. The session runs in under a minute for a 30 GB VM and ends with `Success`. <!-- ev: zip-result -->

Veeam states in [Creating VeeamZIP Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_create_veeamzip.html): "You cannot configure retention settings for VeeamZIP backups created using the plug-in." The **VeeamZIP** window nevertheless shows the check box **Delete this backup automatically in:** with the value `1 week`. With **Backup repository** selected, the check box is cleared and greyed out. <!-- ev: zip-retention -->

![The VeeamZIP window with the greyed-out Delete this backup automatically check box](../images/vbr-console/13e-zip.png)

## Step 3: Find the backup

Open the **Home** view and select **Backups > Disk (Exported)**. Expand the backup `vbr-linux03_2026-11-11T101214`. It holds one restore point for `vbr-linux03`.

## Step 4: Restore from the backup

Select `vbr-linux03`, click **Entire VM** and select **Red Hat OpenShift Virtualization**. Follow the steps in [Restore an entire VM to a new name with Veeam on ROVS](09-restore-entire-vm.md) and use the name `vbr-linux03-from-zip`. Then run:

```bash
oc get vm,vmi -n vbr-eval | grep from-zip
./scripts/lib/guest-health.sh vbr-eval vbr-linux03-from-zip state/vbr-eval-key
```

The VM is `Running` with `READY True`, and the health script prints `read_errors=0` and every counter at 0. <!-- ev: zip-restore -->

## Next steps

Delete the restored VM when you no longer need it. Then continue with the next test page.

## Where these come from

- [Creating VeeamZIP Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_create_veeamzip.html)
