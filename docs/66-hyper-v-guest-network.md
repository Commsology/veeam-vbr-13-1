# Test Hyper-V restores over a guest network with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

Over a guest network, VBR backed up a Linux VM application-aware, restored a file and a VM, re-addressed a replica and passed SureBackup ping.

Time: 3 hours, most of it network fixes in the lab and the guests.

![Architecture diagram: the VBR server vbr131-ga-srv-01 (10.251.0.4) in my-vpc, with a hosts file entry 10.10.1.33 vbr-hv-lin01 for a restore to the original VM. In my-hyperv-vpc, on vSwitch-External with access VLAN 100 and one VPC VLAN interface per MAC: node 1 POC-S2D-BM-SPIK, whose SDN switch extension needs a port profile, holds vbr-hv-lin01 (10.10.1.33, application-aware backup over SSH after linux-cloud-tools, and a deleted file restored to the VM itself), vbr-hv-win01 (10.10.1.34, application-aware backup and indexing, fixed IP, replica source) and vbr-hv-clu-lin01 and vbr-hv-smb-lin01 (10.10.1.31 and .32, DHCP netplan file added). The rebuilt POC-S2D-BM-REPL, VBR entry 10.10.1.7, holds vbr-hv-lin01-alt (10.10.1.38, full VM restore with network mapping, reachable after its own interface MAC), vbr-hv-win01_net (10.10.1.35, failover re-IP from 10.10.1.34, reachable after the MAC swap) and the virtual lab vbr-hv-lab-net with the proxy appliance at 10.10.1.36, where SureBackup heartbeat and ping passed once a VPC route sent 10.255.255.0/24 to the appliance; without that route ping failed.](../images/overview/hyper-v-guest-network.drawio.svg)

