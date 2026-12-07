# Move VMs between vSphere and ROVS with Veeam backups
<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Restore a vSphere VM backup to ROVS from the Veeam console, then see which restore choices the console offers for a ROVS VM backup toward vSphere.

Time: 90 minutes.

![The Veeam server restores the backup of vbr-guide-ubuntu01 from vSphere into the namespace vbr-vs2k on the ROVS cluster. For ROVS backups such as vbr-rlin01 the console offers other restore choices toward vSphere.](../images/overview/39-moves-between-vsphere-and-rovs.drawio.svg)

Diagram: the vSphere backup, the Veeam server and the restored VM in the ROVS namespace. [Download the editable SVG](../images/overview/39-moves-between-vsphere-and-rovs.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Entire VM restore of the vSphere backup (Steps 1 and 2).
2. The restored VM, checked on the cluster in Step 3.

## What you will learn

- How to restore a vSphere VM backup into a ROVS namespace.
- Which restore choices the console offers for a ROVS VM backup toward vSphere.
- What changes in the restored VM.

## Terms used in this page

- **Entire VM restore**: a restore that rebuilds a whole VM, with all its disks, from a restore point.
- **Instant Recovery**: a restore that starts a VM on a hypervisor host directly from the backup file.
- **Restore point**: one backup of a VM at one moment.

## Pass conditions

- The restore session of the vSphere VM ends with `Success` and a VM runs in namespace `vbr-vs2k`.
- The console lists restore choices for a ROVS backup and for a vSphere backup, and the lists differ.
- The Instant Recovery session of a ROVS Windows VM to vSphere ends with `Success`.
- The Instant Recovery session of a ROVS Linux VM to vSphere ends with `Success` once vPower NFS runs on the Linux mount server.

## Before you begin

- `<mount-server-ip>` stands for the address of the Rocky Linux 9 server that is the default Linux mount server: the `VBR_LNX_IP` value in `state/vbr-rky.env`, which `scripts/08-provision-linux-server.sh` writes when you set the Rocky variables named in its header.
- A restore point of a vSphere VM from [Back up a vSphere VM and start Instant Recovery in Veeam](38-vsphere-instant-recovery.md).
- The ROVS cluster `my-rovs-cluster` in the backup infrastructure and the namespace `vbr-vs2k` on it: `oc create ns vbr-vs2k`.
- A restore point of a ROVS VM, here `vbr-rlin01` in job `vbr-r-main`, and one of a ROVS Windows VM, here `vbr-win01`.
- The security group rules from page 38, so that the ESXi hosts reach the backup server.

## Step 1: Open the Entire VM menu for a vSphere backup

In the console, open **Home**, select **Backups > Disk**, expand `vbr-guide-vs`, select `vbr-guide-ubuntu01` and click **Entire VM** on the ribbon. The menu lists `VMware vSphere...`, `Red Hat OpenShift Virtualization...`, `Amazon EC2...`, `Microsoft Azure...` and `Google CE...`. Select `Red Hat OpenShift Virtualization...`. <!-- ev: mv-vs-menu -->

Veeam lists backups of VMware vSphere VMs among the backups that restore to an OpenShift Virtualization cluster. <!-- ev: mv-cited-sources -->

## Step 2: Restore into the new namespace

Click **Next** on the **Virtual Machines** page, select **Restore to a new location, or with different settings** and click **Next**. On the **Cluster** page the namespace shows `Select target namespace` and the cluster `Not specified`. Click **Cluster...**, click the refresh icon, search for `vbr-vs2k`, select it and click **OK**. <!-- ev: mv-cluster -->

On the **Storage** page select the disk, click **Storage...**, search for `ceph-rbd-virtualization`, select the single result and click **OK**. The disk shows as `vbr-guide-ubuntu01-flat.vmdk`. <!-- ev: mv-storage -->

Click **Next** on the **Name** and **Network** pages. The network page maps the vSphere port group to `Not connected`. On the **Summary** page select **Power on target VM after restoring** and click **Finish**. <!-- ev: mv-summary -->

## Step 3: Check the VM on the cluster

The restore session ended with `Success` after 32 minutes. On the cluster, run:

```bash
oc get vm,vmi -n vbr-vs2k
oc get vm vbr-guide-ubuntu01 -n vbr-vs2k -o jsonpath='{.spec.template.spec.domain.devices.disks}'
```

The VM is `Running` with `READY True`. The disk is on the bus `sata` and the VM has no network interface. The console of the VM, read with `virsh screenshot` in the `virt-launcher` pod, shows `Ubuntu 22.04.5 LTS ubuntu tty1` and `ubuntu login:`. <!-- ev: mv-result -->

Veeam documents that it converts the disk controllers of a restored VM from another platform from SCSI to SATA. <!-- ev: mv-cited-sata -->

## Step 4: Open the Entire VM menu for a ROVS backup

In **Backups > Disk**, expand `vbr-r-main`, select `vbr-rlin01` and open **Entire VM** on the ribbon. The menu lists `Red Hat OpenShift Virtualization...`, `Amazon EC2...`, `Microsoft Azure...` and `Google CE...`. It has no `VMware vSphere...` entry. <!-- ev: mv-kv-menu -->

## Step 5: Open Instant Recovery for a ROVS backup

With `vbr-rlin01` selected, click **Instant Recovery** on the ribbon. With a vCenter Server in the backup infrastructure, the console opens the wizard `Instant Recovery to VMware vSphere` with `vbr-rlin01` and its restore point in the list. The **Destination** page asks for a host or cluster, VM folder, resource pool and network. <!-- ev: mv-kv-ir -->

Veeam documents Instant VM Recovery of OpenShift Virtualization VMs to VMware vSphere, Hyper-V, Nutanix AHV and Proxmox VE, and no Instant Recovery from another platform to OpenShift Virtualization. <!-- ev: mv-cited-ir -->

Run `scripts/lib/ps/vsphere-instant-recovery.ps1 -VmName <name> -PowerOn` from page 38 for the newest restore point of a ROVS VM, after the security group change in page 38.

For `vbr-rlin01`, a Linux VM, the session failed after 1 minute 22 seconds, both before and after the change. The log shows `Failed to connect to vPower NFS on host '<mount-server-ip>'` and `Unable to find vPowerNFS component for host`. Veeam picked the Linux mount server, as it did for the vSphere Linux VM in page 38.

After vPower NFS was turned on for the Linux mount server (page 38, "Linux VMs"), the same Instant Recovery of `vbr-rlin01` ended with `Success` after 8 minutes 44 seconds. The log shows `Converting Linux VM`, `Consider installing VMware Tools in the guest OS at your convenience`, `Powering on VM` and `vbr-rlin01-ir has been recovered successfully`. The session then waited for `Migrate to production`. I did not check that the guest reached a login prompt. <!-- ev: mv-kv-ir-run -->

For `vbr-win01`, a Windows VM with the restore point of 7:30:51 AM on 11/13, the session used the backup server as the mount server. Its log shows `Performing V2V conversion`, `Conversion completed, first VM boot may take longer time than usual`, `Consider installing VMware Tools in the guest OS at your convenience`, `Powering on VM` and `vbr-win01-ir has been recovered successfully`. <!-- ev: mv-kv-ir-win -->

In vCenter the recovered VM was `poweredOn` with the guest type `Microsoft Windows Server 2012 (64-bit)`, 4 vCPUs, 16384 MB, EFI firmware, one 20 GB disk on an LSI Logic SAS controller and no network adapter. The console showed the Windows logo and a spinner at 136 seconds, and a plain blue screen at 376 and at 436 seconds. The logon screen did not appear in that time. <!-- ev: mv-kv-ir-boot -->

Stop publishing the VM with `Stop-VBRInstantRecovery`. The VM left vCenter.

## Next steps

Delete the restored VM and its volume: `oc delete vm vbr-guide-ubuntu01 -n vbr-vs2k`, then `oc delete pvc --all -n vbr-vs2k`. Then continue with the next test page.

## Where these come from

- [Performing Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_entire_vm_restore.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- [Performing Instant VM Recovery](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_instant_vm_recovery.html)
