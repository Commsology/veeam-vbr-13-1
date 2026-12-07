# Protect Veeam configuration with a backup to object storage

<!-- evidence: executed where=my-rovs-cluster date=2026-11-13 -->

Send the Veeam configuration backup to a locked IBM Cloud Object Storage bucket, meet the encryption rule and read the file and its retention there.

Time: 30 minutes.

![The Veeam server runs a configuration backup, encrypted with a password from the Password Manager, to the repository vbr131-ga-cos-ibm-immutable. The bucket holds the .bco file under Veeam/Configuration with a 30 day lock.](../images/overview/33-config-backup-and-recovery.drawio.svg)

Diagram: the configuration backup job, its repository and the locked file in the bucket. [Download the editable SVG](../images/overview/33-config-backup-and-recovery.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The configuration backup job, with encryption turned on in Steps 2 and 3 and run in Step 4.
2. The .bco file and its retention, read in Step 5.

## What you will learn

- Which repositories the **Configuration Backup** settings offer.
- What Veeam requires before it runs a configuration backup to object storage.
- Where the configuration backup file lands in the bucket and how long it is locked.
- Where the configuration restore wizard asks for the backup file.

## Terms used in this page

- **Configuration backup**: a backup of the settings of the Veeam backup server, such as jobs, repositories and credentials. It is stored in a file with the extension `.bco`.
- **Password Manager**: the Veeam list of passwords that protect encrypted backups and configuration backups.
- **Retain-until date**: the date and time before which a locked object version in the bucket cannot be deleted or changed.

## Pass conditions

- **Backup now** to the object storage repository with encryption off is refused with the message that encryption must be enabled.
- After encryption is on, **Backup now** ends with `Last successful backup` set to the current time, and the job result is `Success`.
- The bucket holds a `.bco` object under `Veeam/Configuration/` with the mode `COMPLIANCE`.
- The **Configuration Restore** wizard opens and asks for a repository and a backup file.

## Before you begin

- The object storage repository `vbr131-ga-cos-ibm-immutable`, as in [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md).
- The IBM Cloud CLI with the `cloud-object-storage` plug-in, and the HMAC keys of the bucket in `state/cos.env`. Load the bucket settings that the commands use with `source state/cos.env`. This sets `COS_INSTANCE_CRN`, `COS_BUCKET_NAME` and `COS_REGION`.
- The settings before the change were: repository `Default Backup Repository`, 10 restore points to keep, a daily run at 10:00 AM and no encryption.
- A locked bucket keeps each configuration backup file for the retention period. The file from this page cannot be deleted before 2026-12-13.

## Step 1: Choose the object storage repository

Open the main menu with the three-line button at the top left and select **Configuration Backup**. The **Configuration Backup Settings** window shows **Enable configuration backup to the following repository** ticked, the repository `Default Backup Repository (Created by Veeam Backup)`, **Restore points to keep** `10`, **Perform backup on** `Daily at 10:00 AM` and **Enable configuration backup file encryption** unticked. <!-- ev: s01-defaults -->

![The Configuration Backup Settings window before the change](../images/vbr-console/38-config-backup.png)

Open the repository list. It offers three entries: `Default Backup Repository (Created by Veeam Backup)`, `vbr131-ga-cos-ibm-immutable (IBM Cloud Object Storage with object lock)` and `vbr131-ga-nfs-repo (VPC file share, NFS 4.1 (lab repository))`. Select the second. The free-space line shows `N/A`. <!-- ev: s02-list -->

![The object storage repository selected for the configuration backup](../images/vbr-console/38-config-cos.png)

Veeam documents the choice: [Creating Immutable Configuration Backups](https://helpcenter.veeam.com/docs/vbr/userguide/config_backup_immutable.html) lists "Object storage repositories", "Hardened repositories", "HPE StoreOnce repositories" and "Dell Data Domain repositories" as repositories that keep immutable configuration backups. <!-- ev: s03-cited-immutable -->

## Step 2: Run the backup without encryption

Click **Backup now**. Veeam shows an error window: `Configuration backup encryption must be enabled because product configuration contains security information already.` No backup file is written. <!-- ev: s04-refused -->

![The error that encryption must be enabled](../images/vbr-console/38-config-encrypt-required.png)

Veeam documents the rule: [Creating Encrypted Configuration Backups](https://helpcenter.veeam.com/docs/vbr/userguide/config_backup_encrypted.html) reads "If you have created at least one password in the Password Manager on the backup server. In this case, Veeam Backup & Replication will not start configuration backup job until you enable encryption." <!-- ev: s05-cited-encrypted -->

## Step 3: Turn encryption on with a new password

Click **OK** on the error. Tick **Enable configuration backup file encryption** and click **Add** next to the **Password** list. The **Password** window has a **Hint** field that holds `Created by VBR131-GA-SRV-0\Administrator at 11/13/2026 2:30 AM.` and a **Password** field. Enter a password of your own. The field shows the text `Password length is adequate.` and the window warns `Do not lose your passwords. Veeam Support cannot recover lost passwords or retrieve your data from encrypted backup files.` Click **OK**. <!-- ev: s06-password -->

![The Password window with a masked password](../images/vbr-console/38-config-password.png)

The **Password** list now shows `Created by VBR131-GA-SRV-0\Administrator at 11/13/2026 2:30 A...` and a warning `Loss protection disabled`. Keep the password in your own secret store: the configuration restore asks for it. <!-- ev: s07-loss-protection -->

## Step 4: Run the configuration backup

Click **Backup now**. **Last successful backup** shows `Processing...` with a spinner, and when the backup ends it shows `11/13/2026 2:32 AM`. <!-- ev: s08-run -->

![The configuration backup finished](../images/vbr-console/38-config-done.png)

On the backup server read the job:

```powershell
Import-Module Veeam.Backup.PowerShell -DisableNameChecking
Get-VBRConfigurationBackupJob | Select-Object Enabled,Repository,RestorePointsToKeep,EncryptionOptions,LastResult,LastState | Format-List
```

The output shows `Enabled : True`, `RestorePointsToKeep : 10`, `EncryptionOptions : True`, `LastResult : Success` and `LastState : Stopped`. The repository value is the type `Veeam.Backup.Core.S3CompatibleRepositoryAdapter`. <!-- ev: s09-job -->

## Step 5: Read the file in the bucket

List the objects that changed in the bucket and read the retention of the new object. These commands read only:

```bash
. state/cos.env
ibmcloud cos config crn --crn "$COS_INSTANCE_CRN" --force
ibmcloud cos objects --bucket "$COS_BUCKET_NAME" --region "$COS_REGION" --prefix Veeam/Configuration/ --output json
ibmcloud cos object-retention-get --bucket "$COS_BUCKET_NAME" --key "<key of the .bco object>" --region "$COS_REGION" --output json
```

The bucket gained one object: `Veeam/Configuration/native/VBR/VeeamConfigBackup/vbr131-ga-srv-0/vbr131-ga-srv-0_2026-11-13_02-32-09.bco`, 737,511 bytes, written at 08:32:45 UTC. The folder `native` is the folder of the repository. The retention read returns `"Mode": "COMPLIANCE"` and `"RetainUntilDate": "2026-12-13T08:32:26Z"`, which is 30 days after the backup. The version listing of the prefix shows one version and no delete marker. <!-- ev: s10-bucket -->

The data blocks of the VM backup in the same bucket carried 60 days. The configuration backup file carried 30. <!-- ev: s11-compare -->

## Step 6: Open the configuration restore wizard

In the **Configuration Backup Settings** window click **Restore** in the **Restore** group. The **Veeam Backup and Replication Configuration Restore** wizard opens after a few seconds, in its own window. The **Restore Mode** page offers **Restore**, "Use this mode if you have unexpectedly lost your backup server", and **Migrate**, "Use this mode if you are performing planned migration of your backup server to a new computer". <!-- ev: w01-mode -->

![The Restore Mode page of the configuration restore](../images/vbr-console/38-config-restore-wizard.png)

Click **Next**. The **Configuration Backup** page has the list **Backup repository** set to `This server`, a **Backup file** field and a **Browse** button. The page says `Configuration backup files located in remote backup repositories will be copied locally into a temporary folder. This may take some time.` Click **Cancel** and **Yes** to leave without a restore. <!-- ev: w02-file -->

![The Configuration Backup page of the restore wizard](../images/vbr-console/38-config-restore-file.png)

## Step 7: Put the settings back

The configuration backup job runs every day at 10:00 AM. Every run to the locked repository writes a file that stays for its retention period. To stop that, open **Configuration Backup**, select `Default Backup Repository (Created by Veeam Backup)` in the repository list and click **OK**. The job then reports the repository `Default Backup Repository`, `RestorePointsToKeep` `10` and `EncryptionOptions` `True`. Encryption stays on. <!-- ev: x01-revert -->

## Next steps

- Store the configuration backup password where you store the other lab secrets. [Creating Encrypted Configuration Backups](https://helpcenter.veeam.com/docs/vbr/userguide/config_backup_encrypted.html) states that an unencrypted configuration backup restores to any backup server without a password, and that credentials, encryption keys and certificates are not stored in it.
- The file `vbr131-ga-srv-0_2026-11-13_02-32-09.bco` stays in the bucket until 13 December 2026.

## Where these come from

- [Creating Immutable Configuration Backups](https://helpcenter.veeam.com/docs/vbr/userguide/config_backup_immutable.html)
- [Creating Encrypted Configuration Backups](https://helpcenter.veeam.com/docs/vbr/userguide/config_backup_encrypted.html)
