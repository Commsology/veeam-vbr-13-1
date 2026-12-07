# Replicate Hyper-V VMs to a second region with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-29 -->

VBR replicated two Hyper-V VMs from eu-de to a DR host in eu-es, failed the Windows VM over with a new eu-es address, reached it there, and failed it back.

Time: 1 hour. The first replication of two VMs across regions took 5 minutes; each failover and the failback took under 3 minutes.

![Architecture diagram: in region eu-de, the VBR server vbr131-ga-srv-01 (10.251.0.4) in my-vpc runs the job vbr-hv-repl-dr with the re-IP rules 10.10.1.34 to 10.10.50.5 and 192.168.59.* to 192.168.60.*. The transit gateway tgw-de connects both regions, and ping takes 30 ms. In my-hyperv-vpc, the cluster S2D-BM-CLUSTER runs vbr-hv-win01-fb on s2d-bm-n2 (10.10.1.34, VLAN 100) and vbr-hv-clu-lin01 on poc-s2d-bm-spik. In region eu-es, VPC my-hyperv-dr-vpc, the host POC-S2D-BM-DR01 (10.10.50.4) holds vbr-hv-win01-fb_dr, which after failover has 10.10.50.5 and the MAC 02:00:04:93:E2:50 of the VLAN interface vbr-hv-win01-dr-nic, and vbr-hv-clu-lin01_dr, failed over with no network and a re-IP warning. Green arrows, step 1: replication of 4 minutes and 2.7 minutes. Orange arrow, step 2: failover in 57 seconds with re-IP; VBR reaches 10.10.50.5 by ping and TCP 445. Blue arrow, step 3: failback in 2 minutes 10 seconds, with the address changed back to 10.10.1.34.](../images/overview/hyper-v-dr-second-region.drawio.svg)

Diagram: replication from the eu-de cluster to the eu-es DR host, failover with re-IP and failback. [Download the editable SVG](../images/overview/hyper-v-dr-second-region.drawio.svg). It opens in draw.io.

## Terms used in this page

- **DR host**: a standalone Hyper-V host in a second region that holds replicas. If the first region fails, the replicas start there.
- **Re-IP rule**: a rule in a replica job that maps a source IP address to a new one. At failover VBR writes the new address into the Windows replica before it starts; at failback it writes the old address back.
- **VPC VLAN interface**: an IBM Cloud bare metal network interface that carries one VLAN for one MAC address. A VM on the host is reachable only with that MAC. An interface cannot move between regions, so a replica in eu-es needs its own.
- **Transit gateway**: an IBM Cloud router between VPCs, here across eu-de and eu-es.

## Pass conditions

- VBR registers the eu-es host and replicates a Windows and a Linux VM from the eu-de cluster to it.
- A failover of the Windows replica applies the re-IP rule, and the VBR server reaches the replica at its eu-es address.
- A failback returns the changes to the original VM with its eu-de address, and the commit ends with `Success`.

## Before you begin

- The VBR server and the Hyper-V cluster from [page 53](53-hyper-v-hosts-and-first-backup.md), and the guest network from [page 66](66-hyper-v-guest-network.md).
- The DR host `POC-S2D-BM-DR01.poc-s2d-bm.local` (10.10.50.4) in eu-es, joined to the domain, with Hyper-V, the external switch `vSwitch-External` with VLAN 100, and storage on `D:`. Its VPC is attached to the transit gateway `tgw-de`, and its Windows firewall allows TCP 135, 445, 2500-3300, 6160-6170 and 49152-65535 from `10.0.0.0/8`.
- A VPC VLAN interface on the DR host for the Windows replica: VLAN 100, MAC `02:00:04:93:E2:50`, address `10.10.50.5`, gateway `10.10.50.1`. The lab owner creates it.
- The source `vbr-hv-win01-fb` with the fixed address `10.10.1.34`, from [page 75](75-hyper-v-permanent-failover-failback.md).

## Step 1: Register the DR host

```powershell
$c = Get-VBRCredentials | ? Name -eq 'POC-S2D-BM\Administrator'
Add-VBRHvHost -Name 'POC-S2D-BM-DR01.poc-s2d-bm.local' -Credentials $c -Description '...'
```

Before the command, the VBR server reached `10.10.50.4` on TCP 445 and 135. The host was added in 251 seconds as `Microsoft Windows Server 2025 Datacenter`. The command printed `Failed to discover available updates` and `Server has been saved with warnings, missing updates`. <!-- ev: hv-dr-host -->

## Step 2: Create the replica job with two re-IP rules

The first rule maps the Windows VM's eu-de address to its eu-es address. The second rule maps a test range, to show that a job holds more than one rule.

Replace `<source-vm-ip>` with the fixed address of the VM in the first region, `<dr-vm-ip>` and `<dr-gateway-ip>` with the address and gateway it takes in the second region, and `<dns-ip>` with a DNS server that answers in the second region.

```powershell
$r1 = New-VBRHvReplicaReIpRule -SourceIp '<source-vm-ip>' -SourceMask '255.255.255.0' -TargetIp '<dr-vm-ip>' -TargetMask '255.255.255.0' -TargetGateway '<dr-gateway-ip>' -DNS '<dns-ip>' -Description '...'
$r2 = New-VBRHvReplicaReIpRule -SourceIp '192.168.59.*' -SourceMask '255.255.255.0' -TargetIp '192.168.60.*' -TargetMask '255.255.255.0' -TargetGateway '192.168.60.1' -DNS '192.168.60.2' -Description '...'
$j = Add-VBRHvReplicaJob -Name vbr-hv-repl-dr -Entity $vms -Server $dr -Path 'D:\Hyper-V\Replicas' -Suffix '_dr' -Description '...'
Set-VBRHvReplicaJob -Job $j -EnableReIp -ReIpRule $r1,$r2
Start-VBRJob -Job $j
```

