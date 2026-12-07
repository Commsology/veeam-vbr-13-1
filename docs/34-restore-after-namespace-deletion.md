# Restore a ROVS VM with Veeam after its namespace is deleted

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Delete the namespace of a backed-up ROVS VM, see Veeam fail to restore into it, create the namespace again and restore the VM with its data from backup.

Time: 45 minutes.

![The VM vbr-t34-vm in the namespace vbr-t34 is backed up by the Veeam server to the repository vbr131-ga-nfs-repo. The namespace is deleted, the first restore fails, and a restore into the recreated namespace succeeds.](../images/overview/34-restore-after-namespace-deletion.drawio.svg)

Diagram: the backup, the deleted namespace and the restored VM. [Download the editable SVG](../images/overview/34-restore-after-namespace-deletion.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The restored VM in the recreated namespace (Steps 5 and 6).

## What you will learn

- What the Entire VM Restore wizard does when the original namespace no longer exists.
- Which message Veeam gives when the namespace is missing.
- What the restore needs in the cluster before it succeeds.
- How to check that the restored VM holds the data from the backup.

## Terms used in this page

- **Namespace**: the OpenShift object that groups the VM, its data volume and other objects of one project. Deleting a namespace deletes everything in it.
- **Restore to the original location**: a restore of a VM to its original cluster, namespace and name, with its original settings.
- **Rescan**: a Veeam action that reads the clusters again and updates the inventory.

## Pass conditions

- `oc delete ns vbr-t34` removes the namespace and the VM in it.
- The first restore to the original location ends with `Failed` and the log names the missing namespace.
- After the namespace is created again, the second restore ends with `Success`, the VM runs, and the file `/var/lib/t34-marker.txt` holds `marker t34 v1`.

## Before you begin

- A cluster added to Veeam and the repository `vbr131-ga-nfs-repo`, as in [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- `oc` logged in to the cluster, and the script `scripts/lib/new-linux-vm.sh`.

## Step 1: Create a namespace with one VM and a marker

```bash
./scripts/lib/new-linux-vm.sh vbr-t34 vbr-t34-vm
```

Write a marker file in the guest and read it back. The VM `vbr-t34-vm` has a 30 GB root disk:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-t34 vmi/vbr-t34-vm 22" \
  veeam@vbr-t34-vm 'echo "marker t34 v1" | sudo tee /var/lib/t34-marker.txt; sync; cat /var/lib/t34-marker.txt'
```

The output is `marker t34 v1` twice, once from `tee` and once from `cat`. <!-- ev: n01-marker -->

## Step 2: Back up the VM

In **Home**, select **Backup Job > Virtual machine**. Name the job `vbr-t-t34`, add the VM `vbr-t34-vm` and keep the repository `vbr131-ga-nfs-repo`. The **Summary** page lists the name `vbr-t-t34`, the destination `vbr131-ga-nfs-repo` and the protected resource `vbr-t34-vm (my-rovs-cluster)`. Click **Finish**, select the job and click **Start**. <!-- ev: n02-job -->

![The Summary page of the job](../images/vbr-console/38-t34-summary.png)

The session ended with `Success` after 3 minutes 17 seconds. It processed 820 MB, transferred 594.3 MB and named `Target` as the bottleneck. <!-- ev: n03-run -->

![The finished backup session](../images/vbr-console/38-t34-run.png)

## Step 3: Delete the namespace

Delete only this namespace:

```bash
oc get ns vbr-t34
oc delete ns vbr-t34 --wait=true --timeout=300s
oc get ns vbr-t34
```

The delete returned `namespace "vbr-t34" deleted` after 48 seconds. The last command returns `Error from server (NotFound): namespaces "vbr-t34" not found`. The VM, its data volume and its pod went with the namespace. <!-- ev: n04-delete -->

## Step 4: Restore to the original location while the namespace is missing

In **Home > Backups > Disk** expand `vbr-t-t34`, select `vbr-t34-vm`, click **Entire VM > Red Hat OpenShift Virtualization** and click **Next**. The **Restore Mode** page has **Restore to the original location** selected. Click **Next**. Veeam shows `One or more VMs with the same name already exist in the target namespace. Before VM restore starts, the existing VMs will be removed. Do you want to proceed?` The inventory of Veeam still lists the deleted VM, because no rescan ran after the delete. Click **Yes**. <!-- ev: f01-stale -->

![The prompt about an existing VM with the same name](../images/vbr-console/38-t34-stale-prompt.png)

Click **Next** on the **Reason** page. The **Summary** page shows the target cluster `my-rovs-cluster`, the target namespace `vbr-t34` and the storage `root -> ocs-storagecluster-ceph-rbd-virtualization`. Select **Power on target VM after restoring** and click **Finish**. <!-- ev: f02-summary -->

![The Summary page of the restore to the original location](../images/vbr-console/38-t34-summary-restore.png)

The restore session `vbr-t34-vm` ended with `Failed` after 36 seconds, from 2:48:20 AM to 2:48:56 AM. The **Log** tab shows `Processing of restore parameters...` and then a red line `vbr-t34-vm : Failed to perform restore. namespaces "vbr-t34" not found`. `oc get ns vbr-t34` still returns `NotFound`, so the restore did not create the namespace. <!-- ev: f03-failed -->

![The failed restore session](../images/vbr-console/38-t34-failed.png)

## Step 5: Create the namespace and restore again

Create the namespace again and repeat the wizard from Step 4:

```bash
oc create ns vbr-t34
```

The restore session ended with `Success` after 2 minutes 26 seconds, from 2:52:13 AM to 2:54:39 AM. The **Log** tab lists `Restore in progress`, `Finalizing restore`, `Restore finished` and `Session finished at 11/13/2026 2:54:39 AM`. <!-- ev: g01-success -->

![The finished restore session](../images/vbr-console/38-t34-restored.png)

## Step 6: Check the restored VM

```bash
oc get vm,vmi -n vbr-t34
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-t34 vmi/vbr-t34-vm 22" \
  veeam@vbr-t34-vm 'cat /var/lib/t34-marker.txt; hostname'
```

The VM `vbr-t34-vm` shows `Running` and `True`, with the address `172.23.2.117`. The guest prints `marker t34 v1` and `vbr-t34-vm`. The data from before the delete is back. <!-- ev: g02-marker -->

Veeam documents the choice of location: [Step 3. Choose Restore Mode](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_mode.html) reads "choose whether you want to restore the selected VM to the original or to a custom location". <!-- ev: g03-cited -->

## Next steps

- Delete the throwaway namespace with `oc delete ns vbr-t34` and the job `vbr-t-t34` in **Home > Jobs > Backup** when you no longer need them.
- To restore into a namespace that exists, restore to a new location and choose that namespace in the **Cluster** step, as in [Choose Veeam restore targets for ROVS VM backups](30-restore-targets.md).

## Where these come from

- [Step 3. Choose Restore Mode](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_mode.html)
