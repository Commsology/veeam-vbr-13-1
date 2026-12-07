# Size the VSI that hosts Veeam Backup for ROVS VMs
<!-- evidence: executed where=my-rovs-cluster date=2026-11-17 -->

The Veeam backup server runs on a bx2-8x32 Windows VSI in the cluster's VPC. This page gives the reasons, Veeam's sizing rules and the measured load.

![The Veeam backup server, a bx2-8x32 Windows VSI, sits in the same VPC and zone as the ROVS workers. The workers connect to it on TCP 10006 and TCP 6162. The server keeps its disks on VPC block storage, outside the cluster storage.](../images/overview/00a-vsi-sizing-and-why-a-vsi.drawio.svg)

Diagram: the backup server VSI beside the ROVS workers in one VPC, and the ports the workers use to reach it. [Download the editable SVG](../images/overview/00a-vsi-sizing-and-why-a-vsi.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The backup server VSI, sized in the sections of this page.

## Why a VSI beside the cluster

The Veeam Backup & Replication (VBR) server runs on a virtual server instance (VSI) in the same VPC and zone as the ROVS workers. It does not run as a VM on the cluster it protects. These facts set that choice.

**The plug-in lives on the backup server.** The Veeam Plug-in for KubeVirt is installed on the same machine where VBR runs, and it uses the same ports as VBR. VBR then needs a machine of its own with a supported operating system. Veeam lists Windows Server 2022 as a supported operating system for the Windows backup server. <!-- ev: why-plugin-on-server -->

**The workers must reach the backup server.** The OpenShift worker nodes connect to the backup server on TCP 10006 and use TCP 6162 for backup and restore sessions. A VSI in the worker subnet gives these connections a private path inside the VPC. The VSI security group opens the Veeam ports to the worker subnet only, and the VSI has no floating IP. <!-- ev: why-worker-path -->

**The cluster API is restricted.** On the lab cluster the API accepts only addresses in an access zone. A workstation whose address is not in that zone cannot run the preflight check. The VSI sits in the cluster's VPC, and the management workstation reaches it over a VPN. <!-- ev: why-cbr -->

**The backup server stays outside the failure domain it protects.** A VM on ROVS keeps its disks on the cluster's storage. If the backup server ran as a VM there, a loss of that storage would take the backup server with it. A VSI keeps its disks on VPC block storage. <!-- ev: why-independence -->

**The VSI takes no worker capacity.** A VM on ROVS runs on a worker and uses its CPU and memory. A VSI uses none of the cluster's workers. <!-- ev: why-capacity -->

**The Windows image comes from the IBM Cloud catalog.** The VSI uses the public image `ibm-windows-server-2022-full-standard-amd64-42`. <!-- ev: why-image -->

## Terms used in this page

- **VSI**: virtual server instance. An IBM Cloud VPC virtual machine.
- **Instant Recovery cache**: a folder where VBR keeps data while it runs a restored VM straight from a backup.
- **Guest file system catalog**: an index of the files inside backed-up VMs. VBR uses it to find files for restore.
- **Concurrent job**: a backup or restore job that runs at the same moment as other jobs.
- **Task**: the backup or restore of one VM inside a job. VBR runs one task for each VM, up to the task limit.
- **Linux mount server**: a Linux server on which VBR mounts the disks of a restore point, for guest file restore, publishing disks and Instant Recovery. The default Linux mount server is the one VBR picks when no other is chosen.
- **Gateway server**: the server that receives backup data from the cluster and writes it to an Object Storage repository.

## Sizing rules from Veeam

Veeam publishes these requirements for a [Windows-based backup server](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_backup_server.html).

| Item | Veeam requirement | Lab VSI |
|---|---|---|
| CPU | 8 cores (vCPUs) minimum | 8 vCPUs |
| Memory | 16 GB plus 500 MB for each concurrent job | 32 GiB |
| Product disk | 5 GB for the product and 4.5 GB for .NET Framework 4.7.2 | Drive C: |
| Catalog | 10 GB per 100 VMs | Drive E:, 300 GB |
| Instant Recovery cache | At least 100 GB | Drive E:, 300 GB |

Table 1: Veeam requirements for the Windows backup server and the lab values.

Logs need at least 10 GB, and the need grows with the features in use. The network needs 1 Gbps or faster for on-site backup. <!-- ev: sizing-rules -->

## Profile and disks used in this guide

| Part | Value |
|---|---|
| Profile | `bx2-8x32`: 8 vCPUs on 4 cores, 32 GiB memory, 16 Gbps bandwidth cap |
| Image | Windows Server 2022 Standard, IBM Cloud catalog |
| Boot volume | 100 GB, drive C: |
| Data volume | 300 GB, drive E: for the installer, catalog and Instant Recovery cache |
| Network | Worker subnet, no floating IP |

Table 2: the VSI used in this guide.

The IBM `bx2-8x32` profile lists 8 vCPUs, 4 cores, 32 GiB memory and a 16 Gbps bandwidth cap. <!-- ev: profile-bx2-8x32 -->

The IBM Windows image lays out about 100 GB on drive C: whatever the size of the boot volume. A 200 GB boot volume left C: at 99 GB, and the other 100 GB could not be used. The guide therefore uses a 100 GB boot volume and a separate 300 GB data volume that becomes drive E:. <!-- ev: boot-volume-size -->

## Size for the number of VMs

The disk space that depends on the VM count is the catalog, at 10 GB per 100 VMs. Table 3 adds the 100 GB Instant Recovery cache and 10 GB of logs, and compares the sum with the 300 GB data volume.

| VMs | Catalog | With cache and logs | Fits in 300 GB |
|---|---|---|---|
| 100 | 10 GB | 120 GB | Yes |
| 500 | 50 GB | 160 GB | Yes |
| 1,000 | 100 GB | 210 GB | Yes |
| 2,000 | 200 GB | 310 GB | No |

Table 3: data volume needed, calculated from Veeam's rules.

Memory depends on the number of concurrent jobs: 16 GB plus 500 MB each. The 32 GiB profile covers 16 GB plus 32 concurrent jobs at 500 MB each. <!-- ev: sizing-calc --> The measured memory followed the number of tasks, not jobs; [Size memory by tasks](#size-memory-by-tasks) gives the figures.

A total that passes 300 GB, as for 2,000 VMs in Table 3, needs a larger data volume. More than 32 concurrent jobs need more than 32 GiB of memory under Veeam's rule.

## Size memory by tasks

Veeam's memory rule counts jobs, and the measured memory followed tasks. One job of 32 VMs peaked at 28.3 GB, where the rule of 16 GB plus 500 MB a job gives 16.5 GB. Memory for this server is therefore sized by tasks: about 14.2 GB plus 0.4 GB for each task. By that sum, with the 2.5 GB that other Veeam processes and the database grew by between idle and 32 tasks, 32 GiB runs out at about 40 tasks. Runs of more than 32 tasks were not made. <!-- ev: load-memory -->

## Size the Linux mount server and gateway

The guide uses two Linux servers of profile bx2-4x16, with 4 vCPUs and 16 GiB of memory: Ubuntu `vbr131-ga-lnx-01` as the mount server for publishing disks and guest file restore, and Rocky Linux `vbr131-ga-rky-01` as the default Linux mount server. As the gateway for backups to Object Storage, CPU is the first limit, so faster backups through a Linux gateway need more vCPUs. [Measurements: load on the Linux servers](#measurements-load-on-the-linux-servers) gives the measured load. <!-- ev: lnx-load -->

The Linux server takes each role as follows:

- **Gateway for Object Storage**: data passes from the data mover pods, which read the VM disks on the ROVS workers, to the Linux server and on to the bucket. [Choose the Object Storage endpoint and gateway server](02a-repository-sizing.md#choose-the-object-storage-endpoint-and-gateway-server) gives the speeds.
- **Mount server for published disks and guest file restore**: VBR mounts the disks of a restore point on the Linux server, and the server reads the data from the repository.
- **Mount server for Instant Recovery to vSphere of a Linux VM**: VBR uses the default Linux mount server, which serves the restore point to the ESXi host over NFS. A backup of a ROVS VM has no Instant Recovery target on ROVS; the console offers Instant Recovery to VMware vSphere.

## Measurements: load on the bx2-8x32 server during backup

Table 4 and the tables after it are the basis of the sizing rules in this page.

The bx2-8x32 server ran 32 backup tasks at once, with 12% of its memory free at the peak. A task is the backup of one VM inside a job. The number of tasks that run at once is set in two places: **Max concurrent tasks** on the cluster's server entry and **Limit maximum concurrent tasks** on the repository. Both default to 4, and in these tests both were set to the same number.

Each backup in Table 4 was a full backup of VMs that each hold 8.5 GB of random data, to the NFS repository at 10,000 IOPS. Speed is the data processed divided by the time the whole job took. A sampler on the server read Windows performance counters every 5 seconds. CPU is the use of all 8 vCPUs of the server, as an average over the job and the highest 5-second sample. Memory is the highest memory in use; with no job running, the server used 14.2 GB. <!-- ev: load-backup -->

| Run | Data | Job time | Speed | CPU average and peak; memory peak |
|---|---|---|---|---|
| 1 VM, 1 task | 8.5 GB | 1 min 48 s | 79 MB/s | 52% and 91%; 15.5 GB |
| 32 VMs, 8 tasks | 272.6 GB | 10 min 15 s | 443 MB/s | 73% and 100%; 18.9 GB |
| 32 VMs, 16 tasks | 272.6 GB | 9 min 17 s | 490 MB/s | 77% and 100%; 21.7 GB |
| 32 VMs, 32 tasks | 272.6 GB | 8 min 53 s | 512 MB/s | 83% and 100%; 27.1 GB |
| 8 jobs of 4 VMs, 32 tasks | 272.6 GB | 8 min 59 s | 506 MB/s | 83% and 100%; 27.4 GB |

Table 4: server load during full backups.

A second run of 32 tasks took 9 min 0 s and reached 28.3 GB of memory. Every task in every run ended with the result Success. An Instant Recovery started by another user stayed mounted on the server until the first run of 32 tasks ended. The second run of 32 tasks and the run of 8 jobs started after it ended, and their results match the first run of 32 tasks. <!-- ev: load-backup -->

These facts come from Table 4 and the sampler data behind it:

- **Memory grows with the number of tasks, not jobs.** Each task runs a `VeeamAgent` process on the server. At 32 tasks these processes used about 0.39 GB each. Eight jobs of 4 VMs used the same memory as one job of 32 VMs. <!-- ev: load-memory -->
- **Speed rose 15% from 8 to 32 tasks.** No run used 2 to 7 tasks. The run of 1 task is a shorter job, so start-up time is a large part of its 1 min 48 s, and its speed does not compare directly with the other rows. At 32 tasks the speed was 81% of the 635 MB/s that the NFS share at 10,000 IOPS wrote in the NFS test on [page 02a](02a-repository-sizing.md#choose-the-iops-value-for-the-share). <!-- ev: load-backup -->
- **The job statistics do not name the limit.** VBR splits a job into four stages: `Source` reads the VM disks, `Proxy` processes the data, `Network` sends it and `Target` writes it to the repository. In runs of 8 or more tasks, `Network` was 71% to 94% busy and `Target` 87% to 100%. VBR named `Source` as the primary bottleneck in every job except 5 of the 8 jobs in the run of 8 jobs, which named `Target`. With three stages that busy, the name of the primary bottleneck does not identify the limit. <!-- ev: load-backup -->
- **CPU was busy from 8 tasks.** Average CPU was 73% to 83%, and CPU reached 100% in every run of 8 tasks or more. With no job running, average CPU was 31%. <!-- ev: load-idle -->
- **The disks were not busy on average, and backup data crossed the server's network twice.** Drive C: averaged 13% busy or less in every run. Drive E:, which holds the catalog and the Instant Recovery cache, averaged under 1% busy. Data came in from the cluster and went out to the repository at about the same rate: at 32 tasks, 539 MB/s in and 497 MB/s out on average, with highest 5-second samples of 1.13 GB/s in and 0.71 GB/s out. <!-- ev: load-disk-net -->

## Measurements: load on the server during restore

Restores of whole VMs from the 32-VM backup to new VMs on the cluster loaded the server less than backups of 8 or more tasks. Restores of more than 8 VMs at once were not run. <!-- ev: load-restore -->

| Run | Data | Job time | Speed | CPU average and peak; memory peak |
|---|---|---|---|---|
| 4 VMs at once | 34.1 GB | 1 min 59 s | 286 MB/s | 49% and 94%; 15.3 GB |
| 8 VMs at once | 68.2 GB | 2 min 50 s | 401 MB/s | 62% and 97%; 16.4 GB |

Table 5: server load during restores of whole VMs.

## Measurements: load on the Linux servers

A bx2-4x16 Linux server ran each Linux role that was tested. As the gateway it averaged 77% CPU and reached 100%. As a mount server it used at most 41% CPU and 0.83 GB of memory, on tests that moved little data: a mostly empty disk, a 1.5 GB file copy and the start of an Instant Recovery. These tests do not show where a mount server runs out. <!-- ev: lnx-load -->

A sampler on each Linux server read CPU, memory and network every 5 seconds. Table 6 gives the average and the highest sample. <!-- ev: lnx-load -->

| Role and operation | CPU average and peak | Memory average and peak | Network in, average and peak |
|---|---|---|---|
| No job running (Rocky) | 1% and 10% | 1.8 GB | 0 MB/s |
| Gateway, backup of 8 VMs | 77% and 100% | 4.4 and 5.9 GB | 334 and 553 MB/s |
| Gateway, restore of 4 VMs | 51% and 96% | 2.6 and 2.8 GB | 247 and 513 MB/s |
| Published disk, copy of 1.5 GB of files (Ubuntu) | 33% and 36% | 0.8 GB | 45 and 74 MB/s |
| Instant Recovery of a Linux VM, start and boot (Rocky) | 1% and 11% | 1.8 and 1.9 GB | 0.6 and 24 MB/s |

Table 6: load on the Linux servers.

The copy of files from the published disk read 1.5 GB in 16.9 seconds, 88 MB/s. A raw read of the whole published disk reached 551 MB/s, but most of that disk was empty, so the figure does not reflect real files. The Instant Recovery took 3 min 45 s to start; a sustained read inside the recovered VM was not run. <!-- ev: lnx-load -->

## Next steps

- [Provision the VSI for Veeam Backup & Replication on ROVS](01-provision-the-vsi.md)

## Where these come from

- [Ports](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_ports.html)
- [System Requirements for the Backup Server](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_backup_server.html)
- [Balanced profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-general-purpose-vsi-profiles-gen2-x86)
