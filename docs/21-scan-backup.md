# Scan a ROVS VM backup for malware with Veeam Backup

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Run Scan Backup on a backup of a ROVS Windows VM with a YARA rule, read the session and scan log, and see how the scan picks the last clean restore point.

Time: 4 hours, most of it waiting for the scan.

![The Veeam server scans the restore points of vbr-win01 in the backup vbr-eval-nfs with the YARA rule FindEicar.yara, and reports the last clean restore point.](../images/overview/21-scan-backup.drawio.svg)

Diagram: the backup, the YARA rule and the scan result. [Download the editable SVG](../images/overview/21-scan-backup.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Scan Backup session (Steps 2 to 4).
2. The scan log, which names the last clean restore point (Steps 5 and 6).

## What you will learn

- What the Scan Backup dialog offers for a ROVS VM backup.
- What the scan needs: a Linux mount server on Rocky Linux or RHEL, and a YARA rule file on the backup server.
- How the scan reports a match and which restore point it calls clean.

## Terms used in this page

- **Scan Backup**: a Veeam action that mounts the disks of restore points and scans the files for malware.
- **YARA rule**: a text file that describes strings or patterns. The scan reports each file that matches.
- **Mount server**: the host that mounts the backup disks for the scan. For a Windows VM the Windows backup server is used. For a Linux VM a default Linux mount server is used.
- **EICAR**: a harmless 68-byte test string that antivirus products treat as a virus.
- **Clean restore point**: a restore point in which the scan found no match.

## Pass conditions

- The Scan Backup session ends with `Warning` and lists the newest restore point as `Warning` and the previous restore point as `Success`.
- The last session line reads `Latest available clean restore point from the selected time range was created on` followed by the date of the previous restore point.
- The Scan Log names `malware-test\eicar.com`.

## Before you begin

- The backup `vbr-eval-nfs` with a restore point of `vbr-win01` made after the test files were staged. Run `scripts/lib/ps/stage-malware-test-files.ps1` in the VM first. It writes `eicar.com`, three ransom-note style text files and 1000 `*.locked` files under `C:\malware-test`, and adds a Windows Defender exclusion for that folder.
- The rule file `examples/FindEicar.yara` in `C:\Program Files\Veeam\Backup and Replication\Backup\YaraRules\` on the backup server.
- A default Linux mount server on Rocky Linux or RHEL (see [Restore guest files](19-restore-guest-files.md)), only for scans of Linux VMs.

## Step 1: Open the Scan Backup dialog

In the Veeam console, open **Home**, select **Backups > Disk**, expand `vbr-eval-nfs`, select `vbr-win01` and click **Scan Backup** on the ribbon. The dialog offers three scan modes: **Find the last clean restore point**, **Find the last clean restore point in range** and **Scan content of all restore points in range**. Under **Scan engine** it offers a Veeam Threat Hunter scan and a YARA rule scan. A scan range sets the first and last restore point, and a check box continues the scan after the first match. <!-- ev: scan-dialog -->

![The Scan Backup dialog](../images/vbr-console/26-scan-backup-dialog.png)

## Step 2: Choose the YARA rule

Select **Scan restore points with the following YARA rule** and pick `FindEicar.yara`. The list shows the rule files in the `YaraRules` folder of the backup server. The rule matches the text `EICAR-STANDARD-ANTIVIRUS-TEST-FILE`. Select **Find the last clean restore point** and click **OK**. <!-- ev: scan-yara-rule -->

![YARA rule selected](../images/vbr-console/26-scan-yara-selected.png)

## Step 3: Check what a Linux VM needs

A scan of a Linux VM failed until a default Linux mount server existed. The server must run Rocky Linux or RHEL. On Rocky Linux 9 the scan also needed `libmsi1` from EPEL, `samba-client` and `samba-common-tools`. The mount server must reach the backup server on port 443 and the NFS repository on port 2049. A scan of the Btrfs root of `vbr-linux02` read only the EFI volume. <!-- ev: scan-linux-mount -->

![The scan of a Linux VM failed](../images/vbr-console/26-scan-yara-failed.png)

## Step 4: Wait for the scan and read the session

The scan of one restore point of `vbr-win01` took 1 hour 27 minutes for the newest point and 44 minutes for the previous one. The scan reads the whole NTFS volume through the Windows mount server. The session ended with `Warning`. The newest restore point is `Warning` and the previous one is `Success`. The session lists `Latest available clean restore point from the selected time range was created on 11/11/2026 5:24:38 AM`. <!-- ev: scan-result -->

![The Scan Backup session](../images/vbr-console/29-scan-eicar-session.png)

## Step 5: Read the Scan Log

Click **Scan Log**. Notepad opens the antivirus log. It lists `malware-test\eicar.com` with the text `could not open file: Operation did not complete successfully because the file contains a virus`. The mount server's own Windows Defender blocked the file when the YARA scan tried to open it. The log lists no `FindEicar` line for the file. <!-- ev: scan-log -->

![The Scan Log of the EICAR scan](../images/vbr-console/29-scan-eicar-log.png)

## Step 6: See how a rule tag changes the result

A scan with `examples/FindWinHosts.yara` matched the Windows `hosts` file in three restore points and ended with `Warning` and the message `Cannot find a clean restore point in the selected time range`. The Scan Log shows the match as `FindWinHosts [SuppressMalwareDetectionNotification] <path>`. The tag is part of the rule's own text. <!-- ev: scan-hosts -->

![A Warning with no clean restore point](../images/vbr-console/28-scan-win-yara-warning.png)

![The log line for the match](../images/vbr-console/28-scan-win-yara-log.png)

## Step 7: Run the scan from PowerShell

`Start-VBRScanBackup -Object $o -ScanMode MostRecent -EnableYARAScan -YARARule 'FindEicar.yara'` runs the scan. The command blocks until the scan ends and returns no session object. Read the result in the console. Get the object with `Get-VBRBackupObject -Backup $b`. <!-- ev: scan-powershell -->

## Next steps

Remove `C:\malware-test` and its Defender exclusion when you no longer need the test files. Continue with the next test page.

## Where these come from

- [Malware Detection (Veeam help center)](https://helpcenter.veeam.com/docs/vbr/userguide/malware_detection.html)
- [Considerations and Limitations (Veeam Plug-in for KubeVirt)](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
