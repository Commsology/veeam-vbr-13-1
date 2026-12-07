# Create the first Veeam backup job for ROVS VMs
<!-- evidence: executed where=my-rovs-cluster date=2026-11-11 -->

Create a Veeam backup job that backs up three ROVS VMs to an NFS repository, run it twice, and check the result in the console and on the cluster.

Time: 30 minutes.

![The Veeam backup server runs the job vbr-eval-nfs. The job reads the VMs vbr-linux01, vbr-multi01 and vbr-win01 in the namespace vbr-eval on the ROVS cluster and writes restore points to the repository vbr131-ga-nfs-repo.](../images/overview/08-first-backup-job.drawio.svg)

Diagram: the job, the three VMs it protects and the repository it writes to. [Download the editable SVG](../images/overview/08-first-backup-job.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The job vbr-eval-nfs, created in Steps 2 to 6 and run in Step 6.

## What you will learn

- How to create a backup job for a ROVS cluster in the Veeam console.
- How to tell a full backup from an incremental one in the job statistics.
- How to confirm on the cluster that the job ran.

## Terms used in this page

- **Backup job**: a set of Veeam settings that says what to back up, where to store it, and when to run.
- **Restore point**: one backup of a VM at one moment. A backup chain is the full backup and the incrementals that follow it.
- **Forever forward incremental**: a chain with one full backup file followed by incremental files. Veeam uses it when the job has no full backup schedule.
- **Retention policy**: how many restore points a chain keeps before Veeam removes the oldest.

## Pass conditions

- The first run ends with the status `Success` for all three VMs and processes every disk in full.
- A second run of a one-VM job, after 200 MiB of new data in the VM, ends with `Success` and transfers about 205 MB.
- `oc get pods -n vkp` shows `dm-backup-*` pods during a run, and `oc get volumesnapshot -n vbr-eval` shows `vkp-csi-snap-*` snapshots.

## Before you begin

- The three VMs from [Deploy test VMs that Veeam can back up on ROVS](07-deploying-test-vms.md), running in namespace `vbr-eval`.
- The cluster and the repository `vbr131-ga-nfs-repo` added in the Veeam console.
- The Veeam console open on the backup server.

A VM can be in one backup job at a time. If a VM is in several jobs, only the job that started first processes it. <!-- ev: one-job-per-vm -->

## Step 1: Open the New Backup Job wizard

In the Veeam console, open the **Home** view. Right-click **Jobs** and select **Backup > Virtual machine**. <!-- ev: wizard-launch -->

The screenshots on this page show the same wizard for a later job, `vbr-demo-first`, with the VM `vbr-t62rst01`. The pages and fields are the same.

![The Home view with Jobs right-clicked and the menu Backup > Virtual machine > Red Hat OpenShift Virtualization open.](../images/vbr-console/08-new-job-menu.png)

## Step 2: Name the job

Enter `vbr-eval-nfs` as the name. A job name is at most 40 characters and must be unique in the backup server. <!-- ev: job-name -->

![The Name step of the New Backup Job wizard with a job name and a description.](../images/vbr-console/08-wizard-name.png)

## Step 3: Add the VMs

At the **Virtual Machines** step, click **Add**. Select `vbr-linux01`, `vbr-multi01` and `vbr-win01` in namespace `vbr-eval`. A VM or namespace created after the last data collection does not show in the list until you click the **Refresh** icon. <!-- ev: job-vms -->

A VM that is deleted and recreated with the same name has a new identity. The job fails it with `VM identity does not match VBR inventory`. Remove the old entry from the job and add the new VM. <!-- ev: recreated-vm-identity -->

![The Add Objects window, searched for one VM name, listing the VM, its type and namespace.](../images/vbr-console/08-wizard-add-vm.png)

![The Virtual Machines step with one VM of 30.0 GB in the list.](../images/vbr-console/08-wizard-vms.png)

## Step 4: Choose the repository and retention

At the **Storage** step, select the repository `vbr131-ga-nfs-repo`. Leave the retention policy at 7 days. The policy counts days, not restore points. <!-- ev: job-storage -->

![The Storage step with the repository vbr131-ga-nfs-repo, 332 GB free of 500 GB, and a retention policy of 7 days.](../images/vbr-console/08-wizard-storage.png)

## Step 5: Leave the schedule off

At the **Schedule** step, leave **Run the job automatically** cleared. The tests start every run by hand. <!-- ev: job-schedule -->

![The Schedule step with Run the job automatically cleared.](../images/vbr-console/08-wizard-schedule.png)

## Step 6: Finish and run the job

At the **Summary** step, select **Run the job when I click Finish** and click **Finish**. The progress shows under **Jobs > Backups** in the **Home** view. <!-- ev: job-finish -->

![The Summary step with the job name, the repository, the protected VM and Run the job when I click Finish selected.](../images/vbr-console/08-wizard-summary.png)

Select the job in **Home > Jobs > Backup** to see its last session. A finished run shows `Success` for each VM, the data processed and transferred, and the steps of the session.

![The job selected in the Jobs list with Success: duration 1:42, 888 MB processed, 654.3 MB transferred, and the session steps from Job started to Job finished.](../images/vbr-console/08-job-success.png)


The job ends with `Success` for all three VMs. <!-- ev: run1-result -->

## Step 7: Change data in a VM and run a job again

Create a second Linux VM, `vbr-linux02`, from the manifest of page 07 with the name changed:

```bash
export SSH_PUBKEY=$(cat state/vbr-eval-key.pub)
envsubst '${SSH_PUBKEY}' < examples/linux-vm.yaml | sed 's/vbr-linux01/vbr-linux02/g' | oc apply -f -
```

The VM ran Fedora 45 with the guest agent connected 34 seconds later, and its marker file `/var/lib/vbr-marker/root.txt` read `vbr-marker vbr-linux02 root v1`. <!-- ev: linux02-create -->

Create a one-VM job named `vbr-eval-linux02` for `vbr-linux02` with the same steps, and run it once. Then add 200 MiB of new data and start the job again.

```bash
ssh -i state/vbr-eval-key -o IdentitiesOnly=yes \
  -o ProxyCommand="virtctl port-forward --stdio=true -n vbr-eval vmi/vbr-linux02 22" \
  veeam@vbr-linux02 'sudo dd if=/dev/urandom of=/var/lib/vbr-marker/change.bin bs=1M count=200 && sync'
```

In the console, right-click the job and select **Start**. The second run ends with `Success`. The job statistics show **Transferred** of 205.4 MB for the changed VM. <!-- ev: second-run-result -->

## Step 8: Check the result on the cluster

Open the job statistics and compare **Processed**, **Read** and **Transferred**. Then run:

```bash
oc get volumesnapshot -n vbr-eval
oc get pods -n vkp
```

During a run, one `dm-backup-*` pod per VM runs in namespace `vkp`, and one `vkp-csi-snap-*` snapshot per disk shows in `vbr-eval`. <!-- ev: cluster-check -->

## Known issues

When the first job of this page ran on the lab VMs, `vbr-linux01` and `vbr-multi01` returned `Input/output error` for about 10,900 files each under `/usr`, and their btrfs corruption counters were about 99,000. libvirt reported no block errors and Ceph was `HEALTH_OK`. The cause is not known. <!-- ev: findings-open -->

Three new VMs, `vbr-linux02`, `vbr-linux03` and `vbr-linux04`, were clean after a solo backup, after a concurrent two-VM backup and after an incremental run. <!-- ev: findings-open -->

After the two damaged VMs were rebuilt and added back to the job, the job ended with `Success` for all three VMs and both Linux guests showed no read errors and all btrfs counters at 0. <!-- ev: rebuild-three-vm-job -->

## Next steps

- [Restore an entire VM to a new name with Veeam on ROVS](09-restore-entire-vm.md)
- Remove the job with **Delete** in the console when the test run is finished. Backups stay in the repository until you delete them under **Backups > Disk**.

## Where these come from

- [Performing Backup](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_perform_backup.html)
- [Step 1. Launch New Backup Job Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_launch.html)
- [Step 2. Specify Job Name and Description](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_name.html)
- [Step 3. Configure Backup Source Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_vms.html)
- [Step 4. Configure Backup Destination Settings](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_destination.html)
- [Step 5. Define Job Schedule](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_schedule.html)
- [Step 6. Finish Working with Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_backup_job_summary.html)
