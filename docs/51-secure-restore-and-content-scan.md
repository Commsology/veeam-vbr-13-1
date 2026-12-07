# Scan ROVS VM backups for malware before a restore in Veeam

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-19 -->

Secure Restore and a SureBackup content scan ran on a ROVS VM backup, but neither scanned its btrfs root file system. The REST API reports a malware status.

Time: 40 minutes.

![The Veeam server mounts the restore point of vbr-t59rst01 from the job vbr-t62-sobr through a Linux mount server. Secure Restore scans an exported disk, and a content scan SureBackup job scans the restore point.](../images/overview/51-secure-restore-and-content-scan.drawio.svg)

Diagram: the restore point, the mount server and the two scans. [Download the editable SVG](../images/overview/51-secure-restore-and-content-scan.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The disk exported with Secure Restore, in Step 2.
2. The content scan SureBackup job, created and run in Step 3.

## What you will learn

- Which ROVS restore offers Secure Restore, and what it scanned.
- How to create and run a SureBackup job in backup verification and content scan mode with PowerShell.
- Why a scan of a Fedora guest covered only its EFI partition, and where Veeam says so.
- What the REST API returns as the malware status of a ROVS VM restore point.

## Terms used in this page

- **Secure Restore**: a page of some restore wizards that scans the backup with antivirus software before the restore runs.
- **Veeam Threat Hunter**: Veeam's own antivirus engine, offered on the Secure Restore page.
- **SureBackup**: a Veeam job type that checks restore points. In **backup verification and content scan** mode it reads the backup files and scans their content, without starting the VM.
- **Mount server**: the server on which Veeam mounts the file systems of a backup so that they can be scanned. For a Linux guest it is the default Linux mount server, here `<mount-server-ip>`, which runs Rocky Linux 9 ([Scan a ROVS VM backup for malware with Veeam Backup](21-scan-backup.md)).
- **btrfs**: the file system of the Fedora root partition in the test VM.

## Pass conditions

- The page records the result of Secure Restore of a ROVS VM backup.
- The page records the result of a SureBackup job in backup verification and content scan mode.
- The page records whether the REST API reports the malware status of a ROVS VM restore point.

## Before you begin

- `<linux-server-ip>` stands for the address of the Linux server: the `VBR_LNX_IP` value in `state/vbr-lnx.env`, which `scripts/08-provision-linux-server.sh` writes.
- `<mount-server-ip>` stands for the address of the Rocky Linux 9 server that is the default Linux mount server: the `VBR_LNX_IP` value in `state/vbr-rky.env`, which `scripts/08-provision-linux-server.sh` writes when you set the Rocky variables named in its header.
- A backup server with the Veeam Plug-in for KubeVirt, a ROVS VM backup, and a default Linux mount server, as in [Scan a ROVS VM backup for malware with Veeam Backup](21-scan-backup.md).
- This page uses the restore point of `vbr-t59rst01` in job `vbr-t62-sobr`. The VM runs Fedora 45. Its root disk has an EFI partition and a btrfs root partition.

## Step 1: Find the restore that offers Secure Restore

The **Restore entire VM > Red Hat OpenShift Virtualization** wizard has the pages **Virtual Machines**, **Restore Mode**, **Cluster**, **Storage**, **Name**, **Network**, **Reason** and **Summary**. It has no **Secure Restore** page. <!-- ev: s01-wizards -->

![The Summary page of the ROVS entire VM restore wizard, with no Secure Restore page in the list](../images/vbr-console/64-entire-vm-wizard-no-secure-restore.png)

The **Export content as virtual disks** wizard has a **Secure Restore** page, as on [Export VM disks from a Veeam backup of a ROVS VM](18-export-disks.md). <!-- ev: s01-wizards -->

## Step 2: Export a disk with Secure Restore

1. In **Home > Backups > Disk**, right-click the VM and select **Export content as virtual disks**. Keep the newest restore point and all disks.
2. On the **Target** page select the Linux server `<linux-server-ip>`, enter a folder, and select **VHDX** with **Dynamic** disks. The server list holds managed Linux servers and ESXi hosts, not the backup server.
3. On the **Secure Restore** page, select **Scan the backup content with Veeam Threat Hunter prior to performing a recovery**, keep **Abort disk recovery**, and select **Scan the entire image**.

   ![The Secure Restore page with the Threat Hunter scan selected](../images/vbr-console/64-secure-restore-page.png)

4. Enter a reason and click **Finish**.

The session ended with `Warning` after 1 minute 32 seconds. Its log reads `Antivirus scan has been completed for [vbr-t59rst01]: Scanned volumes: [efi]`, then `Mount operation had some errors, not all disks may have been scanned for malware.`, then `[efi] No threats detected`. The disk export then ran and completed. <!-- ev: s02-secure -->

![The Exporting disk session with Warning and Scanned volumes: efi](../images/vbr-console/64-secure-restore-warning.png)

The scan ran on the mount server `<mount-server-ip>`. Its helper session logged `Unable to mount device [/dev/loop1] with filesystem [btrfs]`, so only the EFI partition was scanned. <!-- ev: s02-secure -->

## Step 3: Create and run a content scan SureBackup job

A SureBackup job in this mode needs no virtual lab. Veeam's page [Verifying Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_verify_backup.html) for the KubeVirt plug-in names this mode. Run in PowerShell 7 on the backup server:

```powershell
$job = Get-VBRJob -Name vbr-t62-sobr
$linked = New-VBRSureBackupLinkedJob -Job $job
$opts = New-VBRSureBackupJobVerificationOptions -EnableDiskContentValidation -EnableMalwareScan
$sb = Add-VBRSureBackupContentScanJob -Name vbr-t64-sb -LinkedJob $linked -VerificationOptions $opts
Start-VBRSureBackupJob -Job $sb -RunAsync
```

`Add-VBRSureBackupContentScanJob` printed `Specify SNMP settings in Menu > Options.` as a warning and created the job. <!-- ev: s03-sb -->

The session ran for 2 minutes 53 seconds and ended with `Success`. `Get-VBRSureBackupTaskSession` returned `ValidationTestStatus` `Success` and `VirusScanStatus` `Success`. <!-- ev: s03-sb -->

The task log, `C:\ProgramData\Veeam\Backup\vbr-t64-sb\Task.vbr-t59rst01.<restore point ID>.log`, shows the same mount failure as Secure Restore: `Unable to mount device [/dev/loop1] with filesystem [btrfs]`, then `[efi] Scanning...` and `[efi] No threats detected`. Unlike the Secure Restore session, the SureBackup session and task show no warning. <!-- ev: s03-sb -->

## Step 4: Read the malware status from the REST API

Call the REST API on port 9419 of the backup server. Get a token with `POST /api/oauth2/token` and a form body `grant_type=password`, `username` and `password`, and send the header `x-api-version: 1.3-rev2` with every call. `$h` holds that header and `Authorization: Bearer <token>`:

```powershell
Invoke-RestMethod -SkipCertificateCheck -Headers $h `
  -Uri "https://localhost:9419/api/v1/restorePoints?limit=1000&orderColumn=CreationTime&orderAsc=false"
```

ROVS VM restore points are in the result with `platformName` `CustomPlatform`, the `platformId` of the KubeVirt plug-in, and a `malwareStatus` field:

```json
{"platformName":"CustomPlatform","type":"Full","malwareStatus":"Clean","guestOsFamily":"Linux","name":"vbr-t59rst01","platformId":"3b4a0124-3fc3-4557-a577-b795be2b2f2e","allowedOperations":["StartFlrRestore"]}
```

All 460 restore points on the server, 438 of them ROVS, returned `Clean`. <!-- ev: s04-rest -->

## What the scans cover

| Check | Result shown | What was scanned |
|---|---|---|
| Secure Restore, Export content as virtual disks | Warning: not all disks may have been scanned | EFI partition only |
| SureBackup, backup verification and content scan | Success | EFI partition only |
| REST `malwareStatus` | Clean | Reports the status Veeam holds; it scans nothing |

Table 1. Malware checks on a Fedora 45 ROVS VM backup with a btrfs root partition.

A file system that the mount server cannot mount is not scanned. In the test the SureBackup content scan still reported `Success`, and only its task log named the btrfs partition it skipped. A clean result covers only the file systems that the mount server can mount.

## Limits of this test

- No restore point was marked infected or suspicious, so a change of `malwareStatus` was not seen.
- Only a btrfs guest was scanned. A guest with ext4 or XFS file systems was not.
- A YARA scan was not run.

## Next steps

- Clean up: delete the exported VHDX file on the Linux server, and the SureBackup job with `Remove-VBRSureBackupJob`.
- For a YARA scan of a ROVS VM backup, see [Scan a ROVS VM backup for malware with Veeam Backup](21-scan-backup.md).

## Where these come from

- [Verifying Backups](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_verify_backup.html)
