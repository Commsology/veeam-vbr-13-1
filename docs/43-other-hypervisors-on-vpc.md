# Plan VBR 13.1 backup of nine hypervisors on VPC bare metal

<!-- evidence: none -->

IBM Cloud VPC bare metal hosts three of nine hypervisors that Veeam Backup & Replication (VBR) 13.1 supports. Each verdict and the shared limits follow.

This page is the entry point of a three-page study. It asks, for nine hypervisors, two questions. Can the hypervisor be installed on IBM Cloud Bare Metal Servers for VPC (not Classic)? Can VBR 13.1 then back up its VMs? VBR 13.1 has a plug-in for all nine hypervisors. <!-- ev: plugin-all-nine -->

Three hypervisors ran on this hardware: HPE Morpheus VM Essentials (VME), Proxmox VE and Platform9 Private Cloud Director. Their results are on [page 43a](43a-tested-hypervisors-on-vpc.md). The other six rest on vendor documentation. Their assessment is on [page 43b](43b-desk-study-hypervisors-on-vpc.md). Each hypervisor is blocked, if at all, by IBM's hardware, by its own vendor's support rules, or by Veeam's support rules. <!-- ev: verdict-table -->

![VBR 13.1 has a plug-in for nine hypervisors. Three ran on VPC bare metal, three are lab only, and three are not feasible.](../images/overview/43-other-hypervisors-on-vpc.drawio.svg)

Diagram: the three groups of hypervisors and the verdict for each. [Download the editable SVG](../images/overview/43-other-hypervisors-on-vpc.drawio.svg). It opens in draw.io.

Grey labels are the nine hypervisors. Bold labels are the groups and verdicts of this study; the page creates nothing.

1. Three hypervisors that ran on VPC bare metal (page 43a).
2. Three that only vendor pages support (page 43b).
3. Three that vendor rules exclude (page 43b).

## Terms used in this page

