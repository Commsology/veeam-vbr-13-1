# Require a second Veeam administrator to delete ROVS backups

<!-- evidence: executed where=vbr131-ga-srv-02 date=2026-11-19 -->

With Veeam four-eyes authorization on, a ROVS VM backup deletion waited for a second administrator, and PowerShell refused the same deletion outright.

Time: 30 minutes.

![On the Veeam server vbr131-ga-srv-02, the first administrator asks to delete the backup vbr-t59-copy. Four-eyes authorization holds the request until the second Backup Administrator, vbr-approver, approves it.](../images/overview/48-four-eyes-approval.drawio.svg)

Diagram: who asks, who approves and what is deleted. [Download the editable SVG](../images/overview/48-four-eyes-approval.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The second Backup Administrator vbr-approver, created in Before you begin.
2. Four-eyes authorization, turned on in Step 1 and tested in Steps 2 to 5.

## What you will learn

- Where four-eyes authorization is turned on, and what it needs first.
- What happens to a backup deletion in the console and in PowerShell while it is on.
- What the requester and a second administrator can do with the request.
- What turning it off again takes.

## Terms used in this page

- **Four-eyes authorization**: a Veeam setting that holds sensitive operations until another administrator approves them. The console describes it as protecting "against accidental deletions of backups and repositories by requiring an approval from another Backup Administrator or Security Officer".
- **Pending approval**: a held operation. It runs when another administrator approves it, and is dropped when it is rejected or expires.
- **Backup Administrator**: a built-in Veeam role, assigned in **Users and Roles**.

## Pass conditions

- A backup deletion in the console is held as a pending approval, and the requester cannot approve it.
- The backup stays until the request is approved.
- The page records what PowerShell, the REST API and turning the setting off do while it is on.

## Before you begin

- A backup server with a ROVS VM backup. This page uses the second server `vbr131-ga-srv-02` from [Import ROVS VM backups into a second Veeam server](47-import-on-a-second-server.md), with the imported backup `vbr-t59-copy`, so the test cannot touch the backups of the server that protects the cluster.
- Two Backup Administrators. Four-eyes authorization asks a different administrator to approve. This page adds the local user `vbr-approver`. Create it in Windows PowerShell 5.1, because `New-LocalUser` did not create the user from PowerShell 7 over WinRM. The description takes at most 48 characters. `$p` is a secure string with a new password: <!-- ev: f01-approver -->

  ```powershell
  New-LocalUser vbr-approver -Password $p -PasswordNeverExpires -Description "Four-eyes approver"
  ```

  Then give it the role in PowerShell 7:

  ```powershell
  Add-VBRUserRoleAssignment -Name "$env:COMPUTERNAME\vbr-approver" `
    -RoleEntity (Get-VBRRoleEntity | Where-Object Name -eq "Backup Administrator")
  ```

  `Get-VBRUserRoleAssignment` then lists `BUILTIN\Administrators` and `VBR131-GA-SRV-0\vbr-approver`, both `BackupAdmin`.

## Step 1: Turn on four-eyes authorization

Veeam has no cmdlet for this setting. In the console, open the main menu, select **Users and Roles** and open the **Authorization** tab. Tick **Require additional approval for sensitive operations**, keep **Automatically reject pending approvals after** at `7` days and click **OK**. <!-- ev: f02-on -->

![The Authorization tab with four-eyes authorization ticked](../images/vbr-console/63-four-eyes-setting.png)

## Step 2: Try to delete a backup with PowerShell

```powershell
Remove-VBRBackup -Backup (Get-VBRBackup -Name vbr-t59-copy) -Confirm:$false
```

The cmdlet stops with `Unable to run cmdlet with multiadmin approval enabled.` and the backup is still listed. The module has no cmdlet for approvals. <!-- ev: f03-ps -->

## Step 3: Delete the backup in the console

In **Home > Backups > Object Storage (Imported)**, select `vbr-t59-copy` and click **Remove from > Disk**. The console asks: <!-- ev: f04-submit -->

![This sensitive operation will not be executed until another administrator approves it. Submit the operation for approval?](../images/vbr-console/63-four-eyes-submit-prompt.png)

Click **Yes**. **Home** now has a **Pending approvals (1)** node. The request `Delete multiple backups` lists the requester and an expiry date 7 days ahead. Its details read `Request type: Backup deletion`, `Objects: 1` and the backup name. <!-- ev: f04-submit -->

![The details of the pending request](../images/vbr-console/63-four-eyes-request-details.png)

## Step 4: Check who can act on the request

Select the request. For the administrator who made it, **Approve** is unavailable; **Reject** and **Details** are available. <!-- ev: f05-requester -->

![The context menu of the request with Approve unavailable](../images/vbr-console/63-four-eyes-approve-unavailable.png)

The second administrator sees the request in the REST API. With a token for `vbr-approver`, `GET /api/v1/authorization/events` returns `Delete multiple backups` with `state` `Pending`. The REST API offers no operation to approve or reject; it reads the events only. <!-- ev: f06-rest -->

Click **Reject** as the requester. The event changes to `Rejected`, and the backup stays. <!-- ev: f07-reject -->

## Step 5: Try to turn the setting off

In **Users and Roles > Authorization**, clear the box and click **OK**. Veeam answers that turning it off also needs another administrator: <!-- ev: f08-off -->

![Disabling four-eyes authorization requires approval from another administrator](../images/vbr-console/63-four-eyes-disable-needs-approval.png)

The request to turn it off was left pending.

## Limits of this test

- The second administrator did not approve a request in the console. Signing in as `vbr-approver` needs its password typed into the console sign-in.
- The setting was left on with a pending request to turn it off; the server was deleted afterwards.

## Next steps

- On a server you keep, the second Backup Administrator account is needed for every held operation and for turning the setting off; `Remove-VBRBackup` is refused while it is on.
- Console MFA and role scope are on [Turn on Veeam console MFA and scope roles for ROVS](44-console-mfa-and-roles.md).

## Where these come from

- [Four-Eyes Authorization](https://helpcenter.veeam.com/docs/vbr/userguide/four_eyes_authorization.html)
- [Managing Four-Eyes Authorization Using Console](https://helpcenter.veeam.com/docs/vbr/userguide/four_eyes_authorization_console.html)
