# Encrypt ROVS VM backups and restore them with Veeam

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-19 -->

ROVS VM backups are encrypted by the backup repository, not the job. A rescanned backup cannot be restored until someone types its password.

Time: 45 minutes.

![The Veeam server uses a password from the Password Manager to encrypt backups of the VM vbr-t59rst01 in the repository vbr131-ga-nfs-ext2. Restores create the VM vbr-t60rst01.](../images/overview/49-encrypted-backups.drawio.svg)

Diagram: the password, the encrypted repository and the restored VM. [Download the editable SVG](../images/overview/49-encrypted-backups.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The password, created in Step 2 and supplied again in Step 6.
2. The encrypted repository, set up in Step 2 and used in Step 3.
3. The VM vbr-t60rst01, restored in Step 4.

## What you will learn

- Where encryption is set for a backup made by the Veeam Plug-in for KubeVirt.
- How to tell that a ROVS VM backup is encrypted.
- When a restore needs the password, and how to supply it.

## Terms used in this page

- **Encryption password**: a password stored in the Veeam configuration database. Veeam derives the keys that encrypt the backup files from it. The PowerShell cmdlets call it an encryption key.
- **Hint**: the text saved with an encryption password. Veeam shows it when it asks for the password.
- **Access permissions**: settings of a backup repository that apply to backups written by standalone applications, such as the Veeam Plug-in for KubeVirt. They include the encryption password.
- **Backup record**: the entry for a backup in the backup server's configuration database. Removing it leaves the backup files in the repository.
- **Rescan**: a scan of a repository that adds the backups found in its files to the backup server's configuration as new backup records.

## Pass conditions

- A ROVS VM backup is written encrypted and is marked as encrypted.
- It restores to a new VM that boots.
- After the backup is removed from the configuration and rescanned, no restore is possible without the password, and a restore works after the password is supplied.

## Before you begin

- A backup server with the Veeam Plug-in for KubeVirt and a registered ROVS cluster, as in the earlier pages of this guide.
- A backup repository used only for the test. This page uses `vbr131-ga-nfs-ext2`, an NFS share of 200 GB.
- A ROVS VM. This page uses `vbr-t59rst01`, a Fedora 45 VM in namespace `vbr-t65hrd`.

## Step 1: Find where encryption is set

A backup job for Red Hat OpenShift Virtualization has no encryption setting. In the job wizard, **Storage > Advanced job settings** has the tabs **Backup**, **Maintenance**, **Storage**, **Red Hat OpenShift Virtualization** and **Notifications**, and the **Storage** tab has data reduction, compression and storage optimization only. <!-- ev: e01-job -->

![The Storage tab of the advanced settings of a ROVS VM backup job, with no encryption setting](../images/vbr-console/60-job-storage-tab-no-encryption.png)

Encryption is a setting of the repository. Veeam's page [Encrypting Standalone Application Backups in Backup Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/encrypting_backups.html?ver=13) lists the Veeam Plug-In for KubeVirt (Red Hat OpenShift Virtualization), and says that for an NFS file share "backup files are encrypted before uploading to the backup repository", with the password set in the repository's **Access Permissions**. <!-- ev: e02-doc -->

## Step 2: Create a password and turn on encryption for the repository

Run in PowerShell 7 on the backup server, and keep the same session open for steps 5 and 6, which reuse `$pw`, `$repo` and `$key`. Steps 3 and 4 run in the console meanwhile.

```powershell
$pw = Read-Host "Encryption password"
$key = Add-VBREncryptionKey -Password (ConvertTo-SecureString $pw -AsPlainText -Force) -Description "vbr-t60 test key"
$repo = Get-VBRBackupRepository -Name vbr131-ga-nfs-ext2
Set-VBREPPermission -Repository $repo -Type NoOne -EnableEncryption -EncryptionKey $key -Force
(Get-VBREPPermission -Repository $repo).IsEncryptionEnabled
```

`Add-VBREncryptionKey` creates the encryption password, and its `-Description` becomes the hint. `-Type` sets the access permission type of the repository; this test ran with `NoOne`. The last line returns `True`. <!-- ev: e03-repo -->

In the console the same setting is under **Backup Infrastructure > Backup Repositories**, the repository's **Access permissions** command. Veeam's page says to press and hold Ctrl if the command is not shown.

In one run, while the repository had the permission type `Everyone` and encryption on, the **New Backup Job** wizard did not list the repository. With the type `NoOne` and encryption on, the job wizard listed it. The cause was not isolated. <!-- ev: e03-list -->

![The repository list of the New Backup Job wizard without vbr131-ga-nfs-ext2](../images/vbr-console/60-new-job-repository-list.png)

## Step 3: Back up the VM to the repository

Create a backup job named `vbr-t60-enc` for the VM, with the repository as its target, as in [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md). Start it from the console: `Start-VBRJob` does not start a KubeVirt plug-in job. The job ran in 1 minute 52 seconds and ended with `Success`. <!-- ev: e04-backup -->

The backup is marked as encrypted in two places:

- Under **Home > Backups > Disk**, the backup has a key icon.
- `(Get-VBRBackup -Name vbr-t60-enc).EncryptionState` returns `Decrypted`. The value names an encrypted backup that this server can read because it holds the password. An unencrypted backup returns `Unencrypted`.

![The encrypted backup vbr-t60-enc with a key icon under Backups > Disk](../images/vbr-console/60-encrypted-backup-key-icon.png)

## Step 4: Restore on the same server

Restore the VM with **Restore entire VM > Red Hat OpenShift Virtualization**, to a new location and a new name, as in [Restore an entire VM to a new name with Veeam on ROVS](09-restore-entire-vm.md). While the backup server has the password in its configuration, no password is asked. The restore to `vbr-t60rst01` took 66 seconds, and the VM ran Fedora 45 with the guest agent connected. <!-- ev: e05-restore -->

## Step 5: Remove the backup and the password, then rescan

This step leaves the backup server with the backup files but without the backup record or the password.

```powershell
Remove-VBRBackup -Backup (Get-VBRBackup -Name vbr-t60-enc) -Confirm:$false
Set-VBREPPermission -Repository $repo -Type NoOne -EnableEncryption:$false -Force
Remove-VBREncryptionKey -EncryptionKey $key
Sync-VBRBackupRepository -Repository $repo
```

- `Remove-VBRBackup` without `-FromDisk` removes the record only. The files stay in the repository.
- Encryption must be turned off on the repository before the password can be removed. Otherwise `Remove-VBREncryptionKey` fails with `Unable to delete passwords that are currently in use`.
- Without `-EnableEncryption:$false`, `Set-VBREPPermission` left encryption on. Without `-Force`, it waited for a confirmation that a remote session cannot answer.

After the rescan, the backup was listed by `Get-VBRImportedEncryptedBackup`, and `Get-VBRImportedEncryptedBackupHint` returned the hint `vbr-t60 test key`. The backup was listed as encrypted even in a rescan run while the password was still in the configuration. <!-- ev: e06-locked -->

In the console the backup is under **Home > Backups > Disk (Encrypted)**. Its shortcut menu has only **Specify password** and **Delete from Disk**. No restore is offered. <!-- ev: e06-locked -->

![The locked backup under Disk (Encrypted), with only Specify password and Delete from Disk](../images/vbr-console/60-locked-backup-menu.png)

## Step 6: Supply the password

In the console, use **Specify password**. In PowerShell, pass the password as a plain string:

```powershell
$eb = Get-VBRImportedEncryptedBackup | Where-Object Name -eq vbr-t60-enc
Set-VBREncryptedBackupPassword -Backup $eb -Password $pw
```

`-Password` takes strings. A secure string is converted to the text `System.Security.SecureString`: the cmdlet returned no error, the server log recorded `Invalid password`, and the backup stayed locked. <!-- ev: e07-password -->

With the right password, the backup moved within a minute to **Home > Backups > Disk (Imported)** with its restore point, and `EncryptionState` returned `Decrypted`. <!-- ev: e07-password -->

![The backup under Disk (Imported) after the password was supplied](../images/vbr-console/60-imported-after-password.png)

## Step 7: Restore from the imported backup

Restore from **Disk (Imported)** with **Restore entire VM > Red Hat OpenShift Virtualization**, to a new location. The restore to `vbr-t60rst02` ended with `Success` after 56 seconds, and the VM ran Fedora 45 with the guest agent connected. <!-- ev: e08-restore -->

![The restore session of vbr-t60rst02 with Success](../images/vbr-console/60-restore-after-password.png)

`Get-VBRRestorePoint` does not read the imported backup. It fails with `Cannot get restore points from backup vbr-t60-enc, because it is encrypted or created by an enterprise application plug-in`, so the restore runs from the console. <!-- ev: e07-password -->

## Where the password is needed

| Situation | Password needed |
|---|---|
| Backup and restore on the server that holds the password and the backup's record | No |
| The backup record is removed and the repository is rescanned | Yes. A rescan while the password was still in the configuration also left the backup locked |

Table 1. When a restore of an encrypted ROVS VM backup needs the password.

Without the password the backup data cannot be read, so it is lost. When it asks for the password, the backup server shows only the hint. `Get-VBRImportedEncryptedBackupHint` also returned `IsEnterpriseRestoreAvailable` `False`, so the backup server offered no way to restore the backup without the password. <!-- ev: e06-locked -->

## Limits of this test

- The import ran on the same backup server, after the record and the password were removed. A second backup server, as after a rebuild, was not used.
- Encryption with a key management server was not tried.
- Why the **New Backup Job** wizard left out the repository with the permission type `Everyone` was not isolated.

## Next steps

- Clean up: delete the restored VMs, then the backup from **Disk (Imported)** with **Remove from > Disk**, then the job.
- To put encrypted backups on a scale-out repository, see [Encrypting Standalone Application Backups in Backup Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/encrypting_backups.html?ver=13): the performance tier uses the scale-out repository's access permissions, and the capacity tier has its own encryption setting.

## Where these come from

- [Encrypting Standalone Application Backups in Backup Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/encrypting_backups.html?ver=13)
