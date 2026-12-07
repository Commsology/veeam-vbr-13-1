# Reference architecture for Veeam backup on ROVS
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Veeam Backup & Replication 13.1 runs on a VSI beside the ROVS cluster and protects its VMs through a proxy pod. Backups go to NFS or locked object storage.

## Overview

Veeam Backup & Replication (VBR) 13.1 backs up VMs on Red Hat OpenShift Virtualization Service on IBM Cloud (ROVS). This page shows where each part runs, which part talks to which, and which network ports the parts use. The steps in this guide build the design shown here, and the later pages test it.

The design has one VBR server on a virtual server instance (VSI) in the same VPC and zone as the ROVS workers. A Veeam KubeVirt Proxy runs in the cluster. VBR controls the backup. A data mover pod that the proxy starts reads the VM data and transfers it to the repository. <!-- ev: arch-components -->

## Terms used in this page

- **VSI**: virtual server instance. An IBM Cloud VPC virtual machine. The VBR server runs on one.
- **VBR**: Veeam Backup & Replication. The backup server software that holds jobs, schedules and the backup catalog.
- **VKP**: Veeam KubeVirt Proxy. A pod in the protected cluster that processes backup workloads.
- **Data mover**: a pod that VKP starts for a short time. It reads the data of the VMs and writes it to the repository.
- **CSI snapshot**: a point-in-time copy of a volume that the storage driver makes. VKP backs up from the copy, not from the running disk.
- **Object lock**: an S3 setting that stops anyone from deleting or changing an object version until its retention date passes.
- **Route**: an OpenShift object that publishes a service on a host name. VBR reaches VKP through one.

## Architecture diagram

![Architecture diagram: an admin workstation connects over a VPN to a VBR server VSI in a VPC subnet. The VSI reaches the Veeam KubeVirt Proxy in the ROVS cluster. The proxy writes backup data to a VPC file share and to an IBM Cloud Object Storage bucket.](../images/overview/reference-architecture.drawio.svg)

Diagram: reference architecture. [Download the editable SVG](../images/overview/reference-architecture.drawio.svg). It opens in draw.io.

The diagram has these parts, from left to right:

1. The admin workstation connects over a VPN into IBM Cloud. It reaches the VSI on WinRM and RDP only.
2. The VPC holds one worker subnet, `10.250.0.0/24`, in one zone. The VBR server VSI and the VPC file share mount target are in it.
3. The VSI is a `bx2-8x32` Windows Server 2022 VSI with no floating IP. It has a boot volume (drive C:) and a 300 GB data volume (drive E:) for the catalog, the Instant Recovery cache and the installer files.
4. The ROVS cluster, OpenShift 4.21, holds the Veeam KubeVirt Proxy, the data mover pods, the VMs, and the ODF RBD block storage with its volume snapshot class.
5. IBM Cloud Object Storage holds the bucket for the production pattern.
6. A vSphere vCenter is drawn as optional, for moves between VMware and ROVS.

The numbered lines in the diagram are the flows in Table 1.

## Flows and ports

| Flow | From | To | Port | Source |
|---|---|---|---|---|
| 1 Management | Admin workstation | VSI | TCP 5985 (WinRM), 3389 (RDP) | Security group of this guide |
| 2 Control | VBR server | Veeam KubeVirt Proxy | TCP 443 | Veeam, Ports |
| 3 Repository mount | VBR server | File share mount target | TCP 2049 (NFS) | Security group of this guide |
| 4 Data to NFS | Data mover pods | File share | NFS | Veeam, Solution Architecture |
| 5 Data to COS | Data mover pods | Object storage | HTTPS (S3) | Veeam, Solution Architecture |
| 6 vSphere moves, optional | VBR server | vCenter | Not set by this guide | Not applicable |
| Not drawn: call back | OpenShift workers | VBR server | TCP 10006, 6162 | Veeam, Ports |

Table 1: flows between the parts.

The workers connect to the VBR server on TCP 10006 and use TCP 6162 for backup and restore sessions. If port 6162 is unavailable, the plug-in uses the range 2500 to 3300. The VBR console connects to the backup server on TCP 443 to reach the plug-in. <!-- ev: arch-ports -->

