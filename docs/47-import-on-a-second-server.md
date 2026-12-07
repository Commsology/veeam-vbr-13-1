# Import ROVS VM backups into a second Veeam server

<!-- evidence: executed where=vbr131-ga-srv-02 date=2026-11-19 -->

A second Veeam server imported a ROVS VM backup from an object-locked bucket in read-only mode and started it on vSphere; the guest did not boot.

Time: 1 hour.

![The second Veeam server vbr131-ga-srv-02 adds the bucket vbr131-ga-copy-a657f7bb read-only as the repository vbr131-ga-cos-copy-ro, imports the backup vbr-t59-copy and starts Instant Recovery on vSphere.](../images/overview/47-import-on-a-second-server.drawio.svg)

Diagram: the second server, the read-only repository and the Instant Recovery target. [Download the editable SVG](../images/overview/47-import-on-a-second-server.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The second server with the read-only repository, added in Steps 1 and 2.
2. The Instant Recovery of the imported backup to vSphere, started in Step 5.

## What you will learn

- How a Veeam server that never made the backups reads them from an object-locked bucket without taking it over.
- What the second server needs before it can use a ROVS VM backup.
- Why the second server did not register the same ROVS cluster.
- What happened when the backup was started on vSphere with Instant Recovery.

## Terms used in this page

- **Read-only repository**: an object storage repository added with read-only access. The server can import and restore backups from it, but writes nothing to the bucket, so the server that owns the bucket keeps working.
- **Import**: the step where a backup server reads the backup metadata in a repository and lists the backups under **Backups > Object Storage (Imported)**.
- **Instant Recovery**: a restore that starts a VM on a hypervisor host directly from the backup file.
- **vPower NFS datastore**: an NFS datastore that a Veeam mount server presents to the ESXi host during Instant Recovery. Veeam names it `VeeamBackup_<mount server name>`.
- **NetBIOS name**: the Windows computer name cut to 15 characters. Veeam uses it as the mount server name.

## Pass conditions

- A backup server with no prior knowledge of the backups lists the ROVS VM backup and its restore point after the bucket is added.
- The bucket is added read-only, so the first server's repository on the same bucket is not taken over.
- A restore from the imported backup starts.

## Before you begin

- Replace these placeholders with your own values: `<vcenter-ip>` and `<vcenter-name>` are the address and name of the vCenter Server, `<esxi-host-name>` and `<esxi-ip-1>` to `<esxi-ip-3>` are the names and management addresses of its ESXi hosts, `<esxi-mgmt-subnet>` and `<esxi-storage-subnet>` are the subnets of the hosts' management and storage interfaces, and `<datastore-name>` is the datastore that holds the VMs.
- A ROVS VM backup copied to an object-locked bucket, as in [Copy ROVS VM backups to object-locked Object Storage](46-backup-copy-to-object-storage.md). This page uses the bucket `vbr131-ga-copy-a657f7bb`, folder `vbr131-ga-copy`.
- A second backup server. This page uses `vbr131-ga-srv-02` at `10.250.0.129`, build 13.1.2.57. Before the test it listed only `Default Backup Repository` and itself as a server.
- The HMAC key of the bucket.

## Step 1: Add the bucket read-only

Run in PowerShell 7 on the second server. `$ak` and `$sk` hold the HMAC key of the bucket (`COS_HMAC_ACCESS_KEY` and `COS_HMAC_SECRET_KEY` in `state/cos.env`):

```powershell
$acct = Add-VBRAmazonAccount -AccessKey $ak -SecretKey $sk -Description "COS HMAC for vbr131-ga-copy-a657f7bb"
$conn = Connect-VBRAmazonS3CompatibleService -Account $acct -CustomRegionId eu-de -ConnectionType Direct -Force `
  -ServicePoint https://s3.eu-de.cloud-object-storage.appdomain.cloud
$b = Get-VBRAmazonS3Bucket -Connection $conn -Name vbr131-ga-copy-a657f7bb
$f = Get-VBRAmazonS3Folder -Connection $conn -Bucket $b -Name vbr131-ga-copy
Add-VBRIBMCloudRepository -Name vbr131-ga-cos-copy-ro -Connection $conn -AmazonS3Folder $f `
  -EnableReadOnlyMode -EnableBackupImmutability -ImmutabilityMode BackupRetention -ImmutabilityPeriod 7
```

The repository was added in 19 seconds with `ReadOnlyModeEnabled : True`. Without `-EnableBackupImmutability` the command stops with `Enable backup immutability because the S3 Object Lock feature is enabled on the selected bucket.` <!-- ev: s01-add-ro -->

This page uses the public endpoint. From the second server, the direct endpoint `s3.direct.eu-de.cloud-object-storage.appdomain.cloud` resolved to a virtual private endpoint in the VPC, `10.250.0.7`, whose security group did not admit the server, and the connection failed with `Failed to retrieve certificate`. <!-- ev: s01-endpoint -->

## Step 2: Check the import

Veeam imported the backup on its own after the repository was added; no rescan command was run. One minute after the add, `Get-VBRBackup` listed nothing. At the next check, 20 minutes after the add, `Get-VBRBackup` listed `vbr-t59-copy` on `vbr131-ga-cos-copy-ro` with the restore point of `vbr-t65hrd01`, and the console showed it under **Home > Backups > Object Storage (Imported)**. <!-- ev: s02-import -->

![The imported backup vbr-t59-copy under Object Storage (Imported)](../images/vbr-console/61-imported-backup.png)

## Step 3: Install the KubeVirt plug-in on the second server

A server that restores ROVS VM backups needs the Veeam Plug-in for KubeVirt, even for a restore to another platform. Without it, Instant Recovery of the imported backup failed after 10 seconds with `External platform service 3b4a0124-3fc3-4557-a577-b795be2b2f2e is not registered`. <!-- ev: s03-plugin -->

Install the plug-in, `VeeamPluginKubeVirt_13.1.0.431.exe`, as in [Install the Veeam Plug-in for KubeVirt on the backup server](05-install-the-plug-in-on-the-server.md) (`scripts/06-install-plugin.sh`). The installer ended with exit code 0, and the service `VeeamKbvSvc` was `Running`. No restart of the Veeam services was needed. <!-- ev: s03-plugin -->

## Step 4: Choose where to restore

Veeam's solution architecture has one backup server per protected cluster ([Reference architecture](00-reference-architecture.md), which cites it). A restore into ROVS from the second server would mean registering the same cluster there, while the first server protects it. This page restores to vSphere instead, with Instant Recovery, as on [Move VMs between vSphere and ROVS with Veeam backups](39-moves-between-vsphere-and-rovs.md). Prepare the second server as in [Back up a vSphere VM and start Instant Recovery in Veeam](38-vsphere-instant-recovery.md), step 4: <!-- ev: s04-choice -->

1. Add the ESXi host names to `C:\Windows\System32\drivers\etc\hosts` (here `<esxi-ip-1> <esxi-host-name>`, and the same for `esx001` and `esx002`).
2. Add the vCenter Server by IP address: `Add-VBRvCenter -Name <vcenter-ip> -User <user> -Password <password>`. It was added in 106 seconds with its three hosts. By its name, `<vcenter-name>`, it failed with `No such host is known`.
3. In the server's security group, allow ICMP type 8 and TCP and UDP 111, 1058 and 2049 from each ESXi management address, 21 rules in all.
4. Create the target folder: `govc folder.create /IBMCloud/vm/vbr-t61`.

## Step 5: Start Instant Recovery to vSphere

```powershell
$esx = Get-VBRServer -Name <esxi-host-name>
$rp = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-t59-copy) | Sort-Object CreationTime | Select-Object -Last 1
Start-VBRInstantRecovery -PowerUp -RestorePoint $rp -Server $esx -VMName vbr-t61-ir `
  -Folder (Find-VBRViFolder -Server (Get-VBRServer -Name <vcenter-ip>) -Name vbr-t61) `
  -Datastore (Find-VBRViDatastore -Server $esx -Name <datastore-name>) -GenerateNewSystemUUID
```

`-PowerUp` is a switch. Passed as `-PowerUp $true`, the `$true` bound to the next position and the cmdlet failed with `Cannot validate argument on parameter 'ResourcePool'`. <!-- ev: s05-ir -->

The session reached `vbr-t61-ir has been recovered successfully` after 3 minutes 59 seconds. Its log has one warning: `Failed to perform conversion, restored VM may not be able to boot Details: MAC [] address is invalid`. In vCenter the VM was `poweredOn` with an LSI Logic SAS controller, one 30 GB disk and no network adapter. <!-- ev: s05-ir -->

The guest did not boot. Its console stopped in the initramfs with `Entering emergency mode`. The Fedora image was built on OpenShift Virtualization with virtio disks, and its initramfs had no driver for the LSI Logic SAS controller of the vSphere VM. <!-- ev: s05-guest -->

![The console of vbr-t61-ir in dracut emergency mode](../images/vbr-console/61-ir-guest-emergency-mode.png)

Stop the session with `Stop-VBRInstantRecovery`. It stopped in 43 seconds, and the VM left vCenter. <!-- ev: s05-ir -->

### Two servers with the same short name

The first attempt went to the ESXi host `esx002` and failed after 4 minutes 56 seconds at `Updating VM configuration` with `DiskLib error: [16].No file exists for given path`. Both backup servers are called `vbr131-ga-srv-0…`, and their NetBIOS names are both `VBR131-GA-SRV-0`. `esx002` already mounted the vPower NFS datastore `VeeamBackup_vbr131-ga-srv-0` of the first server, so the host looked for the files in the wrong datastore. On `esx001`, which mounted no Veeam datastore, vCenter named the second server's datastore `VeeamBackup_vbr131-ga-srv-0 (1)` and the recovery went through. In this run, the two servers' datastores had the same name because their names match in the first 15 characters. <!-- ev: s05-name -->

## Limits of this test

- The backup was not restored into OpenShift Virtualization from the second server.
- The guest operating system did not start on vSphere.

## Next steps

- Clean up: stop Instant Recovery, unmount the second server's vPower NFS datastore from the ESXi host (`govc datastore.remove -ds <datastore> <host>`), and delete the second server.
- To test a ROVS restore from a second server, use a second cluster with its own Veeam KubeVirt Proxy and a network path from its workers to that server (page 30).

## Where these come from

- [Object Storage Repository Structure](https://helpcenter.veeam.com/docs/vbr/userguide/object_storage_structure.html)
- [Instant Recovery](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_instant_vm_recovery.html)