`$vms` holds `vbr-hv-win01-fb` and `vbr-hv-clu-lin01`, found under the cluster with `Find-VBRHvEntity`, and `$dr` is the host from Step 1. The job showed `UseReIP: True` and both rules. The first run ended with `Success` in 4 minutes 52 seconds (09:07:41 to 09:12:33 UTC). The Linux VM (6.5 GB used) took 2 minutes 41 seconds and the Windows VM (23.6 GB used) 4 minutes 15 seconds. The bottleneck was `Network` for both. <!-- ev: hv-dr-job -->

## Step 3: Fail over in the second region

```powershell
$r = Get-VBRReplica | ? JobName -eq 'vbr-hv-repl-dr'
$rp = Get-VBRRestorePoint -Backup $r | ? Name -eq 'vbr-hv-win01-fb' | Sort CreationTime | Select -Last 1
Start-VBRHvReplicaFailover -RestorePoint $rp -Reason '...'
```

The Windows failover ended with `Success` in 57 seconds. Its log shows `Applied re-IP rule [10.10.1.34]: 10.10.1.34 was changed to 10.10.50.5 (Microsoft Hyper-V Network Adapter)`. The Linux failover ended with `Warning` at `Applying re-IP rules`, because re-IP applies to Windows guests, and the replica started. <!-- ev: hv-dr-fo -->

![Restore session vbr-hv-win01-fb, Failover, Success: Applying re-IP rules, Applied re-IP rule 10.10.1.34 was changed to 10.10.50.5, Powering on replica VM](../images/vbr-console/76-hyper-v-dr-failover-reip.png)

![Restore session vbr-hv-clu-lin01, Failover, Warning at Applying re-IP rules, then Powering on replica VM and Failover completed successfully](../images/vbr-console/76-hyper-v-dr-failover-linux.png)

On the DR host, the Windows replica reported `10.10.50.5` but had the source's MAC address. Give it the MAC of its eu-es VLAN interface, on the DR host:

```powershell
Stop-VM -Name vbr-hv-win01-fb_dr -Force
$a = Get-VMNetworkAdapter -VMName vbr-hv-win01-fb_dr
Set-VMNetworkAdapter -VMNetworkAdapter $a -StaticMacAddress '02000493E250'
Set-VMNetworkAdapterVlan -VMNetworkAdapter $a -Access -VlanId 100
Start-VM -Name vbr-hv-win01-fb_dr
```

Eleven seconds after the start, the adapter reported `10.10.50.5` with the new MAC. <!-- ev: hv-dr-fo -->

## Step 4: Reach the replica from the VBR server

```powershell
ping.exe -n 4 <dr-vm-ip>
Test-NetConnection <dr-vm-ip> -Port 445
```

All four pings were answered in 30 ms, and TCP 445 was open. <!-- ev: hv-dr-reach -->

## Step 5: Fail back to the original VM and commit

```powershell
Start-VBRHvReplicaFailback -RestorePoint $rp -PowerOn -Reason '...'
Start-VBRHvReplicaFailback -RestorePoint $rp -Complete
```

The failback ended with `Success` in 2 minutes 9 seconds (09:20:49 to 09:22:58 UTC). It compared and synced both disks across the regions, powered the replica off, and logged `Applying re-IP rules` and `Microsoft Hyper-V Network Adapter updated: 10.10.1.34`. It then powered on `vbr-hv-win01-fb` on `s2d-bm-n2`. The commit ended with `Success` in 32 seconds and logged `No Veeam jobs need to be updated (failback to original location)`. The original VM kept its MAC and reported `10.10.1.34`. An undo of the Linux failover ended with `Success` in 22 seconds. <!-- ev: hv-dr-fb -->

![Restore session vbr-hv-win01-fb, Failback, Success: Applying re-IP rules, Microsoft Hyper-V Network Adapter updated: 10.10.1.34, Powering on replica VM vbr-hv-win01-fb on host s2d-bm-n2](../images/vbr-console/76-hyper-v-dr-failback.png)

![History, Replica: Failover of both VMs, Failback and Commit Failback of vbr-hv-win01-fb, and Undo Failover of vbr-hv-clu-lin01](../images/vbr-console/76-hyper-v-dr-history.png)

## What was found

- **Replication across regions through a transit gateway worked** with no change to the job, and the network was the bottleneck.
- **Re-IP gave the replica its eu-es address, and the replica was reachable once it had the MAC of its eu-es VLAN interface.**
- **Failback wrote the eu-de address back into the original VM.** Re-IP works in both directions.
- **A Linux VM in a job with re-IP fails over with a warning**, because re-IP applies to Windows guests only.

## Limits of this test

- The failover was unplanned while the source kept running. The eu-de region was not taken down.
- DNS records for the VM were not changed; clients that use a name still resolve the eu-de address.
- The Linux replica had no network in eu-es.
- Applications in the Windows guest were not checked after the failover.

## Next steps

- Clean up: delete the job `vbr-hv-repl-dr`, the replicas `vbr-hv-win01-fb_dr` and `vbr-hv-clu-lin01_dr` from `D:\Hyper-V\Replicas` on the DR host, the VLAN interface `vbr-hv-win01-dr-nic`, and the host from VBR.
- Back to [page 75](75-hyper-v-permanent-failover-failback.md) for failback to a new location, or to [page 52](52-copy-to-second-region.md) for backup copies to a second region.

## Where these come from

- [Creating Replication Jobs](https://helpcenter.veeam.com/docs/vbr/userguide/replica_job.html)
- [Failover and Failback for Replication](https://helpcenter.veeam.com/docs/vbr/userguide/failover_failback.html)