- **VPC bare metal**: IBM Cloud Bare Metal Servers for VPC. A whole physical server inside a VPC, with no IBM hypervisor on it.
- **VBR plug-in**: the Veeam component that adds one hypervisor type to VBR. VBR talks to the hypervisor manager through it.
- **Worker**: a small Linux VM that the plug-in deploys on the hypervisor. It moves backup data from the VM disks to the repository. The default Proxmox VE worker has 6 vCPU, 6 GB RAM and 100 GB disk, and runs 4 tasks at once ([Veeam, Proxmox VE requirements](https://helpcenter.veeam.com/docs/vbr/userguide/pve_system_requirements.html)). <!-- ev: worker-default -->
- **iPXE**: a network boot program. IBM runs a script you supply, and the script can fetch an installer from a web address.
- **Pensando DSC**: the AMD network card in these servers. Linux drives it with the `ionic` driver.
- **PCI interface and VLAN interface**: the two kinds of network interface on a VPC bare metal server. A PCI interface looks like a physical NIC. A VLAN interface is a tagged child of a PCI interface with its own VPC address.
- **HCL**: hardware compatibility list. A vendor's list of servers and parts it supports.
- **CBT**: changed block tracking. The hypervisor reports which disk blocks changed, so an incremental backup reads only those.
- **NC2**: Nutanix Cloud Clusters. Nutanix's own service that runs AHV on public cloud bare metal.

## Verdicts for the nine hypervisors

A verdict has one of four meanings. Feasible with caveats means every known gap has a workaround. Passed in a lab run means the hypervisor ran on VPC bare metal and VBR 13.1 backed up and restored its VMs. Lab only means at least one documented fact could stop the install or the backup. Not feasible means the vendor's or Veeam's rules exclude this route.

Table 1. Verdict and main blocker for each hypervisor

| Hypervisor | Verdict | Main blocker |
|---|---|---|
| HPE Morpheus VM Essentials (VME) | Feasible with caveats | The hardware is not on HPE's list, so HPE gives no production support. The hypervisor ran on VPC. VBR has not backed it up. |
| Proxmox VE | Backup and restore passed in a lab run | Proxmox VE has no IBM validation. The host needs its own VLAN interface for the Veeam worker. Instant Recovery was not run. |
| Platform9 Private Cloud Director | Feasible with a workaround. Backup and restore passed with caveats | Each guest needs its own VLAN interface with a fixed address, because VPC learns one guest MAC per interface. No CBT. Jobs and restores run from the VBR console only. |
| oVirt KVM (RHV, OLVM) | Lab only | Veeam lists Red Hat Virtualization and Oracle Linux Virtualization Manager, not upstream oVirt. No source shows a host install on VPC. |
| XCP-ng | Lab only | The dom0 kernel is 4.19 with patches. No XCP-ng page names the Pensando NIC. |
| Citrix XenServer | Lab only | Same NIC question as XCP-ng, plus a paid licence for CBT and an HCL. |
| Nutanix AHV | Not feasible | Veeam supports only Nutanix-certified hardware and NC2. Community Edition is excluded. IBM Cloud is not an NC2 cloud. |
| Scale Computing HyperCore | Not feasible | No public installer. The documented routes are an appliance, or HCL hardware with Scale's imaging service. |
| VergeOS | Not feasible today | The install is a non-public ISO written to USB. Its NIC list does not include Pensando. |

## Install an operating system on VPC bare metal

IBM documents network boot as the route for an installer, and it lists stock images that need no installer. Five facts decide the install route for every hypervisor.

Stock images. IBM's bare metal images page lists CentOS 7 and Stream 9, Debian 11, RHEL 8 and 9, SLES, Ubuntu 22 and 20.04, Windows and ESXi ([IBM, bare metal images](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-image)). That page is out of date. The image list in `eu-de` included Ubuntu 22.04, 24.04 and 26.04, Debian 12 and 13, Rocky Linux 8, 9 and 10, CentOS Stream 9 and 10, and `ibm-ipxe-20240326-amd64-1`. The command `ibmcloud is image-bare-metal-server-profiles` returned the same 39 profiles for the Ubuntu 24.04, Debian 12, Debian 13, Rocky 9, CentOS Stream 9 and iPXE images. <!-- ev: image-list-live -->

Custom image. It must be one file, `qcow2` or `vhd`, at most 250 GB, at least 10 GB, with cloud-init ([IBM, custom images](https://cloud.ibm.com/docs/vpc?topic=vpc-planning-custom-images)). For bare metal it must also boot with UEFI from an EFI partition, carry the Pensando driver, and not be encrypted ([IBM, bare metal images](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-image)). If the image fails to boot, IBM names two causes: an unsigned OS with secure boot on, and no UEFI boot setup ([IBM, boot failure](https://cloud.ibm.com/docs/vpc?topic=vpc-troubleshoot-bare-metal-custom-image-boot)). The command `ibmcloud is bare-metal-server-update` has an `--enable-secure-boot` option ([IBM, managing bare metal](https://cloud.ibm.com/docs/vpc?topic=vpc-managing-bare-metal-servers)). <!-- ev: custom-image -->

Installer ISO. IBM's documented route is network boot. You create the server from an iPXE stock image and give an iPXE script as user data. The script can start an installer from a web address, and IBM says the booted OS can be installed to a disk ([IBM, network boot](https://cloud.ibm.com/docs/vpc?topic=vpc-network-boot-bare-metal-servers)). IBM lists a timing problem: the network may not be ready when the script starts, and the workaround is to run the commands by hand from the VNC console ([IBM, known issues](https://cloud.ibm.com/docs/vpc?topic=vpc-known-issues)). The HPE VME lab found that its bootable installer ISO is not usable here without the iPXE route. <!-- ev: ipxe-route --> <!-- ev: vme-iso -->

Console. VNC and serial consoles exist for bare metal. The command `ibmcloud is bare-metal-server-console` opens serial by default, and `--vnc` opens VNC. VNC sessions last at most 60 minutes, each server allows two VNC consoles and one serial console, and the user needs the Bare Metal Console Administrator role ([IBM, ESXi connect page, which describes the same console](https://cloud.ibm.com/docs/vpc?topic=vpc-connect-to-ESXi-bare-metal-servers)). <!-- ev: console -->

Reinitialize. It wipes the boot disk and installs the chosen image again. Data on secondary drives is kept ([IBM, managing bare metal](https://cloud.ibm.com/docs/vpc?topic=vpc-managing-bare-metal-servers)). <!-- ev: reinit -->

## Plan CPU, disks and storage on VPC bare metal

The CPU is Intel only, the boot disks are a fixed pair, and shared storage is NFS only. These three facts limit which hypervisor storage layers fit.

CPU. IBM lists Cascade Lake (x2) and Sapphire Rapids (x3) profiles ([IBM, profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)). An AMD GPU profile exists but needs special approval. <!-- ev: cpu -->

Disks. Every profile has two SSDs in RAID 1 for boot, 960 GB on x2 and 480 GB on x3. The `d` profiles add NVMe drives: 8 x 3.2 TB on x2 and 4 to 8 x 7.68 TB on x3 ([IBM, profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)). Ubuntu images need `linux-modules-extra-ibm` and `modprobe vmd` before the NVMe drives show ([IBM, bare metal images](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-image)). A hypervisor that needs raw disks for its own storage layer therefore has NVMe on `d` profiles but cannot take over the boot pair. <!-- ev: disks -->

Shared file storage. File Storage for VPC (NFS) works with bare metal provisioned after 31 August 2023. It needs NFS 4.1 or later, uses the `dp2` profile, allows security-group access mode only, and shares are up to 32,000 GB ([IBM, File Storage](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about)). <!-- ev: nfs -->

Block volumes. The `ibmcloud is` CLI has no command that attaches a volume to a bare metal server. A prior VME lab recorded that bare metal does not support block attachment. IBM's VPC FAQ says VPC offers no shared block disks. Shared block disks and iSCSI-style shared disks are not available on this route. <!-- ev: block -->

## Plan guest networking on VPC bare metal

A guest VM reaches the VPC only through a network interface that VPC knows. These facts set how each hypervisor gives its guests an address.

NIC. The servers have an AMD Pensando DSC. It exposes no SR-IOV to guests, so guest NICs are virtio only. IBM requires the Pensando driver in custom images ([IBM, bare metal images](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-image)). A hypervisor whose host kernel lacks the `ionic` driver has no network. <!-- ev: nic -->

Interfaces. A server has up to 8 PCI interfaces, and the server must be stopped to add or remove one. IBM's page gives 25 interfaces in total as the supported figure and 128 as the CLI and API limit ([IBM, networking overview](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-network)). The live profile `mx3d-metal-48x512` reported a maximum of 256 attachments. A nested-VM design in a related project used 128. <!-- ev: interfaces -->

Addresses. Linux needs the VLAN interfaces created in the OS. IBM learns a custom MAC address, but DHCP does not work with a custom MAC, so guests need static IPs ([IBM, networking overview](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-network)). <!-- ev: vlan-dhcp -->

Spoofing and NAT. IP spoofing and infrastructure NAT are set per interface. Infrastructure NAT is on by default, and spoofing must be off if NAT is off ([IBM, networking overview](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-network)). The VME lab ran an Open vSwitch bridge on a PCI interface with spoofing on, and a VLAN attachment that carried the manager VM. In that lab VPC delivered traffic on VLAN tag plus IP even with spoofing off. <!-- ev: spoofing -->

Support. IBM has not validated Proxmox or Nutanix on bare metal. The customer owns installation, testing and licensing. <!-- ev: ibm-not-validated -->

## What every VBR 13.1 plug-in asks of the network and the worker

Every plug-in needs a direct IP route from the hypervisor manager to the backup server, and a worker in the protected cluster. These rules come from Veeam's requirement pages for each plug-in.

- The hypervisor manager must reach the backup server by a direct IP connection. NAT in between is not supported (for example [Veeam, HPE VME limits](https://helpcenter.veeam.com/docs/vbr/userguide/hpe_limitations.html) and [Veeam, Xen limits](https://helpcenter.veeam.com/docs/vbr/userguide/xen_limitations.html)). The backup server stays inside the same VPC, or is routed over a Transit Gateway. <!-- ev: plugin-nat -->
- At least one worker must run in the same cluster as the protected VMs (the Veeam HPE VME and Xen limits pages). Each worker is a guest, so on VPC it needs its own address on a VLAN interface, or a spoofing-enabled bridge. <!-- ev: plugin-worker -->
- The Platform9 worker takes its address from Platform9's own DHCP, and the Proxmox VE worker needs a static address ([page 43a](43a-tested-hypervisors-on-vpc.md)). <!-- ev: worker-address -->
- Plug-in compatibility with VBR 13.1.2.57 is listed only for Xen and Scale Computing. The Proxmox, VME, oVirt, AHV and UHAPI tables list only 13.1.0.411 and 13.1.1.18. <!-- ev: build-compat -->
- VBR 13.1 uses one worker image for all hypervisors ([Veeam, What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)). <!-- ev: one-worker-image -->

## Where the sources disagree

Six pairs of sources give different answers. For each pair the page states which source applies.

- IBM's bare metal images page lists Ubuntu 22 and 20.04 and Debian 11. The live image list in `eu-de` has Ubuntu 24.04 and 26.04 and Debian 12 and 13. The VME lab used Ubuntu 24.04. The live list is the one that decides what can be ordered. <!-- ev: image-list-live -->
- IBM's networking page gives 128 interfaces as the CLI limit. The live profile `mx3d-metal-48x512` allows up to 256. The limit depends on the profile. <!-- ev: interfaces -->
- The VME lab says the Veeam VME plug-in is a separate download. Veeam 13.1 says it is included by default. <!-- ev: vme-plugin-included -->
- Veeam's Quick Start Guide limits oVirt to Windows backup servers. Veeam's What's New says the oVirt plug-in is included in the appliance. <!-- ev: ovirt-appliance -->
- Veeam's two oVirt pages give different OLVM minimums, 4.5.4 and 4.5.5. <!-- ev: olvm-minimum -->
- No IBM page says bare metal cannot attach block volumes. The CLI has no command to do it, and the VME lab says it is not supported. <!-- ev: block -->

## Design requirements for choosing a hypervisor

The five requirements in Table 2 set how the verdicts on this page were reached. Each Justification bullet is a fact in the evidence file.

Table 2. Design requirements for the selection of hypervisors

| Requirement ID | Design requirement | Justification | Implication |
|---|---|---|---|
| HYP-SEL-REQD-001 <!-- ev: sel-reqd-001 --> | Count a hypervisor as feasible only if the vendor or Veeam documents a route that works with an IBM stock image or iPXE. | - IBM documents network boot as the installer route.<br>- No IBM page describes attaching an ISO or virtual media. | A route that needs a USB or ISO attach counts as no route. |
| HYP-SEL-REQD-002 <!-- ev: sel-reqd-002 --> | Judge Veeam support separately from vendor support. | - Veeam supports Proxmox VE only when installed with the official ISO image.<br>- Veeam lists RHV and OLVM, not upstream oVirt. | A hypervisor can run on VPC and still not be a Veeam-supported target. |
| HYP-SEL-REQD-003 <!-- ev: sel-reqd-003 --> | Define the verdict words once: feasible with caveats, passed in a lab run, lab only, not feasible. | - Three hypervisors have lab runs and six rest on vendor pages. | A verdict from a vendor page is not a result from a run. |
| HYP-SEL-REQD-004 <!-- ev: sel-reqd-004 --> | State a fact only when a vendor page or a run supports it. | - A claim from a search summary, or from a page that could not be opened, has no readable source. | Open questions are recorded in the evidence files, not on the pages. |
| HYP-SEL-REQD-005 <!-- ev: sel-reqd-005 --> | Do not rate performance. | - The Pensando NIC exposes no SR-IOV to guests, so guest NICs are virtio only. | SR-IOV figures in vendor documents do not apply. |

## Cost and clean-up

Bare metal bills while stopped ([IBM, About bare metal](https://cloud.ibm.com/docs/vpc?topic=vpc-about-bare-metal-servers)). Every test records a resource ledger and deletes its servers at the end. <!-- ev: bm-billing -->

## Next steps

- Read the results of the three hypervisors that ran: [page 43a, tested hypervisors](43a-tested-hypervisors-on-vpc.md).
- Read the assessment of the six vendor-documentation hypervisors: [page 43b, desk-study hypervisors](43b-desk-study-hypervisors-on-vpc.md).

## Where these come from

- IBM Cloud: [About Bare Metal Servers for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-bare-metal-servers), [Bare metal server images](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-image), [Getting started with custom images](https://cloud.ibm.com/docs/vpc?topic=vpc-planning-custom-images), [Custom image fails to boot on bare metal](https://cloud.ibm.com/docs/vpc?topic=vpc-troubleshoot-bare-metal-custom-image-boot), [Network booting with iPXE](https://cloud.ibm.com/docs/vpc?topic=vpc-network-boot-bare-metal-servers), [x86-64 bare metal profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile), [Networking overview for bare metal](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-network), [Managing bare metal servers](https://cloud.ibm.com/docs/vpc?topic=vpc-managing-bare-metal-servers), [Connecting to ESXi on bare metal](https://cloud.ibm.com/docs/vpc?topic=vpc-connect-to-ESXi-bare-metal-servers), [File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about), [VPC known issues](https://cloud.ibm.com/docs/vpc?topic=vpc-known-issues)
- Veeam: [What's New, Hypervisor Protection](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13), [Quick Start, Supported platforms](https://helpcenter.veeam.com/docs/vbr/qsg/quick_platforms.html), [Proxmox VE requirements](https://helpcenter.veeam.com/docs/vbr/userguide/pve_system_requirements.html), [HPE VME limits](https://helpcenter.veeam.com/docs/vbr/userguide/hpe_limitations.html), [Xen limits](https://helpcenter.veeam.com/docs/vbr/userguide/xen_limitations.html)
