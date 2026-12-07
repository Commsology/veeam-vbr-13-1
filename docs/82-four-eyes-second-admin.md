# Approve and reject VBR deletions as a second administrator

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

With VBR four-eyes authorization on, a second Backup Administrator approved one backup deletion, rejected another, and approved turning the setting off.

Time: 30 minutes, including about 10 minutes for the second administrator's console session.

![Architecture diagram: on the VBR server vbr131-ga-srv-01, the Administrator submits three requests, which wait under Pending approvals: delete vbr-hv-vmm, delete vbr-xplat-vi, and disable four-eyes authorization, each expiring after 7 days. A purple arrow shows Remove-VBRBackup refused with Unable to run cmdlet with multiadmin approval enabled. The second administrator vbr-approver2, a local user with the Backup Administrator role who signs in to the console by RDP, approves and rejects. Results: vbr-hv-vmm deleted, approved at 17:30:33 UTC; vbr-xplat-vi kept, rejected at 17:30:44 UTC; four-eyes off, approved at 17:31:11 UTC. A note says the REST API call GET /api/v1/authorization/events lists the requests and who processed them, and no operation approves or rejects.](../images/overview/four-eyes-second-admin.drawio.svg)

Diagram: the requests, the second administrator's decisions and their results. [Download the editable SVG](../images/overview/four-eyes-second-admin.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Four-eyes authorization**: a VBR setting that holds sensitive operations, such as deleting backups, until a different Backup Administrator or Security Officer approves them.
- **Backup Administrator**: the VBR role with full rights. Four-eyes authorization needs at least two accounts with it.
- **Pending approvals**: the console node under **Home** that lists held requests, with who made them and when they expire.

## Pass conditions

- A second Backup Administrator approves a held deletion, and the backup is deleted.
- The same administrator rejects a held deletion, and the backup stays.
- Turning four-eyes authorization off is also held, and takes effect only after the second administrator approves it.

## Before you begin

- The VBR server from [page 53](53-hyper-v-hosts-and-first-backup.md), with two backups that may be deleted. This page uses `vbr-hv-vmm` from [page 62](62-hyper-v-scvmm.md) and `vbr-xplat-vi` from [page 63](63-hyper-v-xplat.md).
- A person who can sign in to the console as the second administrator. Its password is typed into the Windows sign-in by that person.
- [Page 48](48-four-eyes-approval.md) shows the same setting on another server, where no approval was made.

## Step 1: Add the second administrator

On the VBR server, create a local user in Windows PowerShell 5.1, give it the Backup Administrator role in PowerShell 7, and let it sign in by RDP:

```powershell
New-LocalUser vbr-approver2 -Password $p -PasswordNeverExpires -Description 'Four-eyes approver'
Add-LocalGroupMember -Group 'Remote Desktop Users' -Member vbr-approver2
Add-VBRUserRoleAssignment -Name "$env:COMPUTERNAME\vbr-approver2" -RoleEntity (Get-VBRRoleEntity | ? Name -eq 'Backup Administrator')
```

`$p` holds the password as a secure string. `New-LocalUser` refuses a description longer than 48 characters. **Users and Roles > Security** then lists `Administrators` and `VBR131-GA-SRV-0\vbr-approver2`, both `Backup Administrator`. <!-- ev: fe2-admin -->

![Users and Roles, Security tab: Administrators and VBR131-GA-SRV-0\vbr-approver2, both Backup Administrator](../images/vbr-console/82-four-eyes-users.png)

## Step 2: Turn on four-eyes authorization

Veeam has no cmdlet for this setting. In the console, open the main menu, select **Users and Roles**, open **Authorization**, tick **Require additional approval for sensitive operations**, and click **OK**. <!-- ev: fe2-on -->

![Authorization tab with Require additional approval for sensitive operations ticked and pending approvals rejected after 7 days](../images/vbr-console/82-four-eyes-setting.png)

