# Run a Hyper-V failover plan and re-IP with VBR

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-27 -->

VBR failed over two Hyper-V replicas in order with a failover plan, ran an unplanned failover with a re-IP rule, and undid both, each in under 2 minutes.

Time: 45 minutes. The first replica run of the Windows VM takes about 4 minutes; each failover and undo takes under 2 minutes.

![Architecture diagram: the VBR server vbr131-ga-srv-01 in my-vpc holds the failover plan vbr-hv-fp (first vbr-hv-clu-lin01, then wait 60 seconds, then vbr-hv-win01) and the re-IP rule 192.168.59.* to 192.168.60.*. In my-hyperv-vpc, the Hyper-V host POC-S2D-BM-REPL runs vbr-hv-win01 with the static IP 192.168.59.10 and holds vbr-hv-clu-lin01_replica. The cluster node poc-s2d-bm-spik runs the source vbr-hv-clu-lin01 and holds vbr-hv-win01_replica on the CSV. Green arrows: the jobs vbr-hv-repl-win (3.5 minutes) and vbr-hv-repl. Orange arrow: unplanned failover of the Windows replica with re-IP in 38 seconds, undo in 25 seconds. Purple arrows: the failover plan starts the Linux replica, then the Windows replica 60 seconds later, in 101 seconds, and its undo takes 46 seconds. A red note says that VBR wrote 192.168.60.10 to the registry key of the source adapter, but the replica's adapter came up as a new device on DHCP, so the new address was not in use.](../images/overview/hyper-v-failover-plan.drawio.svg)

Diagram: the two replicas, the failover plan and the unplanned failover. [Download the editable SVG](../images/overview/hyper-v-failover-plan.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Unplanned failover**: VBR starts a replica from its latest restore point without contacting the source VM. It is for a source that has failed. Undo failover powers the replica off and returns it to its replica state.
- **Failover plan**: a list of replicas that VBR fails over together, in a set boot order, with a delay after each VM.
- **Re-IP rule**: a rule in a replica job that maps the source's IP addresses to new ones. At failover, VBR edits the IP settings stored in the Windows registry of the replica before it starts the VM.
- **Network adapter device**: Windows keeps IP settings per adapter device, under a key named by the adapter's interface GUID. A new device gets a new key and starts on DHCP.

## Pass conditions

- A replica job with a re-IP rule replicates `vbr-hv-win01`, and its failover log shows the rule applied.
- An unplanned failover starts the replica, and an undo returns it to `Off`.
- A failover plan starts both replicas in its boot order with the delay between them, and the undo powers both off.

## Before you begin

- The VBR server and the Hyper-V hosts from [page 53](53-hyper-v-hosts-and-first-backup.md), and the replica `vbr-hv-clu-lin01_replica` of the job `vbr-hv-repl` from [page 55](55-hyper-v-replication.md).
- `vbr-hv-win01` (Windows Server 2025) running on `POC-S2D-BM-REPL`, with the guest credentials. Re-IP in VBR applies to Windows guests.
- PowerShell 7 on the VBR server, with the module loaded and a connection to the server open.

## Step 1: Give the source VM a static IP

Re-IP changes a static address, so the source needs one. The test VM's adapter is not connected to a switch, so `New-NetIPAddress` refused it (`Inconsistent parameters PolicyStore PersistentStore and Dhcp Enabled`). Inside the guest, through PowerShell Direct from the host:

```powershell
netsh interface ipv4 set address name="Ethernet 2" static 192.168.59.10 255.255.255.0 192.168.59.1
Set-DnsClientServerAddress -InterfaceAlias "Ethernet 2" -ServerAddresses 192.168.59.2
Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\<adapter GUID>" EnableDHCP 0 -Type DWord
```

The adapter's registry key then held `EnableDHCP 0`, `IPAddress 192.168.59.10`, `SubnetMask 255.255.255.0`, `DefaultGateway 192.168.59.1` and `NameServer 192.168.59.2`. <!-- ev: hv-reip-src -->

## Step 2: Create the replica job with a re-IP rule

```powershell
$rule = New-VBRHvReplicaReIpRule -SourceIp '192.168.59.*' -SourceMask '255.255.255.0' -TargetIp '192.168.60.*' -TargetMask '255.255.255.0' -TargetGateway '192.168.60.1' -DNS '192.168.60.2' -Description 'Hyper-V test: 192.168.59.x to 192.168.60.x'
$vm = Find-VBRHvEntity -Server (Get-VBRServer -Name 'poc-s2d-bm-repl.poc-s2d-bm.local' -Type HvServer) -Name 'vbr-hv-win01'
$j = Add-VBRHvReplicaJob -Name vbr-hv-repl-win -Entity $vm -Server (Get-VBRServer -Name poc-s2d-bm-spik -Type HvServer) -Path 'C:\ClusterStorage\S2D-CSV\Replicas' -Suffix '_replica' -Description 'Hyper-V test: replication of vbr-hv-win01 to the cluster node poc-s2d-bm-spik with re-IP'
Set-VBRHvReplicaJob -Job $j -EnableReIp -ReIpRule $rule
Start-VBRJob -Job $j
```

`Add-VBRHvReplicaJob` has no `-EnableReIp` parameter, so the rule is added with `Set-VBRHvReplicaJob`. `Get-VBRHvReplicaReIpRule -Job $j` then returns the rule. The first run ended with `Success` in 3 minutes 34 seconds (12:44:29 to 12:48:03 UTC). The VM is 50 GB with 15.4 GB used, and the checkpoint was crash-consistent. <!-- ev: hv-reip-job -->

## Step 3: Run an unplanned failover with re-IP

```powershell
$rep = Get-VBRReplica | ? JobName -eq 'vbr-hv-repl-win'
$rp = Get-VBRRestorePoint -Backup $rep | ? Name -eq 'vbr-hv-win01' | Sort CreationTime | Select -Last 1
Start-VBRHvReplicaFailover -RestorePoint $rp -Reason 'Hyper-V test: unplanned failover of vbr-hv-win01 with re-IP'
```

The failover ended with `Success` in 38 seconds (12:49:36 to 12:50:14 UTC). Its log has `Applying re-IP rules` and `Applied re-IP rule [192.168.59.D]: 192.168.59.10 was changed to 192.168.60.10 (Microsoft Hyper-V Network Adapter)`, then `Powering on replica VM`. The source VM kept running, because an unplanned failover does not touch it. <!-- ev: hv-unplanned -->

## Step 4: Check the address inside the replica

On `poc-s2d-bm-spik`, through PowerShell Direct into `vbr-hv-win01_replica`, list the adapters and the IP settings stored in the registry. <!-- ev: hv-reip-guest -->

- The registry key of the source adapter, `{AAE92001-...}`, held `EnableDHCP 0`, `IP 192.168.60.10`, `GW 192.168.60.1` and `DNS 192.168.60.2`. VBR's re-IP had written the right values.
- The only present adapter was `Ethernet 3`, `{3D82F846-...}`, with the same MAC address `00-15-5D-01-07-02`. Its key had no static address, and it held the automatic address `169.254.16.21`.

The replica is a separate VM from the source. Windows in it saw the network adapter as a new device and gave it a new key. The new address sat on the old device's key, which no present adapter uses. In this test, re-IP did not change the address that the replica used.

## Step 5: Undo the failover

```powershell
Stop-VBRReplicaFailover -RestorePoint $rp
```

The undo ended with `Success` in 25 seconds (12:52:21 to 12:52:46 UTC), with `Powering off replica VM`, `Applying last snapshot` and `Unlocking VM files`. <!-- ev: hv-unplanned -->

## Step 6: Create and run the failover plan

```powershell
$pl = Get-VBRRestorePoint -Backup (Get-VBRReplica | ? JobName -eq 'vbr-hv-repl') | Sort CreationTime | Select -Last 1
$o1 = New-VBRFailoverPlanObject -RestorePoint $pl -BootOrder 0 -BootDelay 60
$o2 = New-VBRFailoverPlanObject -RestorePoint $rp -BootOrder 1 -BootDelay 0
$fp = Add-VBRFailoverPlan -Name vbr-hv-fp -FailoverPlanObject $o1,$o2 -Description 'Hyper-V test: failover plan, Linux VM first, Windows VM 60 s later'
Start-VBRFailoverPlan -FailoverPlan $fp -Wait
```

The plan ran from 12:53:25 to 12:55:06 UTC and ended with `Success`. Its log shows `Processing VM: vbr-hv-clu-lin01`, `Waiting 60 sec before the next VM`, `Processing VM: vbr-hv-win01` and `Failover plan executed, 2 VMs processed. Successes: 2`. The Windows VM's part repeats the re-IP line of Step 3. Four minutes later both replicas were `Running`, the Linux one 53 seconds longer than the Windows one. <!-- ev: hv-plan -->

The plan's sessions are in **History > Restore > Failover Plan**. `Get-VBRRestoreSession` does not return them.

![Failover plan vbr-hv-fp: vbr-hv-clu-lin01 processed, Waiting 60 sec before the next VM, vbr-hv-win01 processed, Success](../images/vbr-console/60-hyper-v-failover-plan.png)

![The same session, vbr-hv-win01: Applying re-IP rules, 192.168.59.10 was changed to 192.168.60.10, Powering on replica VM](../images/vbr-console/60-hyper-v-plan-reip.png)

While the plan is active, **Home > Replicas > Active** lists both replicas with the status `Failover`.

![Home, Replicas, Active: vbr-hv-clu-lin01 and vbr-hv-win01 in Failover state](../images/vbr-console/60-hyper-v-replicas-active.png)

## Step 7: Undo the failover plan

```powershell
Undo-VBRFailoverPlan -FailoverPlan $fp -Wait
```

The command returned after 47 seconds; the session ran from 13:02:57 to 13:03:43 UTC and ended with `Undo failover plan completed for 2 VMs. Successes: 2`. Both replicas were `Off`, and the plan's status went back to `Ready`. <!-- ev: hv-plan -->

![Undo Failover Plan session of vbr-hv-fp: undo failover for both VMs, Success](../images/vbr-console/60-hyper-v-undo-plan.png)

## Step 8: Use several re-IP rules

A job can hold more than one rule, for example one per source subnet. `Set-VBRHvReplicaJob -ReIpRule` adds the rules it is given to the job; it does not replace the list, and there is no cmdlet that removes a rule. Each call also copies the rules the job already holds. After one call with one rule the job held 1 rule; after a second call with a different rule it held 3, one of them twice. After repeated calls the list held 168 rules, and a call with `-EnableReIp:$false` and no rule raised it to 338. The list held only three different rules. <!-- ev: hv-reip-several -->

To clear the list, remove every rule from the job's options and save them:

```powershell
$j = Get-VBRJob -Name vbr-hv-repl-win
$opt = $j.GetOptions()
foreach ($r in @($opt.ReIPRulesOptions.AllRules)) { [void]$opt.ReIPRulesOptions.Remove($r) }
Set-VBRJobOptions -Job $j -Options $opt
```

The job then held 0 rules. With the list holding a rule for `10.99.0.*` first and a rule for `192.168.59.*` second, an unplanned failover of `vbr-hv-win01` ended with `Success` in 33 seconds (19:49:00 to 19:49:33 UTC). Its log has one line, `Applied re-IP rule [192.168.59.D]: 192.168.59.10 was changed to 192.168.60.10`, for the rule whose source subnet matches the VM. The rule for `10.99.0.*` left no line. The undo ended with `Success` in 24 seconds. <!-- ev: hv-reip-several -->

Two rules that match the same address were added with two separate `Set-VBRHvReplicaJob` calls, `192.168.59.*` to `192.168.61.*` first and `192.168.59.*` to `192.168.60.*` second. The job then listed three rules, the first one twice. An unplanned failover ended with `Success` in 34 seconds. Its log has one re-IP line, `Applied re-IP rule [192.168.59.D]: 192.168.59.10 was changed to 192.168.61.10`, so the first matching rule was applied and the second was not. A call that was given both rules in one array kept only the first. <!-- ev: hv-reip-overlap -->

`New-VBRHvReplicaReIpRule` refused an IPv6 source address and mask with `fd00:59::* is not a well-formatted IPv4 mask or address`, so a re-IP rule is IPv4 only. <!-- ev: hv-reip-ipv6 -->

## What was found

- **A failover plan starts Hyper-V replicas on two hosts in boot order, with the set delay, and its undo returns both.**
- **An unplanned failover of a Hyper-V replica took 38 seconds, and its undo 25 seconds.**
- **Test mode of a Hyper-V failover plan did not start.** `Start-VBRFailoverPlan -Test -Wait` on a plan with one Hyper-V replica, `vbr-hv-win01_replica`, had not returned after 60 minutes. VBR created no session for the plan in that time, and the replica stayed `Off`. The plan was then removed. The cmdlet help links the test-mode option `-KeepAliveDuration` to CDP failover plans only. <!-- ev: hv-plan-test -->
- **`Set-VBRHvReplicaJob -ReIpRule` adds rules and repeats the rules already in the job.** The list grew with each call, and only the job's options can remove a rule. With several rules, the failover log named only the rule that matched the VM.
- **Re-IP wrote the new address, but the replica did not use it.** VBR changed the IP settings of the source adapter's registry key. Windows in the replica saw the adapter as a new device on DHCP, so the replica had no static address. The log line `Applied re-IP rule` does not show which address the replica uses; only a check inside the guest does.

## Limits of this test

- The VMs have no connected network, so no connection to the new address was tested. Whether Windows keeps the same adapter device when the replica's adapter is connected to a switch was not tested.
- IPv6 rules were not tested, and the rule order was tested with one matching rule, not with two rules that both match one address.
- A permanent failover, a failback from these replicas, and a failover plan with pre- or post-failover scripts were not run.
- Test mode was tried once, on a one-VM plan; a plan with several VMs in test mode was not tried.

## Next steps

- Clean up: delete the failover plan `vbr-hv-fp`, the job `vbr-hv-repl-win` and its replica `vbr-hv-win01_replica` from disk, and set the guest adapter of `vbr-hv-win01` back to DHCP.
- Back to [page 59](59-hyper-v-copy-malware.md) for backup copy and malware scans.

## Where these come from

- [Failover Plans](https://helpcenter.veeam.com/docs/vbr/userguide/failover_plan.html)
- [Creating Failover Plans](https://helpcenter.veeam.com/docs/vbr/userguide/creating_failover_plans.html)
- [Running Failover Plans](https://helpcenter.veeam.com/docs/vbr/userguide/running_failover_plans.html)
