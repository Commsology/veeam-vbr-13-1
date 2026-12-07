# Check which ROVS VM settings Veeam backup refuses

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Back up ROVS VMs that use settings Veeam documents as unsupported, such as shared volumes and long PVC names, and see which ones the job refuses.

Time: 1 hour, most of it waiting for the job.

![The job vbr-lim reads 13 VMs in namespace vbr-limits. Ten back up to the NFS repository. The VMs lim-shared-a, lim-shared-b and lim-name-over are refused.](../images/overview/36-documented-limits.drawio.svg)

Diagram: the VMs of the test, the job that reads them and the repository that holds the ten that back up. [Download the editable SVG](../images/overview/36-documented-limits.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The ten VMs the job backs up (Step 4).
2. The three VMs the job refuses, with the message for each limit (Steps 4 and 5).
3. The job vbr-lim, which processes 10 of 13 VMs (Step 3).

## What you will learn

- Which documented limits of Veeam Plug-in for KubeVirt the job enforces, and the exact message for each.
- Which documented limits the job does not enforce, and what the backup holds for those VMs.
- Where the full text of a refused VM is: the job session window and the log of the VKP pod.
- That the job offers no guest processing and has one quiescence option.

## Terms used in this page

- **VKP**: Veeam KubeVirt Proxy, the component in the cluster that takes the snapshots and starts the data mover pods.
- **vTPM**: a virtual Trusted Platform Module. With `persistent: true` KubeVirt keeps its state in a separate volume, `persistent-state-for-<vm>`.
- **EFI persistence**: `firmware.bootloader.efi.persistent: true` keeps the EFI variables across restarts in a separate volume.
- **Secure Boot**: `firmware.bootloader.efi.secureBoot: true` makes the guest firmware check boot loader signatures.
- **Shared volume**: one PVC that is attached to more than one VM.
- **Ephemeral volume**: a volume whose data lives only as long as the VM, such as `emptyDisk`, `containerDisk` or `hostDisk`.
- **Hot-plugged disk**: a disk attached to a running VM. It sits in the VMI only, unless it is also written into the VM spec.

## Pass conditions

- The job `vbr-lim` ends with `Failed` and `10 of 13 VMs` processed.
- The VMs `lim-shared-a`, `lim-shared-b` and `lim-name-over` show a failure message that names the limit.
- The ten other VMs end with `Success`.
- The job wizard has no guest processing step.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- The golden image `fedora` in namespace `openshift-virtualization-os-images`, as used in [Back up and restore a matrix of ROVS VMs with Veeam](35-vm-matrix.md).
- `oc` and `virtctl` logged in to the cluster.
- The objects created in this page are in namespace `vbr-limits` and start with `lim-`.

## Veeam documents these limits

[Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html) lists them for Veeam Plug-in for KubeVirt:

- "Veeam Plug-in for KubeVirt does not support backup of VMs with TPM or EFI persistence enabled."
- "Veeam Plug-in for KubeVirt does not support backup of VMs in UEFI mode with secure boot active."
- "Veeam Plug-in for KubeVirt supports only persistent volumes that use the Block volume mode — the Filesystem mode is not supported."
- "Veeam Plug-in for KubeVirt does not support backup of VMs with shared volumes."
- "Veeam Plug-in for KubeVirt does not support backup of attached resources, such as service accounts, secrets and ConfigMaps."
- "Veeam Plug-in for KubeVirt does not support backup of VMs with persistent volume claims (PVCs) whose names are longer than 128 characters."
- "Veeam Plug-in for KubeVirt does not support guest processing."
- "Veeam Plug-in for KubeVirt does not support backup of data stored on volumes attached as CD-ROM or volumes with the ReadOnlyMany access mode."

The page does not mention ephemeral volumes or hot-plugged disks. <!-- ev: l01-cited --> <!-- ev: l15-cdrom-rox -->

## Veeam documents these features as unavailable for ROVS VM backups

Veeam states three limits for backups of ROVS VMs on pages of their own:

- SureBackup, which verifies backups: the page [Verifying Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_verify_backup.html) for Veeam Plug-in for KubeVirt tells the reader to select the verification mode "Backup verification and content scan only" in the New SureBackup Job wizard and names no other mode. A full recoverability test, which starts the VM in a virtual lab, is therefore not available for these backups. <!-- ev: l16-surebackup -->
- Restore from tape: [Copying Backups to Tapes](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_copy_backup_to_tape.html) states "You cannot restore Red Hat OpenShift Virtualization VMs directly from tapes. To restore a Red Hat OpenShift Virtualization VM, you must first restore its backups to a repository as described in section Backup Restore from Tape to Repository." <!-- ev: l17-tape -->
- Guest processing: the limits page of Veeam states "Veeam Plug-in for KubeVirt does not support guest processing." The job wizard has no guest processing step (Step 3). <!-- ev: l18-guest -->

The same limits affect other pages of this guide. [Page 22](22-malware-detection.md) records that Veeam's inline scan does not list OpenShift Virtualization. [Page 13](13-veeamzip.md) records that Veeam states no retention can be set for a VeeamZIP backup. <!-- ev: l19-crossref -->

## Step 1: Create the VMs

Create the namespace and the 13 VMs from the files in `examples/`. Each VM clones its 30 GiB root disk from the `fedora` golden image and differs from the others in one setting.

```bash
oc create namespace vbr-limits
for f in tpm tpm-np efi-persistent secure-boot shared secret-configmap ephemeral hotplug name-under name-over; do
  oc apply -f examples/limits-$f.yaml
done
oc get vm -n vbr-limits
```

| VM | The setting that differs |
|---|---|
| `lim-tpm`, `lim-tpm-np` | vTPM with `persistent: true`, and with `persistent: false` |
| `lim-efipers` | EFI with persistent variables |
| `lim-secboot` | EFI with Secure Boot |
| `lim-shared-a`, `lim-shared-b` | the same ReadWriteMany Block PVC `lim-shared-data`, attached to both |
| `lim-secret`, `lim-cfgmap` | a Secret disk, and a ConfigMap disk |
| `lim-eph` | an `emptyDisk` and a `containerDisk` next to the root PVC |
| `lim-cdonly` | a `containerDisk` as the only volume |
| `lim-hp` | a hot-plugged PVC `lim-hp-disk`, added in Step 2 |
| `lim-name-under`, `lim-name-over` | a data PVC whose name has 128 and 129 characters |

All 13 VMs showed `Running` within 3 minutes. The guest of `lim-secboot` reads the EFI variable `SecureBoot` as 1, and `lim-tpm` shows the device `/sys/class/tpm/tpm0` with `tpm_version_major` 2. <!-- ev: l02-create -->

The cluster rejects a VM with a `hostDisk` volume at creation:

```bash
oc apply -f examples/limits-hostdisk.yaml
```

The output is `The request is invalid: spec.template.spec.volumes[1]: HostDisk feature gate is not enabled`. No VM with a `hostDisk` volume exists, so Veeam has none to back up. <!-- ev: l03-hostdisk -->

## Step 2: Hot-plug a disk that is not written to the VM spec

`virtctl addvolume` in version 1.9.1 writes the volume into the VM spec, so it does not give a hot-plugged disk that is missing from the spec. Call the add-volume endpoint of the VMI directly through `oc proxy`:

```bash
oc proxy --port=8099 &
curl -s -X PUT -H 'Content-Type: application/json' \
  -d '{"name":"lim-hp-disk","disk":{"disk":{"bus":"scsi"},"serial":"HPDISK"},"volumeSource":{"persistentVolumeClaim":{"claimName":"lim-hp-disk","hotpluggable":true}}}' \
  http://127.0.0.1:8099/apis/subresources.kubevirt.io/v1/namespaces/vbr-limits/virtualmachineinstances/lim-hp/addvolume
oc get vm lim-hp -n vbr-limits -o jsonpath='{.spec.template.spec.volumes[*].name}{"\n"}'
oc get vmi lim-hp -n vbr-limits -o jsonpath='{.spec.volumes[*].name}{"\n"}'
```

The call returned HTTP 202. The VM spec lists `root`. The VMI lists `root lim-hp-disk` and the volume status of `lim-hp-disk` is `Ready`. <!-- ev: l04-hotplug -->

## Step 3: Create one job for all VMs

In **Home**, select **Backup Job > Virtual machine**. Name the job `vbr-lim`, click **Add...**, click **Refresh**, search for `lim-`, select all rows and click **OK**. The list holds 13 VMs and a total size of 364 GB. The VM `lim-cdonly` shows 0 B and `lim-hp` shows 30.0 GB without the hot-plugged disk. <!-- ev: l05-job -->

![The 13 VMs in the job vbr-lim](../images/vbr-console/40-l-vms2.png)

The wizard lists the steps **Name**, **Virtual Machines**, **Storage**, **Schedule** and **Summary**. It has no guest processing step. On the **Storage** page the repository is `vbr131-ga-nfs-repo`. Click **Advanced job settings...**: the tabs are **Backup**, **Maintenance**, **Storage**, **Red Hat OpenShift Virtualization** and **Notifications**. <!-- ev: l06-guest -->

![The tabs of the advanced job settings](../images/vbr-console/40-l-advanced.png)

The **Red Hat OpenShift Virtualization** tab holds one option, **Enable Red Hat OpenShift Virtualization Guest Tools quiescence**, with the note that the VM freeze happens only for VMs where the QEMU Guest Agent is enabled. The box is cleared by default. The tab has no fields for credentials, application-aware processing or file indexing. Veeam describes the option in [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html). <!-- ev: l07-quiescence --> <!-- ev: l07b-cited -->

![The Red Hat OpenShift Virtualization tab](../images/vbr-console/40-l-rhov.png)

Keep the defaults on the other pages, click **Finish**, select the job and click **Start**.

## Step 4: Read the job result

The job ran from 10:22:42 AM to 10:43:05 AM, 20 minutes 22 seconds, and ended with `Failed`. The session window shows `10 of 13 VMs` with 10 `Success`, a total of 7.2 GB processed and 5.3 GB transferred. The VMs that failed are not in the VM list of the window. Their messages are in the **Action** list, which ends with `Job finished with error at 11/13/2026 10:43:05 AM`. <!-- ev: l08-job -->

![The session window of the job vbr-lim](../images/vbr-console/40-l-session.png)

The console shows these messages:

- `lim-name-over : failed to build pod start arguments - backup of a VM with PVC names exceeding 128 characters the datamover limit is not supported - invalid backup request`
- `lim-shared-a : failed to build pod start arguments - backup of a VM sharing PVCs/DataVolumes with another VM is not supported: lim-shared-data - invalid backup request`
- `lim-shared-b` shows the same message as `lim-shared-a`.

Read the same text, with the fields, in the log of the VKP pod:

```bash
oc -n vkp logs deploy/vkp --since=40m | grep '"invalid backup request"' | jq -c '.error.cause | {message, function, fields}'
```

The log holds three lines at level `info`. The first has `function` `validateVolumes`, `maxPVCNameLength` 128, `vmName` `lim-name-over` and the 129-character PVC name in `overlongPVCs`. The other two have `function` `validateNoSharedResources`, the `vmName` `lim-shared-a` and `lim-shared-b`, and `sharedResources` `lim-shared-data`. <!-- ev: l09-fail-messages -->

## Step 5: Compare the 128 and 129 character names

`lim-name-under` has a data PVC with a 128-character name and ended with `Success` after 5 minutes 26 seconds. `lim-name-over` has a 129-character name and failed in Step 4. The VKP log lists the 128-character PVC among the volumes planned for snapshotting. <!-- ev: l10-name -->

## Step 6: Check which unsupported settings the job backed up

Ten VMs ended with `Success` and no warning in the console, including VMs with settings that Veeam documents as unsupported. Read what the VKP backed up for each:

```bash
oc -n vkp logs deploy/vkp --since=40m | jq -r 'select(.msg=="Planned volume for snapshotting") | .pvcName' | sort -u
oc -n vkp logs deploy/vkp --since=40m | jq -r 'select(.msg|startswith("Skipping disk")) | [.vmName,.volName,.error] | @tsv' | grep lim-
```

The first command lists the root PVC of each backed-up VM and the 128-character data PVC. It does not list `persistent-state-for-lim-tpm-jf6vf`, `persistent-state-for-lim-efipers-ct8m5`, `lim-hp-disk` or `lim-shared-data`. The second command lists the volumes that the VKP skipped with the warning `Skipping disk in VM metadata: failed to resolve its PVC` and the error `no PVC or DataVolume found`: the Secret disk of `lim-secret`, the ConfigMap disk of `lim-cfgmap`, the `emptyDisk` and `containerDisk` of `lim-eph`, and the only volume of `lim-cdonly`. No log line names a TPM, EFI persistence or Secure Boot check. <!-- ev: l11-backed-up -->

| VM | Result | What the backup holds | Veeam documents it as |
|---|---|---|---|
| `lim-tpm`, `lim-tpm-np` | `Success` | root disk, no TPM state volume | unsupported |
| `lim-efipers` | `Success` | root disk, no EFI variables volume | unsupported |
| `lim-secboot` | `Success` | root disk | unsupported |
| `lim-secret`, `lim-cfgmap` | `Success` | root disk, no Secret or ConfigMap disk | unsupported |
| `lim-eph` | `Success` | root disk, no `emptyDisk` or `containerDisk` | not stated |
| `lim-cdonly` | `Success` | no disk, 0 B | not stated |
| `lim-hp` | `Success` | root disk, no hot-plugged disk | not stated |
| `lim-name-under` | `Success` | root disk and the 128-character data disk | limit is 128 |

<!-- ev: l12-results -->

## Step 7: Restore a VM with a persistent vTPM

Restore the newest point of `lim-tpm` as `lim-tpm-r` in namespace `vbr-limits` with the wizard from [Choose Veeam restore targets for ROVS VM backups](30-restore-targets.md). The **Summary** page lists the disk `root` on `ocs-storagecluster-ceph-rbd-virtualization`.

![The Summary page of the restore of lim-tpm](../images/vbr-console/40-lr-summary.png)

```bash
oc get vm lim-tpm-r -n vbr-limits -o jsonpath='{.spec.template.spec.domain.devices.tpm}{"\n"}{.spec.template.spec.volumes[*].name}{"\n"}'
oc get pvc -n vbr-limits | grep persistent-state
```

The restore session ended with `Success` after 2 minutes 32 seconds, from 11:15:29 AM to 11:18:01 AM. `lim-tpm-r` ran, has `tpm` with `persistent` true, lists only the volume `root`, and its guest shows `/sys/class/tpm/tpm0`. KubeVirt created its own state volume `persistent-state-for-lim-tpm-r-6gdsp`. The state volume of `lim-tpm` is not part of the backup, and the restored VM uses the new state volume. <!-- ev: l13-restore -->

## Step 8: Read the results

| Case | VM | Result | Message or effect | Source |
|---|---|---|---|---|
| vTPM | `lim-tpm`, `lim-tpm-np` | `Success` | no message; TPM state not backed up | Veeam page |
| EFI persistence | `lim-efipers` | `Success` | no message; variables volume not backed up | Veeam page |
| Secure Boot | `lim-secboot` | `Success` | no message | Veeam page |
| Filesystem mode | `mx-cephfs` | `Failed` | see [page 35](35-vm-matrix.md) | Veeam page |
| Shared volume | `lim-shared-a`, `lim-shared-b` | `Failed` | `backup of a VM sharing PVCs/DataVolumes with another VM is not supported` | Veeam page |
| Secret, ConfigMap | `lim-secret`, `lim-cfgmap` | `Success` | disk skipped, warning in the VKP log only | Veeam page |
| Name of 129 characters | `lim-name-over` | `Failed` | `PVC names exceeding 128 characters` | Veeam page |
| Name of 128 characters | `lim-name-under` | `Success` | backed up | Veeam page |
| Guest processing | job wizard | not offered | one quiescence option | Veeam page |
| CD-ROM volume, ReadOnlyMany volume | none | not run | not run | Veeam page |
| `emptyDisk`, `containerDisk` | `lim-eph`, `lim-cdonly` | `Success` | volumes skipped; `lim-cdonly` has 0 B | none |
| `hostDisk` | `lim-hostdisk` | not created | `HostDisk feature gate is not enabled` | none |
| Hot-plugged disk, not in spec | `lim-hp` | `Success` | root disk only | none |

<!-- ev: l14-summary -->

## Next steps

- Delete the throwaway objects when you no longer need them: the namespace `vbr-limits` with `oc delete namespace vbr-limits`, which removes the VMs, the restored VM `lim-tpm-r` and their volumes, and the job `vbr-lim` in **Home > Jobs > Backup**. The backups of `vbr-lim` stay on the repository until their retention of 7 days ends.
- For quiescence of Linux guests, see [Check Veeam backup chains and guest freeze on ROVS VMs](26-chains-and-quiescence.md).

## Where these come from

- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html)
- [Verifying Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_verify_backup.html)
- [Copying Backups to Tapes](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_copy_backup_to_tape.html)
