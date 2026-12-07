# Start here: protect ROVS VMs with Veeam Backup & Replication
<!-- evidence: cited date=2026-11-19 where=desk-study (pages 00, 00a, 01 to 09 and 36 of this guide) -->

Read this page first. It explains Veeam, the IBM Cloud services the guide uses, what to have ready before page 01, and the order to read the pages.

## What this guide helps you do

This guide shows how to back up and restore virtual machines (VMs) that run on Red Hat OpenShift Virtualization Service on IBM Cloud (ROVS). The backup software is Veeam Backup & Replication 13.1. You build the whole setup yourself: a backup server in your IBM Cloud VPC, storage for the backups, and the Veeam parts that connect to your cluster. You then run a backup job and restore a VM from it.

The guide assumes you know VMs and cloud accounts. It does not assume you know IBM Cloud VPC or Veeam. This page covers both.

## Terms used in this page

- **ROVS**: Red Hat OpenShift Virtualization Service on IBM Cloud. An OpenShift cluster that runs VMs next to containers.
- **VBR**: Veeam Backup & Replication. The backup software. Its server holds the jobs, the schedules and the catalog of backups.
- **VSI**: virtual server instance. An IBM Cloud VPC virtual machine.
- **VPC**: virtual private cloud. Your own isolated network in IBM Cloud, with subnets in one or more zones.
- **VKP**: Veeam KubeVirt Proxy. A pod in the cluster that VBR calls to start backup work. KubeVirt is the open-source project that runs VMs on OpenShift.
- **Data mover**: a pod that VKP starts for each task. It reads the VM data and writes it to the repository.
- **Repository**: the storage where Veeam keeps backups.
- **Restore point**: one backup of a VM at one moment.
- **CBR**: context-based restrictions. IBM Cloud rules that allow access to a resource only from listed network addresses.

## How Veeam protects a ROVS VM

A backup job runs these steps. Each step names the component that does it.

1. The backup server starts the job on its schedule, or when you start it in the Veeam console.
2. The backup server calls the Veeam KubeVirt Proxy (VKP) in the cluster over HTTPS on port 443.
3. VKP takes a CSI snapshot of each disk of the VM. A CSI snapshot is a point-in-time copy of a volume that the storage driver makes. VKP backs up from the copy, so the running VM keeps working.
4. VKP starts a data mover pod for the task.
5. The data mover reads the snapshot data and writes it to the repository: an NFS file share or an Object Storage bucket.
6. The data mover pod ends. The repository now holds a new restore point for the VM.

To restore, you pick a restore point in the Veeam console. The backup server and the data mover do the same path in reverse and rebuild the VM in the cluster.

The data mover pods in the cluster call back to the backup server on TCP 10006 and use TCP 6162 for backup and restore sessions. This is why the backup server sits in the same VPC as the cluster workers.

## The Veeam parts

| Part | What it is | Where it runs in this guide |
|---|---|---|
| Backup server | The VBR software. It schedules jobs, coordinates backups and restores, and keeps the catalog. | A Windows Server 2022 VSI (page 01) |
| Veeam console | The window where you create jobs and start restores. In version 13.1, creating and starting a KubeVirt backup job and restoring an entire VM work only in the console; PowerShell can read their state. | On the backup server |
| Plug-in | The Veeam Plug-in for KubeVirt. It adds OpenShift Virtualization support to the backup server. | On the backup server (page 05) |
| VKP | The proxy that processes backup workloads in the protected cluster. Each cluster has one. | A pod in the cluster (page 04) |
| Data mover | A short-lived pod that VKP starts. It moves VM data to or from the repository. | A pod in the cluster |
| Repository | Where backups are stored. This guide uses an NFS file share and an Object Storage bucket. | VPC File Storage and Object Storage (page 02) |
| Job | A set of settings that says what to back up, where to store it and when to run. | In the backup server |
| Restore point | One backup of a VM at one moment. A chain is a full backup and the incremental backups after it. | In the repository |

