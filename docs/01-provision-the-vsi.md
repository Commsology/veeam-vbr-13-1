# Provision the VSI for Veeam Backup & Replication on ROVS
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Check that the ROVS cluster meets Veeam's requirements, then create the Windows VSI in the cluster's VPC that will run Veeam Backup & Replication 13.1.

![The workstation reaches the VPC over a VPN. In the VPC, next to the ROVS cluster, the Windows VSI vbr-vsi runs Veeam Backup & Replication. The workstation checks the cluster with the preflight script and reaches the VSI over WinRM.](../images/overview/01-provision-the-vsi.drawio.svg)

Diagram: the workstation, the VPN into the VPC, and the new VSI beside the ROVS cluster. [Download the editable SVG](../images/overview/01-provision-the-vsi.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The Windows VSI vbr-vsi, created in Step 3 and checked in Step 4.

## What you will learn

- How to check that a ROVS cluster has the version and storage Veeam needs.
- How to create the VSI, its security group and its data volume with one script.
- Which address to allow for management access when a VPN translates addresses.

## Terms used in this page

- **VSI**: virtual server instance. An IBM Cloud VPC virtual machine.
- **Security group**: a set of rules that allow traffic to and from a VSI.
- **WinRM**: Windows Remote Management. The scripts of this guide use it to run PowerShell on the VSI.
- **Volume snapshot class**: a cluster object that names the storage driver and settings used to take a snapshot of a volume.

## Pass conditions

- `bash scripts/00-preflight.sh` ends with `wrote state/cluster-context.env`.
- `bash scripts/01-check-vsi.sh` ends with `OK` and reports that the VSI matches the specification and WinRM answers.

## Before you begin

- A ROVS cluster. This guide uses `my-rovs-cluster` in `eu-de`.
- The IBM Cloud CLI, the OpenShift CLI `oc`, `jq` and `nc` on your workstation.
- The scripts download of this guide, `vbr-13-1-scripts.tar.gz`, linked on the guide's home page. Unpack it and run every `bash scripts/...` command in this guide from the unpacked folder. It holds `scripts/`, `examples/` and `env.example`.
- A Python virtual environment for the WinRM scripts, in the unpacked folder: `python3 -m venv .venv && .venv/bin/pip install pywinrm`.
- A `.env` file made by copying `env.example` from the download, with the cluster name, the region, a CLI home folder, a kubeconfig path and an API key.
- A VPN or other route from your workstation into the VPC. The cluster API accepts only addresses in its access zone, so add your workstation's address to that zone first.

Read [Size the VSI that hosts Veeam Backup for ROVS VMs](00a-vsi-sizing-and-why-a-vsi.md) for the profile and disk sizes used here.

## Step 1: Check the cluster

Load the settings and run the preflight script. It reads the cluster and changes nothing in it.

```bash
source .env
bash scripts/00-preflight.sh
```

The script checks that the `oc` context matches the cluster name, that the OpenShift version is 4.20, 4.21 or 4.22, and that an ODF RBD volume snapshot class and storage class exist. It then reads the VPC, resource group and zone from `ibmcloud ks cluster get` and writes them to `state/cluster-context.env`. <!-- ev: preflight-script -->

On the lab cluster the file holds these values: <!-- ev: preflight-run -->

```text
CLUSTER_NAME=my-rovs-cluster
OCP_VERSION=4.21.35
RESOURCE_GROUP=my-resource-group
ZONE=eu-de-3
SNAPSHOT_CLASS=ocs-storagecluster-rbdplugin-snapclass
BLOCK_STORAGE_CLASS=ocs-storagecluster-ceph-rbd-virtualization
```

The script fails with one plain line for each unmet requirement. From a workstation whose address is not in the cluster's access zone it fails. <!-- ev: preflight-first-run -->

## Step 2: Find the address the VSI sees for your VPN traffic

The security group allows management traffic from one address. When a VPN translates addresses, the VSI sees the translated address and not the address of your workstation. On a VPN that translates addresses, the address of your workstation and the address the VSI sees are different. Use the second one. <!-- ev: vpn-translates -->

To find the translated address:

1. Add ICMP rules to the security group of the VSI that allow two halves of a candidate address range.
2. Ping the VSI from your workstation. Keep the half whose rule lets the ping through and split it again.
3. Repeat until one address answers, then remove the test rules. <!-- ev: vpn-translates -->

Set the address in `.env`:

```bash
export MGMT_EGRESS_CIDR="<vpn-address-as-seen-by-the-vsi>/32"
```

## Step 3: Create the VSI

Run the provisioning script. It is safe to run again, because it skips what already exists.

```bash
source .env
bash scripts/01-provision-vsi.sh
```

The script does these things in order: <!-- ev: vsi-script -->

1. Creates a local SSH key and uploads it to IBM Cloud. Windows uses the key to encrypt the first Administrator password.
2. Creates the security group `vbr131-ga-srv-01-sg`. It allows WinRM (5985), RDP (3389) and ping from `MGMT_EGRESS_CIDR`. It allows TCP 2500-3300, 6160-6170 and 10001-10006 from the worker subnet `10.250.0.0/24`.
3. Finds the newest public Windows Server 2022 image.
4. Creates the VSI `vbr131-ga-srv-01` with profile `bx2-8x32`, a 100 GB boot volume and no floating IP.
5. Creates a 300 GB data volume and attaches it.
6. Decrypts the first Administrator password and stores it in `state/vbr-vsi.env`. The script never prints it.
7. Formats the data volume as drive `E:` over WinRM with `scripts/lib/ps/init-data-disk.ps1`.

On the lab account the VSI `vbr131-ga-srv-01` uses the image `ibm-windows-server-2022-full-standard-amd64-42` and has the private IP `10.250.0.180`. It has no floating IP. <!-- ev: vsi-created -->

The IBM Windows image lays out about 100 GB on drive C: whatever the size of the boot volume, so the script creates a 100 GB boot volume and a separate 300 GB data volume. <!-- ev: boot-volume -->

## Step 4: Check the VSI

Run the check script. It is read-only.

```bash
bash scripts/01-check-vsi.sh
```

The script passes when the VSI is `running`, the profile is `bx2-8x32`, a data volume is attached, drive E: is about 300 GB, the VSI has no floating IP and WinRM answers on port 5985. It also compares the boot volume size with `VBR_VSI_BOOT_GB`, which is 100 GB when unset, and fails on any other size. <!-- ev: vsi-check -->

In the IBM Cloud console, **Infrastructure > Compute > Virtual server instances** lists the VSI with the status `Running`. Its **Overview** tab shows the resource group, the zone and the VPC.

![The Overview tab of the VSI vbr131-ga-srv-01 in the IBM Cloud console, status Running, zone eu-de-3, VPC my-cluster-vpc, image Windows Server 2022.](../images/ibm-cloud/01-vsi-overview.png)

**Infrastructure > Network > Security groups** lists the security group of the VSI. Its **Rules** tab shows the Veeam ports open to the worker subnet `10.250.0.0/24`, and WinRM (5985), RDP (3389), SSH (22) and ping open only to the VPN address.

![The Rules tab of the security group vbr131-ga-srv-01-sg: TCP 2500-3300, 6160-6170, 10001-10006 and 443 from 10.250.0.0/24, and ICMP, TCP 5985 and TCP 3389 from the VPN address.](../images/ibm-cloud/01-security-group-rules.png)

## Next steps

- [Provision the NFS file share and the object storage bucket for Veeam on ROVS](02-provision-nfs-and-cos.md)
- To list everything this guide creates, run `bash scripts/99-teardown.sh` with no options. It prints the resources recorded in `state/` and deletes nothing. The `--yes` option deletes them.

## Where these come from

- [System Requirements, Veeam Backup & Replication KubeVirt plug-in](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_sys_req.html)
- [System Requirements for the Backup Server](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_backup_server.html)
- [About images, IBM Cloud VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-images)
