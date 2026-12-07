# Restore a Veeam backup over the original ROVS VM

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Restore a ROVS VM from an older Veeam restore point to its original location, choose the power-on option, and read the restore session log in the console.

Time: 30 minutes.

![The Veeam server reads an older restore point of vbr-rlin02-s from the job vbr-t-ret and restores it over the VM vbr-rlin02-s in the namespace vbr-rtest on the ROVS cluster.](../images/overview/29-restore-original-location.drawio.svg)

Diagram: the older restore point and the VM that it replaces. [Download the editable SVG](../images/overview/29-restore-original-location.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The restore session, started in Steps 1 to 3 and read in Step 4.
2. The restored VM, checked on the cluster in Step 5.

## What you will learn

- How to pick a restore point other than the newest one.
- What Veeam does to the VM that already exists when you restore to the original location.
- What the power-on option does to the restored VM.
- What the restore session shows on its Reason, Parameters and Log tabs.

## Terms used in this page

- **Original location**: the cluster, namespace and VM name that the backed-up VM had. A restore to the original location keeps the name, the settings and the storage class.
- **Restore point**: one backup of a VM at one moment. A restore creates a VM from it.
- **Restore session**: the record that Veeam keeps for one restore, with its reason, parameters and log.

## Pass conditions

- The restore session of `vbr-rlin02-s` ends with `Success`.
- The restore point in the session parameters is the full restore point of 12:00:29 AM that was chosen.
- The VM `vbr-rlin02-s` in namespace `vbr-rtest` is new and has the status `Stopped`.

## Before you begin

- A backup of `vbr-rlin02-s` in the job `vbr-t-ret`, from [Test Veeam retention, health check and GFS on ROVS](28-retention-health-check-gfs.md). The VM `vbr-rlin02-s` in namespace `vbr-rtest` is a throwaway VM, because this page replaces it.
- `oc` logged in to the cluster.

## Step 1: Select a restore point

In the Veeam console, open **Home**, select **Backups > Disk**, expand `vbr-t-ret`, select `vbr-rlin02-s` and click **Entire VM > Red Hat OpenShift Virtualization**. The wizard opens on the **Virtual Machines** page with the newest restore point selected. <!-- ev: p01-default -->

![The Virtual Machines page with the newest restore point selected](../images/vbr-console/37-wizard-vms.png)

Select the VM and click **Point...**. The **Restore Points** window lists the restore points of the VM name `vbr-rlin02-s` under the backup jobs that hold them: `vbr-t-ret`, `vbr-t-fwd` and `vbr-t-quiesce2`. Each row shows its age, its type (`Full (R)` or `Increment (R)`) and its repository. Expand `vbr-t-ret`, select the `Full (R)` row of 12:00 AM and click **OK**. <!-- ev: p02-points -->

![The Restore Points window with the restore points of vbr-t-ret](../images/vbr-console/37-restore-points.png)

Veeam documents the same choice: [Step 2. Select Restore Point](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_select_vms.html) reads "By default, Veeam Backup & Replication uses the most recent valid restore point. However, you can restore the VM data to an earlier state."

## Step 2: Restore to the original location

Click **Next**. On the **Restore Mode** page, **Restore to the original location** is selected. Its text reads "Quickly initiate the restore of selected VM to its original location, with the original name and settings." The page has no cluster, storage, name or network step in this mode. <!-- ev: o01-mode -->

![The Restore Mode page with the original location selected](../images/vbr-console/37-restore-mode.png)

Click **Next**. Veeam shows a prompt because a VM with the same name exists in the target namespace: "One or more VMs with the same name already exist in the target namespace. Before VM restore starts, the existing VMs will be removed. Do you want to proceed?" Click **Show VMs**. The list holds `vbr-rlin02-s`, namespace `vbr-rtest`, cluster `my-rovs-cluster`. Click **Yes**. <!-- ev: o02-warning -->

![The prompt that the existing VM will be removed](../images/vbr-console/37-original-warning.png)

![The list of VMs that the restore removes](../images/vbr-console/37-original-show-vms.png)

Veeam describes the same sequence: [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_entire_restore.html) reads "Connects to the Veeam KubeVirt Proxy in the Red Hat OpenShift Virtualization cluster to power off and remove the backed-up VM from the cluster." <!-- ev: o03-cited -->

## Step 3: Finish the wizard with power-on cleared

On the **Reason** page enter `restore to original location test` and click **Next**. The **Summary** page shows the original name, the new name (the same), the restore point `11/13/2026 12:00:29 AM`, the target cluster `my-rovs-cluster`, the target namespace `vbr-rtest`, the storage `root -> ocs-storagecluster-ceph-rbd-virtualization` and the network mapping `Default Pod Network -> Default Pod Network`. <!-- ev: o04-summary -->

![The Summary page of the restore to the original location](../images/vbr-console/37-original-summary.png)

**Power on target VM after restoring** is cleared by default. Leave it cleared and click **Finish**. Veeam documents the option: [Step 9. Finish Working with Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_summary.html) reads "If you want to start the recovered VM as soon as the restore process completes, select the Power on target VM after restoring check box." <!-- ev: o05-poweron-off -->

## Step 4: Read the restore session

The **Restore session** window opens and has three tabs. The **Reason** tab shows the text that was entered. The **Parameters** tab has a **Destination** group with `Host` `my-rovs-cluster`, `Namespace` `vbr-rtest`, `Restored VM name` `vbr-rlin02-s` and `Target storage` `ocs-storagecluster-ceph-rbd-virtualization`, and a **Restore point** group with the date and time `11/13/2026 12:00:29 AM`. <!-- ev: s01-tabs -->

![The Parameters tab of the restore session](../images/vbr-console/37-session-parameters.png)

![The Reason tab of the restore session](../images/vbr-console/37-session-reason.png)

The **Log** tab lists these lines in order: `Session started at 11/13/2026 12:59:30 AM`, `Waiting for backup infrastructure resources availability`, `Processing of restore parameters...`, `Restore in progress`, `Finalizing restore`, `Restore finished` and `Session finished at 11/13/2026 1:02:21 AM`. The status is `Success`, 2 minutes 51 seconds after the start, for a VM with a 30 GB disk. <!-- ev: s02-log -->

![The Log tab of the finished restore session](../images/vbr-console/37-original-session-log.png)

## Step 5: Check the VM on the cluster

Run:

```bash
oc get vm vbr-rlin02-s -n vbr-rtest
oc get vm vbr-rlin02-s -n vbr-rtest -o jsonpath='{.spec.runStrategy}{"\n"}'
```

The VM has an age of a few minutes, not the age of the VM that it replaced, and the status `Stopped` with `READY` `False`. The run strategy is `Halted`. The VM is stopped because the power-on option was cleared. <!-- ev: o06-cluster -->

## Next steps

- Start the VM with `virtctl start vbr-rlin02-s -n vbr-rtest` when you need it.
- Continue with [Choose Veeam restore targets for ROVS VM backups](30-restore-targets.md).

## Where these come from

- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_entire_restore.html)
- [Step 9. Finish Working with Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_summary.html)
