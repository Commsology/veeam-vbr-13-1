# Deploy Veeam Backup & Replication 13.1 on ROVS

This is a deploy guide for protecting virtual machines (VMs) on Red Hat OpenShift Virtualization Service on IBM Cloud (ROVS) with Veeam Backup & Replication 13.1. It has about 80 pages. You set up a backup server on IBM Cloud, install the Veeam plug-in for KubeVirt, register a cluster, and then back up, restore and test the main Veeam features. Extra pages cover Hyper-V on IBM Cloud VPC bare metal, Veeam ONE, and other hypervisors. The repository also holds the Bash and PowerShell scripts that the pages run, and the example VM manifests and YARA rules they use.

![Reference architecture: a workstation reaches a Veeam backup server in an IBM Cloud VPC over a VPN. The server controls a Veeam proxy in the ROVS cluster, which writes backups to a file share and to Object Storage.](images/overview/reference-architecture.drawio.svg)

This guide is not an IBM product and not a Veeam product. It is not supported by IBM, Red Hat or Veeam.

The full guide, with a navigation menu, is at https://www.commsology.com/guides/veeam-vbr-13-1/. This repository is a copy of its source files.

## Status

Each procedure page records what was run on a live ROVS cluster or on a Hyper-V cluster on IBM Cloud VPC, with Veeam Backup & Replication 13.1 (GA, build 13.1.2.57). Pages 43, 43a and 43b rest on lab runs or desk studies of other hypervisors, and say which. The scripts were written for one lab and have not been tried in other accounts. Expect to adapt names, sizes and addresses. The examples use placeholder names such as `my-rovs-cluster` and `my-vpc`.

## Requirements

- An IBM Cloud account that can create a VPC virtual server, a file share and an Object Storage bucket.
- A ROVS cluster, or any OpenShift cluster with OpenShift Virtualization and a CSI driver that supports snapshots.
- On your workstation: the `ibmcloud` CLI, `oc`, `jq`, `helm`, and Python 3 with `pywinrm` for the steps that drive the Windows server over WinRM.
- A Veeam account and your own Veeam evaluation licence file, and the Veeam installer. Neither is in this repository, and you must not add them to it.

## Use the guide

1. Read [Start here](docs/start-here.md).
2. Follow the tutorial path in order, from page 00 to page 09. Each page lists what it needs under **Before you begin**.
3. Pick the feature pages that you need. Each one runs on its own after page 09.
4. See the [feature map](docs/feature-map.md) for which Veeam features work for ROVS VMs and which IBM Cloud service each one uses.

## Use the scripts

```
cp .env.example .env
```

Fill in `.env`, then run `source .env` in your shell. Put your IBM Cloud API key in the `IC_API_KEY` variable first. The scripts in `scripts/` are numbered in the order that the pages run them, and each `NN-check-*.sh` script checks the result of the step before it. `scripts/99-teardown.sh` prints a removal plan and deletes nothing unless run with `--yes`.

The scripts keep generated settings, such as the backup server address and the Administrator password they create, in a `state/` folder that they make. That folder is not part of this repository. Keep it out of any copy you share.

## Contributions

Pull requests and issues are not accepted here. This repository is published from a private source repository, and each publish replaces the files. To get in touch, use the contact details at https://www.commsology.com.

## Licence

Apache License 2.0. See [LICENSE](LICENSE).