The VSI security group of this guide allows 2500-3300, 6160-6170 and 10001-10006 from the worker subnet. It allows WinRM, RDP and ping only from the address that the VSI sees for VPN traffic. The VPN translates the client address, so that address is the translated one, not the address of the workstation. <!-- ev: arch-lab-layout -->

## Components

| Component | Where it runs | What it does | Source |
|---|---|---|---|
| Backup server | VSI in the cluster's VPC | Coordinates backup and restore, schedules jobs, and acts as a general-purpose backup proxy | Veeam, Solution Architecture |
| Veeam Plug-in for KubeVirt | On the backup server | Lets VBR connect to the cluster and protect its resources | Veeam, Solution Architecture |
| Veeam KubeVirt Proxy | Pod in the protected cluster | Processes backup workloads to and from the repositories | Veeam, Solution Architecture |
| VKP data mover | Pod that VKP starts for a task | Reads VM data and moves it to or from the repository | Veeam, Solution Architecture |
| Repository | NFS file share or object storage | Stores the backups | Veeam, Solution Architecture |

Table 2: components of the design.

Each protected cluster has one dedicated Veeam KubeVirt Proxy. One VBR server can protect several clusters, and one cluster connects to one backup server. <!-- ev: arch-one-per-cluster -->

## Requirements on the cluster

Veeam supports Red Hat OpenShift Virtualization 4.20, 4.21 and 4.22. The proxy needs at least one block-mode volume with a snapshot-capable CSI driver and a volume snapshot class. <!-- ev: arch-cluster-reqs -->

On the lab cluster the storage class `ocs-storagecluster-ceph-rbd-virtualization` provides block volumes, and the snapshot class `ocs-storagecluster-rbdplugin-snapclass` takes the snapshots. The storage class carries the annotation `vkp.veeam.com/volume-snapshot-class` that names the snapshot class. The cluster also has a snapshot class of another backup product, so the annotation names the class that VKP uses. <!-- ev: arch-lab-storage -->

The VBR server reaches VKP over a route. The route on the lab cluster is an edge route that terminates TLS and redirects plain HTTP. <!-- ev: arch-route -->

## Repositories

| Repository | Where | Used for | Immutable |
|---|---|---|---|
| NFS file share | VPC File Storage, NFS 4.1, in the cluster's zone | The lab repository | No |
| Object storage bucket | IBM Cloud Object Storage with versioning and object lock | The production pattern | Yes, through object lock |

Table 3: repositories in this design.

VBR supports NFS shares and S3-compatible object storage, and a list of other storage types, as repositories for the plug-in. It does not support Veeam Cloud Connect repositories as a direct target. <!-- ev: arch-repo-types -->

IBM Cloud File Storage for VPC needs NFS version 4.1 or higher. You create a file share in a zone and control access with a security group. <!-- ev: arch-nfs -->

For object storage, VBR makes data immutable with object lock and versioning on S3-compatible storage and on IBM Cloud storage. After you turn immutability on, VBR does not delete data from the repository until the immutability expiration date. <!-- ev: arch-immutability -->

IBM Cloud Object Storage Object Lock states that data cannot be deleted by anyone and that there is no way to suspend retention on an object. A bucket with locked objects therefore cannot be removed until the retention ends. <!-- ev: arch-ibm-lock -->

[Back up a ROVS VM to immutable IBM Cloud Object Storage](32-cos-immutable-backup.md) runs this pattern and reads the retention dates on the objects.

## Next steps

- [Why the backup server runs on a VSI, and how to size it](00a-vsi-sizing-and-why-a-vsi.md)
- [Provision the VSI for Veeam Backup & Replication on ROVS](01-provision-the-vsi.md)

## Where these come from

- [Solution Architecture](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_architecture.html)
- [Ports](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_ports.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- [System Requirements](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_sys_req.html)
- [Configuring Backup Repositories](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_configure_repository.html)
- [About File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about)
- [How Immutability Works](https://helpcenter.veeam.com/docs/vbr/userguide/hiw_immutability_os.html)
- [Protecting data with Object Lock in IBM Cloud Object Storage](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-ol-overview)
