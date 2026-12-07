# Assess six hypervisors on VPC bare metal for VBR 13.1

<!-- evidence: none -->

oVirt, XCP-ng and XenServer are lab only. Nutanix AHV, Scale Computing and VergeOS are not feasible on VPC bare metal for VBR 13.1, per vendor pages.

None of these six hypervisors has a lab run. Each statement comes from a vendor page, linked in the text. The platform limits that apply to all nine hypervisors are on [page 43](43-other-hypervisors-on-vpc.md). The three hypervisors with lab runs are on [page 43a](43a-tested-hypervisors-on-vpc.md). Veeam Backup & Replication is written VBR. <!-- ev: scope-43b -->

![Of six hypervisors assessed from vendor pages, oVirt, XCP-ng and XenServer are lab only, and Nutanix AHV, Scale Computing HyperCore and VergeOS are not feasible on VPC bare metal.](../images/overview/43b-desk-study-hypervisors-on-vpc.drawio.svg)

Diagram: the six hypervisors without a lab run, grouped by verdict. [Download the editable SVG](../images/overview/43b-desk-study-hypervisors-on-vpc.drawio.svg). It opens in draw.io.

Grey labels are the six hypervisors. Bold labels are the verdicts from vendor pages; this page creates nothing.

1. oVirt KVM: lab only.
2. XCP-ng: lab only.
3. Citrix XenServer: lab only.
4. Nutanix AHV: not feasible.
5. Scale Computing HyperCore: not feasible.
6. VergeOS: not feasible.

## Terms used in this page

- **VPC bare metal**: IBM Cloud Bare Metal Servers for VPC. A whole physical server inside a VPC, with no IBM hypervisor on it.
- **VBR plug-in**: the Veeam component that adds one hypervisor type to VBR. VBR talks to the hypervisor manager through it.
- **Worker**: a small Linux VM that the plug-in deploys on the hypervisor. It moves backup data from the VM disks to the repository.
- **iPXE**: a network boot program. IBM runs a script you supply, and the script can fetch an installer from a web address.
- **Pensando DSC**: the AMD network card in these servers. Linux drives it with the `ionic` driver.
- **HCL**: hardware compatibility list. A vendor's list of servers and parts it supports.
- **CBT**: changed block tracking. The hypervisor reports which disk blocks changed, so an incremental backup reads only those.
- **NC2**: Nutanix Cloud Clusters. Nutanix's own service that runs AHV on public cloud bare metal.
- **UHAPI**: the Veeam Universal Hypervisor API plug-in. Veeam uses it for Platform9 and VergeOS.
- **RHV and OLVM**: Red Hat Virtualization and Oracle Linux Virtualization Manager, the two oVirt-based products that Veeam lists.

## oVirt KVM (upstream oVirt, RHV, OLVM)

The verdict is lab only. Veeam supports RHV and OLVM, not upstream oVirt. <!-- ev: ovirt-support -->

### Install route

