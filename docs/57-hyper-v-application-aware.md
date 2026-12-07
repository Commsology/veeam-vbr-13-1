# Back up a Hyper-V VM application-aware with no guest network

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR ran application-aware processing and guest file indexing of a Windows VM with no network through PowerShell Direct, and restored a guest file the same way.

Time: 60 minutes. The first application-aware backup takes about 6 minutes, and a file restore to the guest takes about 14 minutes, most of it spent trying the network first.

![Architecture diagram: the VBR server in my-vpc runs the job vbr-hv-app with application-aware processing, guest file indexing and the guest credentials vbr-hv-win01\Administrator. The Hyper-V host POC-S2D-BM-REPL is the on-host proxy and the guest interaction proxy. A box lists the order the job tried: inject runtime over the network failed, guest agent over the network failed, runtime through PowerShell Direct worked, then inventory, VSS freeze, application-aware recovery checkpoint, file system index and log truncation. An arrow labelled PowerShell Direct, VMBus, no IP, goes to the VM vbr-hv-win01, which has no network adapter connected. A green arrow carries the disks and GuestIndexData.zip to the repository vbr131-hv-repo and the catalog E:\VBRCatalog. A dashed note says the credentials test validated only PowerShell Direct.](../images/overview/hyper-v-app-aware.drawio.svg)

