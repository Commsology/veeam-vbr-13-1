# Turn on Veeam console MFA and scope roles for ROVS

<!-- evidence: executed where=vbr131-ga-srv-02 date=2026-11-18 -->

Veeam MFA covers all users of a backup server except service accounts, blocks PowerShell and REST for them, and roles list no OpenShift Virtualization.

Time: 30 minutes.

![On the Veeam server vbr131-ga-srv-02, the user vbr-mfa-test signs in to the console with a code from an authenticator app. The service account Administrator uses PowerShell and the REST API without MFA.](../images/overview/44-console-mfa-and-roles.drawio.svg)

Diagram: who is asked for an MFA code and who is not. [Download the editable SVG](../images/overview/44-console-mfa-and-roles.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The test user with the Backup Administrator role (Step 1), who enrols in Step 5.
2. The service account Administrator, added in Step 3.
3. MFA turned on for the server in Step 4.

## What you will learn

- Where multi-factor authentication (MFA) is turned on, and what it applies to.
- What an account needs so that scripts and the REST API keep working while MFA is on.
- What a user sees at the first sign-in and after a wrong code.
- Which workloads a custom role can be limited to, and that OpenShift Virtualization is not one of them.

## Terms used in this page

- **MFA**: multi-factor authentication. After the password, the console asks for a 6-digit code from an authenticator app (TOTP, RFC 6238).
- **Service account**: in Veeam, a user entry with the box **This is a service account** ticked. MFA is not asked of that account.
- **Role**: a set of permissions in **Users and Roles**. Veeam has built-in roles such as Backup Administrator, and custom roles.
- **Inventory scope**: the part of a custom role that lists the workloads the role may back up and restore.
- **Restore target scope**: the part of a custom role that lists where the role may restore to.

## Pass conditions

- MFA turns on only after every group is removed from the **Security** tab.
- A user without the service account box is asked to enrol at the first console sign-in, and a wrong code is refused.
- `Connect-VBRServer` and a REST token request as that user are refused. The service account gets both.
- MFA is turned off again and the user list is the same as before the test. The configuration backup job is the one setting that does not return (Step 4).

## Before you begin

- A second Veeam Backup & Replication server, `vbr131-ga-srv-02`, build 13.1.2.57. MFA is one setting for the whole backup server, so the test ran there and not on the server that runs the ROVS jobs.
- At the start, the **Security** tab listed one entry: the group `BUILTIN\Administrators` with the role Backup Administrator.
- An authenticator app, or any TOTP tool, for the codes.
- Veeam has no cmdlet for MFA. The `Get-VBRSecurityOptions` and `Set-VBRSecurityOptions` cmdlets carry `HostPolicy`, `AuditLogPath` and `EnableFipsCompliantMode` only. MFA is set in the console. <!-- ev: m01-no-cmdlet -->

## Step 1: Add a test user with the Backup Administrator role

Create a local Windows user and give it the Backup Administrator role. Run in PowerShell 7 on the backup server:

```powershell
$pw = Read-Host -AsSecureString   # the test user's password
New-LocalUser vbr-mfa-test -Password $pw
Add-VBRUserRoleAssignment -Name "$env:COMPUTERNAME\vbr-mfa-test" -RoleEntity (Get-VBRRoleEntity | ? Name -eq "Backup Administrator")
```

The output shows `Role BackupAdmin`, `Type User` and `Name VBR131-GA-SRV-0\vbr-mfa-test`. Windows cuts the computer name to 15 characters, so the server `vbr131-ga-srv-02` appears as `VBR131-GA-SRV-0`. <!-- ev: m02-user -->

## Step 2: Open the Security tab

In the console, open the main menu and click **Users and Roles**. The **Security** tab lists the users and groups, their roles, and the box **Enable multi-factor authentication (MFA)**.

![The Security tab of Users and Roles](../images/vbr-console/63-users-roles-security-tab.png)

## Step 3: Add the service account and remove the group

Select **Enable multi-factor authentication (MFA)** while the group is still listed, and click **OK**. Veeam refuses: `Security groups cannot be used with multi-factor authentication. Please remove all groups from the list and add individual user accounts instead.` <!-- ev: m03-groups -->

![The error when a group is listed](../images/vbr-console/63-mfa-groups-not-supported.png)

The scripts on this server run as the local `Administrator`, which has Veeam access only through the group. Add `Administrator` as a user before the group is removed: click **Add**, enter `<computer name>\Administrator` (here `VBR131-GA-SRV-0\Administrator`), choose the role Backup Administrator, and tick **This is a service account (disables multi-factor authentication)**. <!-- ev: m04-service-account -->

![The Add user dialog with the service account box](../images/vbr-console/63-add-user-service-account-checkbox.png)

Then select `BUILTIN\Administrators` and click **Remove**. Veeam warns: `Warning: console lockout risk. Removing the BUILTIN\Administrators group may permanently prevent access to this Veeam Backup & Replication server.` Click **Yes**.

![The warning when the Administrators group is removed](../images/vbr-console/63-remove-administrators-group-warning.png)

## Step 4: Turn MFA on

Select **Enable multi-factor authentication (MFA)** and click **OK**. The setting applies to every user on the list except service accounts; there is no per-user switch. Veeam's [Multi-Factor Authentication](https://helpcenter.veeam.com/docs/vbr/userguide/mfa.html) page lists "Enabling/disabling MFA for all users" and "Disabling MFA for service accounts". <!-- ev: m05-all-users -->

On this server, the **OK** also showed: `Configuration backup is disabled for security purposes. Please configure encryption in the configuration backup settings before re-enabling.` After that, `Get-VBRConfigurationBackupJob` showed `Enabled : False`, and the job stayed disabled after MFA was turned off again. The job's state before MFA was not read, and the configuration backup on this server was not encrypted. Veeam's MFA page does not mention the configuration backup. <!-- ev: m06-config-backup -->

![The configuration backup warning after MFA was turned on](../images/vbr-console/63-mfa-enabled-config-backup-warning.png)

To turn the configuration backup back on, enable encryption in **Configuration Backup**, as in [Protect Veeam configuration with a backup to object storage](33-config-backup-and-recovery.md).

## Step 5: Sign in as the test user and enrol

Close the console and open it again. On the **Sign in** page, do not click **Sign in as current user**; enter `VBR131-GA-SRV-0\vbr-mfa-test` and its password. A **Configure MFA** page shows a QR code, a 32-character key and a code box. The page shows the secret key in plain text. <!-- ev: m07-enrol -->

- A wrong code is refused with `Invalid MFA code.`
- The correct code signs in. The status bar shows `Logged in: VBR131-GA-SRV-0\vbr-mfa-test`.

![The console signed in as the MFA user](../images/vbr-console/63-console-signed-in-as-mfa-user.png)

At the next sign-in, a **Confirm MFA** page asks for the code, and a wrong code gets the same `Invalid MFA code.` One wrong code was tried at each page, and no lock-out followed. More than 5 wrong codes were not tried. Veeam's MFA page states that after more than 5 failed attempts the user waits at least one minute before trying again. <!-- ev: m08-confirm -->

![The Confirm MFA page after a wrong code](../images/vbr-console/63-confirm-mfa-wrong-code.png)

## Step 6: Check PowerShell and the REST API

In the next two commands, `$p` holds the test user's password as plain text. As the MFA user, `Connect-VBRServer` is refused:

```powershell
Connect-VBRServer -Server localhost -User "VBR131-GA-SRV-0\vbr-mfa-test" -Password $p
```

The error is `Unable to connect to backup server with MFA-enabled user account.` <!-- ev: m09-powershell -->

A REST token request as the MFA user returns HTTP 401:

```powershell
Invoke-RestMethod -Method Post -Uri https://localhost:9419/api/oauth2/token -SkipCertificateCheck `
  -Headers @{ 'x-api-version' = '1.3-rev2' } `
  -Body @{ grant_type = 'password'; username = 'VBR131-GA-SRV-0\vbr-mfa-test'; password = $p }
```

The body is `{"errorCode":"AccessDenied","message":"Multifactor Authentication is not currently supported.", ... "status":401}`. <!-- ev: m10-rest -->

The same two calls as the service account `Administrator` succeed: the token request returns HTTP 200, and the cmdlets run. The console opened with **Sign in as current user** as `Administrator` asks for no code. Veeam's MFA page states that MFA is not supported for PowerShell or the REST API, and that those must run under a service account. A script that drives Veeam through PowerShell or REST therefore fails under any account that is not marked as a service account. <!-- ev: m11-service-ok -->

![The console signed in as the service account with no code asked](../images/vbr-console/63-console-signed-in-service-account-no-mfa-prompt.png)

## Step 7: Look at what a custom role can be scoped to

On the **Roles** tab, click **Add**, tick **Manage backups** and **Manage restores**, and open each page of the wizard. <!-- ev: m12-role-scope -->

- **Inventory Scope** > **The following workloads only** > **Add** offers Virtualization, Physical infrastructure, File shares, Object storage, Specific jobs and Microsoft Entra ID tenants. **Virtualization** offers VMware vSphere, Microsoft Hyper-V, Nutanix AHV and Proxmox VE.
- **Restore Target Scope** > **The following infrastructure scope only** > **Add** offers Original location, the same four virtualization platforms, Physical infrastructure, File shares and Object storage.
- **Repository Scope** offers all repositories or chosen repositories.

Red Hat OpenShift Virtualization appears in neither list, so neither list can name ROVS VMs or a Kubernetes namespace. A scope by **Specific jobs** that holds a ROVS job, and a scope by repository, were not tried. Veeam's [Inventory Scope](https://helpcenter.veeam.com/docs/vbr/userguide/add_new_role_inventory_scope.html) page lists the same categories. Click **Cancel** and **Yes** to leave without saving.

![The Virtualization list of the inventory scope](../images/vbr-console/63-role-inventory-scope-virtualization.png)

![The Virtualization list of the restore target scope](../images/vbr-console/63-role-restore-target-scope-virtualization.png)

## Step 8: Put the settings back

1. Sign in as the service account, open **Users and Roles** > **Security**, clear **Enable multi-factor authentication (MFA)** and click **OK**.
2. Run:

   ```powershell
   Add-VBRUserRoleAssignment -Name 'BUILTIN\Administrators' -RoleEntity (Get-VBRRoleEntity | ? Name -eq "Backup Administrator")
   Get-VBRUserRoleAssignment | ? Name -match 'vbr-mfa-test|\\Administrator$' | % { Remove-VBRUserRoleAssignment -Assignment $_ }
   Remove-LocalUser vbr-mfa-test
   ```

`Get-VBRUserRoleAssignment` then lists `BUILTIN\Administrators`, `Group`, `BackupAdmin`, as at the start. The configuration backup job still shows `Enabled : False` (Step 4). <!-- ev: m13-revert -->

## Next steps

- On a backup server that runs ROVS jobs, mark the account the scripts use as a service account before MFA is turned on, and check the configuration backup job afterwards.
- Four-eyes approval, which makes a second administrator approve deletions: [Require a second Veeam administrator to delete ROVS backups](48-four-eyes-approval.md).
- Veeam's MFA page states that the code check fails if the server clock and the authenticator app are not synchronized with UTC.

## Where these come from

- [Multi-Factor Authentication](https://helpcenter.veeam.com/docs/vbr/userguide/mfa.html)
- [Creating Encrypted Configuration Backups](https://helpcenter.veeam.com/docs/vbr/userguide/config_backup_encrypted.html)