Table 1: the Veeam parts.

A retention policy sets how long a chain keeps restore points. The first job in this guide keeps 7 days, and the policy counts days, not restore points.

## Where the parts run in IBM Cloud

![Architecture diagram: an admin workstation connects over a VPN to a VBR server VSI in a VPC subnet. The VSI reaches the Veeam KubeVirt Proxy in the ROVS cluster. The proxy writes backup data to a VPC file share and to an IBM Cloud Object Storage bucket.](../images/overview/reference-architecture.drawio.svg)

Diagram: reference architecture. [Download the editable SVG](../images/overview/reference-architecture.drawio.svg). It opens in draw.io.

Your workstation reaches the backup server VSI over a VPN. The VSI and the cluster workers share one VPC and one zone. The VSI controls the backup. The data movers in the cluster write to the repositories. [Reference architecture for Veeam backup on ROVS](00-reference-architecture.md) explains every flow and port.

## IBM Cloud services used

| Service | What it does here | Page that builds it |
|---|---|---|
| Virtual server instance (VSI) | Runs the Veeam backup server on Windows Server 2022. It sits beside the cluster so the workers have a private path to it and the backup server does not depend on the cluster's storage. | [01](01-provision-the-vsi.md), reasons in [00a](00a-vsi-sizing-and-why-a-vsi.md) |
| Security groups | Rules that allow traffic to and from a VSI. They open the Veeam ports to the worker subnet only, and WinRM, RDP and ping only from your VPN address. | [01](01-provision-the-vsi.md) |
| VPN | Connects your workstation to the VPC. The VSI has no floating IP, so the VPN is the way in. | [01](01-provision-the-vsi.md) |
| Context-based restrictions (CBR) | Limit which addresses can reach the cluster API. You add your workstation address to the allowed zone before you run commands against the cluster. | [00a](00a-vsi-sizing-and-why-a-vsi.md), [01](01-provision-the-vsi.md) |
| File Storage for VPC | An NFS 4.1 file share in the cluster's zone. It is the lab repository. | [02](02-provision-nfs-and-cos.md) |
| Cloud Object Storage | A bucket with versioning and object lock. It is the immutable repository for the production pattern. | [02](02-provision-nfs-and-cos.md) |
| Virtual private endpoint | A private address in the worker subnet for the Object Storage direct endpoint. The backup server reached the bucket through it. | [02](02-provision-nfs-and-cos.md) |

Table 2: IBM Cloud services and the page that builds each.

Object lock stops anyone from deleting an object until its retention date passes. A bucket that holds locked objects cannot be deleted until the retention ends. Read [page 02](02-provision-nfs-and-cos.md) before you create the bucket.

## What you need before page 01

| Item | Where to get it |
|---|---|
| A ROVS cluster with OpenShift 4.20, 4.21 or 4.22, cluster-admin access, and block storage with a snapshot-capable CSI driver and a volume snapshot class | Veeam supports OpenShift Virtualization 4.20, 4.21 and 4.22. |
| An IBM Cloud account with permission to create a VSI, a security group, a file share, an Object Storage bucket and an HMAC credential in the cluster's resource group | Your account administrator sets this through IBM Cloud IAM. |
| A route from your workstation into the VPC, such as a VPN | Your network team. The guide does not build the VPN. |
| Your workstation address in the CBR zone of the cluster | Add it to the zone in IBM Cloud, if your cluster uses CBR. |
| A Veeam account | Register at veeam.com. The account gives access to the My Account downloads page. |
| The Veeam Backup & Replication 13.1.2.57 installer ISO, about 20 GB | The My Account downloads page, under Veeam Backup & Replication 13.1. |
| A 13.1 evaluation licence file | Your Veeam account at veeam.com. |
| On your workstation: `ibmcloud` with the `vpc-infrastructure` and `cloud-object-storage` plug-ins, `oc` 4.20 or later, Helm 4.1 or later, `virtctl`, `jq`, `nc` and Python 3 | Install from each tool's own site. Python runs the WinRM scripts: `python3 -m venv .venv && .venv/bin/pip install pywinrm`. |
| The scripts download, `vbr-13-1-scripts.tar.gz`. It holds `scripts/`, `examples/` and `env.example`. Run every `bash scripts/...` command in the guide from the unpacked folder | The link on the guide's home page. |
| A `.env` file made from `env.example`, with the cluster name, region, CLI home folder, kubeconfig path and API key | Copy `env.example` from the download to `.env` and fill it in. |

