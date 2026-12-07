# Back up ROVS VMs to a Veeam hardened repository on a VSI

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-19 -->

A Veeam hardened repository on a Rocky Linux VSI keeps ROVS VM backups immutable: Veeam refused to delete one, and an Entire VM restore from it succeeded.

Time: 45 minutes, plus about 15 minutes to build the server.

![The Veeam server vbr131-ga-srv-01 adds the VSI vbr131-ga-hrd-01 as the hardened repository vbr131-ga-hrd-repo. The data mover for the VM vbr-t65hrd01 writes immutable backups to it.](../images/overview/45-hardened-repository.drawio.svg)

Diagram: the Linux VSI that holds the hardened repository and how the server and the VM reach it. [Download the editable SVG](../images/overview/45-hardened-repository.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The VSI vbr131-ga-hrd-01 with the hardened repository vbr131-ga-hrd-repo, built in Step 1 and added in Steps 2 and 3.

## What you will learn

- How to build a Linux server in IBM Cloud VPC that Veeam accepts as a hardened repository.
- How to add it to Veeam with single-use credentials, so that Veeam keeps no password for it.
- What happens when someone tries to delete an immutable backup.
- Which access to take away from the server after Veeam has added it.

## Terms used in this page

- **Hardened repository**: a Veeam backup repository on a Linux server where Veeam sets the Linux immutable attribute on backup files. Veeam does not change or delete those files until the immutability period ends.
- **Single-use credentials**: an SSH user name and password that Veeam uses once, to deploy its Data Mover service on the server. Veeam does not save them ([Hardened Repository](https://helpcenter.veeam.com/docs/vbr/userguide/hardened_repository.html?ver=13)).
- **Immutability period**: the number of days a backup file stays immutable after it is written.
- **Veeam Data Mover**: the Veeam service on the Linux server that writes and reads backup files. It listens on port 6162 and uses ports 2500-3300 for data.
- **XFS fast clone**: block cloning on an XFS file system with `reflink=1`. Veeam uses it to build synthetic full backups without copying data.

## Pass conditions

- The repository is added as type `LinuxHardened` with immutability on, and Veeam keeps no credentials for the server.
- A ROVS VM backup in the repository carries the immutable attribute.
- A request to delete the backup ends with the warning `Unable to delete 1 immutable backup file`, and the backup is still listed.
- An Entire VM restore from the repository ends with `Success` and the VM boots.
- After password SSH, `sudo` and the port 22 rules are removed, Veeam still reaches the repository.

## Before you begin

- `<backup-server-ip>` stands for the private address of the backup server VSI: the `VBR_VSI_PRIVATE_IP` value in `state/vbr-vsi.env`.
- A Veeam Backup & Replication server (VBR) that runs ROVS VM backups. This page uses `vbr131-ga-srv-01` at `<backup-server-ip>`, build 13.1.2.57, with PowerShell 7 and the `Veeam.Backup.PowerShell` module.
- The IBM Cloud CLI with the VPC plug-in, logged in to the account and region of the cluster's VPC.
- An SSH key in the VPC, for emergency access to the server's console.

## Step 1: Build the Linux server

Run `scripts/09-provision-hardened-repo.sh` from this repository. It reads the VPC, zone, subnet and resource group from `state/cluster-context.env`, and uses its own copy of the CLI configuration in `IBMCLOUD_HOME`, so that the CLI target of other sessions does not change. It creates a VSI named `vbr131-ga-hrd-01` (profile `bx2-2x8`, Rocky Linux 9) with a 200 GB data volume. At first boot, cloud-init does the following:

1. Formats the data volume as XFS with `reflink=1` and 4 KiB blocks, and mounts it at `/mnt/veeam-hrd`.
2. Creates the non-root user `veeamhrd` with a random password, and gives it `sudo` and password SSH. Both are taken away in Step 7.
3. Locks the `root` password.
4. Creates `/mnt/veeam-hrd/repo`, owned by `veeamhrd`, mode `0700`.

The script also creates a security group. It allows port 22 from the VPC subnet for the one-time setup, ports 6160 and 6162 and 2500-3300 from the VBR server, and ports 6162 and 2500-3300 from the OpenShift workers, whose data movers write to the repository.

```bash
export IBMCLOUD_HOME=$(mktemp -d); cp -R ~/.bluemix "$IBMCLOUD_HOME/"
bash scripts/09-provision-hardened-repo.sh
```

The script ends with `hardened repository server vbr131-ga-hrd-01 running at 10.250.0.134`. It writes the server's address, the temporary password and the security group ID (`VBR_HRD_SG_ID`) to `state/vbr-hrd.env`.

## Step 2: Add the server with single-use credentials

On the VBR server, in PowerShell 7, add the server. `-SSHTempCredentials` makes the credentials single-use. The module in 13.1 has no cmdlet that reads an SSH fingerprint, and the command worked without `-SSHFingerprint`. Without it, the host key of the server is not checked against a value you supply, so run it only on a network you trust, such as the VPC subnet:

```powershell
Import-Module Veeam.Backup.PowerShell
Add-VBRLinux -Name <hardened-repo-ip> -Description "Hardened repository (single-use credentials)" `
  -SSHUser veeamhrd -SSHPassword $pw -SSHElevateToRoot -SSHTempCredentials
```

`$pw` holds the temporary password from `state/vbr-hrd.env`, and `<hardened-repo-ip>` is the server address from the same file. The command took 74 seconds and returned the server with `Type : Linux`. <!-- ev: h01-add-server -->

Check that Veeam kept no credentials for the user:

```powershell
(Get-VBRCredentials | Where-Object UserName -like "*veeamhrd*").Count
```

The output is `0`. <!-- ev: h01-add-server -->

## Step 3: Add the hardened repository

```powershell
Add-VBRBackupRepository -Name vbr131-ga-hrd-repo -Description "Hardened repository on vbr131-ga-hrd-01" `
  -Server (Get-VBRServer -Name <hardened-repo-ip>) -Folder /mnt/veeam-hrd/repo -Type Hardened `
  -EnableXFSFastClone -EnableBackupImmutability -ImmutabilityPeriod 7
```

The repository was added in 26 seconds, with `Type : LinuxHardened` and `Path : /mnt/veeam-hrd/repo`. `GetImmutabilitySettings()` on the repository shows `IsEnabled : True` and `IntervalDays : 7`. <!-- ev: h02-add-repo -->

## Step 4: Back up a ROVS VM to the repository

A ROVS VM backup job is created and started in the console only (page 25). In **Home**, select **Backup Job > Virtual machine > Red Hat OpenShift Virtualization...**. Name the job `vbr-t65-hrd` and add the VM `vbr-t65hrd01`. On the **Storage** page, select `vbr131-ga-hrd-repo` in **Backup repository**. The free-space line shows `198 GB free of 199 GB`. <!-- ev: h03-job -->

![Storage page of the backup job wizard with vbr131-ga-hrd-repo selected](../images/vbr-console/65-job-storage-hardened-repo.png)

Leave the schedule off. On the **Summary** page, tick **Run the job when I click Finish** and click **Finish**. The job ran at 10:29 UTC and finished in under 2 minutes. <!-- ev: h03-job -->

On the hardened server, `lsattr` shows the `i` (immutable) attribute on the full backup file (`.vbk`), but not on the metadata file (`.vbm`): <!-- ev: h04-lsattr -->

```text
----i----------------- /mnt/veeam-hrd/repo/vbr-t65hrd01 Backup/vbr-t65hrd01 Backup_2026-11-19T102930.vbk
---------------------- /mnt/veeam-hrd/repo/vbr-t65hrd01 Backup/vbr-t65hrd01 Backup.vbm
```

## Step 5: Try to delete the backup

Ask Veeam to delete the backup from disk:

```powershell
Remove-VBRBackup -Backup (Get-VBRBackup -Name vbr-t65-hrd) -FromDisk -Confirm:$false
```

The backup deletion session ended with result `Warning` after 11 seconds. Its log includes these lines: <!-- ev: h05-delete -->

```text
Unable to delete 1 immutable backup file
Backup files can be deleted after 11/26/2026 5:00 AM
vbr131-ga-hrd-repo: 0 deleted, 0 skipped, 1 warned, 0 failed
```

`Get-VBRBackup -Name vbr-t65-hrd` still returns the backup. The backup was written at 4:29 AM in the console's time zone (UTC-6). The date in the log is 7 days later, at the next full hour.

## Step 6: Restore the VM from the repository

In **Home > Backups > Disk**, search for `vbr-t65`. Select the VM `vbr-t65hrd01` in the row whose repository is `vbr131-ga-hrd-repo`, and click **Entire VM > Red Hat OpenShift Virtualization...**. Select **Restore to the original location** and click **Next**. Veeam asks before it replaces the running VM: <!-- ev: h06-restore -->

![Prompt that the existing VM will be removed before the restore](../images/vbr-console/65-restore-overwrite-prompt.png)

Click **Yes**, enter a reason, tick **Power on target VM after restoring** and click **Finish**. The restore session ended with `Success` after 46 seconds. <!-- ev: h06-restore -->

![Restore session for vbr-t65hrd01 with status Success](../images/vbr-console/65-restore-success.png)

Check that the VM booted:

```bash
oc get vmi vbr-t65hrd01 -n vbr-t65hrd -o jsonpath='{.status.phase} {.status.guestOSInfo.prettyName}'
```

The output is `Running Fedora Linux 45 (Cloud Edition)`. The guest agent reports, so the guest operating system has started. <!-- ev: h06-restore -->

## Step 7: Take away the setup access

After Step 2, remove the setup access: password SSH, `sudo` for `veeamhrd`, and the port 22 rules. A stolen password then gives no way into the server.

1. Remove the password SSH setting and the `sudo` rule. Run as `veeamhrd`, the last time `sudo` works:

   ```bash
   sudo sh -c "unlink /etc/ssh/sshd_config.d/00-veeam-hrd-setup.conf; systemctl reload sshd; unlink /etc/sudoers.d/veeamhrd"
   ```

   The next password login is refused with `Permission denied (publickey,gssapi-keyex,gssapi-with-mic)`. <!-- ev: h07-harden -->

2. Delete the port 22 rules from the server's security group:

   ```bash
   SG=$VBR_HRD_SG_ID   # from state/vbr-hrd.env
   ibmcloud is security-group-rules $SG --output json | jq -r '.[] | select(.port_min==22) | .id'
   ibmcloud is security-group-rule-delete $SG <rule id> -f
   ```

   No port 22 rule is left. <!-- ev: h07-harden -->

3. Check that Veeam still reaches the repository. Rescan it:

   ```powershell
   Sync-VBRBackupRepository -Repository (Get-VBRBackupRepository -Name vbr131-ga-hrd-repo)
   ```

   The session `Configuration Database Resynchronize` ends with `Success`. The rescan uses the Data Mover on port 6162, with no SSH. A new job or a Veeam upgrade after this step was not tried. <!-- ev: h07-harden -->

## Limits of this test

- The restore went to the original location only, and the chain held one restore point.
- Root access to the server was not tried. The `root` password is locked, and the SSH key in the VPC is the remaining way in.

## Next steps

- Clean up: delete the job `vbr-t65-hrd`. The backup files stay on the server until the immutability period ends. The immutable attribute is a setting inside the Linux file system. The script attaches the data volume with `delete_volume_on_instance_delete`, so deleting the VSI in IBM Cloud also deletes the volume and the backups on it. IBM Cloud IAM decides who can delete the VSI and the volume.
- A copy of the same backups in object-locked Object Storage is on page 46.
- Veeam's requirements for a hardened repository: [Hardened Repository](https://helpcenter.veeam.com/docs/vbr/userguide/hardened_repository.html?ver=13).

## Where these come from

- [Hardened Repository](https://helpcenter.veeam.com/docs/vbr/userguide/hardened_repository.html?ver=13)