Diagram: the guest network, the hosts and the five tests. [Download the editable SVG](../images/overview/hyper-v-guest-network.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Guest network**: a network connection inside the VM's operating system that the VBR server can reach. Here each VM gets an address on VLAN 100 from DHCP.
- **VPC VLAN interface**: an IBM Cloud bare metal network interface that carries one VLAN and answers DHCP for one MAC address. Each guest VM needs its own, on the host where it runs.
- **Production checkpoint**: a Hyper-V checkpoint taken with the guest's own backup service, so files on disk are consistent. On Linux the service is `hv_vss_daemon`.
- **Re-IP rule**: a VBR replica job setting that changes a Windows replica's IP address when it fails over.
- **Masquerade network**: the address range VBR uses to reach VMs inside a SureBackup virtual lab, routed through the lab's proxy appliance.

## Pass conditions

- The VBR server reaches the test VMs over the guest network.
- A Linux VM is backed up with application-aware processing, and a deleted file is restored into it.
- A VM is restored to a second Hyper-V host with network mapping and answers on the network.
- A replica fails over with a re-IP rule and answers on its new address.
- A SureBackup job runs heartbeat and ping tests through a proxy appliance, or the page records why ping fails.

## Before you begin

- Replace these placeholders with your own values: `<replica-host-ip>` is the address of the second Hyper-V host, `<source-vm-ip>` and `<target-vm-ip>` are the fixed address of a VM and the address it takes after failover, `<appliance-ip>` is the address of the proxy appliance, `<gateway-ip>` and `<dns-ip>` are the gateway and DNS server of the VM subnet.
- The VBR server and the repository `vbr131-hv-repo` from [page 53](53-hyper-v-hosts-and-first-backup.md), and the Hyper-V node `POC-S2D-BM-SPIK` of the cluster.
- A guest network on VLAN 100 from the lab owner: one VPC VLAN interface per VM MAC address, on the host where the VM runs. On node 1 the switch's SDN extension also needs a port profile on each VM adapter; the lab owner sets it.
- The rebuilt host `POC-S2D-BM-REPL` with the Hyper-V role.
- `vbr-hv-lin01` and `vbr-hv-win01` restored to node 1 from their backups, because the rebuild removed them.

## Step 1: Connect the VMs to the guest network

Set each VM's adapter to the MAC address of its VPC VLAN interface, connect it to the external switch and tag VLAN 100:

```powershell
Set-VMNetworkAdapter -VMName vbr-hv-lin01 -StaticMacAddress 020015DF02D7
Connect-VMNetworkAdapter -VMName vbr-hv-lin01 -SwitchName vSwitch-External
Set-VMNetworkAdapterVlan -VMName vbr-hv-lin01 -Access -VlanId 100
```

The Windows VM got no DHCP answer, `169.254.92.55`, until the lab owner set the port profile; after `ipconfig /renew` it had `10.10.1.34`. The Ubuntu VMs had no network file, because the installer had seen no network, so each needed one in `/etc/netplan`:

```yaml
network:
  version: 2
  ethernets:
    all-e:
      match: {name: "e*"}
      dhcp4: true
```

It was written through the VM console from the host, one key at a time with the Hyper-V keyboard's `TypeKey` method. `TypeText` sent no characters to the Ubuntu console. After `netplan apply`, `eth0` had `10.10.1.33`, and the VBR server reached all four VMs: SSH on the Linux VMs and SMB on the Windows VM. <!-- ev: hv-net-guest -->

## Step 2: Add the rebuilt host to VBR

Re-saving the host's old VBR entry failed with `Unable to use the existing installer service nor to install a new one`, because the new installer service did not match the certificate VBR held for the old one. Adding the host again under its IP address worked:

```powershell
Add-VBRHvHost -Name <replica-host-ip> -Credentials (Get-VBRCredentials | ? Name -eq 'POC-S2D-BM\Administrator')
```

The host was added in 65 seconds, and VBR installed its components. <!-- ev: hv-net-repl -->

## Step 3: Back up a Linux VM with application-aware processing

Add the guest's account, then a job with guest processing for both VMs:

```powershell
Add-VBRCredentials -Type Linux -User veeam -Password $guestPassword -ElevateToRoot
$j = Add-VBRHvBackupJob -Name vbr-hv-net -Entity $vms -BackupRepository (Get-VBRBackupRepository -Name vbr131-hv-repo)
$o = $j.GetVssOptions(); $o.Enabled = $true; $o.GuestFSIndexingType = 'EveryFolders'
$o.WinCredsId = $winCred.Id; $o.LinCredsId = $linCred.Id
Set-VBRJobVssOptions -Job $j -Options $o
```

The Windows VM succeeded at once: `Using guest interaction proxy`, `Creating VM recovery checkpoint (mode: Veeam application-aware processing)`, `Indexing guest file system`. The Linux VM failed with `Production checkpoints cannot be created for 'vbr-hv-lin01'`. Allowing guest processing errors, and allowing a crash-consistent fallback, gave the same error. <!-- ev: hv-net-aap -->

A production checkpoint of a Linux VM needs Hyper-V's backup service in the guest. Install it and restart the guest:

```bash
sudo apt-get install -y linux-cloud-tools-$(uname -r) linux-cloud-tools-common
sudo systemctl reboot
```

After the restart `hv-vss-daemon` and `hv-kvp-daemon` were active, and the job ended with `Success`. The Linux VM's log shows the SSH connection and the application-aware checkpoint:

![Job statistics of vbr-hv-net for vbr-hv-lin01: guest interaction proxy, connecting to guest OS using SSH, VM recovery checkpoint in application-aware mode](../images/vbr-console/66-net-job-linux-ssh.png)

![Job statistics of vbr-hv-net: two VMs processed successfully in 17 minutes 52 seconds](../images/vbr-console/66-net-job-summary.png)

<!-- ev: hv-net-aap -->

## Step 4: Restore a deleted file into the Linux VM

Delete `/var/lib/vbr-marker/root.txt` in the guest. Mount the backup on the VM itself and copy the file back:

```powershell
$f = Start-VBRLinuxFileRestore -RestorePoint $rp -MountToOriginalHost -Credentials $linCred
$it = Get-VBRLinuxGuestItem -LinuxFlrObject $f -Path '/var/lib/vbr-marker/root.txt'
Start-VBRLinuxGuestItemRestore -LinuxFlrObject $f -Item $it -TargetHvVm $vm -GuestCredentials $linCred -TargetDirectory '/var/lib/vbr-marker' -Overwrite:$false
Stop-VBRLinuxFileRestore -LinuxFlrObject $f
```

VBR connects to the VM by its name, so the VBR server needs to resolve `vbr-hv-lin01`. Without a DNS record the mount failed with `No such host is known`; a hosts file entry fixed it. `-Overwrite` is mandatory: without it the cmdlet waits for input. With both in place the backup was mounted on the VM in 31 seconds, and the file came back over SSH with its original date. <!-- ev: hv-net-flr -->

![Restore session FLR vbr-hv-lin01: mounting restore point to host vbr-hv-lin01, transport mode SSH, restored file /var/lib/vbr-marker/root.txt](../images/vbr-console/66-linux-flr-original-vm.png)

### Restore a file through the console wizard

The same file-level restore ran in the console, on the backup `vbr-hv-smb` of the Linux VM `vbr-hv-smb-lin01` (backup point 4:57 AM, 2 December 2026). The wizard **Restore Guest Files** asked for the restore point and for a reason, then listed the mount server it had chosen, `10.251.0.5`, the Linux helper host. **Browse** opened the Backup Browser after about 70 seconds. <!-- ev: hv-flr-wizard -->

![File Level Restore wizard summary: VM vbr-hv-smb-lin01, original host poc-s2d-bm-spik, mount server 10.251.0.5](../images/vbr-console/66-hv-flr-wizard-summary.png)

In the Backup Browser, a search for `hostname` in `/etc` found the 13-byte file. **Copy to** needs a destination server and a folder. With the server `10.10.1.7` (the Windows replica host) and the folder `C:\Windows\Temp`, the copy stayed at `Starting...` for about 3 minutes and ended with `Failed to connect to the endpoint [10.251.0.5:2507]. A connection attempt failed because the connected party did not properly respond after a period of time`. The destination host could not reach the mount server's data port. The security group of the Linux server (`10.251.0.5`) allowed ports 22, 2500 to 3300, 6160 to 6170 and 3260 only from `10.251.0.0/26`, and the replica host `10.10.1.7` is outside that range. From `10.10.1.7`, ports 22 and 6160 on `10.251.0.5` did not answer; from the VBR server, in `10.251.0.0/26`, they did. After a rule for TCP 6160 to 6170 from `10.10.1.7` was added, port 6160 answered from `10.10.1.7`, and the rule was removed. No file was written. <!-- ev: hv-flr-wizard-windows --> <!-- ev: hv-flr-wizard-port -->

![Copy error in the Backup Browser: failed to connect to the endpoint 10.251.0.5:2507](../images/vbr-console/66-hv-flr-wizard-copy-error.png)

With the destination `10.251.0.5` (the mount server itself) and the folder `/tmp`, the copy ended in 1 second with `Restore completed`, 13 B transferred, `Success 1` and `Errors 0`. <!-- ev: hv-flr-wizard-linux -->

![Copy to the mount server: Restore completed, 13 B, Success 1, Errors 0](../images/vbr-console/66-hv-flr-wizard-copy-ok.png)

## Step 5: Restore a VM to the second host with network mapping

```powershell
$map = New-VBRHvInstantRecoveryNetworkMappingRule -SourceNetwork (Get-VBRComputerNetworkInfo -RestorePoint $rp | Select -First 1) -TargetNetwork (Get-VBRHvServerNetworkInfo -Server $repl | ? NetworkName -eq 'vSwitch-External')
Start-VBRHvRestoreVM -RestorePoint $rp -Server $repl -Path 'D:\Hyper-V\vbr-hv-lin01-alt' -VMName 'vbr-hv-lin01-alt' -PreserveMACs:$true -NICsEnabled:$true -NetworkMapping $map -PowerUp:$true
```

`-PreserveMACs` takes a Boolean value. The restore ended with `Success` in 111 seconds, and the VM started on `POC-S2D-BM-REPL` with its original MAC, switch and VLAN. It got no address: the VPC VLAN interface of that MAC stays on node 1, and an interface follows a VM only when the VM is live-migrated. With the MAC of an interface created on the second host, `02001FDF02D7`, the VM got `10.10.1.38` and answered SSH with the original hostname and files. <!-- ev: hv-net-alt -->

![Restore session parameters: host 10.10.1.7, VM name vbr-hv-lin01-alt, path D:\Hyper-V\vbr-hv-lin01-alt, preserve VM ID True](../images/vbr-console/66-restore-other-host-params.png)

## Step 6: Fail over a replica with re-IP

Create a replica job of `vbr-hv-win01` to the second host with a re-IP rule:

```powershell
$j = Add-VBRHvReplicaJob -Name vbr-hv-repl-net -Server $repl -Entity $vm -Path 'D:\Hyper-V\Replicas' -Suffix '_net'
$rule = New-VBRHvReplicaReIpRule -SourceIp '<source-vm-ip>' -SourceMask '255.255.255.0' -TargetIp '<target-vm-ip>' -TargetMask '255.255.255.0' -TargetGateway '<gateway-ip>' -DNS '<dns-ip>'
Set-VBRHvReplicaJob -Job $j -EnableReIp -ReIpRule $rule
```

With the source on DHCP, the failover logged a warning at `Applying re-IP rules` and changed nothing: re-IP rewrites fixed addresses only. With the source set to a fixed `10.10.1.34`, the next failover logged `Applied re-IP rule [10.10.1.34]: 10.10.1.34 was changed to 10.10.1.35`. <!-- ev: hv-net-reip -->

![Failover session of vbr-hv-win01: applying failover snapshot, applying re-IP rules, 10.10.1.34 was changed to 10.10.1.35](../images/vbr-console/66-failover-reip.png)

The failover also put back the source VM's MAC address on the replica. Stop the replica, set the MAC of its own interface, `020019DF02D7`, and start it. The guest kept `10.10.1.35`, and the VBR server reached it by ping and SMB. <!-- ev: hv-net-reip -->

## Step 7: Run SureBackup with a proxy appliance

```powershell
$pa = New-VBRHvVirtualLabProxyAppliance -Server $repl -Name 'vbr-hv-lab-net-proxy' -Network $net -VLANID 100 -EnableIPv4Interface -IPAddress <appliance-ip> -SubnetMask 255.255.255.0 -DefaultGateway <gateway-ip> -PreferredDNSServer <dns-ip>
Add-VBRHvSimpleVirtualLab -Name vbr-hv-lab-net -Server $repl -Path 'D:\Hyper-V\vbr-hv-lab-net' -ProxyAppliance $pa
```

Set the appliance's production adapter to the MAC of its interface, `02001BDF02D7`, then run a SureBackup job of `vbr-hv-net` with the heartbeat and ping tests. The appliance started and answered at `10.10.1.36`. Both VMs passed the heartbeat test and file validation and failed the ping test. <!-- ev: hv-net-sb -->

![SureBackup session vbr-hv-sb-net: heartbeat Success, ping Failed, validation Success for vbr-hv-win01 and vbr-hv-lin01](../images/vbr-console/66-surebackup-ping-failed.png)

VBR reaches the lab VMs through the masquerade network `10.255.255.0/24`. It adds `route.exe add 10.255.255.0 mask 255.255.255.0 10.10.1.36` on the VBR server, and Windows accepts it, but the VBR server is in another VPC: no VPC route sends `10.255.255.0/24` to the appliance. <!-- ev: hv-net-sb -->

## Step 8: Route the masquerade network to the proxy appliance

The VBR server's packets for `10.255.255.0/24` leave its VPC through the transit gateway. Three changes in the VPC of the Hyper-V hosts, `my-hyperv-vpc`, carry them to the appliance:

1. A route in the routing table for transit gateway ingress, `10.255.255.0/24` in zone `eu-de-2` with next hop `10.10.1.36`, advertised to the transit gateway.
2. Route advertisement to the transit gateway turned on for that routing table.
3. IP spoofing allowed on the appliance's VPC interface, because the appliance forwards packets for addresses that are not its own.

Check that the transit gateway learned the route. In the route report of the transit gateway, the connection `my-hyperv-vpc` lists the prefix:

```text
my-hyperv-vpc routes {'prefix': '10.255.255.0/24'}
my-hyperv-vpc bgps {'prefix': '10.255.255.0/24', 'is_used': True, 'local_preference': '190'}
```

Run the SureBackup job again. Both VMs passed the heartbeat, ping and validation tests in 767 seconds. `vbr-hv-win01` ended `Success`. `vbr-hv-lin01` ended `Warning`, because VBR could not map the VM's IPv6 link-local address into the masquerade network; its ping test on IPv4 passed. <!-- ev: hv-net-sb-route -->

![SureBackup session vbr-hv-sb-net: vbr-hv-win01 Success and vbr-hv-lin01 Warning, both with heartbeat, ping and validation Success](../images/vbr-console/66-surebackup-passed.png)

## What was found

- **Linux application-aware processing on Hyper-V needs `hv_vss_daemon` in the guest.** Without it the job fails, even with errors ignored and crash-consistent fallback allowed. Ubuntu Server does not install it by default.
- **A Linux file restore can mount the backup on the VM itself**, with no helper host, when the VBR server resolves the VM name and reaches it over SSH.
- **A full VM restore to another host keeps the MAC, switch and VLAN**, but on IBM Cloud bare metal the VM also needs a VPC VLAN interface on that host.
- **Re-IP works on a fixed address only**, and the failover restores the source MAC on the replica.
- **SureBackup ping tests need a route from the VBR server to the masquerade network through the proxy appliance.** Across VPCs, an advertised ingress route on the transit gateway and IP spoofing on the appliance's interface carried it, and ping passed.
- **A rebuilt host needs a new VBR entry**; the old entry cannot trust the new installer service.

## Limits of this test

- SureBackup script and application tests were not run.
- Secure restore with the network disabled was not run, because it needs a backup that VBR finds infected.
- Instant Recovery with network mapping was not run; the full restore in step 5 used the same mapping rule.
- Linux guest file indexing was not checked.

## Next steps

- Clean up: in `my-hyperv-vpc`, delete the masquerade route, stop advertising the ingress table to the transit gateway and turn IP spoofing off on the appliance's interface. Remove the jobs `vbr-hv-net`, `vbr-hv-repl-net` and `vbr-hv-sb-net`, the virtual lab `vbr-hv-lab-net`, the VMs `vbr-hv-lin01-alt` and `vbr-hv-win01_net` on `POC-S2D-BM-REPL`, the hosts file entry on the VBR server, and the Linux credential `veeam`.
- Back to [page 65](65-kms-key-protect.md) for IBM Key Protect as a KMS server.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
