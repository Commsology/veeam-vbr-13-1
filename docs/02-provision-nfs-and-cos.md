# Provision NFS and object storage for Veeam backups on ROVS
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Create a VPC file share for the lab repository and an IBM Cloud Object Storage bucket with versioning and object lock for the production pattern.

![The Veeam server on the VSI vbr-vsi uses two repositories: the VPC file share vbr131-ga-nfs-repo mounted over NFS, and the Cloud Object Storage bucket vbr131-ga-cos-01 with versioning and object lock.](../images/overview/02-provision-nfs-and-cos.drawio.svg)

Diagram: the two backup targets this page creates, both reached from the VSI. [Download the editable SVG](../images/overview/02-provision-nfs-and-cos.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The file share, created in Step 1.
2. The bucket with versioning and object lock, created in Step 3.

## What you will learn

- How to create an NFS 4.1 file share that only the Veeam server can mount.
- How to create a bucket that supports Veeam immutability.
- Why locked objects stop you from deleting the bucket.
- Which decisions set the speed and size of the repositories, and where the measurements are.

## Terms used in this page

- **File share**: IBM Cloud File Storage for VPC. A network file system that VSIs mount over NFS.
- **Mount target**: the network endpoint in a subnet through which a VSI mounts a file share.
- **VNI**: virtual network interface. The mount target is a VNI with its own IP address and security group.
- **HMAC credential**: an access key ID and secret access key pair that S3-compatible tools use with IBM Cloud Object Storage.
- **dp2**: the File Storage for VPC profile that lets you set the IOPS value of a share within a range that depends on its size.
- **Data mover pod**: a pod that Veeam runs on the cluster for each task. Here one task is one VM that a job processes.
- **Gateway server**: the Veeam component that moves backup data between the data mover pods and a repository such as an Object Storage bucket.
- **sdp**: the second-generation Block Storage for VPC profile, with IOPS and throughput set for each volume.
- **Object lock**: an S3 setting that stops anyone from deleting or changing an object version until its retention date passes.

## Pass conditions

- `bash scripts/02-check-nfs.sh` ends with `OK`, `NFS share stable` and the mount path.
- `bash scripts/03-check-cos.sh` ends with `OK` and reports that versioning and object lock are enabled on the bucket.

## Before you begin

- The VSI from [Provision the VSI for Veeam Backup & Replication on ROVS](01-provision-the-vsi.md). The scripts read `state/cluster-context.env` and `state/vbr-vsi.env`, which that page creates.
- The IBM Cloud CLI with the `vpc-infrastructure` and `cloud-object-storage` plug-ins, and `jq`.

## Step 1: Create the file share

Run the script. It is safe to run again.

```bash
source .env
bash scripts/02-provision-nfs.sh
```

The script does these things in order: <!-- ev: nfs-script -->

1. Creates a security group for the mount target and allows TCP 2049 into it from the security group of the VBR server.
2. Creates the file share `vbr131-ga-nfs-repo` with the `dp2` profile, 500 GB and the IOPS in `NFS_SHARE_IOPS` (default 3000) in the cluster's zone, and waits for the state `stable`.
3. Creates a mount target on the cluster subnet, with NFS 4 access and no encryption in transit, and waits for the mount path.

The IOPS value sets the speed of the share. A `dp2` share that is created without `--iops` runs at its minimum of 100 IOPS. IBM states that the bandwidth of a `dp2` share is its IOPS multiplied by 256 KB, that a 500 GB share accepts 100 to 10,000 IOPS, that the IOPS can be changed later, and that one session transfers at most 64 KB per request ([File Storage for VPC profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-profiles)). One session at 64 KB per request and 100 IOPS moves 6.4 MB/s. <!-- ev: nfs-iops-cited -->

[Choose the IOPS value for the share](02a-repository-sizing.md#choose-the-iops-value-for-the-share) gives the backup and restore speeds at each value from 1,000 to 10,000 IOPS.

A share created with `--iops 3000` and 500 GB reported `iops 3000`. <!-- ev: nfs-iops-create -->

The file share in this lab is 500 GB in `eu-de-3`. Its mount target sits on the cluster subnet and accepts NFS only from the security group of the VBR server. <!-- ev: nfs-created -->

The script creates the mount target on a subnet with a virtual network interface. The mount-target form that names the VPC instead is rejected on a share that uses security-group access control. <!-- ev: nfs-mount-target-form -->

## Step 2: Check the file share

```bash
bash scripts/02-check-nfs.sh
```

The script passes when the share is `stable`, the mount target is `stable` with NFS 4, and the mount target's security group has an inbound rule on port 2049 that names a security group as its source. The output ends with `OK` and the mount path. <!-- ev: nfs-check -->

### Change the IOPS of a share

To raise the IOPS of an existing share, run this command. The share keeps its mount target and its data.

```bash
ibmcloud is share-update vbr131-ga-nfs-repo --iops 3000
```

The output shows `iops 3000` and the share was `stable` within about 15 seconds. <!-- ev: nfs-iops-raise -->

Mounting the share from the VBR server happens when you add the repository in [Register the ROVS cluster and the repositories in Veeam](06-register-the-cluster-and-repositories.md).

In the IBM Cloud console, **Infrastructure > Storage > File storage shares** lists the share with the status `Stable`. Its **Overview** tab shows the zone, the size, the profile `dp2` and the maximum IOPS.

![The Overview tab of the file share vbr131-ga-nfs-repo: status Stable, zone eu-de-3, size 500 GB, profile dp2, 3000 maximum IOPS.](../images/ibm-cloud/02-file-share.png)

## Step 3: Create the object storage bucket

Run the script. It is safe to run again.

```bash
bash scripts/03-provision-cos-locked.sh
```

The script does these things in order: <!-- ev: cos-script -->

1. Creates the Object Storage instance `vbr131-ga-cos-01` on the `standard` plan, global, if it does not exist.
2. Creates an HMAC credential with the `Writer` role. It saves the key pair in `state/cos.env` and never prints it.
3. Creates a bucket in `eu-de` with the `smart` storage class.
4. Turns on versioning, then object lock, with no default retention.

The lab bucket has versioning `Enabled` and object lock `Enabled` and no default retention. Veeam sets the retention on each object it writes. <!-- ev: cos-created -->

## Step 4: Check the bucket

```bash
bash scripts/03-check-cos.sh
```

The script reads the bucket's versioning status and object lock configuration. The output ends with `OK` and the line `versioning and object lock enabled`. <!-- ev: cos-check -->

In the IBM Cloud console, open **Cloud Object Storage**, the instance and the bucket. Once Veeam has written backups, the **Objects** tab lists folders under `Veeam/`.

![The Objects tab of the bucket vbr131-ga-repo-3cfdf229, with the folders Veeam/Archive and Veeam/Backup that Veeam writes.](../images/ibm-cloud/02-bucket-objects.png)

## Step 5: Know what object lock does to cleanup

Once Veeam writes locked objects to the bucket, nobody can delete them until the retention ends. The Object Storage instance cannot be deleted until then either. The locked objects in the lab bucket carry a retention date 60 days after they were written, as [Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md) shows. <!-- ev: cos-lock-cleanup -->

## Decisions that depend on your data

Each decision has a short answer here. The measurements behind it are on [Size Veeam repositories for ROVS backups on IBM Cloud](02a-repository-sizing.md).

### Choose the repository: file share, Object Storage or block volume

Veeam lists NFS shares, Object Storage and direct attached volumes as repository types for the Veeam Plug-in for KubeVirt. In single test runs the file share gave the fastest backups, the block volume the slowest, and Object Storage was the only one that locks backups against deletion. [Choose the repository](02a-repository-sizing.md#choose-the-repository-file-share-object-storage-or-block-volume) gives the speeds.

### Choose the IOPS value for the share

The speed of full backups to a `dp2` share rose with its IOPS value, from 1,000 up to the 10,000 IOPS maximum of a 500 GB share. Up to 4,000 IOPS each 1,000 IOPS added about 57 MB/s of job time. The script creates the share at 3,000 IOPS unless `NFS_SHARE_IOPS` says otherwise. [Choose the IOPS value for the share](02a-repository-sizing.md#choose-the-iops-value-for-the-share) gives the table and the formula for your backup window.

### Check restore speed at each IOPS value

Restoring four VMs of 36 GiB took between 2 minutes 41 seconds and 4 minutes 3 seconds at 3,000 IOPS or more, and 10 minutes 19 seconds at 1,000 IOPS. One run per value gives no sizing rule. [Check restore speed at each IOPS value](02a-repository-sizing.md#check-restore-speed-at-each-iops-value) gives every run.

### Size the repository

A full backup stores the data written inside the VM disks, after compression, and an incremental backup stores the data that changed. Space that was never written costs almost nothing. [Size the repository](02a-repository-sizing.md#size-the-repository) gives the factors and a worked example.

### Size an Object Storage repository

A bucket with object lock keeps every object for the minimum immutability period plus 30 days of Block Generation, so the bucket holds more than the job retention suggests. [Size an Object Storage repository](02a-repository-sizing.md#size-an-object-storage-repository) gives the sizes and the lock period.

### Choose the Object Storage endpoint and gateway server

The direct endpoint with the Veeam backup server as the gateway gave the fastest backups in single runs, and a Linux gateway on the public endpoint came within 2% of it. The private endpoint did not work from this VPC. [Choose the Object Storage endpoint and gateway server](02a-repository-sizing.md#choose-the-object-storage-endpoint-and-gateway-server) gives the speeds.

## Next steps

- [Install Veeam Backup & Replication 13.1 on the VSI](03-install-veeam-backup.md)

## Where these come from

- [File Storage for VPC profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-profiles)
