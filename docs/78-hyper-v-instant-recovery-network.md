# Run Hyper-V VMs from a VBR backup on a mapped network

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-30 -->

Instant Recovery started Windows and Linux Hyper-V VMs from backup on isolated switches, then moved the Windows VM to production while it ran.

Time: 30 minutes.

![Architecture diagram: the VBR server vbr131-ga-srv-01 in my-vpc runs Instant Recovery from the backup vbr-hv-net in the repository vbr131-hv-repo, with a network mapping from the source switch vSwitch-External to a private switch. On host poc-s2d-bm-repl in eu-de, vbr-hv-win01-ir starts with its network adapter connected to the private switch "vbr-hv-lab-net vSwitch-External", which has no uplink; the guest reports 10.10.1.34, and after migration the same VM keeps running on .vhdx disks. On host POC-S2D-BM-DR01 in eu-es, vbr-hv-lin01-ir starts connected to the private switch vbr-hv-ir-isolated, added for this test, reports heartbeat OK, and is then stopped, which removes the VM and its disks.](../images/overview/hyper-v-instant-recovery-network.drawio.svg)

Diagram: two Instant Recoveries, each mapped to a private switch. [Download the editable SVG](../images/overview/hyper-v-instant-recovery-network.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Instant Recovery**: VBR starts a VM directly from a backup file. The VM's disks are served from the backup repository, and writes go to differencing disks on the host, until the VM is migrated or stopped.
- **Network mapping**: a rule that connects a recovered VM's network adapter to a different virtual switch on the target host than the one the source VM used.
- **Private switch**: a Hyper-V virtual switch that connects only the VMs on that host to each other, with no physical uplink. A recovered VM on it cannot clash with the running source VM's address.
- **Migration to production**: VBR copies the recovered VM's disks from the backup to the host and switches the VM to them, so it no longer depends on the backup repository.

## Pass conditions

- A Windows and a Linux VM start from backup with their network adapters connected to the mapped switch.
- The Windows guest starts and reports its network settings; the Linux guest reports a heartbeat.
- The Windows VM is migrated to production; the Linux recovery is stopped and cleaned up.

## Before you begin

- The backup `vbr-hv-net` of `vbr-hv-win01` and `vbr-hv-lin01` from [page 66](66-hyper-v-guest-network.md).
- A private virtual switch on each target host. The host `poc-s2d-bm-repl` has `vbr-hv-lab-net vSwitch-External` (the name contains a space). On `POC-S2D-BM-DR01`, add one in Hyper-V PowerShell:

  ```powershell
  New-VMSwitch -Name vbr-hv-ir-isolated -SwitchType Private
  ```

- A target host with no VM that has the source VM's ID. A full restore keeps the source VM ID and removes a VM with that ID on the target host ([page 80](80-sobr-move-capacity-tier.md)). The host `poc-s2d-bm-repl` holds a copy of `vbr-hv-lin01` with its ID, so the Linux VM goes to `POC-S2D-BM-DR01`.

## Step 1: Build the network mapping

The mapping rule takes the source network from the restore point and the target network from the host. Other object types are refused.

```powershell
$rp  = Get-VBRRestorePoint -Backup (Get-VBRBackup -Name vbr-hv-net) -Name vbr-hv-win01 | sort CreationTime | select -Last 1
$h   = Get-VBRServer -Type HvServer | ? { $_.Name -ceq 'poc-s2d-bm-repl.poc-s2d-bm.local' }
$src = Get-VBRComputerNetworkInfo -RestorePoint $rp
$tgt = Get-VBRHvServerNetworkInfo -Server $h | ? { $_.NetworkName -like 'vbr-hv-lab-net*' }
$map = New-VBRHvInstantRecoveryNetworkMappingRule -SourceNetwork $src -TargetNetwork $tgt
```

`$src` is `vSwitch-External`, the switch of the source VM. Passing a host network as `-SourceNetwork` fails with `Cannot bind parameter 'SourceNetwork'`. <!-- ev: ir-net-start -->

## Step 2: Start Instant Recovery with the network adapters on

`-PowerUp` and `-NICsEnabled` take a value; written without one, the command fails with `Missing an argument for parameter 'PowerUp'`.

```powershell
Start-VBRHvInstantRecovery -RestorePoint $rp -Server $h -Path 'D:\Hyper-V\vbr-hv-win01-ir' -VMName vbr-hv-win01-ir `
  -PowerUp $true -NICsEnabled $true -NetworkMapping $map -Reason 'Instant Recovery with network mapping'
```

The Linux VM was started the same way, to `POC-S2D-BM-DR01`, path `D:\Hyper-V\vbr-hv-lin01-ir`, mapped to `vbr-hv-ir-isolated`. Each command returned within 6 seconds, and `Get-VBRInstantRecovery` then showed both recoveries `Mounted`. <!-- ev: ir-net-start -->

Both sessions are listed under **Home > Last 24 Hours > Running**.

![Running node: Instant VM Recovery sessions for vbr-hv-lin01-ir and vbr-hv-win01-ir, status Working](../images/vbr-console/78-ir-running-sessions.png)

The Windows session log shows the disks mounted from the backup, a snapshot taken for the writes, and the VM started. The **Parameters** tab shows the network state `Connected`.

![Restore session log of vbr-hv-win01-ir: restoring from vbr131-hv-repo, all VHDs mounted, snapshot created, VM started, VM published](../images/vbr-console/78-ir-windows-log.png)

![Parameters tab: restored VM name vbr-hv-win01-ir, host poc-s2d-bm-repl, network state Connected, restore point from vbr-hv-net](../images/vbr-console/78-ir-windows-parameters.png)

## Step 3: Check the guests on the hosts

```powershell
Get-VMNetworkAdapter -VMName vbr-hv-win01-ir | select SwitchName, Connected, MacAddress, IPAddresses
Get-VMIntegrationService -VMName vbr-hv-win01-ir -Name Heartbeat
```

About 3 minutes after the start:

| VM | Switch | Guest address | Heartbeat |
|---|---|---|---|
| `vbr-hv-win01-ir` | `vbr-hv-lab-net vSwitch-External` | `10.10.1.34` | `OK` |
| `vbr-hv-lin01-ir` | `vbr-hv-ir-isolated` | link-local IPv6 only | `OK` |

Table: the two recovered VMs on the mapped switches.

Hyper-V's data exchange reported `Windows Server 2025 Datacenter Evaluation` and the name `VBR-HV-WIN01` for the Windows guest, and `Ubuntu` for the Linux guest. Both recovered VMs got new VM IDs, unlike a full restore, and kept the source MAC addresses. The source `vbr-hv-win01-fb` also uses `10.10.1.34`; the private switch keeps the two apart. <!-- ev: ir-net-guest -->

## Step 4: Migrate the Windows VM, stop the Linux VM

```powershell
Start-VBRHvInstantRecoveryMigration -InstantRecovery (Get-VBRInstantRecovery | ? VMName -eq vbr-hv-win01-ir)
Stop-VBRInstantRecovery -InstantRecovery (Get-VBRInstantRecovery | ? VMName -eq vbr-hv-lin01-ir)
```

The migration finished in 6 minutes. Its session ended with `Success`: both disks `was restored successfully`, then `Restore finalized`. The VM did not restart: its uptime was 14 minutes afterwards, with the same VM ID, adapter and address, and its disks were now `vbr-hv-win01-os.vhdx` and `vbr-hv-win01-data1.vhdx` instead of differencing disks. <!-- ev: ir-net-migrate -->

Stopping the Linux recovery took 22 seconds. The log shows `VM was stopped successfully`, `VM was removed successfully` and `Preallocated disks were removed successfully`, and no VM was left on the host. <!-- ev: ir-net-migrate -->

## What was found

- **Instant Recovery connects the network adapter to the mapped switch** when `-NICsEnabled $true` and a mapping rule are passed; the Windows guest came up with its own address on an isolated switch.
- **The mapping rule needs the source network from the restore point**, not from a host.
- **Instant Recovery gives the VM a new VM ID**, so it does not remove a VM with the source ID; a full restore keeps the ID.
- **Migration to production ran with the VM running**; no restart was needed.

## Limits of this test

- Neither guest was logged on to, and neither was reached over the network, because the switches are private.
- The Linux guest had no IPv4 address on the private switch; its network configuration was not read.
- The console's Instant Recovery wizard was not used.

## Next steps

- Clean up: on `poc-s2d-bm-repl`, stop and delete `vbr-hv-win01-ir` and its folder; on `POC-S2D-BM-DR01`, remove the switch with `Remove-VMSwitch vbr-hv-ir-isolated`.
- Back to [page 54](54-hyper-v-restores.md) for the other Hyper-V restore types.

## Where these come from

- [Microsoft Hyper-V (Veeam Backup & Replication)](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hv.html)
- [Entire VM Restore](https://helpcenter.veeam.com/docs/vbr/userguide/full_recovery.html)