`Remove-VBRBackup -Backup (Get-VBRBackup -Name vbr-hv-sofs) -FromDisk` then fails with `Unable to run cmdlet with multiadmin approval enabled.`, and the backup stays. <!-- ev: fe2-on -->

## Step 3: Submit two deletions and the request to turn the setting off

As the first administrator, in **Home > Backups > Disk**, right-click `vbr-hv-vmm`, choose **Remove from > Disk**, and click **Yes** in the dialog. Do the same for `vbr-xplat-vi`. <!-- ev: fe2-requests -->

![Dialog: This sensitive operation will not be executed until another administrator approves it. Submit the operation for approval?](../images/vbr-console/82-four-eyes-submit.png)

Then clear the box in **Users and Roles > Authorization** and click **OK**. The console answers that turning the setting off needs approval too, and that four-eyes authorization stays in force until then. <!-- ev: fe2-requests -->

![Dialog: Disabling four-eyes authorization requires approval from another administrator](../images/vbr-console/82-four-eyes-disable.png)

**Home > Pending approvals (3)** lists two `Delete multiple backups` requests and one `Disable four-eyes authorization`, all initiated by `VBR131-GA-SRV-0\Administrator`. <!-- ev: fe2-requests -->

![Pending approvals (3): two Delete multiple backups requests and Disable four-eyes authorization](../images/vbr-console/82-four-eyes-pending.png)

## Step 4: Approve and reject as the second administrator

The second administrator signs in to the server by RDP as `vbr-approver2` and opens the console with their Windows session. In **Home > Pending approvals**, **Details** shows which backup each request deletes. They approve the deletion of `vbr-hv-vmm`, reject the deletion of `vbr-xplat-vi`, approve `Disable four-eyes authorization`, and sign out of Windows. <!-- ev: fe2-decisions -->

## Step 5: Read the results

`GET /api/v1/authorization/events` on the REST API lists every request with its state and who processed it:

| Request | State | Processed by | Processed at (UTC) |
|---|---|---|---|
| Delete `vbr-hv-vmm` | `Approved` | `VBR131-GA-SRV-0\vbr-approver2` | 17:30:33 |
| Delete `vbr-xplat-vi` | `Rejected` | `VBR131-GA-SRV-0\vbr-approver2` | 17:30:44 |
| Disable four-eyes authorization | `Approved` | `VBR131-GA-SRV-0\vbr-approver2` | 17:31:11 |

Table: the three requests and the second administrator's decisions. <!-- ev: fe2-decisions -->

`Get-VBRBackup -Name vbr-hv-vmm` then returns nothing, and `Get-VBRBackup -Name vbr-xplat-vi` still returns the backup. The REST API in version `1.3-rev2` has only `GET` operations for these events, so approvals are made in the console. <!-- ev: fe2-decisions -->

## What was found

- **A second Backup Administrator's approval carries out the held deletion, and a rejection cancels it.** The REST API records who decided and when.
- **Turning four-eyes authorization off needs the same approval,** so one administrator alone cannot remove the protection.
- **PowerShell refuses deletions while the setting is on,** and no cmdlet or REST operation approves; approvals need a console session of another administrator.

## Limits of this test

- The Security Officer role, the other role that can approve, was not tested.
- The automatic rejection after 7 days was not waited for.
- The console's **Backups > Disk** list did not show backups created after the console was opened, so two older test backups were used.

## Next steps

- Clean up: remove the role assignment and the local user `vbr-approver2`, and the password line in the lab secrets file.
- Back to [page 48](48-four-eyes-approval.md) for the same setting with imported ROVS backups.

## Where these come from

- [Four-Eyes Authorization](https://helpcenter.veeam.com/docs/vbr/userguide/four_eyes_authorization.html)
- [Managing Four-Eyes Authorization Using Console](https://helpcenter.veeam.com/docs/vbr/userguide/four_eyes_authorization_console.html)