Upstream oVirt documents Enterprise Linux 9 hosts (CentOS Stream 9 or AlmaLinux 9) with the oVirt repositories, or an oVirt Node ISO ([oVirt, self-hosted engine guide](https://www.ovirt.org/documentation/installing_ovirt_as_a_self-hosted_engine_using_the_command_line/index.html)). Stock CentOS Stream 9, Rocky 9 and RHEL 9 images exist on VPC bare metal. RHV 4.4 hosts are RHEL-based and OLVM hosts are Oracle Linux. Oracle Linux is not a stock bare metal image, so OLVM needs a custom image. <!-- ev: ovirt-install -->

### Blockers

Veeam's platform page lists only Red Hat Virtualization and Oracle Linux Virtualization nodes (version 4.5, cluster compatibility 4.7), with RHV Manager 4.5.0 or later and OLVM Manager 4.5.5 or later ([Veeam, oVirt platform support](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_olvm_rhv.html)). The requirements page says RHV 4.4 SP1 only and OLVM 4.5.4 or later ([Veeam, oVirt requirements](https://helpcenter.veeam.com/docs/vbr/userguide/ovirt_system_requirements.html)). The two pages disagree on the OLVM minimum. <!-- ev: ovirt-blockers -->

### Storage

oVirt's self-hosted engine supports NFS, iSCSI, Fibre Channel and Gluster ([oVirt guide](https://www.ovirt.org/documentation/installing_ovirt_as_a_self-hosted_engine_using_the_command_line/index.html)). NFS from File Storage for VPC is the only shared option on VPC, and it needs NFS 4.1 or later on the IBM side. <!-- ev: ovirt-storage -->

### VBR 13.1

The plug-in is Veeam Plug-in for oVirt KVM, release 8, build 13.8.0.359, with VBR 13.1.0.411 or 13.1.1.18 and Veeam JeOS 9.6 ([Veeam, oVirt requirements](https://helpcenter.veeam.com/docs/vbr/userguide/ovirt_system_requirements.html)). Workers need 1 vCPU and 1 GB RAM per concurrent task. <!-- ev: ovirt-plugin -->

The limits are: no application-consistent backups, only RAW and QCOW2 disks, no hosted-engine VM backup, no shareable or direct-LUN disks, VDSM 4.50.3.5 or later, and no IPv6 ([Veeam, oVirt limits](https://helpcenter.veeam.com/docs/vbr/userguide/ovirt_limitations_rhv.html)). <!-- ev: ovirt-limits -->

The Quick Start Guide marks oVirt VMs as available on a Windows-based backup server only ([Veeam, Quick Start platforms](https://helpcenter.veeam.com/docs/vbr/qsg/quick_platforms.html)). VBR 13.1 says the plug-in is now included in the Veeam Software Appliance ([Veeam, What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)). <!-- ev: ovirt-appliance -->

## XCP-ng

The verdict is lab only. XCP-ng documents an install route that fits IBM's iPXE user data. No XCP-ng page names the Pensando NIC. <!-- ev: xcp-verdict -->

### Install route

XCP-ng documents UEFI PXE with a TFTP tree and `grubx64.efi`, and iPXE over HTTP ([XCP-ng, install](https://docs.xcp-ng.org/installation/install-xcp-ng/)). This maps onto IBM's iPXE user data. The page warns that PXE does not work on tagged VLANs, so the boot interface must be an untagged PCI interface. The installer dedicates a whole physical disk, and the boot RAID 1 volume is one disk to the OS. <!-- ev: xcp-install -->

XCP-ng 8.3's control domain runs "4.19 + patches + additional drivers", with an alternate kernel at 4.19.316 ([XCP-ng, 8.3 release](https://docs.xcp-ng.org/releases/release-8-3/)). Neither that page nor XCP-ng's hardware page mentions Pensando or `ionic` ([XCP-ng, hardware](https://docs.xcp-ng.org/installation/hardware/)). <!-- ev: xcp-nic -->

### Blockers

Hardware on the HCL is guaranteed. Other hardware "is also supported, but not tested routinely" ([XCP-ng, hardware](https://docs.xcp-ng.org/installation/hardware/)), so the HCL is not a hard gate. The requirements page says nothing about nested use or a VM host ([XCP-ng, requirements](https://docs.xcp-ng.org/installation/requirements/)). <!-- ev: xcp-blockers -->

### Storage

Veeam needs one storage repository of a supported type: Local EXT, NFS, LVM, GFS2, LINSTOR, ZFS, XFS, GlusterFS, SMB and others ([Veeam, Xen requirements](https://helpcenter.veeam.com/docs/vbr/userguide/xen_system_requirements.html)). Local EXT on `d` profile NVMe, or NFS, fits. File Storage for VPC needs NFS 4.1. <!-- ev: xcp-storage -->

### VBR 13.1

The plug-in is Veeam Plug-in for Xen, release 1, build 13.1.0.295. It supports XCP-ng 8.3 and later and XenServer 8.4.x and 9.0.x ([Veeam, Xen requirements](https://helpcenter.veeam.com/docs/vbr/userguide/xen_system_requirements.html)). It is new in 13.1 and fully supported, with CBT and Direct Guest File Level Restore ([Veeam, What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)). <!-- ev: xen-plugin -->

The limits are: no replication, no guest quiescence, no RAW disks, no backup encryption, VM names over 80 characters truncated on restore to a new location, HotAdd not supported on SMAPIv3 storage, and NBD needs OpenSSL 3.0.9 ([Veeam, Xen limits](https://helpcenter.veeam.com/docs/vbr/userguide/xen_limitations.html)). <!-- ev: xen-limits -->

## Citrix XenServer

The verdict is lab only. XenServer uses the same Veeam plug-in as XCP-ng, and a paid licence is needed for CBT. <!-- ev: xs-verdict -->

### Blockers

XenServer's system requirements page tells the reader to check its HCL, and calls hosts "server-class" machines ([XenServer, system requirements](https://docs.xenserver.com/en-us/xenserver/8/system-requirements)). CBT needs a paid licence ([Veeam, Xen requirements](https://helpcenter.veeam.com/docs/vbr/userguide/xen_system_requirements.html)). <!-- ev: xs-blockers -->

### Storage

XenServer uses the same storage list as XCP-ng, from the Veeam Xen requirements page. File Storage for VPC needs NFS 4.1. <!-- ev: xs-storage -->

### VBR 13.1

XenServer 8.4.x and 9.0.x are supported ([Veeam, Xen platform support](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_xen.html)). The plug-in and its limits are the same as for XCP-ng. <!-- ev: xs-plugin -->

## Nutanix AHV

The verdict is not feasible. Veeam supports only certified hardware and Nutanix's own cloud service. <!-- ev: ahv-verdict -->

### Install route

Veeam supports no install route on VPC. Nutanix runs AHV on public cloud bare metal only through NC2, which Nutanix lists on AWS, Azure, Google Cloud and OVHcloud ([Nutanix, NC2](https://www.nutanix.com/products/nutanix-cloud-clusters)). IBM Cloud is not on that list. <!-- ev: ahv-nc2 -->

### Blockers

Veeam's platform page reads: "Nutanix-certified hardware and Nutanix Cloud Clusters (NC2) running Nutanix AOS versions 6.8.1.6 and above. Note that Nutanix Community Edition (CE) is not supported by Veeam Backup & Replication" ([Veeam, AHV platform support](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_ahv.html)). IBM has not validated Nutanix on bare metal. <!-- ev: ahv-blockers -->

### Storage

AHV needs an iSCSI data services IP in the cluster ([Veeam, AHV platform support](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_ahv.html)). <!-- ev: ahv-storage -->

### VBR 13.1

The plug-in is Veeam Plug-in for Nutanix AHV, release 10, build 13.10.0.605. It needs AOS 6.8.1.6 and later, Prism Central pc.2022.6 to pc.2024.3.1.10 and pc.7.3 and later (except 7.3.1.2, 7.3.1.3 and 7.5.0), and UEFI boot support ([Veeam, AHV requirements](https://helpcenter.veeam.com/docs/vbr/userguide/ahv_system_requirements.html)). VBR 13.1 adds Instant Disk Recovery, a full Web UI and advanced RBAC ([Veeam, What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)). <!-- ev: ahv-plugin -->

## Scale Computing HyperCore

The verdict is not feasible. Scale publishes no installer, and its documented routes do not reach VPC bare metal. <!-- ev: sch-verdict -->

### Install route

Scale describes an Imaging Service: remote, guided help to install SC//HyperCore on hardware that "meets published minimum requirements and appears on the current Hardware Compatibility List" ([Scale, Imaging Service](https://www.scalecomputing.com/resources/sc-hypercore-imaging-service)). The page does not say whether bare metal in a cloud counts. <!-- ev: sch-install -->

### Blockers

The routes are an appliance or HCL hardware. IBM VPC bare metal does not publish its OEM server model. <!-- ev: sch-blockers -->

### VBR 13.1

The plug-in is Veeam Plug-in for Scale Computing HyperCore, release 4.1, build 13.4.1.328, with JeOS 9.6. It supports HyperCore 9.4.x from 9.4.32.218226, 9.5.x, 9.6.x (needed for application-aware processing) and 9.7.x (plug-in 13.4.1.328 or later), with VBR 13.1.0.411 or later. HyperCore 9.6.6 or later accepts TLS 1.3 only, so a Windows backup server must be Server 2022, Server 2025 or Windows 11 ([Veeam, HyperCore requirements](https://helpcenter.veeam.com/docs/vbr/userguide/sch_system_requirements.html)). <!-- ev: sch-plugin -->

## VergeOS

The verdict is not feasible today. The install media is not public and the documented install is USB only. <!-- ev: verge-verdict -->

### Install route

VergeOS installs from one ISO, written to a USB drive for each node. The ISO comes from VergeOS support or the account team ([VergeOS, pre-installation](https://docs.verge.io/learn-the-platform/module-3-installation/01-pre-installation)). The page does not mention PXE or virtual media. IBM documents no option to attach USB or virtual media. <!-- ev: verge-install -->

### Blockers

The NIC list is "Intel, NVIDIA Mellanox, or Broadcom", and "consumer-grade or off-brand NICs are not supported". Pensando is not on that list. Hardware RAID must be in JBOD or IT mode, and every VPC profile has a boot RAID 1 pair. Secure boot must be off, and UEFI is required when all drives are NVMe ([VergeOS, hardware requirements](https://docs.verge.io/learn-the-platform/module-2-sizing-and-design/01-hardware-requirements)). The page does not address cloud or bare metal hosting. Whether VergeOS supports VPC bare metal and can supply a network-bootable installer is a question only VergeOS can answer. <!-- ev: verge-blockers -->

### Storage

VergeOS builds its own storage from node-local drives. NVMe direct attached is preferred, and every installation needs at least two controller nodes ([VergeOS, hardware requirements](https://docs.verge.io/learn-the-platform/module-2-sizing-and-design/01-hardware-requirements)). The `d` profile NVMe drives could serve. No shared storage from IBM is used. <!-- ev: verge-storage -->

### VBR 13.1

The plug-in is Veeam Plug-in for Universal Hypervisor API (UHAPI), for VergeOS 26.1.7 or later ([Veeam, UHAPI requirements](https://helpcenter.veeam.com/docs/vbr/userguide/uh_system_requirements.html)). CBT works for VergeOS, and the no-CBT limit applies to Platform9 only. The shared UHAPI limits apply: no application-consistent backup and one job per VM ([Veeam, UHAPI limits](https://helpcenter.veeam.com/docs/vbr/userguide/uh_limitations.html)). <!-- ev: verge-plugin -->

## Next steps

- Read the platform limits that apply to every hypervisor: [page 43, plan VBR 13.1 backup on VPC bare metal](43-other-hypervisors-on-vpc.md).
- Read the results of the three hypervisors that ran: [page 43a, tested hypervisors](43a-tested-hypervisors-on-vpc.md).

## Where these come from

- Veeam: [oVirt platform](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_olvm_rhv.html), [oVirt requirements](https://helpcenter.veeam.com/docs/vbr/userguide/ovirt_system_requirements.html), [oVirt limits](https://helpcenter.veeam.com/docs/vbr/userguide/ovirt_limitations_rhv.html), [Xen platform](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_xen.html), [Xen requirements](https://helpcenter.veeam.com/docs/vbr/userguide/xen_system_requirements.html), [Xen limits](https://helpcenter.veeam.com/docs/vbr/userguide/xen_limitations.html), [AHV platform](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_ahv.html), [AHV requirements](https://helpcenter.veeam.com/docs/vbr/userguide/ahv_system_requirements.html), [Scale Computing platform](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_sch.html), [HyperCore requirements](https://helpcenter.veeam.com/docs/vbr/userguide/sch_system_requirements.html), UHAPI platform, [UHAPI requirements](https://helpcenter.veeam.com/docs/vbr/userguide/uh_system_requirements.html), [UHAPI limits](https://helpcenter.veeam.com/docs/vbr/userguide/uh_limitations.html), [Quick Start platforms](https://helpcenter.veeam.com/docs/vbr/qsg/quick_platforms.html), [What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)
- oVirt: [Self-hosted engine guide](https://www.ovirt.org/documentation/installing_ovirt_as_a_self-hosted_engine_using_the_command_line/index.html)
- XCP-ng: [Install](https://docs.xcp-ng.org/installation/install-xcp-ng/), [Requirements](https://docs.xcp-ng.org/installation/requirements/), [Hardware](https://docs.xcp-ng.org/installation/hardware/), [8.3 release](https://docs.xcp-ng.org/releases/release-8-3/)
- XenServer: [System requirements](https://docs.xenserver.com/en-us/xenserver/8/system-requirements)
- Nutanix: [NC2](https://www.nutanix.com/products/nutanix-cloud-clusters)
- Scale Computing: [Imaging Service](https://www.scalecomputing.com/resources/sc-hypercore-imaging-service)
- VergeOS: [Hardware requirements](https://docs.verge.io/learn-the-platform/module-2-sizing-and-design/01-hardware-requirements), [Pre-installation](https://docs.verge.io/learn-the-platform/module-3-installation/01-pre-installation)
