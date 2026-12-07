# Back up and restore SQL Server in a Hyper-V VM with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

VBR backed up SQL Server in a Hyper-V VM application-aware, truncated its log, and exported a database from the backup with Veeam Explorer for SQL Server.

Time: 90 minutes. The SQL Server download and copy take about 10 minutes, the install about 6 minutes, and the first backup of the 50 GB VM about 11 minutes.

![Architecture diagram: on cluster node s2d-bm-n2, the guest vbr-hv-win01-fb runs SQL Server 2025 Express, instance SQLEXPRESS, with the database vbrtest in the full recovery model; its log in use was 4.1 MB before the backup and 0.54 MB after. Purple label 1: VBR reaches the guest through PowerShell Direct for the VSS freeze and log truncation. Green arrow 2: the job vbr-hv-sql on the VBR server vbr131-ga-srv-01 takes the checkpoint and reads the VM through the on-host proxy, Success in 10 minutes 43 seconds, read 25.7 GB, to the repository vbr131-hv-repo. The msdb backup history shows a VSS snapshot full backup at 16:50:40 and a log backup to NUL at 16:57:53. Blue arrow 3: Veeam Explorer for SQL Server, run as a scheduled task as SYSTEM, mounts the backup and exports vbrtest.mdf and vbrtest_log.ldf in 37 seconds. Blue arrow 4: the files are copied into the guest and attached as vbrtest_restored, which has 25,000 rows while vbrtest has 20,000 after a delete. A red dashed arrow shows that a restore straight to the guest at 10.10.1.34 was not possible because port 445 was closed.](../images/overview/hyper-v-sql.drawio.svg)

