# Check Instant Recovery for ROVS VM backups in Veeam

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Start Instant Recovery from a backup of a ROVS VM in the Veeam console and see which target the console accepts and which restore operations Veeam lists.

Time: 10 minutes.

![The Veeam server holds the restore point of vbr-linux02. Instant Recovery shows a message asking for a hypervisor host, because none of VMware, Hyper-V or Nutanix is registered. No OpenShift Virtualization target is offered.](../images/overview/20-instant-recovery.drawio.svg)

Diagram: the restore point, the Instant Recovery button and the missing hypervisor host. [Download the editable SVG](../images/overview/20-instant-recovery.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Instant Recovery request and its message (Steps 1 and 2).

## What you will learn

- What the Instant Recovery button does for a ROVS VM backup.
- Which restore operations Veeam documents for the plug-in.

## Terms used in this page

- **Instant Recovery**: a restore that starts a VM directly from the backup file on a hypervisor host, without copying the disks first.
- **Hypervisor host**: a VMware vSphere, Microsoft Hyper-V or Nutanix host registered in the Veeam backup infrastructure.

## Pass conditions

- The console shows the message `To perform instant recovery to a VM, you must register a hypervisor host first.`
- No wizard for an OpenShift Virtualization target opens.

## Before you begin

- A restore point of `vbr-linux02` in job `vbr-eval-linux02`.
- No VMware, Hyper-V or Nutanix host registered in the backup server.

## Step 1: Click Instant Recovery

In the Veeam console, open **Home**, select **Backups > Disk**, expand `vbr-eval-linux02`, select `vbr-linux02` and click **Instant Recovery** on the ribbon. <!-- ev: ir-click -->

## Step 2: Read the message

The console shows `To perform instant recovery to a VM, you must register a hypervisor host first. Would you like to do it now?` Click **No**. The ribbon offers no choice of target platform. The Veeam page for VM restore lists two restore operations for the plug-in: entire VM restore and file-level recovery. <!-- ev: ir-message -->

## Next steps

With a vCenter Server registered, the same button opens the vSphere wizard. Continue with [Move VMs between vSphere and ROVS with Veeam backups](39-moves-between-vsphere-and-rovs.md).

## Where these come from

- [VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_restore.html)
