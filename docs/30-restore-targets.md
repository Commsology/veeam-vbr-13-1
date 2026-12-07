# Choose Veeam restore targets for ROVS VM backups

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Restore a ROVS VM with two disks to a new name with a different storage class for one disk, and restore a VM to a different network, with the Veeam wizard.

Time: 30 minutes.

![The Veeam server restores the backup of vbr-rlin01 and vbr-rlin02-s through the Entire VM Restore wizard to a new VM, with a chosen storage class per disk, a different network, or a second ROVS cluster.](../images/overview/30-restore-targets.drawio.svg)

Diagram: the backups, the wizard and the three kinds of target it offers. [Download the editable SVG](../images/overview/30-restore-targets.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The two-disk restore with a storage class per disk (Steps 2 to 5).
2. The restore to a different network (Step 6).
3. The restore to a second ROVS cluster (Step 7).

## What you will learn

- Which choices the Entire VM Restore wizard offers for the cluster, namespace, storage class, name and network.
- What happens when you choose a storage class for one disk of a VM with two disks.
- What the power-on option does to the new VM.
- Which network a restored VM can be connected to.
- What a restore to a second ROVS cluster needs from the network.

## Terms used in this page

- **New location restore**: a restore to a different cluster, namespace, name, storage class or network than the original. The wizard shows the **Cluster**, **Storage**, **Name** and **Network** pages in this mode.
- **Storage class**: the OpenShift object that sets which storage backs a disk. The wizard sets one storage class for each disk.
- **Network attachment**: the OpenShift definition that connects a VM interface to a network. The wizard lists the networks of the cluster.

## Pass conditions

- The restore of `vbr-rlin01` with the new name `vbr-rlin01-d3` ends with `Success`, and the VM runs with its `root` disk on `ocs-storagecluster-ceph-rbd-virtualization` and its `vbr-rlin01-hot1` disk on `ocs-storagecluster-ceph-rbd`.
- The restore of `vbr-rlin02-s` with the new name `vbr-rlin02-x` ends with `Success`, and the VM uses the network `openshift-ovn-kubernetes/default`.

## Before you begin

- `<backup-server-ip>` stands for the private address of the backup server VSI: the `VBR_VSI_PRIVATE_IP` value in `state/vbr-vsi.env`.
- A backup of `vbr-rlin01` in the job `vbr-r-main` and a backup of `vbr-rlin02-s` in the job `vbr-t-ret`, as in [Check how Veeam backs up ROVS VMs that change during a run](23-vms-that-change-during-backup.md) and [Restore a Veeam backup over the original ROVS VM](29-restore-original-location.md).
- `oc` logged in to the cluster.

## Step 1: Open the new location wizard and read the Cluster page

Select `vbr-rlin01` under `vbr-r-main` in **Home > Backups > Disk**, click **Entire VM > Red Hat OpenShift Virtualization** and click **Next**. On the **Restore Mode** page select **Restore to a new location, or with different settings** and click **Next**. The **Cluster** page shows the VM with its namespace `vbr-rtest` and its cluster `my-rovs-cluster`. <!-- ev: c01-page -->

![The Cluster page of the wizard](../images/vbr-console/37-wizard-cluster.png)

Select the VM and click **Cluster...**. The **Choose Cluster** window shows a tree with the node **Clusters**, the cluster `my-rovs-cluster` under it and the namespaces of the cluster under that, with a refresh button. The backup server has one cluster, so the tree offers one. <!-- ev: c02-tree -->

![The Choose Cluster window with the namespaces of the cluster](../images/vbr-console/37-choose-cluster-namespaces.png)

Veeam states what a cluster needs to appear in the list: [Step 4. Specify Target Cluster](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_target_cluster.html) reads "For a cluster to be displayed in the list of the available clusters, it must be added to the backup infrastructure". <!-- ev: c03-cited -->

## Step 2: Choose a storage class for each disk

Click **Cancel** and then **Next**. The **Storage** page lists the VM with two disks: `root` at 40.0 GB and `vbr-rlin01-hot1` at 8.00 GB. Each disk shows a storage class that starts with `ocs-storagecluster-`. The page has a **Storage...** button and no check box that leaves a disk out. <!-- ev: d01-two-disks -->

![The Storage page with two disks](../images/vbr-console/37-wizard-storage.png)

Select `vbr-rlin01-hot1` and click **Storage...**. The **Choose Storage** window lists every storage class of the cluster under `my-rovs-cluster`, including the file classes, and has a search box. Search for `ocs-storagecluster-ceph-rbd`, select the entry without the suffix `-virtualization` and click **OK**. <!-- ev: d02-classes -->

![The Choose Storage window with the storage classes of the cluster](../images/vbr-console/37-choose-storage.png)

Veeam documents the choice: [Step 5. Select Storage Class](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_container.html) reads "For a storage class to be displayed in the list of the available classes, it must be created in OpenShift". <!-- ev: d03-cited -->

## Step 3: Name the VM

Click **Next**. Select the VM, click **Name...**, enter `vbr-rlin01-d3` and click **OK**. A name has at most 63 characters from a-z, 0-9 and `-`, and does not start or end with `-`, as in [Step 6. Specify VM Name](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_vm_name.html).

If the new name and the namespace match a VM that exists, Veeam shows the same prompt as in the restore to the original location. A restore of `vbr-rlin02-s` into `vbr-rtest` with the name `vbr-rlin02-s` showed "One or more VMs with the same name already exist in the target namespace. Before VM restore starts, the existing VMs will be removed." when **Next** was clicked on the **Name** page. <!-- ev: n01-prompt -->

![The prompt on the Name page for a name that exists](../images/vbr-console/37-name-exists-warning.png)

## Step 4: Read the Network page

Click **Next**. The **Network** page maps the interface `Default Pod Network` to the target `Default Pod Network` and has the buttons **Network...** and **Disconnect**. <!-- ev: w01-page -->

![The Network page of the wizard](../images/vbr-console/37-network-page.png)

Click **Next**, enter a reason and click **Next**. The **Summary** page shows the storage mapping `root -> ocs-storagecluster-ceph-rbd-virtualization` and `vbr-rlin01-hot1 -> ocs-storagecluster-ceph-rbd`. Select **Power on target VM after restoring** and click **Finish**. <!-- ev: d04-summary -->

![The Summary page of the two-disk restore](../images/vbr-console/37-twodisk-summary.png)

## Step 5: Check the two-disk restore

The restore session ended with `Success` 3 minutes 1 second after its start at 1:08:52 AM. The session window shows the name of the source VM, `vbr-rlin01`, in its **Name** field, and its **Parameters** tab shows `Restored VM name` `vbr-rlin01-d3` and the target storages. <!-- ev: d05-session -->

![The log of the finished two-disk restore](../images/vbr-console/37-twodisk-session.png)

Run:

```bash
oc get vm vbr-rlin01-d3 -n vbr-rtest
oc get pvc -n vbr-rtest -o custom-columns=N:.metadata.name,SZ:.status.capacity.storage,SC:.spec.storageClassName,MODE:.spec.volumeMode
oc get vm vbr-rlin01-d3 -n vbr-rtest -o jsonpath='{range .spec.template.spec.domain.devices.disks[*]}{.name} {.disk.bus}{"\n"}{end}'
```

The VM had the status `Running` with `READY` `True` 23 seconds after it appeared, because the power-on option was selected. Two new PVCs exist, both in `Block` mode: `vbr-rlin01-root-` plus a suffix at 40Gi on `ocs-storagecluster-ceph-rbd-virtualization` and `vbr-rlin01-hot1-` plus a suffix at 8Gi on `ocs-storagecluster-ceph-rbd`. The VM disks are `root` and `cloudinit` on the `virtio` bus and `vbr-rlin01-hot1` on the `scsi` bus. <!-- ev: d06-cluster -->

## Step 6: Restore to a different network

Start a new location restore of `vbr-rlin02-s` from `vbr-t-ret` and go to the **Network** page. Select the interface and click **Network...**. The **Choose Network** window lists two networks under `my-rovs-cluster`: `Default Pod Network` and `openshift-ovn-kubernetes/default`. Select `openshift-ovn-kubernetes/default` and click **OK**. <!-- ev: w02-choose -->

![The Choose Network window with two networks](../images/vbr-console/37-choose-network.png)

Veeam documents the list: [Step 7. Configure Network Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_network.html) reads "For a network to be displayed in the list of the available networks, it must be configured in the virtual environment". The same page reads "If you do not want to connect the VM to any virtual network, select the VM and click Disconnect." <!-- ev: w03-cited -->

Name the VM `vbr-rlin02-x`, leave **Power on target VM after restoring** cleared and finish the wizard. The **Summary** page shows `Network adapter mapping: Default Pod Network -> openshift-ovn-kubernetes/default`. <!-- ev: w04-summary -->

![The Summary page with the network mapped to openshift-ovn-kubernetes/default](../images/vbr-console/37-network-summary.png)

The session ended with `Success` at 1:44:53 AM, 3 minutes 6 seconds after the start. Run:

```bash
oc get vm vbr-rlin02-x -n vbr-rtest
oc get vm vbr-rlin02-x -n vbr-rtest -o jsonpath='{.spec.template.spec.networks}{"\n"}{.spec.template.spec.domain.devices.interfaces}{"\n"}'
```

The VM has the status `Stopped`. Its network is `{"multus":{"networkName":"openshift-ovn-kubernetes/default"},"name":"net0"}`, and its interface has the MAC address `02:85:a7:89:36:4c`, which differs from the source VM. <!-- ev: w05-cluster -->

## Step 7: Restore to a second ROVS cluster

The second cluster was registered in Veeam with its own Veeam KubeVirt Proxy, as in [Register the ROVS cluster and the repositories in Veeam](06-register-the-cluster-and-repositories.md). The second cluster in this step, `virtualization-Nov-26`, ran in a different VPC from the backup server and had no private route to it. <!-- ev: x01-setup -->

The **Namespace** list of the wizard holds only namespaces that already exist on the cluster. Create the target namespace first, with `oc` logged in to the second cluster:

```bash
oc create namespace vbr-xc-restore
```

Start a new location restore of `vbr-linux01`. On the **Cluster** page, click **Cluster...**. The **Choose Cluster** window lists both registered clusters, `my-rovs-cluster` and `virtualization-nov-26`. **OK** stays unavailable until you select a namespace under a cluster. Click the refresh icon, then select `vbr-xc-restore` under `virtualization-nov-26`. <!-- ev: x02-cluster -->

![The Choose Cluster window listing the clusters my-rovs-cluster and virtualization-nov-26](../images/vbr-console/38-xc-choose-cluster.png)

On the **Storage** page, **Storage...** lists the storage classes of the second cluster. Select `ocs-storagecluster-ceph-rbd-virtualization`. The **Network** page maps `Default Pod Network` to `Default Pod Network` with no change needed. <!-- ev: x03-pages -->

The session ended with `Failed` after 2 minutes 28 seconds, and no VM, volume or pod was created on the second cluster. The log reads `Failed to perform restore` with the cause `failed to connect to any VBR server at provided addresses`. The Veeam KubeVirt Proxy on the second cluster started a restore data mover pod, and that pod tried to reach the backup server at `<backup-server-ip>` on TCP 10006 and failed. <!-- ev: x04-failed -->

![The restore session of vbr-linux01 with the status Failed](../images/vbr-console/38-xc-restore-session-failed.png)

The backup server connects to the cluster through the route of the Veeam KubeVirt Proxy, but the data moves the other way: the data mover pods on the workers connect to the backup server. Veeam lists TCP 10006 and TCP 6162 from the OpenShift worker nodes to the backup server in [Ports](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_ports.html). The workers of the second cluster had no path to those ports. A restore with such a path in place, for example a Transit Gateway between the VPCs and a security group rule on the backup server for the worker subnet of the second cluster, was not run. <!-- ev: x05-ports -->

## Next steps

- Delete the restored VMs `vbr-rlin01-d3` and `vbr-rlin02-x` with `oc delete vm`, then delete the data volumes that the restores created and that `oc get dv -n vbr-rtest` still lists. The restored data volumes do not go with the VM.
- Delete the namespace `vbr-xc-restore` on the second cluster, remove the cluster from Veeam (right-click it under **Inventory** and click **Remove**), and uninstall the proxy with `helm uninstall vkp -n vkp`.
- Continue with [Mount ROVS VM disks from Veeam on a Linux server](31-restore-mount-linux.md).

## Where these come from

- [Step 4. Specify Target Cluster](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_target_cluster.html)
- [Step 5. Select Storage Class](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_container.html)
- [Step 7. Configure Network Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore_network.html)