Table 3: what to have ready before page 01.

Page 36 lists the VM settings that Veeam does not back up: vTPM state, persistent EFI variables, shared volumes and Filesystem-mode disks. Read [Check which ROVS VM settings Veeam backup refuses](36-documented-limits.md) before you protect a VM that uses them.

## Names used in the examples

The pages use the names of the lab that ran them. Replace each name with your own when you run a command.

| Name in the pages | What it is | Replace it with |
|---|---|---|
| `my-rovs-cluster` | The ROVS cluster, and the name of its VPC and resource group prefix | Your cluster name |
| `eu-de`, `eu-de-3` | The IBM Cloud region and the zone of the cluster workers | Your region and zone |
| `vbr131-ga-srv-01` | The VSI that runs the Veeam backup server | The name you give the VSI |
| `vbr131-ga-nfs-repo` | The NFS file share repository | The name you give the share and repository |
| `vbr131-ga-cos-ibm-immutable` | The Object Storage repository with object lock | The name you give the repository |
| `vbr131-ga-repo-<suffix>` | The bucket that `scripts/03-provision-cos-locked.sh` creates; the suffix comes from your account | The bucket name you set in `COS_BUCKET_NAME` |
| `vbr-eval` | The namespace that holds the test VMs | Your test namespace |
| `vbr-linux01`, `vbr-win01` | A Linux and a Windows test VM | Your test VMs |

Table 4: names used in the examples.

## Reading order

Follow the tutorial path in order. Each page lists what it needs under **Before you begin**.

1. [00 Reference architecture](00-reference-architecture.md): the design. Then, optionally, [00a VSI sizing](00a-vsi-sizing-and-why-a-vsi.md): the sizing rule and the measured load.
2. [01 Provision the VSI](01-provision-the-vsi.md)
3. [02 Provision NFS and Object Storage](02-provision-nfs-and-cos.md)
4. [03 Install Veeam Backup & Replication](03-install-veeam-backup.md)
5. [04 Deploy the proxy into the cluster](04-deploy-the-plug-in.md)
6. [05 Install the plug-in on the backup server](05-install-the-plug-in-on-the-server.md)
7. [06 Register the cluster and repositories](06-register-the-cluster-and-repositories.md)
8. [07 Deploy test VMs](07-deploying-test-vms.md), which page 08 needs
9. [08 Create the first backup job](08-first-backup-job.md)
10. [09 Restore an entire VM](09-restore-entire-vm.md)

## Next steps

After page 09, choose the features you need. [Map Veeam features for ROVS VMs to IBM Cloud VPC services](feature-map.md) lists each feature, the IBM Cloud service it uses and its page. The guide's home page groups the feature pages into backup, restore, security and operations, and lists the reference and test reports. When you finish, `scripts/99-teardown.sh` prints the removal plan and deletes nothing unless run with `--yes`.

Start with [Reference architecture for Veeam backup on ROVS](00-reference-architecture.md).

## Where these come from

- [Solution Architecture](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_architecture.html)
- [Ports](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_ports.html)
- [System Requirements](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_sys_req.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- [About File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about)
- [Protecting data with Object Lock in IBM Cloud Object Storage](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-ol-overview)
