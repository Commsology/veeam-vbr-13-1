# Group Hyper-V VMs with Veeam ONE Business View

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

A Veeam ONE Business View category grouped the Hyper-V test VMs by name, and a report scoped to that group listed only those VMs.

Time: 30 minutes.

![Architecture diagram: in my-hyperv-vpc, the failover cluster S2D-BM-CLUSTER has 14 VMs. In my-vpc, Veeam ONE on vbr131-ga-srv-01 holds the category Lab role for virtual machines, with multiple conditions and the rule Name starts with vbr-hv-, beside 9 predefined Hyper-V categories. The rule put 6 VMs in the group VBR test VMs: vbr-hv-win01, vbr-hv-lin01, vbr-hv-clu-lin01, vbr-hv-smb-lin01, vbr-hv-smb-lin01-rst and vbr-hv-win01_replica; the other 8 VMs stay uncategorized. The Veeam ONE Client shows the group's VM list and performance charts, the Protected VMs report scoped to the group lists 6 VMs with 3 unprotected, and the REST API returns the categories, groups and each VM's group IDs.](../images/overview/veeam-one-business-view.drawio.svg)

Diagram: the category, its group and where the group is used. [Download the editable SVG](../images/overview/veeam-one-business-view.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Business View**: the Veeam ONE feature that sorts infrastructure objects into groups by rules, so alarms, charts and reports can follow how the business sees them rather than where the objects run.
- **Category**: a named way of sorting one type of object, such as virtual machines, into groups.
- **Group**: one value of a category. An object joins the group whose conditions it matches; one that matches no group is `Uncategorized`.

## Pass conditions

- A custom category puts the Hyper-V test VMs in a group by rule, without picking them by hand.
- A report uses the group as its scope.

## Before you begin

- Veeam ONE with the Hyper-V cluster added as a data source ([page 68](68-veeam-one-setup.md)).
- A naming rule that marks the VMs to group. Here every test VM's name starts with `vbr-hv-`.

## Step 1: Look at the predefined categories

In the Veeam ONE Client, open **Business View**, then the **Categories** tab. Veeam ONE created 9 categories for the Hyper-V objects when the cluster was added, among them **SLA**, **Datastore**, **VMs with Snapshots** and **Last Backup Date**:

![Business View Categories: VM Location, SLA for four object types, Datastore, Storage Type, VMs with Snapshots and Last Backup Date](../images/veeam-one/71-predefined-categories.png)

The predefined **Last Backup Date** category already split the VMs into **Within the last 24 hours** and **No backup**, and **VMs with Snapshots** found one VM, `vbr-hv-win01_replica`, with a checkpoint older than one day. <!-- ev: bv-predefined -->

## Step 2: Add a category with a naming rule

Choose **Add Category**. Name it `Lab role`, keep the type **Virtual Machine** and choose **Next**. Of the three methods, choose **Multiple conditions**, which lets each group have its own rule:

![Add Category, Categorization Method: Single parameter, Multiple conditions or Grouping expression](../images/veeam-one/71-categorization-method.png)

Choose **Add** to create a group named `VBR test VMs`. On **Grouping Conditions**, set **Property** to **Name**, **Operator** to **Starts with** and **Value** to `vbr-hv-`:

![Add Group, Grouping Conditions: Name, Starts with, vbr-hv-](../images/veeam-one/71-group-condition.png)

The property list also offers backup job, checkpoint age, guest OS, IP address and whether the VM has backups, so a group can follow backup state as well as names. Save the group. The category lists it with its rule:

![Grouping Criteria: group VBR test VMs, conditions Name Starts with vbr-hv-](../images/veeam-one/71-grouping-criteria.png)

Choose **Save**. **Lab role** appears in the category list with one group:

![Categories list with Lab role, Virtual Machine, 1 group](../images/veeam-one/71-category-added.png)

<!-- ev: bv-category -->

## Step 3: Check the group's members

Veeam ONE sorted the VMs within two minutes. In the tree, open **Virtual Machines**, **Lab role**, **VBR test VMs** and the **Virtual Machines** tab. The six `vbr-hv-` VMs are in the group, including the replica and the restored VM:

![VBR test VMs, Virtual Machines tab: vbr-hv-win01_replica, vbr-hv-smb-lin01-rst, vbr-hv-win01, vbr-hv-smb-lin01, vbr-hv-lin01 and vbr-hv-clu-lin01](../images/veeam-one/71-group-vms.png)

The **Performance** tab charts the group as a whole:

![VBR test VMs, Performance: Guest Run Time, Guest Visible Physical Memory, Current Pressure, Virtual Storage Usage and Virtual Network](../images/veeam-one/71-group-performance.png)

The REST API returns the same membership. `GET /api/v2.3/businessview/groups` lists the new group, and `GET /api/v2.3/hyperV/vms` gives each VM's group IDs:

```text
vbr-hv-lin01     ['C:\ClusterStorage\S2D-CSV', 'No snapshots', 'Within the last 24 hours', 'VBR test VMs']
vbr-hv-clu-lin01 ['C:\ClusterStorage\S2D-CSV', 'No snapshots', 'No backup', 'VBR test VMs']
sdn-gw           ['C:\ClusterStorage\S2D-CSV', 'No snapshots', 'No backup']
```

<!-- ev: bv-members -->

## Step 4: Scope a report to the group

In the Web Client, open the **Protected VMs** report from the **Report Catalog**. Set **Scope** to **Business View objects**, then choose **Lab role** and **VBR test VMs**:

![Select Business View Objects: Lab role expanded with VBR test VMs and Uncategorized](../images/veeam-one/71-report-scope.png)

Choose **Select**, then **Preview**. The report covers only the group: 6 VMs, of which 3 have no restore point within 24 hours:

![Protected VMs scoped to Lab role: VBR test VMs, Total VMs 6, Protected VMs 6 in VM and job pairs, Unprotected VMs 3](../images/veeam-one/71-report-by-group.png)

<!-- ev: bv-report -->

## What was found

- **A naming rule groups VMs automatically**, including replicas and restored copies whose names keep the prefix.
- **Predefined categories already answer backup questions**, such as which VMs have no backup and which have an old checkpoint.
- **A report and the client's charts used the group as their scope**; the report dropped from 14 VMs to 6.
- **The REST API reads Business View** but does not create categories.

## Limits of this test

- Only one group was created; a second group for the shared lab VMs was not.
- Group owner email notifications need an SMTP server and were not tested.
- An alarm assigned to the group was not tested.

## Next steps

- Clean up: delete the category `Lab role`.
- Next: the Veeam Threat Center and security checks.
- Back to [page 70](70-veeam-one-reports.md) for Veeam ONE reports.

## Where these come from

- [About Veeam ONE Monitor](https://helpcenter.veeam.com/docs/one/monitor/about.html)
