# Test permissions, licences, upgrade and removal of Veeam VKP

<!-- evidence: executed where=my-rovs-cluster date=2026-11-16 -->

Compare the VKP cluster role with Veeam's page, read the licence count, upgrade the proxy, remove the proxy and the plug-in, and check that the backups stay.

Time: 2 hours.

![The Veeam server holds the plug-in, the jobs and the licence count. The proxy in namespace vkp is upgraded and then removed. The backups stay in the repository vbr131-ga-nfs-repo.](../images/overview/42-vkp-operations.drawio.svg)

Diagram: the proxy that the page upgrades and removes, the Veeam server and the repository that keeps the backups. [Download the editable SVG](../images/overview/42-vkp-operations.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The proxy, upgraded in Step 4 and removed in Step 5.

## What you will learn

- How the cluster role that the VKP proxy created differs from the role that Veeam documents.
- How many licence instances the lab used, and which VMs counted.
- Whether a proxy upgrade keeps the backup jobs working.
- What stays in Veeam Backup & Replication after you remove the proxy and the plug-in.

## Terms used in this page

- **VKP**: Veeam Plug-in for KubeVirt. It has a part on the backup server, the plug-in, and a part on the cluster, the Veeam KubeVirt Proxy.
- **Proxy**: the Veeam KubeVirt Proxy. It runs in the namespace `vkp` of the cluster and is installed with a Helm chart.
- **Helm release**: one installed copy of a Helm chart. The release `vkp` holds the proxy.
- **Cluster role**: a set of permissions on the whole cluster. The cluster role `vkp-vkp` belongs to the service account `vkp`.
- **SCC**: security context constraints. An OpenShift object that says which security settings a pod may use.
- **Instance**: one unit of a Veeam Universal License. A protected VM uses one instance.
- **Restore point**: one backup of a VM at one moment.

## Pass conditions

- The page lists every difference between Veeam's permissions page and the cluster role `vkp-vkp`, and records what the service account cannot do.
- The page records the licence instances used, and which of the VMs on the cluster count and which do not.
- After the proxy upgrade the release shows the new chart version, the proxy pod runs, all jobs are listed and a job ends with `Success`.
- After the removal, the proxy objects are gone from the cluster, the plug-in is gone from the backup server and the backups are listed with their restore points.

## Before you begin

- The cluster, the proxy and the plug-in from [Deploy the plug-in](04-deploy-the-plug-in.md) and [Install the plug-in on the server](05-install-the-plug-in-on-the-server.md), and backup jobs with at least one run.
- `oc` and `helm` logged in to the cluster, and PowerShell 7 on the backup server.
- Step 5 removes the plug-in. Do it last, and not while another test needs the console or the plug-in.

## Step 1: Compare the cluster role with Veeam's page

Veeam lists the permissions of the VKP service account on its page [Permissions](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_permissions.html). Read the rules of the cluster role and compare them with that page.

<!-- ev: veeam-perm-cited -->

```bash
oc get clusterrole vkp-vkp -o json | jq -r '.rules[] | [(.apiGroups|join(",")), (.resources|join(",")), (.verbs|join(","))] | join(" | ")'
```

The page names the cluster role `vkp-<ns>` and the SCC `vkp-<ns>-scc` for an installation in the namespace `<ns>`. The installation in the namespace `vkp` produced the cluster role `vkp-vkp`, the cluster role binding `vkp-vkp` and the SCC `vkp-vkp-scc`. The SCC has `allowPrivilegedContainer` false and `seLinuxContext` `MustRunAs`, and `RunAsAny` for the user, the file system group and the supplemental groups, as the page says. <!-- ev: vkp-names -->

The page lists 25 resource entries and the cluster role holds 27. Eighteen entries have the same verbs as the page. Seven entries have extra verbs and no verb that the page lists is missing. Two entries are not on the page. <!-- ev: vkp-role-compare -->

| Resource | Verbs on Veeam's page | Verbs on the cluster role |
|---|---|---|
| `configmaps` | get, list, create | get, list, create, update, delete |
| `secrets` | get, create, update | get, create, update, delete |
| `serviceaccounts` | get, list, create | get, list, create, update, delete |
| `datavolumes` (cdi.kubevirt.io) | get, list, watch, create, delete | get, list, watch, create, delete, update |
| `*` (instancetype.kubevirt.io) | get, list, watch, create | get, list, watch, create, update, delete |
| `network-attachment-definitions` | get, list, create | get, list, create, update, delete |
| `volumesnapshotcontents` | create, delete, get, update | create, delete, get, update, patch |

The cluster role holds these two entries that the page does not list: `clusterversions` in `config.openshift.io` with `get` and `list`, and `expand-vm-spec` in `subresources.kubevirt.io` with `update`. <!-- ev: vkp-role-extra -->

## Step 2: Check what the service account cannot do

Veeam states that the cluster role does not include the cluster-admin role, wildcard cluster roles, write access to nodes, custom resource definitions, RBAC objects and webhook configurations, or the permission to run privileged containers. Ask the API server whether the service account may do these things.

<!-- ev: veeam-perm-cited -->

```bash
oc auth can-i create nodes --as=system:serviceaccount:vkp:vkp --all-namespaces
```

The answer was `no` for create, update and patch on `nodes`, create and update on `customresourcedefinitions.apiextensions.k8s.io`, create on `clusterroles`, `clusterrolebindings` and `rolebindings`, and create on `validatingwebhookconfigurations` and `mutatingwebhookconfigurations`. The answer for every verb on every resource (`*`) was `no`. The answer was `yes` for `get` and `delete` on `secrets`, `delete` on `configmaps`, `update` on `serviceaccounts`, `get` on `clusterversions` and `create` on `virtualmachines`. <!-- ev: vkp-cani -->

The run did not test whether the service account may use a privileged SCC.

## Step 3: Read the licence count

Veeam states that each protected VM uses one Veeam Universal License instance, and that a VM counts as protected when it has a restore point from the past 31 days ([Licensing](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_licensing.html)). <!-- ev: veeam-licence-rule -->

Read the instance summary of the installed licence in PowerShell 7 on the backup server.

```powershell
Import-Module Veeam.Backup.PowerShell -DisableNameChecking
$s = (Get-VBRInstalledLicense).InstanceLicenseSummary
$s.LicensedInstancesNumber; $s.UsedInstancesNumber
@($s.Workload).Name | Sort-Object
```

The lab licence is an evaluation licence of 1,000 instances, and 140 were used: 136 for VMs and 4 for servers. The list of workloads held 100 VMs of the scale test, which were deleted from the cluster, and VMs that the project's other tests had deleted. The deleted VMs still used instances. <!-- ev: licence-count -->

None of these nine VMs on the cluster appeared in the list: `vbr-linux01-restored`, `vbr-linux02-from-copy`, `vbr-linux03-from-zip`, `vbr-linux04-cos`, `vbr-multi01-restored`, `vbr-win01-restored`, `vbr-rlin01-r`, `vbr-rlin01-r6` and `vbr-rlin01-r7`. Each is a copy that a restore created, and no job has backed it up. `vbr-rlin02-r` and `vbr-rlin02-s` appeared in the list. The run did not check why. <!-- ev: licence-restored -->

The cmdlets `Get-VBRInstanceLicenseSummary` and `Get-VBRLicensedInstanceWorkload` returned nothing over WinRM within 150 seconds, and the second one was stopped after 15 minutes. The property `InstanceLicenseSummary` of `Get-VBRInstalledLicense` returned within seconds. <!-- ev: licence-cmdlets -->

The run did not restore a VM and compare the count before and after.

## Step 4: Upgrade the proxy

Veeam documents the upgrade as `helm repo update` and `helm upgrade --reuse-values vkp veeamrepo/vkp -n <vkp_name>` ([Upgrading Veeam KubeVirt Proxy](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_upgrading_proxy.html)). <!-- ev: veeam-upgrade-cited -->

1. Read the release before the upgrade.

   ```bash
   helm list -n vkp
   ```

   The release `vkp` was at revision 1, chart `vkp-1.0.3`, and the proxy ran the image `gcr.io/kasten-images/vkp:1.0.3`. The repository `veeamrepo` listed the chart version 1.0.4 as the newest. <!-- ev: upgrade-before -->

2. Run the upgrade.

   ```bash
   helm repo update
   helm upgrade --reuse-values vkp veeamrepo/vkp -n vkp --wait --timeout 5m
   ```

   The output ended with `Upgrade complete`. The release was at revision 2, chart `vkp-1.0.4`, and a new pod `vkp-659c95d495-zvgxc` ran the image `gcr.io/kasten-images/vkp:1.0.4` 21 seconds after the command started. The secrets `vbr-credentials` and `vkp-token` and the `clusterID` in the config map were still there. <!-- ev: upgrade-run -->

3. In the console, open **Home > Jobs**. The jobs were still listed. Select `vbr-eval-linux02` and click **Start**. The job ended with `Success` after 1 minute 47 seconds, read 1.3 GB and transferred 42.5 KB. <!-- ev: upgrade-job -->

   The run did not upgrade the plug-in on the backup server, which stayed at 13.1.0.431.

## Step 5: Remove the proxy and the plug-in

Veeam advises removing the Red Hat OpenShift Virtualization server from the backup infrastructure before the plug-in is uninstalled ([Uninstalling Veeam Plug-in for KubeVirt and Veeam KubeVirt Proxy](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_uninstall.html)). The run did not remove the server, so it records what stays when a cluster and its plug-in are removed without that step. <!-- ev: veeam-uninstall-cited -->

1. Remove the proxy from the cluster.

   ```bash
   helm uninstall vkp -n vkp
   oc delete namespace vkp
   ```

   The output was `release "vkp" uninstalled` and `namespace "vkp" deleted`. The cluster role, the cluster role binding and the SCC `vkp-vkp` were gone after `helm uninstall`. The 24 VMs of this project were still on the cluster. <!-- ev: uninstall-cluster -->

2. Uninstall the plug-in on the backup server. The registry listed three entries named Veeam Plug-In for KubeVirt: the user interface extension, the plug-in and a third entry with its own uninstaller. Run `msiexec` for the first two.

   ```powershell
   msiexec.exe /x {BB394B83-0A67-49AD-B48D-92536261FB28} /qn /norestart
   msiexec.exe /x {CCF39007-66FB-4C74-BD0C-CA9A0663D5A4} /qn /norestart
   ```

   Both commands exited with code 0, and no entry named KubeVirt was left in the registry. <!-- ev: uninstall-plugin -->

## Step 6: Check the backups after the removal

1. List the backups.

   ```powershell
   Get-VBRBackup | Sort-Object Name | ForEach-Object { '{0} | {1}' -f $_.TypeToString, $_.Name }
   ```

   The list held the same 20 KubeVirt backups as before the removal, and `Get-VBRJob` returned 27 jobs. The managed server entry of the cluster was still in the backup infrastructure. <!-- ev: after-list -->

2. In the console, open **Home > Backups**. The console listed 26 backups, 20 of them with the platform `KubeVirt`. Expand `vbr-eval-linux02`: the VM `vbr-linux02` had 12 restore points, and the restore buttons on the ribbon were enabled. <!-- ev: after-console -->

   ![The Backups view after the plug-in was uninstalled](../images/vbr-console/42-t63-backups-after-uninstall.png)

   ![The restore points of vbr-linux02 after the plug-in was uninstalled](../images/vbr-console/42-t63-restore-points-after-uninstall.png)

3. A publish of a restore point worked with the plug-in removed. A REST request of type `ISCSITarget` for a restore point of `vvr-p03c-ubuntu` reached the state `Mounted` with mode `ISCSI` on port 3260, and presented both disks of the VM. <!-- ev: after-publish -->

The run did not restore a VM to a cluster after the removal, and did not repeat the publish after the cluster was deleted.

## Next steps

- Delete the jobs and their backups when you finish the test rounds.
- To protect VMs again after a removal, start with [Deploy the plug-in](04-deploy-the-plug-in.md).

## Where these come from

- [Permissions](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_permissions.html)
- [Licensing](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_licensing.html)
- [Upgrading Veeam KubeVirt Proxy](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_upgrading_proxy.html)
- [Uninstalling Veeam Plug-in for KubeVirt and Veeam KubeVirt Proxy](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_uninstall.html)
