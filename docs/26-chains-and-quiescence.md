# Check Veeam backup chains and guest freeze on ROVS VMs

<!-- evidence: executed where=my-rovs-cluster date=2026-11-12 -->

Run a Veeam job with a periodic Active Full and a forever forward incremental job for ROVS VMs, read the chain files, then check the guest freeze.

Time: 2 hours, most of it waiting for jobs.

![On the Veeam server, the job vbr-t-fwd backs up vbr-rlin02-s with a forward incremental chain, vbr-t-ffi backs up vbr-rlin02-r with a forever forward incremental chain, and vbr-t-quiesce backs up vbr-rlin01 with guest quiescence. All write to vbr131-ga-nfs-repo.](../images/overview/26-chains-and-quiescence.drawio.svg)

Diagram: the three jobs, the VM each one protects and the shared repository. [Download the editable SVG](../images/overview/26-chains-and-quiescence.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. Forward incremental job with periodic Active Full, created in Step 1.
2. Forever forward incremental job, created in Step 5.
3. Job with guest quiescence on, created in Step 7.

## What you will learn

- Which files and restore points a forward incremental chain and a forever forward incremental chain hold after three sessions.
- What an Active Full adds to a chain.
- What the QEMU guest agent logs during a backup with guest quiescence on.
- What the job reports when the freeze fails or the agent does not run.

## Terms used in this page

- **VBK**: a full backup file.
- **VIB**: an incremental backup file. It holds the blocks that changed since the previous restore point.
- **Forward incremental**: a chain with several VBK files, each followed by VIB files.
- **Forever forward incremental**: a chain with one VBK file and VIB files after it.
- **Active Full**: a full backup that reads all data from the VM and starts a new chain.
- **Quiescence**: a short pause of file system writes in the VM while the snapshot is taken. Veeam calls the check box **Guest Tools quiescence**.
- **QEMU guest agent**: a service inside the VM that the cluster calls to freeze and thaw the file systems.
- **Crash-consistent**: a restore point that holds the disk as it would be after a power cut.

## Pass conditions

- The forward incremental job ends three sessions with `Success`, and its chain holds one `.vbk` file and two `.vib` files.
- An Active Full adds a second `.vbk` file and keeps the first chain.
- The forever forward incremental job ends three sessions with `Success`, and its chain holds one `.vbk` file and two `.vib` files.
- With the agent running on a single-disk VM, the guest log shows one freeze and one thaw and the job ends with `Success`.
- The result with the agent stopped, and with a freeze that the guest refuses, is read from the session.

## Before you begin

- The cluster, the repository `vbr131-ga-nfs-repo` and the console from [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md).
- Three running Linux VMs with the QEMU guest agent: `vbr-rlin02-s` and `vbr-rlin01` in namespace `vbr-rtest`, and `vbr-rlin02-r` in the same namespace. `oc get vmi -n vbr-rtest` shows `AgentConnected` in the conditions of each. `vbr-rlin01` has a second, hot-plugged disk from [Check how Veeam backs up ROVS VMs that change during a run](23-vms-that-change-during-backup.md).
- `oc` and `virtctl` logged in to the cluster, and the key `state/vbr-eval-key`.

## Step 1: Create a job with a periodic Active Full

Create the job `vbr-t-fwd` for `vbr-rlin02-s` as in [Manage Veeam backup jobs and backups for ROVS VMs](25-job-management.md). On the **Storage** step click **Advanced job settings**. On the **Backup** tab the wizard offers **Create synthetic full backups periodically on** with `Saturday` selected, and **Create active full backups periodically on** with the box cleared. Clear the synthetic box, select the active full box and click **Configure**. Select **Weekly**, click **Days**, select `Thursday`, clear `Saturday` and click **OK** three times. Finish the wizard without a schedule. <!-- ev: c01-advanced -->

![The Backup tab with synthetic full cleared and active full on Thursday](../images/vbr-console/34-fwd-advanced.png)

## Step 2: Run the job three times

Select `vbr-t-fwd` and click **Start**. When the session ends, start it again, and then a third time. The runs happened on a Thursday. All three ended with `Success`. The first run took 3 minutes 22 seconds and transferred 653.4 MB. The third run took 1 minute 36 seconds and transferred 29.1 KB. <!-- ev: c02-runs -->

![The statistics of the third run of the forward incremental job](../images/vbr-console/34-fwd-run3.png)

Veeam states that a scheduled Active Full runs only when the job has a schedule: [Active Full Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_active_full_backup.html) reads "If the backup job is not scheduled to run automatically or is disabled, Veeam Backup & Replication will not perform active full backup." The job had no schedule, and runs 2 and 3 did not create a full backup.

## Step 3: Run an Active Full

Select `vbr-t-fwd` and click **Active Full**. Click **Yes** on the prompt `Run Active Full backup for the selected job now?`. The session ended with `Success` after 3 minutes 12 seconds and transferred 653.4 MB, the same size as the first full backup. <!-- ev: c03-active-full -->

![The prompt that asks to run an Active Full](../images/vbr-console/34-active-full-confirm.png)

![The statistics of the Active Full session](../images/vbr-console/34-fwd-active-full-run.png)

## Step 4: Read the chain files of the forward incremental job

In **Home > Backups > Disk**, press **F5**, select `vbr-t-fwd` and click **Properties**. The file list shows four files and `Restore points: 4`: <!-- ev: c04-fwd-files -->

| File (time in UTC in the file name) | Type | Backup size |
|---|---|---|
| `vbr-rlin02-s Backup_2026-11-12T220031.vbk` | full, first session | 635 MB |
| `vbr-rlin02-s Backup_2026-11-12T220520.vib` | incremental, second session | 1.55 MB |
| `vbr-rlin02-s Backup_2026-11-12T220832.vib` | incremental, third session | 1.55 MB |
| `vbr-rlin02-s Backup_2026-11-12T222338.vbk` | full, Active Full | 635 MB |

Table: Files of the backup `vbr-t-fwd`

![The files of the backup vbr-t-fwd](../images/vbr-console/34-fwd-files.png)

The first `.vbk` and its two `.vib` files stayed on the repository after the Active Full. Veeam states the same: "The old full backup file from the old backup chain remains on disk until it is automatically deleted according to the retention policy" ([Active Full Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_active_full_backup.html)).

## Step 5: Create and run a forever forward incremental job

Create the job `vbr-t-ffi` for `vbr-rlin02-r`. In **Advanced job settings** clear the synthetic full box on the **Backup** tab and leave the active full box cleared. Leave **Retention policy** at `7` days and finish the wizard without a schedule. Start the job three times. All three sessions ended with `Success`. <!-- ev: c05-ffi-runs -->

![The Backup tab with both periodic full backups cleared](../images/vbr-console/34-ffi-advanced.png)

![The statistics of the third run of the forever forward incremental job](../images/vbr-console/34-ffi-run3.png)

Veeam describes this setup as a job with no full backup schedule: [Forever Forward Incremental Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_forever_forward_backup.html).

## Step 6: Read the chain files of the forever forward incremental job

Select `vbr-t-ffi` under **Backups > Disk** and click **Properties**. The list shows `Restore points: 3` and these files: <!-- ev: c06-ffi-files -->

| File (time in UTC in the file name) | Type | Backup size |
|---|---|---|
| `vbr-rlin02-r Backup_2026-11-12T221133.vbk` | full, first session | 635 MB |
| `vbr-rlin02-r Backup_2026-11-12T221615.vib` | incremental, second session | 1.55 MB |
| `vbr-rlin02-r Backup_2026-11-12T221925.vib` | incremental, third session | 1.55 MB |

Table: Files of the backup `vbr-t-ffi`

![The files of the backup vbr-t-ffi](../images/vbr-console/34-ffi-files.png)

The chain holds one full file and no second full file. Veeam states that this method stores one full backup file and removes incremental files once the retention period is exceeded ([Backup Methods](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_methods.html)). The 7-day retention was not exceeded in this run, so no file was removed.

## Step 7: Turn on guest quiescence

Create the job `vbr-t-quiesce2` for the single-disk VM `vbr-rlin02-s`. In **Advanced job settings** open the **Red Hat OpenShift Virtualization** tab and select **Enable Red Hat OpenShift Virtualization Guest Tools quiescence**. The tab text reads `VM Freeze will only happen for virtual machines where QEMU Guest Agent is enabled.` Click **OK** and finish the wizard. <!-- ev: q01-enable -->

![The Red Hat OpenShift Virtualization tab with quiescence on](../images/vbr-console/34-quiesce-enabled.png)

Veeam states that the agent must be installed by hand before the job starts: [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html). The KubeVirt guide states that a snapshot of a running VM freezes the file systems before the snapshot and thaws them after it when the agent exists, and takes a best-effort snapshot when it does not: [Snapshot and restore API](https://kubevirt.io/user-guide/storage/snapshot_restore_api/).

## Step 8: Read the freeze with the agent running

Start the job. Then read the guest log and the VKP log:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rlin02-s 22" \
  veeam@vbr-rlin02-s 'sudo journalctl --since "22:44:00" --no-pager -o short-precise | grep -iE "fsfreeze|fsthaw"'
oc -n vkp logs deploy/vkp --since=15m | grep -E "VM has been (frozen|unfrozen)"
```

Replace the time with the start time of your run. The guest log shows `guest-fsfreeze called` at 22:45:31.566 and `guest-fsthaw called` at 22:45:33.590, a freeze of 2.0 seconds. The VKP log shows `VM has been frozen` and `VM has been unfrozen` for `vbr-rlin02-s` at the same two moments. The job ended with `Success`. <!-- ev: q02-agent -->

![The session of the job with the agent running](../images/vbr-console/34-quiesce-success.png)

## Step 9: Read the freeze with a refused freeze and with the agent stopped

Create the job `vbr-t-quiesce` for `vbr-rlin01`, which has a root disk and a hot-plugged XFS disk mounted on `/hot1`, with quiescence on, and start it. The guest log shows three pairs of `guest-fsfreeze called` and `guest-fsthaw called` within 0.5 seconds at 22:35:17, each with an SELinux denial for `qemu-ga` on the disk `sda`. The VKP log shows `Best-effort VM freeze failed, continuing without freeze` with the cause `guest-fsfreeze-freeze: failed to open /hot1: Permission denied`. The session ended with `Warning`, and its action list reads `Best-effort VM freeze failed: single disk VMs will be crash-consistent, multi-disk VMs may be inco...`. Both disks were backed up. <!-- ev: q03-refused -->

![The warning of the job on the VM with two disks](../images/vbr-console/34-quiesce-warning-multidisk.png)

Stop the agent in `vbr-rlin02-s` and start the job `vbr-t-quiesce2` again:

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-rtest vmi/vbr-rlin02-s 22" \
  veeam@vbr-rlin02-s 'sudo systemctl stop qemu-guest-agent'
oc -n vbr-rtest get vmi vbr-rlin02-s -o jsonpath='{range .status.conditions[*]}{.type}={.status} {end}{"\n"}'
```

The conditions list no `AgentConnected` after 15 seconds. The session ended with `Warning` with the message `Best-effort VM freeze failed: single disk VMs will be crash-consistent...`, and the VKP log reads `Best-effort VM freeze failed, continuing without freeze` with the cause `guest agent is not running on VMI vbr-rlin02-s`. The backup completed: an incremental restore point of 8.8 MB transferred. <!-- ev: q04-no-agent -->

![The warning of the job with the agent stopped](../images/vbr-console/34-quiesce-no-agent-warning.png)

Start the agent again with `sudo systemctl start qemu-guest-agent`. The `AgentConnected` condition returned within 10 seconds.

## Next steps

- Continue with [Find Veeam notification and job option settings for ROVS](27-notifications.md).
- Delete the jobs `vbr-t-fwd`, `vbr-t-ffi`, `vbr-t-quiesce` and `vbr-t-quiesce2` in the console, then their backups under **Backups > Disk (Orphaned)** with **Remove from > Disk**.

## Where these come from

- [Backup Methods](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_methods.html)
- [Active Full Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_active_full_backup.html)
- [Forever Forward Incremental Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_forever_forward_backup.html)
- [Configuring Advanced Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_advanced.html)
- [KubeVirt snapshot and restore API](https://kubevirt.io/user-guide/storage/snapshot_restore_api/)
