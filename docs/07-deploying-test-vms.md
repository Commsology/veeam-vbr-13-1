# Deploy test VMs that Veeam can back up on ROVS
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Create a Linux, a multi-disk Linux and a Windows VM on Red Hat OpenShift Virtualization Service with settings that Veeam Backup & Replication supports.

Time: 30 minutes.

![In the namespace vbr-eval on the ROVS cluster, the page creates the VMs vbr-linux01, vbr-multi01 and vbr-win01.](../images/overview/07-deploying-test-vms.drawio.svg)

Diagram: the three VMs created in the namespace. [Download the editable SVG](../images/overview/07-deploying-test-vms.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. vbr-linux01, created in Step 2.
2. vbr-multi01, created in Step 3.
3. vbr-win01, created in Step 4.

## What you will learn

- Which VM settings Veeam Plug-in for KubeVirt cannot back up, and how to switch them off.
- How to create three VMs that every later test in this guide protects and restores.
- How to prove a restore later, with a marker file on the Linux VMs. The Windows VM has no marker file.

## Terms used in this page

- **ROVS**: Red Hat OpenShift Virtualization Service on IBM Cloud. A managed OpenShift cluster that runs VMs.
- **VMI**: VirtualMachineInstance. The running copy of a VM.
- **DataVolume**: a CDI object that creates a disk volume by importing or cloning data.
- **Block mode**: a PersistentVolumeClaim mode that gives a VM a raw device. Veeam backs up Block mode volumes only.
- **Marker file**: a small file written at creation, read after a restore to prove the data came back.

## Before you begin

- A ROVS cluster with the Ceph RBD virtualization storage class annotated for Veeam, as in the previous page.
- `oc` logged in to the cluster, and `virtctl` on your workstation. [Veeam: Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- A Windows Server 2022 image volume on the cluster. Set `WINDOWS_IMAGE_NAMESPACE` and `WINDOWS_IMAGE_PVC` in `.env` to its namespace and name. `.env.example` holds the placeholders `my-windows-images` and `windows-server-2022`.

The Veeam plug-in does not back up VMs with TPM or EFI persistence, VMs in UEFI mode with secure boot active, VMs with shared volumes, or volumes in Filesystem mode. <!-- ev: veeam-limits -->

## Step 1: Create the namespace and an SSH key

```bash
oc create namespace vbr-eval
ssh-keygen -q -t ed25519 -N '' -C vbr-eval -f state/vbr-eval-key
```

The namespace `vbr-eval` holds all test VMs. The key is used only to read marker files.

## Step 2: Create the Linux VM

```bash
export SSH_PUBKEY=$(cat state/vbr-eval-key.pub)
envsubst '${SSH_PUBKEY}' < examples/linux-vm.yaml | oc apply -f -
```

The VM uses the Fedora golden image, the `u1.medium` instance type and one 30 GiB Block volume. The manifest sets `secureBoot: false`, because the Fedora preference turns secure boot on. <!-- ev: preference-secureboot -->

## Step 3: Create the multi-disk VM

```bash
envsubst '${SSH_PUBKEY}' < examples/multidisk-vm.yaml | oc apply -f -
```

The VM has a root disk and two 20 GiB data disks. Cloud-init formats the data disks and writes a marker file on each.

## Step 4: Create the Windows VM

```bash
oc apply -f examples/windows-vm.yaml
```

The manifest clones the existing Windows volume into `vbr-eval`, sets `persistent: false` and `secureBoot: false` for EFI, and sets `tpm.enabled: false`. The Windows preference enables a persistent vTPM and persistent EFI, and the cluster then creates an extra `persistent-state-for-…` volume that Veeam cannot protect. <!-- ev: windows-defaults -->

## Step 5: Wait for the VMs to run

```bash
oc get vmi -n vbr-eval
```

The `PHASE` column shows `Running` for `vbr-linux01`, `vbr-multi01` and `vbr-win01`.

In the OpenShift web console, **Virtualization > VirtualMachines** with the project `vbr-eval` selected lists the VMs with the status `Running`. The screenshot also shows `vbr-linux02`, which page 08 adds.

![The VirtualMachines page of the OpenShift web console, project vbr-eval, with vbr-linux01, vbr-linux02, vbr-multi01 and vbr-win01 Running.](../images/openshift/07-test-vms.png)

## Step 6: Check the result

```bash
scripts/07-check-vms.sh
```

The script ends with `three VMs running, five Block PVCs, markers read`. It fails if any VM has secure boot, EFI persistence or TPM persistence on, if a volume is not Block mode, if the guest agent of any VM is not connected, or if a marker file is missing on a Linux VM. The Windows VM is checked by its guest agent only. <!-- ev: check-green -->

## Next steps

- Back up the VMs: [Create the first backup job](08-first-backup-job.md).
- To remove the test VMs: `oc delete namespace vbr-eval`.

## Where these come from

- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