Diagram: how the job reached the guest in this page. [Download the editable SVG](../images/overview/hyper-v-app-aware.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Application-aware processing**: VBR asks the guest's volume shadow copy service (VSS) to bring applications and the file system to a consistent state before the checkpoint, then truncates application logs after a successful backup.
- **VSS writer**: a component of an application or of Windows that prepares its data for a shadow copy. The test VM has only the Windows writers, such as `System Writer` and `Registry Writer`.
- **Guest interaction proxy (GIP)**: the server that VBR uses to reach the guest OS. Here it is the Hyper-V host `POC-S2D-BM-REPL`.
- **PowerShell Direct**: a Hyper-V feature that runs PowerShell inside a VM from its host over the VM bus, the host-to-guest channel of Hyper-V, with no network between them. It needs the guest's credentials.
- **Guest file indexing**: VBR records the names of the files in the guest at each backup, so that files can be found without mounting the backup. The index of each restore point is a file `GuestIndexData.zip` in the VBR catalog.
- **Recovery checkpoint**: the Hyper-V checkpoint that VBR uses as the point-in-time copy for a backup. Its mode is crash-consistent without guest processing and application-aware with it.

## Pass conditions

- A run of the job `vbr-hv-app` ends with `Success`, and the VM log shows `failing over to guest runtime components through PowerShell Direct` and `Creating VM recovery checkpoint (mode: Veeam application-aware processing)`.
- The index of the second run contains a file that was created in the guest between the two runs.
- A restore of a deleted guest file to its original location ends with `Success`, its log shows `Restoring via PowerShell Direct`, and the file is back in the guest with its original content.

## Before you begin

- The VBR server and the Hyper-V host `POC-S2D-BM-REPL` from [page 53](53-hyper-v-hosts-and-first-backup.md), with the Windows test VM `vbr-hv-win01` (Windows Server 2025) running on the host.
- The VM's integration services running, including `Guest Service Interface` and `VSS`. `Get-VMIntegrationService -VMName vbr-hv-win01` on the host lists all six services with the status `OK`.
- The VM's network adapter is not connected. The lab has no guest network, so VBR cannot reach the guest over IP.
- The password of the guest's local `Administrator` account.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open.

## Step 1: Check that PowerShell Direct reaches the guest

Run on the Hyper-V host. `$c` holds the guest credentials.

```powershell
Invoke-Command -VMName vbr-hv-win01 -Credential $c -ScriptBlock { $env:COMPUTERNAME; vssadmin list writers | Select-String 'Writer name' }
```

The output shows `VBR-HV-WIN01` and nine VSS writers, among them `System Writer`, `Registry Writer` and `WMI Writer`. <!-- ev: hv-app-psd -->

## Step 2: Store the guest credentials in VBR

```powershell
$c = Add-VBRCredentials -Type Windows -User 'vbr-hv-win01\Administrator' -Password '<guest password>' -Description 'Hyper-V test: local Administrator of vbr-hv-win01'
```

`-Password` takes a plain string, so the password is in clear text in the script that runs the command. <!-- ev: hv-app-job -->

## Step 3: Create the job with application-aware processing and indexing

```powershell
$vm = Find-VBRHvEntity -Server (Get-VBRServer -Name 'poc-s2d-bm-repl.poc-s2d-bm.local' -Type HvServer) -Name 'vbr-hv-win01'
$j = Add-VBRHvBackupJob -Name vbr-hv-app -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm -Description 'Hyper-V test: application-aware processing and guest file indexing of vbr-hv-win01'
$v = Get-VBRJobVSSOptions -Job $j
$v.Enabled = $true; $v.IgnoreErrors = $false; $v.WinCredsId = $c.Id
$v.VssSnapshotOptions.Enabled = $true; $v.VssSnapshotOptions.ApplicationProcessingEnabled = $true; $v.VssSnapshotOptions.IgnoreErrors = $false
Set-VBRJobVssOptions -Job $j -Options $v
Enable-VBRJobGuestFSIndexing -Job $j
```

`IgnoreErrors` is `$false`, so the run fails if guest processing fails, instead of falling back to a crash-consistent checkpoint. The job then reads `Enabled: True`, `AreWinCredsSet: True` and `GuestFSIndexingType: EveryFolders`. <!-- ev: hv-app-job -->

The console shows the same settings in the job's **Guest Processing** page: application-aware processing and guest file system indexing are on, the guest interaction proxy is `Automatic selection`, and the credentials are `vbr-hv-win01\Administrator`.

![Edit Backup Job, Guest Processing page: application-aware processing and guest file system indexing turned on, guest OS credentials vbr-hv-win01\Administrator](../images/vbr-console/57-hyper-v-guest-processing.png)

## Step 4: Test the credentials from the job

In the **Guest Processing** page, click **Verify network connectivity and credentials**. The test ended with `Success` in 28 seconds. For `vbr-hv-win01` it shows `IP addresses: n/a`, then failures for `Connecting to guest OS via Administrative share` and `Connecting to guest OS via Guest agent`, then `Credentials and connectivity have been validated successfully for PowerShell Direct transport`. <!-- ev: hv-app-creds -->

![Test Connection for vbr-hv-win01: the administrative share and guest agent fail, PowerShell Direct is validated](../images/vbr-console/57-hyper-v-test-credentials.png)

## Step 5: Run the job

```powershell
Start-VBRJob -Job $j -RunAsync
```

The first run, a full backup, ended with `Success` in 6 minutes 12 seconds (08:20:31 to 08:26:43 UTC). The VM is 50 GB with 15.4 GB used. The VM log shows the guest interaction in this order: <!-- ev: hv-app-run -->

```text
08:21:05 Using guest interaction proxy poc-s2d-bm-repl.poc-s2d-bm.local (Different subnet)
08:21:05 Failed to inject guest runtime components via GIP, failing over to guest agent connection via GIP
08:21:05 Failed to connect to guest agent via GIP, failing over to guest runtime components through PowerShell Direct
08:21:33 Subscribing to guest processing components
08:21:33 Inventorying guest system
08:21:57 Creating VM recovery checkpoint (mode: Veeam application-aware processing)
08:22:41 Indexing guest file system
08:26:15 Truncating transaction logs
08:26:32 Saving GuestIndexData.zip
08:26:32 Publishing guest file system index to catalog
```

Both network methods failed within the same second, and PowerShell Direct took over. The run also skipped 159 MB of swap file blocks and 260 MB of deleted file blocks. <!-- ev: hv-app-run -->

![VM log of an application-aware run: the guest interaction proxy, the two failures and the failover to PowerShell Direct](../images/vbr-console/57-hyper-v-powershell-direct-log.png)

![VM log of the same run: the application-aware recovery checkpoint, indexing of the guest file system and truncation of transaction logs](../images/vbr-console/57-hyper-v-app-aware-log.png)

## Step 6: Check that the index finds a new file

Create a file in the guest through PowerShell Direct, then run the job again.

```powershell
Invoke-Command -VMName vbr-hv-win01 -Credential $c -ScriptBlock { New-Item -ItemType Directory -Force D:\vbr-index-test; Set-Content D:\vbr-index-test\indexed-marker-57.txt "page 57 index test" }
```

The second run ended with `Success` in 2 minutes 52 seconds (08:27:52 to 08:30:44 UTC), with the same PowerShell Direct and application-aware lines. <!-- ev: hv-app-run -->

The VBR server keeps the index of each restore point in its catalog, here `E:\VBRCatalog\Index\Machines\vbr-hv-win01\<restore point>\internal\src\GuestIndexData.zip`. Each archive holds `summary.txt` and one file per volume, `volume.c_.ifd` and `volume.d_.ifd`. A text search of the archives found `indexed-marker-57` and `vbr-index-test` in `volume.d_.ifd` of the second run and in neither file of the first run. <!-- ev: hv-app-index -->

## Step 7: Restore a deleted file to the guest

Delete the file in the guest, then restore it from the second run to its original location.

```powershell
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-app) | Sort CreationTime | Select -Last 1
$fr = Start-VBRWindowsFileRestore -RestorePoint $rp -Reason 'Hyper-V test: restore a deleted guest file to its original location'
$item = Get-VBRWindowsGuestItem -FileRestore $fr -Path 'D:\vbr-index-test\indexed-marker-57.txt'
Start-VBRWindowsGuestItemRestore -FileRestore $fr -Item $item -RestorePolicy Keep -GuestCredentials $c
Stop-VBRWindowsFileRestore -FileRestore $fr
```

The restore session ended with `Success` in 13 minutes 27 seconds (08:38:22 to 08:51:49 UTC). Mounting the restore point on the VBR server took until 08:41:00. The item restore started at 08:41:05. The guest had only link-local addresses (`169.254.28.113` and an `fe80::` address), and VBR switched to `Restoring via PowerShell Direct` at 08:51:30. The file was restored at 08:51:31. <!-- ev: hv-app-restore -->

In the guest, `D:\vbr-index-test\indexed-marker-57.txt` was back with 54 bytes, its original time stamp and its original text. <!-- ev: hv-app-restore -->

![Restore session log: Restoring via PowerShell Direct, files to restore 1](../images/vbr-console/57-hyper-v-file-restore-psdirect.png)

## Step 8: Restore over a changed file, and to another folder

The restore of Step 7 used `-RestorePolicy Keep`. Two more runs used a restore point of `vbr-hv-sql` that holds the same file, taken at 16:51:13 UTC, and restored into the guest `vbr-hv-win01-fb`. Before them, the file in the guest was changed to `changed after backup`.

```powershell
Start-VBRWindowsGuestItemRestore -FileRestore $fr -Item $item -RestorePolicy Overwrite -GuestCredentials $c
Start-VBRWindowsGuestItemRestore -FileRestore $fr -Item $item -RestorePolicy Keep -TargetDirectory 'D:\vbr-restore-alt' -GuestCredentials $c
```

`Overwrite` returned after 787 seconds, and the file in the guest again held `page 57 index test 2026-11-27T08:27:23...`, the text of the backup, at its original path. `Keep` with `-TargetDirectory` returned after 633 seconds. It did not create `D:\vbr-restore-alt`. It wrote `indexed-marker-57_RESTORED_20261130_122556.txt` in `D:\vbr-index-test`, next to the original, with the same 54 bytes and time stamp. <!-- ev: hv-app-restore-variants -->

### Turn off the Guest Service Interface, and use wrong credentials

Two more runs of an application-aware job on a Windows VM were made. The VM was `vbr-hv-win01-smb2`, whose job is described on [page 56](56-hyper-v-smb3-offhost.md).

With the integration service `Guest Service Interface` disabled in the VM (`Disable-VMIntegrationService -VMName vbr-hv-win01-smb2 -Name 'Guest Service Interface'`), the job ended with `Success` in 4 minutes 32 seconds (07:25:05 to 07:29:37 UTC). The log shows the same failover to PowerShell Direct, `Creating VM recovery checkpoint (mode: Veeam application-aware processing)` and `Truncating SQL server transaction logs`. PowerShell Direct and the application-aware checkpoint did not need that service. <!-- ev: hv-app-gsi-off -->

With the job's credential replaced by one that had the right user name and a wrong password (`Add-VBRCredentials`, then `Set-VBRJobVssOptions -Credentials`), the job ended with `Failed` in 7 minutes (07:31:46 to 07:38:44 UTC). After the failover to PowerShell Direct the log shows `Failed to inject guest runtime components through PowerShell Direct, failing over to guest agent connection through PowerShell Direct`, then `Failed to create VM recovery checkpoint (mode: Veeam application-aware processing)` with a warning, and the error `Unable to perform application-aware processing because connection to the guest could not be established`. No restore point was made. <!-- ev: hv-app-wrong-cred -->

The same run with `IgnoreErrors` set to `True` in the job's guest processing options (`Set-VBRJobVssOptions -Options`, read back as `True` before the run) also ended with `Failed`, after 7 minutes (08:12:51 to 08:19:49 UTC), with the same log and error. The setting did not turn the failure into a backup without application-aware processing. <!-- ev: hv-app-ignore-errors -->

A credential with a user name that does not exist in the guest (`vbr-hv-win01\NoSuchUser157`) gave the same result: the job ended with `Failed` after 7 minutes (10:43:04 to 10:50:02 UTC). <!-- ev: hv-app-wrong-user -->

### Choose the guest interaction proxy

By default the job selects the guest interaction proxy itself (`Automatic selection`). In the job's **Guest Processing** page, **Choose** under **Guest interaction proxy** opens a list of managed servers. **Prefer the following servers** with only `POC-S2D-BM-DR01` ticked pinned the proxy. The job `vbr-hv-app-smb2` was run with that setting and ended with `Success` in 4 minutes 40 seconds (13:14:44 to 13:19:24 UTC). The log shows `Using guest interaction proxy POC-S2D-BM-DR01.poc-s2d-bm.local (Different subnet)`, then the same failover to PowerShell Direct as in the earlier runs, and `Truncating SQL server transaction logs`. The setting is stored in the job's guest processing options as `GuestProxyAutoDetect` `False`, and no cmdlet of this build sets the proxy list. <!-- ev: hv-app-gip -->

![Guest Interaction Proxy dialog with Prefer the following servers selected and POC-S2D-BM-DR01 ticked](../images/vbr-console/57-hv-gip-choose.png)

### Open a domain controller backup in Veeam Explorer for Active Directory

The lab domain `poc-s2d-bm.local` has a domain controller, `s2d-bm-dc`, that runs on Windows Server 2025 as an IBM Cloud VPC virtual server. It is not a Hyper-V VM, so VBR protected it with Veeam Agent for Windows. A protection group with `-InstallAgent` installed the agent through ports 135 and 445, and the job `vbr-dc-ad` (entire computer, application processing on) ended with `Success`. The first run, with application processing off, took 26 minutes for a full backup of 31 GB. The second run, with it on, took 6 minutes 28 seconds. <!-- ev: ad-agent-backup -->

`Get-VBRApplicationRestorePoint -ActiveDirectory` returned no restore point for the agent backup. In the console, Restore, Agent, Application items restore, Microsoft Active Directory listed the backup only after `Show all objects` was ticked. Browse then ended with the error `The specified database cannot be opened on this OS version.` and the text `Database must be opened on the same OS version or later than the version of the domain controller OS in the backup.` The VBR server runs Windows Server 2022 (build 20348) and the domain controller runs Windows Server 2025 (build 26100), so Veeam Explorer for Active Directory did not open the backup and no object was restored. <!-- ev: ad-explorer-os -->

## What was found

- **Application-aware processing and guest indexing work on a Hyper-V VM with no network.** The job fails over to PowerShell Direct within a second, and the checkpoint is application-aware.
- **A file restore to the guest also uses PowerShell Direct, but only after about 10 minutes of network attempts.** Of the 13.5 minutes the restore took, the copy itself took one second.
- **`-RestorePolicy Overwrite` replaces a changed file with the backed-up version, and `Keep` writes a `_RESTORED_` copy next to the original.** With `Keep`, the `-TargetDirectory` value did not change where the copy went. Both runs took 10 to 13 minutes through PowerShell Direct.
- **Wrong guest credentials fail the job after about 7 minutes of fallbacks, with or without `IgnoreErrors`, and a disabled Guest Service Interface does not matter.** The failed run made no restore point; the run without the service made one.
- **Veeam Explorer for Active Directory refuses a backup of a domain controller whose Windows Server version is newer than the VBR server's.** The console shows the error when the backup is opened.
- **The guest file index holds a file created between two runs.** It is stored per restore point in the VBR catalog.

## Limits of this test

- The guest has only the Windows VSS writers. No database or mail application ran, so application item restore and log backup of an application were not tested.
- The index was checked with a text search of the catalog files. A search in Veeam Backup Enterprise Manager was not run, because Enterprise Manager is not installed.
- One Windows VM on a standalone host. A Linux guest has no PowerShell Direct, and the Linux VM `vbr-hv-lin01` was not processed with guest credentials.

## Next steps

- Clean up: delete the job `vbr-hv-app` and its backups, the credentials `vbr-hv-win01\Administrator` in VBR, and the folder `D:\vbr-index-test` in the guest.
- Back to [page 56](56-hyper-v-smb3-offhost.md) for VMs on an SMB 3 share and the off-host proxy.

## Where these come from

- [Application-Aware Processing](https://helpcenter.veeam.com/docs/vbr/userguide/application_aware_processing.html)
- [Enable Application-Aware Processing](https://helpcenter.veeam.com/docs/vbr/userguide/backup_job_vss_application_vm.html)
