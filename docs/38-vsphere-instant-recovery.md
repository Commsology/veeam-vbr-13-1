# Back up a vSphere VM and start Instant Recovery in Veeam
<!-- evidence: executed where=my-rovs-cluster date=2026-11-14 -->

Back up a VMware vSphere VM to the NFS repository, open the network path that the vPower NFS mount needs, and start Instant Recovery of it to an ESXi host.

Time: 120 minutes.

![The Veeam server backs up a vSphere VM to the repository vbr131-ga-nfs-repo, serves it over vPower NFS, and an ESXi host runs the recovered VM from that mount. A security group on the backup server limits which addresses can reach it.](../images/overview/38-vsphere-instant-recovery.drawio.svg)

Diagram: the vSphere VM, the backup server and repository, and the ESXi host that runs the recovered VM. [Download the editable SVG](../images/overview/38-vsphere-instant-recovery.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The security group rules and the Instant Recovery session on the backup server (Steps 4 and 5).
2. The recovered VM on the ESXi host (Steps 5 and 6).

## What you will learn

- How to back up a vSphere VM with a PowerShell-created job.
- How Veeam chooses the mount server for Instant Recovery of a Linux or a Windows VM.
- Which ports the ESXi host needs to reach on the backup server, and how to open them to single addresses.
- What Migrate to production does to the Instant Recovery session.

## Terms used in this page

- **Instant Recovery**: a restore that starts a VM on an ESXi host directly from the backup file, without copying the disks first.
- **vPower NFS datastore**: an NFS datastore that the mount server presents to the ESXi host. It shows the virtual disks of the restore point as VMDK files while the data stays in the backup repository.
- **Migrate to production**: the Veeam operation that copies the disks of a VM started by Instant Recovery to a production datastore while the VM keeps its identity in vCenter.
- **Mount server**: the server that runs the vPower NFS service. The service listens as an NFS server.

## Pass conditions

- The backup session ends with `Success`.
- The Instant Recovery session of the Windows VM ends with `Success` and the recovered VM runs on the ESXi host.
- The Instant Recovery session of the Linux VM ends with `Success` once vPower NFS runs on the Linux mount server.
- The migration session ends with `Success` and the migrated VM is listed in vCenter.

## Before you begin

- Replace these placeholders with your own values: `<vcenter-ip>` and `<vcenter-name>` are the address and name of the vCenter Server, `<esxi-host-name>` and `<esxi-ip-1>` to `<esxi-ip-3>` are the names and management addresses of its ESXi hosts, `<esxi-mgmt-subnet>` and `<esxi-storage-subnet>` are the subnets of the hosts' management and storage interfaces, and `<datastore-name>` is the datastore that holds the VMs.
- `<mount-server-ip>` stands for the address of the Rocky Linux 9 server that is the default Linux mount server: the `VBR_LNX_IP` value in `state/vbr-rky.env`, which `scripts/08-provision-linux-server.sh` writes when you set the Rocky variables named in its header.
- `<backup-server-ip>` stands for the private address of the backup server VSI: the `VBR_VSI_PRIVATE_IP` value in `state/vbr-vsi.env`.
- The vCenter Server and its ESXi hosts are in the backup infrastructure. Page 06 shows how to add servers.
- The repository `vbr131-ga-nfs-repo` exists.
- A small VM in vCenter that is yours to clone. Disconnect its network adapter before you power the clone on, so that it does not clash with the original.
- A security group on the backup server that you may change, here `vbr131-ga-srv-01-sg`, and the management addresses of the ESXi hosts.
- No other Veeam job or restore is running. A backup server of this size runs one session at a time.

## Step 1: Clone a small VM with its network disconnected

Clone the VM into its own folder, then disconnect the adapter so that it stays disconnected at power-on.

```bash
govc folder.create /IBMCloud/vm/vbr-guide-test
govc vm.clone -vm ubuntu-1 -folder vbr-guide-test -ds <datastore-name> -on=false -waitip=false vbr-guide-ubuntu01
govc device.disconnect -vm vbr-guide-ubuntu01 ethernet-0
govc device.info -vm vbr-guide-ubuntu01 ethernet-0 | grep -E 'Connected|Start'
```

The output shows `Connected: false` and `Start connected: false`. The same commands made a Windows Server 2022 clone, `vbr-guide-win01`. <!-- ev: vs-clone -->

## Step 2: Back up the clone

Create a job and start it. Veeam 13.1 has PowerShell cmdlets for vSphere jobs, so this step needs no console. Run `scripts/lib/ps/vsphere-backup-job.ps1` on the backup server under PowerShell 7 with the VM name set inside the script.

The 10 GB Linux VM (9.5 GB used) ended with `Success` after 14 minutes 31 seconds. The task log shows `Using backup proxy VMware Backup Proxy for disk Hard disk 1 [nbd]` and `Primary bottleneck: Target`. The 90 GB Windows VM (6.4 GB used) ended with `Success` after 13 minutes 54 seconds. <!-- ev: vs-backup -->

## Step 3: Check which mount server Veeam uses

Read the mount server options of the repository.

```powershell
Get-VBRRepositoryMountServerOptions -Repository (Get-VBRBackupRepository -Name vbr131-ga-nfs-repo)
Get-VBRDefaultLinuxMountServer
```

The repository lists the backup server as its Windows mount server with `EnableVPowerNFS : True`. The default Linux mount server `<mount-server-ip>` shows `EnableVPowerNFS : False`. <!-- ev: vs-mount-options -->

## Step 4: Open the network path from the ESXi hosts

Veeam documents that the ESXi host reaches the vPower NFS server through a VMkernel interface, and lists TCP and UDP 111, the mount port 1058 or higher, and 2049 or higher from the ESXi host to the mount server. <!-- ev: vs-cited-ports -->

In the first run, a ping from the ESXi host to the backup server (`govc host.esxcli -host <host> network diag ping -H <backup-server-ip> -c 3`) showed `Received: 0` and `PacketLost: 100`. From the backup server, `Test-NetConnection <backup-server-ip> -Port 6161` succeeded and the Windows firewall rules `Veeam vPower NFS Service (In)` and `(Out)` were enabled. The security group of the backup server allowed the Veeam ports only from `10.250.0.0/24` and ICMP only from one address, so it dropped traffic from the ESXi management addresses. <!-- ev: vs-esx-ping -->

On the backup server, `Get-NetTCPConnection -State Listen` showed the process `VeeamNFSSvc` listening on 111, 1058 and 2049. Add one inbound rule per protocol and port for each ESXi management address, as a single-address source (`/32`):

```bash
SG=vbr131-ga-srv-01-sg
for ip in <esxi-ip-1> <esxi-ip-2> <esxi-ip-3>; do
  ibmcloud is security-group-rule-add $SG inbound icmp --icmp-type 8 --remote $ip/32
  for proto in tcp udp; do
    for port in 111 2049 1058; do
      ibmcloud is security-group-rule-add $SG inbound $proto --port-min $port --port-max $port --remote $ip/32
    done
  done
done
```

This made 21 rules. The same ping then showed `Received: 3` and `PacketLost: 0`. <!-- ev: vs-sg-rules -->

## Step 5: Start Instant Recovery

Run `scripts/lib/ps/vsphere-instant-recovery.ps1` on the backup server under PowerShell 7, for example `-VmName vbr-guide-win01 -PowerOn`. It starts Instant Recovery of the newest restore point to the ESXi host, datastore `<datastore-name>`, folder `vbr-guide-test`. The recovered VM keeps its adapters disconnected.

The session for the Windows VM used the backup server as the mount server and ended with `Success`. Its log shows `Checking if vPower NFS datastore is mounted on host`, `Publishing backup files`, `Registering VM`, `Powering on VM` and `vbr-guide-win01-ir has been recovered successfully`, then `Waiting for user to start migration`. In vCenter the VM was `poweredOn`, its disk was under `VeeamIR` on the datastore, and its console showed `Press Ctrl-Alt-Del to unlock`. VMware Tools was not running. <!-- ev: vs-ir-windows -->

In the first run, before step 4, the same session had failed after 2 minutes 4 seconds with `Failed to mount NFS volume (<backup-server-ip>:/VeeamBackup_vbr131-ga-srv-0)` and `Unable to connect to NFS server`.

The session for the Linux VM failed after 43 seconds, both before and after step 4. The log shows `Failed to connect to vPower NFS on host '<mount-server-ip>'` and `Unable to find vPowerNFS component for host`. For a Linux VM, Veeam picked the Linux mount server, which did not run vPower NFS, so the network path made no difference. The cmdlet has no parameter to choose another mount server. <!-- ev: vs-ir-linux -->

### Linux VMs: turn on vPower NFS on the Linux mount server

A Linux VM needs vPower NFS on the default Linux mount server. Do three things.

1. Prepare the Rocky server with `scripts/lib/prepare-rocky-mount-server.sh`. It installs `bindfs` from EPEL and gives the mount folder to the group `veeam-grp-ircache`, mode `2770`. The Veeam services on the server (`veeam-usr-mount`, `veeam-usr-transportsvc` and `veeam-usr-vpowernfs`) run as members of that group. A folder owned by the login user, such as `veeamsvc`, fails with `No permissions to access the directory [/var/lib/veeam-mount]`.
2. Add the same inbound rules as in step 4 to the security group of the Rocky server, for the three ESXi addresses only.
3. Turn the service on:

```powershell
Set-VBRDefaultLinuxMountServer -MountServer (Get-VBRServer -Name <mount-server-ip>) -MountFolder /var/lib/veeam-mount -EnableVPowerNFS
```

The setting then showed `MountPort : 1058`, `VPowerNFSPort : 2049` and `EnableVPowerNFS : True`. The Instant Recovery of the Linux clone then ended with `Success` after 4 minutes 6 seconds. The log shows `Checking if vPower NFS datastore is mounted on host`, `Publishing backup files`, `Registering VM`, `Powering on VM` and `vbr-guide-ubuntu01-ir has been recovered successfully`. In vCenter the VM was `poweredOn` on the ESXi host and its adapter showed `Connected: false`. <!-- ev: vs-ir-linux-fixed -->

The cmdlet cannot turn the service off again. `-EnableVPowerNFS:$false` is ignored, the property of the options object is read-only, and passing `-MountPort` without the switch fails with `Enable vPowerNFS first`. The console cannot do it either. In **Backup Infrastructure > Managed Servers > Linux**, select the server and click **Set as Default Mount Server**. Clear **Enable vPower NFS service on the mount server** and finish the wizard. It reports `Default mount server has been set`, but the setting stays on and the box is ticked again when you reopen the dialog. Plan for the service to stay on, or remove the server from the backup infrastructure and add it again (not tested). <!-- ev: vs-linux-off -->

## Step 6: Migrate the recovered VM to production

Instant Recovery runs the VM from the backup file through vPower NFS, and its session waits with `Waiting for user to start migration`. The run in this step used an Instant Recovery of another vSphere VM, `vvr-src-vs2-mbr`, started as in step 5 without `-PowerOn`, so the recovered VM `vvr-src-vs2-mbr-t38ir` stayed powered off. Start the migration from PowerShell 7 on the backup server. Name an existing vCenter folder in place of `<folder>`:

```powershell
$esx = Get-VBRServer -Name <esxi-host-name>
$ds = Find-VBRViDatastore -Server $esx -Name <datastore-name>
$folder = Find-VBRViFolder -Server (Get-VBRServer -Name <vcenter-ip>) -Name '<folder>' | Select-Object -First 1
$ir = Get-VBRInstantRecovery | Select-Object -First 1
Start-VBRViInstantRecoveryMigration -InstantRecovery $ir -Server $esx -Datastore $ds -Folder $folder -ForceVeeamQM -RunAsync
```

Veeam describes the cmdlet in [Start-VBRViInstantRecoveryMigration](https://helpcenter.veeam.com/docs/vbr/powershell/start-vbrviinstantrecoverymigration.html) as "Starts VMs quick migration to specified ESXi host.", and `-ForceVeeamQM` "Defines that the cmdlet will apply the Veeam Quick Migration mechanism to migrate VMs." Only the Quick Migration mechanism was run here; a migration without `-ForceVeeamQM` was not. <!-- ev: vs-ir-migrate-cited -->

The migration of a powered-off VM with 1.1 GB of data ran as the session `Quick Migration Job` and ended with `Success` after 4 minutes 1 second. Its log shows `Starting migration`, `Processing VM vvr-src-vs2-mbr-t38ir` and `Job finished`. The Instant Recovery of the same restore point had taken 1 minute 46 seconds. In vCenter the migrated VM was `PoweredOff` on host esx002, with 1.1 GB committed on `<datastore-name>`. <!-- ev: vs-ir-migrate -->

After the migration ended, **Home > Instant Recovery** still showed the session as `Mounted`, and the **Migrate to Production** button was unavailable. The Instant Recovery session log still ended with `Waiting for user to start migration`. Stop publishing as in step 7 to remove the entry. The migrated VM stayed in vCenter after that. <!-- ev: vs-ir-after-migrate -->

![The Instant Recovery view with the session Mounted and the Migrate to Production button unavailable](../images/vbr-console/38-ir-migrate-to-production-greyed.png)

## Step 7: Stop publishing and clean up

Stop publishing the recovered VM. In PowerShell, run `Stop-VBRInstantRecovery -InstantRecovery $ir` with the object from `Get-VBRInstantRecovery`. The session changed to `Stopped` with result `Success`, and the VM was no longer in vCenter. The vPower NFS datastore `VeeamBackup_vbr131-ga-srv-0` stayed mounted on the host, as Veeam documents. <!-- ev: vs-ir-stop -->

Delete the clones, any migrated VM (`govc vm.destroy`), the jobs and their backups. Then delete the security group rules you added (on both servers), by their ids, and list the group to confirm that only the earlier rules remain.

## Next steps

Continue with [Move VMs between vSphere and ROVS](39-moves-between-vsphere-and-rovs.md).

## Where these come from

- [Ports](https://helpcenter.veeam.com/docs/vbr/userguide/used_ports.html)
- [vPower NFS Service](https://helpcenter.veeam.com/docs/vbr/userguide/vpower_nfs_service.html)