Diagram: the backup, the log truncation and the database export in this page. [Download the editable SVG](../images/overview/hyper-v-sql.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Application-aware processing**: VBR asks the guest's Volume Shadow Copy Service (VSS) writers, such as the SQL Server writer, to bring their data to a consistent state before the VM checkpoint, so the backup holds databases that start without recovery errors.
- **Full recovery model**: a SQL Server database setting that keeps every transaction in the log until a log backup. The log grows until something backs it up or truncates it.
- **Log truncation**: after a successful backup, VBR runs a log backup to `NUL` in the guest. SQL Server then marks the log space as free for reuse.
- **PowerShell Direct**: a Hyper-V feature that runs PowerShell inside a VM from its host over the VM bus, with no network between them. VBR uses it when it cannot reach the guest over the network.
- **Veeam Explorer for SQL Server**: the VBR tool that opens a backup and restores or exports single databases from it. Its PowerShell module is `Veeam.SQL.PowerShell`.

## Pass conditions

- An application-aware backup of the VM ends with `Success`, and its log shows the SQL transaction logs truncated.
- SQL Server's backup history records the VSS backup and the log backup, and the log space in use falls.
- A database is brought back from the backup with Veeam Explorer for SQL Server and holds the rows that were in it at backup time.

## Before you begin

- The Windows VM `vbr-hv-win01-fb` (Windows Server 2025, 4 GB of memory, 15 GB free on `C:`) on the cluster `S2D-BM-CLUSTER`, with the Guest Service Interface integration service on. It comes from the failback on [page 75](75-hyper-v-permanent-failover-failback.md).
- The VBR credential record for the guest's local administrator, `vbr-hv-win01\Administrator`, from [page 57](57-hyper-v-application-aware.md).
- Internet access on the VBR server to download SQL Server, and agreement to Microsoft's SQL Server Express licence terms.

## Step 1: Download SQL Server Express on the VBR server

The guest has no internet access, so download the media on the VBR server. The Express bootstrapper downloads the full installer:

```powershell
Invoke-WebRequest -Uri 'https://go.microsoft.com/fwlink/p/?linkid=2216019' -OutFile E:\sqlmedia\SQL2022-SSEI-Expr.exe
Start-Process E:\sqlmedia\SQL2022-SSEI-Expr.exe -ArgumentList '/ACTION=Download','/MEDIAPATH=E:\sqlmedia\media','/MEDIATYPE=Core','/QUIET','/ENU' -Wait
```

The bootstrapper (4.6 MB) carries a valid Microsoft signature. The download wrote `SQLEXPR_x64_ENU.exe` (714 MB), also with a valid signature. `/MEDIATYPE` accepts only `Core` and `LocalDB`; `Express` made the bootstrapper exit with `-1`. The link named for SQL Server 2022 installed SQL Server 2025 Express, version 17.0.1000.7. <!-- ev: sql-install -->

## Step 2: Copy the installer into the guest

Copy the file to the VM's host, then into the guest through the Guest Service Interface, which needs no network:

```powershell
Copy-Item E:\sqlmedia\media\SQLEXPR_x64_ENU.exe -Destination C:\ProgramData\sqlmedia\ -ToSession $n2
Invoke-Command -Session $n2 { Copy-VMFile -Name vbr-hv-win01-fb -SourcePath C:\ProgramData\sqlmedia\SQLEXPR_x64_ENU.exe -DestinationPath C:\sqlmedia\SQLEXPR_x64_ENU.exe -CreateFullPath -FileSource Host }
```

`$n2` is a PowerShell session to the host `s2d-bm-n2`. The copy to the host took 247 seconds and the copy into the guest 97 seconds. <!-- ev: sql-install -->

## Step 3: Install SQL Server in the guest

Run in the guest, for example through PowerShell Direct from the host (`Invoke-Command -VMName vbr-hv-win01-fb -Credential $gc`):

```powershell
Start-Process C:\sqlmedia\SQLEXPR_x64_ENU.exe -ArgumentList '/q','/x:C:\sqlmedia\x' -Wait
Start-Process C:\sqlmedia\x\setup.exe -Wait -ArgumentList '/Q','/ACTION=Install','/FEATURES=SQLEngine','/INSTANCENAME=SQLEXPRESS','/SQLSYSADMINACCOUNTS="BUILTIN\Administrators"','/IACCEPTSQLSERVERLICENSETERMS','/UPDATEENABLED=0','/TCPENABLED=1'
```

`/IACCEPTSQLSERVERLICENSETERMS` accepts Microsoft's licence terms. Setup ended with exit code `0` after 380 seconds, and its summary reads `Final result: Passed`. The services `MSSQL$SQLEXPRESS` and `SQLWriter` were `Running`. <!-- ev: sql-install -->

## Step 4: Create a test database in the full recovery model

In the guest, create the database `vbrtest`, set it to the full recovery model, add rows, and take one native full backup so the log keeps transactions until a log backup:

```sql
CREATE DATABASE vbrtest;
ALTER DATABASE vbrtest SET RECOVERY FULL;
CREATE TABLE vbrtest.dbo.orders(id int identity primary key, item nvarchar(100), created datetime2 default sysutcdatetime());
-- insert 5,000 rows
BACKUP DATABASE vbrtest TO DISK='C:\sqlmedia\vbrtest-base.bak' WITH INIT;
-- insert 20,000 more rows
```

The database then had 25,000 rows, `recovery_model_desc` `FULL`, and 4.1 MB of its 8 MB log in use. <!-- ev: sql-db -->

## Step 5: Back up the VM application-aware

On the VBR server, create the job with application-aware processing and the guest credentials, as on [page 57](57-hyper-v-application-aware.md):

```powershell
$c = Get-VBRCredentials | ? UserName -eq 'vbr-hv-win01\Administrator'
$vm = Find-VBRHvEntity -Name vbr-hv-win01-fb | ? Path -like 'S2D-BM-CLUSTER*'
$j = Add-VBRHvBackupJob -Name vbr-hv-sql -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo) -Entity $vm
$v = Get-VBRJobVSSOptions -Job $j
$v.Enabled = $true; $v.IgnoreErrors = $false; $v.WinCredsId = $c.Id
$v.VssSnapshotOptions.Enabled = $true; $v.VssSnapshotOptions.ApplicationProcessingEnabled = $true; $v.VssSnapshotOptions.IgnoreErrors = $false
Set-VBRJobVssOptions -Job $j -Options $v
Start-VBRJob -Job $j
```

The job's SQL setting `TransactionLogsProcessing` was already `TruncateOnlyOnSuccessJob`, the default. The run ended with `Success` in 10 minutes 43 seconds (16:47:24 to 16:58:07 UTC) and read 25.7 GB. The VM log shows `Failed to connect to guest agent via GIP, failing over to guest runtime components through PowerShell Direct`, `Creating VM recovery checkpoint (mode: Veeam application-aware processing)`, and near the end `Truncating SQL server transaction logs`. <!-- ev: sql-backup -->

## Step 6: Check the backup in SQL Server

In the guest, the `msdb` backup history lists two new entries for `vbrtest`: a full backup (`D`) with `is_snapshot` `True` at 16:50:40, the VSS backup taken with the checkpoint, and a log backup (`L`) to the device `NUL` at 16:57:53, the truncation. The log in use fell from 4.1 MB to 0.54 MB. <!-- ev: sql-backup -->

To have something to restore, delete 5,000 rows: `DELETE FROM vbrtest.dbo.orders WHERE id > 20000`. The table then has 20,000 rows. <!-- ev: sql-backup -->

## Step 7: Export the database with Veeam Explorer for SQL Server

On the VBR server, in PowerShell 7, get the application restore point before loading the Veeam Explorer module, then export the database files:

```powershell
$rp = Get-VBRApplicationRestorePoint -SQL | ? Name -eq 'vbr-hv-win01-fb' | Sort CreationTime | Select -Last 1
Import-Module 'C:\Program Files\Veeam\Backup and Replication\Explorers\SQL\Veeam.SQL.PowerShell\Veeam.SQL.PowerShell.psd1'
$ses = Start-VESQLRestoreSession -RestorePoint $rp
$db = Get-VESQLDatabase -Session $ses -Name vbrtest
Export-VESQLDatabase -Database $db -Path E:\sqlexport
Stop-VESQLRestoreSession -Session $ses
```

The export returned after 37 seconds and wrote `vbrtest.mdf` and `vbrtest_log.ldf` (8 MB each) to `E:\sqlexport`. It warned that `Export-VESQLDatabase is deprecated, please use Start-VESQLDatabaseExport instead`. <!-- ev: sql-restore -->

Three conditions apply. Loading the module first made `Get-VBRApplicationRestorePoint` fail with `Could not load file or assembly 'Microsoft.IdentityModel.Tokens, Version=8.16.0.0'`. From a remote PowerShell session, `Start-VESQLRestoreSession` failed with `Access to the path is denied. (localhost:80)`; the same script worked as a scheduled task running as `SYSTEM` on the VBR server. And `Restore-VESQLDatabase` to the guest needs the guest reachable over the network: TCP 445 on `10.10.1.34` was closed from the VBR server, and its `-GuestCredentials` takes a PowerShell credential, not a VBR credential record. <!-- ev: sql-restore -->

Copy the two files into the guest with `Copy-VMFile` as in Step 2, put them in the SQL Server data folder under new names, and attach them:

```sql
CREATE DATABASE vbrtest_restored ON (FILENAME='...\DATA\vbrtest_restored.mdf'),(FILENAME='...\DATA\vbrtest_restored_log.ldf') FOR ATTACH;
SELECT COUNT(*) FROM vbrtest_restored.dbo.orders;
```

`vbrtest_restored` came `ONLINE` with 25,000 rows, the count at backup time, while `vbrtest` has 20,000. <!-- ev: sql-restore -->

## What was found

- **Application-aware processing of a Hyper-V VM with SQL Server took a VSS snapshot backup and truncated the log,** through PowerShell Direct, with no guest network.
- **SQL Server's own history shows what VBR did:** a snapshot full backup and a log backup to `NUL`.
- **Veeam Explorer for SQL Server exported a database from the backup in 37 seconds,** and the attached copy held every row at backup time.
- **Veeam Explorer's PowerShell needs a local session on the VBR server,** and a direct restore into the guest needs network access to it.

## Limits of this test

- The restore straight into the guest (`Restore-VESQLDatabase`), point-in-time restore and log backups were not tested, because the guest is not reachable from the VBR server on TCP 445.
- SQL Server ran one small database (16 MB) in Express edition; a busy or large database was not tested.
- The Veeam Explorer console was not used.

## Next steps

- Clean up: drop the databases `vbrtest` and `vbrtest_restored`, uninstall SQL Server from the guest, delete `C:\sqlmedia` and `C:\sqlrestore` in the guest, `E:\sqlmedia` and `E:\sqlexport` on the VBR server, `C:\ProgramData\sqlmedia` and `C:\ProgramData\sqlrestore` on `s2d-bm-n2`, and the job `vbr-hv-sql` with its backup.
- Back to [page 57](57-hyper-v-application-aware.md) for application-aware processing without an application.

## Where these come from

- [Microsoft SQL Server Log Backup](https://helpcenter.veeam.com/docs/vbr/userguide/sql_backup.html)
- [Microsoft SQL Server Transaction Log Settings](https://helpcenter.veeam.com/docs/vbr/userguide/backup_job_vss_sql_vm.html)
- [Application-Aware Processing](https://helpcenter.veeam.com/docs/vbr/userguide/application_aware_processing.html)
