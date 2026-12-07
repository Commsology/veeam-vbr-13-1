# Size Veeam repositories for ROVS backups on IBM Cloud
<!-- evidence: executed where=my-rovs-cluster date=2026-11-17 -->

Choose the repository type, the file share IOPS value, the Object Storage endpoint and the repository size from the speeds and sizes measured on a ROVS lab.

This page holds the measurements behind the choices in [Provision NFS and object storage for Veeam backups on ROVS](02-provision-nfs-and-cos.md). The build steps are on that page.

![Sixteen test VMs on the ROVS cluster are read by data mover pods. The pods write to a File Storage for VPC share whose IOPS value was measured, and to an Object Storage bucket whose endpoint and object lock were measured.](../images/overview/02a-repository-sizing.drawio.svg)

Diagram: the VMs, the data mover pods and the two repository types whose speed and size the page measures. [Download the editable SVG](../images/overview/02a-repository-sizing.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The share, whose IOPS value sets the job speed (Tables 1 and 2).
2. The bucket, whose endpoint and object lock set the speed and the size (later sections).

## Terms used in this page

- **Repository**: the storage where Veeam keeps backups.
- **IOPS**: input and output operations per second. The File Storage for VPC `dp2` profile sets the speed of a share from this value.
- **dp2**: the File Storage for VPC profile that lets you set the IOPS value of a share within a range that depends on its size.
- **sdp**: the second-generation Block Storage for VPC profile, with IOPS and throughput set for each volume.
- **Data mover pod**: a pod that Veeam runs on the cluster for each task. Here one task is one VM that a job processes.
- **Gateway server**: the Veeam component that moves backup data between the data mover pods and a repository such as an Object Storage bucket.
- **Object lock**: an S3 setting that stops anyone from deleting or changing an object version until its retention date passes.
- **Block Generation**: extra days that Veeam adds to the lock of each object written to IBM Cloud Object Storage.
- **Bottleneck**: the stage of a Veeam job that limits its speed: Source, Proxy, Network or Target.

## Choose the IOPS value for the share

With 16 VMs backed up at the same time, a higher IOPS value made a full backup faster at every value from 1,000 to 10,000 IOPS. Up to 4,000 IOPS each extra 1,000 IOPS added the same speed; above 4,000 IOPS each step added less. A 500 GB `dp2` share accepts at most 10,000 IOPS, and an update to 12,000 IOPS failed with `shares_profile_capacity_iops_invalid`. The limit depends on the size of the share; [File Storage for VPC profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-profiles) gives the range for each size. <!-- ev: nfs-iops-veeam-sweep -->

The test job backed up 16 VMs. Each VM had a small system disk and an 8 GiB disk filled with random data, which does not compress. Veeam reported 136.3 GB read and 128.8 GB transferred in each run, so the job wrote about 95% of the bytes that it read. The job was a full backup at each value. Two settings were set to 16: **Max concurrent tasks** on the ROVS cluster entry in the Veeam console, and **Limit maximum concurrent tasks** on the repository. 16 data mover pods therefore ran at the same time. [Measure Veeam backup and restore of 100 ROVS VMs](37-scale-tests.md) shows where the two settings are. <!-- ev: nfs-iops-veeam-sweep -->

The NFS column in Table 1 is the write speed of one Linux server that wrote 1 MiB blocks to the same share with `fio`. The Linux NFS client mounted the share with a request size of 64 KB, so it sent each 1 MiB write as 16 requests of 64 KB. The write speed was the IOPS value multiplied by 64 KB. <!-- ev: nfs-iops-fio-sweep -->

Table 1. Full backup of 16 VMs (136.3 GB read) at each IOPS value of the share

| Share IOPS | NFS write speed (fio) | Veeam processing rate | Job duration | 136.3 GB divided by duration |
|---|---|---|---|---|
| 1,000 | 64 MB/s | 64 MB/s | 39 min 37 s | 57 MB/s |
| 2,000 | not measured | 126 MB/s | 19 min 8 s | 119 MB/s |
| 3,000 | 189 MB/s | 190 MB/s | 13 min 2 s | 174 MB/s |
| 4,000 | not measured | 251 MB/s | 10 min 11 s | 223 MB/s |
| 6,000 | 381 MB/s | 352 MB/s | 7 min 21 s | 309 MB/s |
| 8,000 | 508 MB/s | 447 MB/s | 5 min 56 s | 383 MB/s |
| 10,000 | 635 MB/s | 519 MB/s | 5 min 17 s | 430 MB/s |

The processing rate is the figure that Veeam shows in the job statistics. It is higher than the data size divided by the job duration, so plan a backup window from the last column. Values between the rows were not measured. Every run ended with `Success`. <!-- ev: nfs-iops-veeam-sweep -->

Up to 3,000 IOPS the processing rate equalled the NFS write speed, so the share set the speed of the job. At 6,000 IOPS the rate was 92% of the NFS speed and at 10,000 IOPS it was 82%, so above 4,000 IOPS another part of the path also slowed the job. The job statistics do not show which part. Veeam splits a job into four stages: Source reads the disk, Proxy processes the data, Network sends it and Target writes it ([Analyzing Performance Bottlenecks](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_job_bottlenecks.html)). In every run the console named `Source` as the primary bottleneck, and the load line showed `Source`, `Network` and `Target` each between 93% and 99% busy. With three stages that busy, the name of the primary bottleneck does not identify the limit. <!-- ev: nfs-iops-veeam-sweep -->

To choose a value for backups, take the amount of data that a full backup reads from the VMs and divide it by the time allowed for the backup. Allow about 57 MB/s of job time for each 1,000 IOPS up to 4,000 IOPS, from the last column of Table 1. For example, 1 TB in a 4-hour window needs about 70 MB/s, which is about 1,300 IOPS. Data that compresses writes fewer bytes to the share than the job reads, so a job of such data finishes sooner than this estimate. A job with few VMs can be limited by reading the source instead: the one-VM job `vbr-eval-linux02` in [Step 2 of page 02](02-provision-nfs-and-cos.md#step-2-check-the-file-share) took the same time at 100 and at 3,000 IOPS. <!-- ev: nfs-iops-veeam-sweep -->

## Check restore speed at each IOPS value

A restore reads the backup files from the share. Four of the VMs, 36 GiB in all, were restored to new VMs in the same namespace from the backup taken at 10,000 IOPS. The IOPS value of the share was changed before each restore, and each value was restored once. <!-- ev: nfs-iops-veeam-restore -->

Table 2. Restore of 4 VMs (36 GiB) at each IOPS value of the share

| Share IOPS | Restore duration, all 4 VMs |
|---|---|
| 1,000 | 10 min 19 s |
| 3,000 | 4 min 3 s |
| 6,000 | 2 min 41 s |
| 10,000 | 3 min 38 s |

During the restore at 1,000 IOPS, two restores of other jobs ran on the same backup server, so that time is longer than this restore alone would take. The restore at 10,000 IOPS was not faster than the restore at 6,000 IOPS: three of its VMs finished in about 1 minute 50 seconds and the fourth VM set the total time. With one run for each value, these restores give no rule for sizing. <!-- ev: nfs-iops-veeam-restore -->

## Size the repository

A full backup stores the data that is written inside a VM's disks, after compression. Space that was never written, or that holds zeros, costs almost nothing. Veeam read 558 MB from a VM with 51 GiB of disks of which only the 1 GiB system disk held data, and stored a full backup of 22 MB. <!-- ev: cap-nfs -->

An incremental backup stores the data that changed since the last run. One GiB of new random data, which does not compress, added between 1,078 and 1,101 MB to the next incremental backup of the Windows VM and of the disk of random data. One GiB is 1,074 MB. One GiB of zeros added nothing. A run with no change in the guest stored about 2 MB for each Linux VM and 19 MB for the Windows VM. <!-- ev: cap-nfs -->

Table 3. Space used on the file share repository by one VM of each type

| VM | Disks and data in the guest | Full backup | Incremental, no change | Incremental after the change |
|---|---|---|---|---|
| Linux (`vbr-linux01`) | 30 GiB disk, 749 MB used | 668 MB | 2.2 MB | 1,129 MB after 1 GiB of random data and 1 GiB of text |
| Windows (`vbr-win01`) | 20 GiB disk, 11.6 GB used | 6,286 MB | 18.9 MB | 1,101 MB after a 1 GiB file of random data |
| Data disk of random data (`iops-01`) | 1 GiB system disk and 8 GiB of random data | 8,683 MB | 1.6 MB | 1,084 MB after 1 GiB of the data disk was overwritten |
| Mostly empty disk (`cap-empty01`) | 1 GiB system disk and a 50 GiB disk never written | 22 MB | 1.6 MB | 1.6 MB after 1 GiB of zeros |

The full backup divided by the data that Veeam read was 0.58 for the Windows VM, 0.71 for the Linux VM and 0.95 for the disk of random data. The Linux guest uses the btrfs file system with zstd compression, so it compresses files as it writes them. Its 1 GiB text file was already small on disk, and the incremental backup after the change is mostly the 1 GiB random file. Veeam does not show its own compression ratio for these backups. <!-- ev: cap-nfs -->

Use these figures to size the repository:

1. For each VM, take the used space inside the guest and multiply it by 0.6 for Windows system data, by 0.9 for Linux system data and by 1.0 for data that is already compressed or encrypted. The sum is the space for the full backups. These factors come from the full backup divided by the used space of the three VMs in Table 3: 0.54 for Windows, 0.89 for Linux and 0.90 for the disk of random data.
2. Estimate the data that changes each day and add it once for each restore point that the job keeps. Count changed data at its full size, because new data that does not compress was stored at its full size. A job with no full backup schedule keeps one full backup and incremental backups, as described in [Create the first Veeam backup job for ROVS VMs](08-first-backup-job.md). Each extra full backup, as in [Create full backups on demand with Veeam on ROVS](11-full-backups.md), adds the size of a full backup again.
3. After the first run of a job, replace the factors with your own: the job statistics show the data read, and the repository shows the size of each full backup.

For example, 50 VMs with 40 GB of used space each on Linux, 2% daily change and 7 restore points need about 50 x 40 x 0.9 = 1,800 GB for the full backups and 50 x 0.8 x 7 = 280 GB for the incremental backups, about 2.1 TB in all.

For an Object Storage repository with object lock, step 2 counts the days that the objects stay locked, not the restore points of the job. [Size an Object Storage repository](#size-an-object-storage-repository) gives the lock period. <!-- ev: cap-rule -->

## Size an Object Storage repository

The same four VMs were backed up to the Object Storage repository `vbr131-ga-cos-ibm-immutable`. The incremental backups stored the same amounts as on the file share. The bucket grew by 17.27 GB for the full backup, 7.7 MB for the run with no change and 3.30 GB for the run after the change. The runs transferred 17.27 GB, 8.2 MB and 3.30 GB. <!-- ev: cap-cos -->

Table 4. Bytes that each run stored on the Object Storage repository, by VM

| VM | Full backup | Incremental, no change | Incremental after the change |
|---|---|---|---|
| Linux (`vbr-linux01`) | 1,804 MB | 0.07 MB | 1,129 MB |
| Windows (`vbr-win01`) | 6,798 MB | 7.8 MB | 1,097 MB |
| Data disk of random data (`iops-01`) | 8,644 MB | 0.28 MB | 1,078 MB |
| Mostly empty disk (`cap-empty01`) | 20 MB | 0.06 MB | 0.09 MB |

The full backups are not comparable with Table 3: they ran after the first change, when the Linux VM held 2 GiB more data and the Windows VM 1 GiB more. The second change wrote the same kinds of data again: 1 GiB of random data in each of the first three VMs and 1 GiB of zeros in the mostly empty disk. <!-- ev: cap-cos -->

The bucket keeps backups longer than the job does. Every object of these backups was locked in compliance mode until 60 days after it was written, while the job keeps 7 days of restore points. Nobody can delete a locked object before that date, so plan the bucket for every full and incremental backup written in the last 60 days. In step 2 of the sizing steps, add the daily change for 60 days instead of 7. <!-- ev: cap-cos-lock -->

The 60 days are the minimum immutability period of the repository, 30 days, plus 30 days of Block Generation, which Veeam adds for IBM Cloud Object Storage. Veeam documents that the lock lasts the job retention plus the Block Generation period, or the minimum immutability period plus the Block Generation period when the minimum is longer than the job retention ([How Immutability Works](https://helpcenter.veeam.com/docs/vbr/userguide/hiw_immutability_os.html)). With a job retention of 7 days the minimum applies. A job that keeps 45 days of restore points would lock its objects for 45 + 30 = 75 days. [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md) shows the repository setting and the lock date in the bucket. <!-- ev: cos-lock-why -->

## Choose the Object Storage endpoint and gateway server

A gateway server is the machine that receives backup data from the data mover pods and writes it to Object Storage. With the Veeam backup server as the gateway, backups to the direct endpoint ran at 349 MB/s, and to the public endpoint at 285 MB/s. With a bx2-4x16 Rocky Linux server as the gateway on the public endpoint, backups ran at 343 MB/s. Each backup was run once. <!-- ev: cos-speed -->

IBM Cloud Object Storage in eu-de offers three endpoints. Each was tested from the Veeam backup server and the two Linux servers in the worker subnet:

- **Direct**, `s3.direct.eu-de.cloud-object-storage.appdomain.cloud`: a private-network endpoint that resolved to 10.250.0.7, a virtual private endpoint in the worker subnet. The Veeam backup server connected on port 443. Neither Linux server could connect, so in this lab a Linux server could not be the gateway for this endpoint. The cause was not found. <!-- ev: cos-endpoints -->
- **Private**, `s3.private.eu-de.cloud-object-storage.appdomain.cloud`: resolved to an address in 10.1.129.0/24, which this VPC does not route to. No server connected on port 443, and Veeam returned `Failed to retrieve certificate`. <!-- ev: cos-endpoints -->
- **Public**, `s3.eu-de.cloud-object-storage.appdomain.cloud`: all three servers connected, through the public gateway of the worker subnet. <!-- ev: cos-endpoints -->

Each backup in Table 5 was a full backup of 8 VMs, 68.16 GB of random data, with 8 tasks at once. A task is the backup or restore of one VM. Each restore was 4 of those VMs, 34.1 GB, restored as whole VMs to new names. Speed is the data divided by the time of the whole job. <!-- ev: cos-speed -->

Table 5. Backup and restore speed to Object Storage by endpoint and gateway server

| Endpoint | Gateway server | Backup time and speed | Restore time and speed |
|---|---|---|---|
| Direct | Veeam server | 3 min 15 s, 349 MB/s | 2 min 20 s, 243 MB/s |
| Public | Veeam server | 3 min 59.6 s, 285 MB/s | 2 min 9 s, 264 MB/s |
| Public | Rocky Linux server, bx2-4x16 | 3 min 19 s, 343 MB/s | 2 min 11 s, 260 MB/s |

A backup of 16 VMs at 16 tasks to the direct endpoint ran at 347 MB/s, no faster than 8 tasks. During backups with the Veeam backup server as the gateway, its CPU averaged 82% to 86% and reached 100%; during restores it averaged 75% to 79%. With the Linux server as the gateway, the backup data did not pass through the Veeam backup server: the Linux server received 334 MB/s and sent 329 MB/s on average, while the backup server's network carried almost nothing. The load table in [Size the Linux mount server and gateway](00a-vsi-sizing-and-why-a-vsi.md#size-the-linux-mount-server-and-gateway) gives the Linux server's load.

In these runs the direct endpoint with the Veeam backup server as the gateway gave the fastest backups. The Linux gateway on the public endpoint came within 2% of it and took the data load off the backup server. The public endpoint sends the data through the public gateway of the subnet. <!-- ev: cos-speed -->

## Choose the repository: file share, Object Storage or block volume

Veeam lists these repository types for the Veeam Plug-in for KubeVirt: direct attached storage on Windows and Linux servers, NFS and SMB shares, deduplicating appliances and object storage, including IBM Cloud. The plug-in does not store backups directly in Veeam Cloud Connect repositories ([Configuring Backup Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_configure_repository.html)). A VPC block volume attached to the Windows backup server is direct attached storage on a Windows server. <!-- ev: repo-support -->

All three were tested with full backups of VMs that each hold 8.5 GB of random data, and with restores of 4 of those VMs as whole VMs. Speed is the data divided by the time of the whole job. <!-- ev: repo-compare -->

Table 6. Backup and restore speed by repository type

| Repository | Backup, 8 tasks | Backup, 16 tasks | Restore of 4 VMs |
|---|---|---|---|
| File share, `dp2`, 500 GB, 10,000 IOPS | 443 MB/s | 490 MB/s | 286 MB/s |
| Object Storage, direct endpoint, Veeam backup server as gateway | 349 MB/s | 347 MB/s | 243 MB/s |
| Block volume, `sdp`, 500 GB, 10,000 IOPS, 3,200 Mbps (400 MB/s), on the bx2-8x32 backup server | 274 MB/s | 302 MB/s | 254 MB/s |

Each case was run once. The file share runs backed up 32 VMs at each task limit; the other runs backed up 8 VMs at 8 tasks and 16 VMs at 16 tasks. The Object Storage runs used a bucket without object lock; speed with the lock was not measured. The restore speeds differ by less than a fifth, which single runs do not separate. <!-- ev: repo-compare -->

The facts that separate the three:

- **File share**: the fastest backups of the three in these runs. Its speed follows its IOPS value, which can be changed while it is in use; [Choose the IOPS value for the share](#choose-the-iops-value-for-the-share) gives the speed at each value. A 500 GB `dp2` share accepts at most 10,000 IOPS. <!-- ev: repo-compare -->
- **Object Storage**: the only repository in this guide that locks backups against deletion; [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md) shows the lock. Backup speed did not rise from 8 to 16 tasks. A Linux gateway on the public endpoint came within 2% of the backup server on the direct endpoint, as [Choose the Object Storage endpoint and gateway server](#choose-the-object-storage-endpoint-and-gateway-server) shows. <!-- ev: repo-compare -->
- **Block volume**: the slowest backups of the three in these runs. The backup server's VSI limits the volume as well as the volume's own profile does. A bx2-8x32 VSI gives 4,000 Mbps, about 500 MB/s, to all its volumes together, and the boot volume and the data volume E: each take 393 Mbps. That left 3,200 Mbps, 400 MB/s, for the repository volume, although an `sdp` volume accepts up to 8,192 Mbps. IBM states that "the maximum bandwidth for your volume is constrained by both the virtual server instance's and the volume's bandwidth limits" ([Bandwidth allocation for Block Storage volumes](https://cloud.ibm.com/docs/vpc?topic=vpc-block-storage-bandwidth)). During the backups the volume took writes at 277 MB/s on average at 8 tasks and 316 MB/s at 16 tasks, under that 400 MB/s, and its disk queue averaged 126 requests at 8 tasks and 257 at 16 tasks, far above the other disks. Veeam named `Source` as the primary bottleneck, so the volume was a possible limit, not a proven one. A larger share of the VSI bandwidth for storage can be set for an instance; that was not tested. <!-- ev: repo-block -->

## Backup speed on the lab share before and after raising the IOPS

The lab share `vbr131-ga-nfs-repo` was created without `--iops` and ran at 100 IOPS. The backup speeds of 6 to 10 MB/s with `Target` as the bottleneck in pages 24, 35 and 40 were measured on that share. <!-- ev: nfs-iops-live -->

On the share at 3,000 IOPS the job `vbr-r-big` from [Check Veeam backup of ROVS VM specs and large disks](24-vm-specs-and-large-disks.md) ran again as an active full. It ended with `Success` after 2 minutes 42 seconds, processed 34.1 GB and transferred 8.2 GB. That is about 50 MB/s transferred, and the console named `Source` as the bottleneck with `Target 45%` in the load line. The first attempt of that job at 100 IOPS had transferred 6.8 GB in 20 minutes, about 6 MB/s, and named `Target` as the bottleneck with `Target 99%`. The two runs are not the same: the first attempt was the first run and its data did not compress, and the later run compressed the data 4.2 times. <!-- ev: nfs-iops-rbig -->

![The active full of the job vbr-r-big on the share at 3,000 IOPS](../images/vbr-console/02-share-3000-iops-rbig-active-full.png)

The job `vbr-eval-linux02` ran as an active full again and took 3 minutes 42 seconds with `Source` as the bottleneck. The earlier active full of that job at 100 IOPS took 3 minutes 52 seconds. A small job that is limited by reading the source does not change with the IOPS of the share. <!-- ev: nfs-iops-linux02 -->

![The active full of the job vbr-eval-linux02 on the share at 3,000 IOPS](../images/vbr-console/02-share-3000-iops-linux02-active-full.png)

## Next steps

- Build the repositories: [Provision NFS and object storage for Veeam backups on ROVS](02-provision-nfs-and-cos.md).
- See the lock on the bucket: [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md).
- See the task limits at scale: [Measure Veeam backup and restore of 100 ROVS VMs](37-scale-tests.md).

## Where these come from

- [Configuring Backup Repositories (Veeam Plug-in for KubeVirt section)](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_configure_repository.html)
- [Bandwidth allocation for Block Storage volumes](https://cloud.ibm.com/docs/vpc?topic=vpc-block-storage-bandwidth)
