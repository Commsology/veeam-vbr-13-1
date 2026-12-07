# Compare three hypervisors on VPC bare metal with VBR 13.1

<!-- evidence: none -->

HPE VME, Proxmox VE and Platform9 ran on IBM Cloud VPC bare metal. VBR 13.1 backed up and restored VMs on Proxmox VE and Platform9; it has not backed up VME.

This page covers the three hypervisors that have lab runs. The platform limits that apply to all nine hypervisors are on [page 43](43-other-hypervisors-on-vpc.md). The six hypervisors without a run are on [page 43b](43b-desk-study-hypervisors-on-vpc.md). Veeam Backup & Replication is written VBR. <!-- ev: scope-43a -->

![VBR 13.1 backed up and restored VMs on Proxmox VE and on Platform9 Private Cloud Director in lab runs on VPC bare metal. HPE VME ran on VPC bare metal but VBR has not backed it up.](../images/overview/43a-tested-hypervisors-on-vpc.drawio.svg)

Diagram: the three hypervisors that ran on VPC bare metal and the backup result for each. [Download the editable SVG](../images/overview/43a-tested-hypervisors-on-vpc.drawio.svg). It opens in draw.io.

Grey labels are the hypervisors. Bold labels are the results of the lab runs; this page creates nothing.

1. HPE VME, which ran on VPC and has not been backed up by VBR.
2. Proxmox VE, backed up and restored in a lab run.
3. Platform9 Private Cloud Director, backed up and restored in a lab run.

## Terms used in this page

- **VPC bare metal**: IBM Cloud Bare Metal Servers for VPC. A whole physical server inside a VPC, with no IBM hypervisor on it.
- **VBR plug-in**: the Veeam component that adds one hypervisor type to VBR. VBR talks to the hypervisor manager through it.
- **Worker**: a small Linux VM that the plug-in deploys on the hypervisor. It moves backup data from the VM disks to the repository.
- **iPXE**: a network boot program. IBM runs a script you supply, and the script can fetch an installer from a web address.
- **Pensando DSC**: the AMD network card in these servers. Linux drives it with the `ionic` driver.
- **PCI interface and VLAN interface**: the two kinds of network interface on a VPC bare metal server. A PCI interface looks like a physical NIC. A VLAN interface is a tagged child of a PCI interface with its own VPC address.
- **CBT**: changed block tracking. The hypervisor reports which disk blocks changed, so an incremental backup reads only those.
- **PCD**: Platform9 Private Cloud Director.
- **UHAPI**: the Veeam Universal Hypervisor API plug-in. Veeam uses it for Platform9 and VergeOS.
- **VNI**: virtual network interface. The VPC object that carries one address on a VLAN attachment.

## HPE Morpheus VM Essentials (VME)

The verdict is feasible with caveats. The hypervisor ran on VPC bare metal in a lab, and HPE will not support production on this hardware. VBR has not backed it up.

### Install route

The lab used the stock Ubuntu 24.04 image, then HPE's `.deb` package from HPE's ISO, then the VME Manager qcow2 appliance. HPE's bootable installer ISO was not used. The lab ran VME 8.1.2 on the `mx2-metal-96x768` profile. <!-- ev: vme-route -->

### Blockers

The servers are not on HPE's compatibility list, so HPE support for hypervisor faults is limited. <!-- ev: vme-blockers -->

### Storage

The lab used one NFS share from File Storage for VPC. Veeam needs at least one Active datastore of type Directory, NFS or GFS2 in each cluster ([Veeam, VME platform support](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hpe_vme.html)), so NFS meets it. Ceph-based layouts were not used. <!-- ev: vme-storage -->

### Guest networking

The lab used five PCI interfaces, an Open vSwitch bridge on the workload interface with spoofing on, and VLAN attachments for guests that need their own VPC address. Morpheus's own VXLAN overlay did not work on VME 8.1.2. <!-- ev: vme-network -->

### VBR 13.1

The plug-in is Veeam Plug-in for HPE Morpheus VM Essentials. It supports VME and Morpheus Enterprise 8.0.13-2 to 9.0.X, host agent 3.1.3 or later, and `morpheus-ws-node` 3.3.19-1 or later ([Veeam, VME requirements](https://helpcenter.veeam.com/docs/vbr/userguide/hpe_system_requirements.html)). The lab's 8.1.2 is inside that range. Workers need a VME cluster. <!-- ev: vme-plugin -->

The limits are listed on Veeam's page ([Veeam, VME limits](https://helpcenter.veeam.com/docs/vbr/userguide/hpe_limitations.html)): no replication, no backup of the manager VM or worker VMs, no backup of VMs created by hand with libvirt, NBD mode not supported between clusters, unique VM names needed, and no IPv6. VBR 13.1 adds application-aware processing and VirtIO driver injection ([Veeam, What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)). <!-- ev: vme-limits -->

Veeam 13.1 says the VME plug-in is included by default. A lab note for VBR 13.0.1 says it was a separate download. <!-- ev: vme-plugin-included -->

## Proxmox VE lab results

VBR 13.1 backed up and restored a VM on Proxmox VE 9.2.2. The host was a VPC bare metal server of profile `mx3-metal-16x128` in zone `eu-de-1`. <!-- ev: pve-run -->

The official Proxmox VE 9.2 installer, started by iPXE and an answer file, saw the Pensando network card (driver `ionic`) and the NVMe disk, and installed. VBR 13.1.2.57 with Proxmox plug-in 13.4.1.3 accepted the host. Capacity in zone `eu-de-3` failed first, so the server was created in `eu-de-1`. <!-- ev: pve-install --> <!-- ev: pve-capacity -->

A guest got its own VPC address through a VLAN 100 interface and reached the Veeam server with no address translation. The Veeam worker VM needs a static address, and the host needs its own VLAN 100 interface so the worker can reach the Proxmox API. Without that interface the first backup failed. <!-- ev: pve-network -->

The full backup processed 30 GB, transferred 4.7 GB, and took 6 min 13 s at 236 MB/s. An incremental after 200 MB of new data transferred 201.8 MB in 2 min 37 s. Restore to a new VM, restore to the original VM and guest file restore all passed. A restored VM can rename its network card from `eth0` to `ens18`, so its saved network setting does not apply. <!-- ev: pve-backup -->

VBR accepted an iPXE install as an installation with the official ISO image. No Veeam statement says so. <!-- ev: pve-official-iso -->

Steps, figures and tutorials are in the `proxmox-on-vpc` repository: `FINDINGS.md` and the tutorials in `docs/tutorials/` (install parts 1 and 2, back up with Veeam, restore with Veeam). <!-- ev: pve-repo -->

## Proxmox VE install route, storage and plug-in

### Install route

Proxmox documents three routes to an install. The first is the official installer over iPXE. Proxmox documents PXE boot for its automated installer: `proxmox-auto-install-assistant prepare-iso --pxe` produces a `vmlinuz` and `initrd.img`, and `--pxe-loader ipxe` makes an iPXE snippet. The answer file can be fetched over HTTP ([Proxmox, Automated Installation](https://pve.proxmox.com/wiki/Automated_Installation)). This fits IBM's iPXE user-data route. Proxmox VE 9.1 ships kernel 6.17.2 and 9.2 ships 7.0 ([Proxmox, Roadmap](https://pve.proxmox.com/wiki/Roadmap)). The Linux kernel documents the Pensando `ionic` driver ([kernel.org, ionic](https://docs.kernel.org/networking/device_drivers/ethernet/pensando/ionic.html)). <!-- ev: pve-install-options -->

The second is a Debian 13 stock image plus Proxmox packages. Proxmox documents this and calls the ISO the recommended path ([Proxmox, install on Debian 13](https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie)). Debian 12 and 13 exist as stock bare metal images. Veeam supports only Proxmox "installed using the official ISO image" ([Veeam, Proxmox requirements](https://helpcenter.veeam.com/docs/vbr/userguide/pve_system_requirements.html)), so a Debian-based install is outside Veeam's stated support. <!-- ev: pve-debian -->

The third is a custom image. It needs a UEFI image with the Pensando driver. <!-- ev: pve-custom-image -->

### Blockers

IBM has not validated Proxmox VE on bare metal. <!-- ev: ibm-not-validated -->

### Storage

Local ZFS or LVM-thin can use the `d` profile NVMe. NFS is shared and supports snapshots on qcow2 ([Proxmox, Storage](https://pve.proxmox.com/wiki/Storage)). Veeam needs at least one file-level storage, and workers need file-level storage that supports snapshots ([Veeam, Proxmox requirements and limits](https://helpcenter.veeam.com/docs/vbr/userguide/pve_limitations.html)). NFS or a local directory fits. <!-- ev: pve-storage -->

### Guest networking

Proxmox uses a Linux bridge `vmbr0` ([Proxmox, install on Debian 13](https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie)). A VLAN-tagged uplink under the bridge, with one VPC VLAN interface for each VM, is the layout a related project (VVM) uses. VBR 13.1 can assign a VLAN tag to the worker VM and to restored VMs ([Veeam, What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)). <!-- ev: pve-network-design -->

### VBR 13.1

The plug-in is Veeam Plug-in for Proxmox VE, release 4, build 13.4.0.300, with VBR 13.1.0.411 or 13.1.1.18 and a worker on Veeam JeOS 9.6. It supports Proxmox VE 8.2 to 9.2 on x86-64 ([Veeam, Proxmox requirements](https://helpcenter.veeam.com/docs/vbr/userguide/pve_system_requirements.html)). VBR 13.1 adds replication, a full Web UI and VirtIO injection. Instant Recovery to Proxmox is experimental. <!-- ev: pve-plugin -->

The limits are: no LXC containers, no templates, iSCSI and passthrough disks skipped, no BTRFS, cluster nodes added one by one, no IPv6, and Proxmox must reach the backup server without NAT ([Veeam, Proxmox limits](https://helpcenter.veeam.com/docs/vbr/userguide/pve_limitations.html)). <!-- ev: pve-limits -->

## Platform9 hosting and network

The verdict for hosting is feasible with a workaround. Platform9 Private Cloud Director (PCD) ran on a VPC bare metal server in `eu-de`. <!-- ev: p9-run -->

### Management plane and host

The management plane was Platform9 Community Edition 2026.8-478 on one VSI. It is free, has a single node and is not for production. The install took about 12 minutes. A production self-hosted plane needs 3 servers and a sales key. <!-- ev: p9-mgmt -->

The bare metal host onboarded to the management plane with the hypervisor, storage and image roles, all applied and online. <!-- ev: p9-host -->

### Install route and blockers

Hosts run Ubuntu 24.04 or Platform9 OS (Rocky Linux 10.2). Ubuntu 22.04 support ends in the April 2027 release ([Platform9, pre-requisites](https://docs.platform9.com/private-cloud-director/getting-started/pre-requisites)). IBM's 24.04 bare metal image is the minimal one, which Platform9 does not list as supported. Onboarding succeeded after packages were added. <!-- ev: p9-os --> The Platform9 page lists x86 only, 8 vCPU, 16 GB RAM and 250 GB local disk per host. It does not mention bare metal clouds or IBM, so Platform9 makes no support statement for VPC. The management plane is SaaS-hosted (outbound port 443), self-hosted with its own prerequisites, or the free Community Edition. Veeam needs PCD 2026.4-46 or later. <!-- ev: p9-blockers -->

### Storage

Veeam needs Cinder volumes with snapshots. A Cinder NFS backend on a File Storage for VPC share worked, and a VM booted from it. A snapshot of an in-use volume needs Force Snapshot. Block volumes do not attach to bare metal. Local LVM is for labs only, according to Platform9. <!-- ev: p9-storage -->

### Guest networking

A guest is reachable only when it has its own VLAN attachment on the host, with its own VNI and a reserved IP, and a Neutron port whose fixed IP equals that reserved IP. VPC learns one guest MAC per VNI, so a second guest on a shared attachment gets no traffic. The host network link must be toggled after each new attachment. A guest reached the Veeam server with no address translation. <!-- ev: p9-network -->

Platform9's Veeam page says the proxy appliance (PVP) and the workers need DHCP on the PCD network, and must be on Veeam's network or routed to it. Both are guests, so each needs an address that VPC delivers to. The PCD DHCP pool matched the reserved VPC addresses, and the PVP and the worker both got addresses. Veeam cannot set a static IP on a Platform9 worker, so the worker's address comes from PCD DHCP. Guests resolve names through the VPC resolvers 161.26.0.7 and 161.26.0.8, where private DNS zones are visible. <!-- ev: p9-dhcp -->

## Platform9 backup and restore with Veeam

The verdict for backup and restore is feasible with caveats. VBR 13.1 backed up and restored a VM on PCD in `eu-de`. <!-- ev: p9-backup-run -->

### Results

The full backup took 7 min 18 s, reading 11 GB and sending 5.1 GB. After a 50 MB change, the second run took 8 min 48 s and sent 0.06 GB. Restore as a new VM took 4 min 37 s on the second attempt. Guest file restore passed. VBR reached the proxy appliance at 10.250.2.165 on TCP 443. VBR added the manager and ran the worker test against the worker at 10.250.2.162. <!-- ev: p9-backup --> <!-- ev: p9-worker-reported -->

Steps, evidence and figures are in the Platform9 on VPC pages on commsology.com. Feature-by-feature results are in [Which Platform9 features work on IBM Cloud VPC](https://www.commsology.com/platforms/platform9/). <!-- ev: p9-repo -->

### VBR 13.1 plug-in and limits

The plug-in is Veeam Plug-in for Universal Hypervisor API (UHAPI), build 13.1.0.191. It supports Platform9 2026.4 or later ([Veeam, UHAPI requirements](https://helpcenter.veeam.com/docs/vbr/userguide/uh_system_requirements.html)). The limits for Platform9 only are: no static IP for workers, no host affinity for workers, no CBT, no restore to the original VM (restore as a new VM), and a restored VM always powers on. The general UHAPI limits are no application-consistent backup and one job per VM ([Veeam, UHAPI limits](https://helpcenter.veeam.com/docs/vbr/userguide/uh_limitations.html)). <!-- ev: p9-plugin -->

Without CBT, each incremental scans the full disk, and the run time in the lab did not fall. <!-- ev: p9-no-cbt -->

Further limits appeared in the lab. Jobs and restores run from the VBR console only, and no PowerShell or REST route was found. A restore needs a free guest address with its own VLAN attachment. The tenant quota had to go from 20 to 40 cores. A backup leaves a snapshot layer on the disk, and a failed restore left a volume behind. <!-- ev: p9-lab-limits -->

## Platform9 migration and platform features

Two further lab runs covered migration from vSphere and the platform features that guests use. <!-- ev: p9-extra-runs -->

### Migration from vSphere with vJailbreak

A cold migration of an 11 GB Ubuntu 22.04 VM from vSphere into Platform9 on VPC took 7 min 1 s. A hot migration of a second clone took 7 min 8 s. The cold VM was reachable on TCP 22. <!-- ev: p9-vjailbreak -->

Both migrations needed changes that the vJailbreak documentation does not state. The ESXi host name must resolve, and a private DNS zone was used. The vJailbreak VM needs a reboot to flush its DNS cache. The VDDK must be uploaded for Standard Copy. The Platform9 user needs an admin role on the tenant. Both migrations also left an empty netplan file in the guest, which blocks guest networking until it is fixed. It appeared on the first migration and was reproduced on the second. Each migrated VM also needs its own VLAN attachment. Steps are in the [Platform9 on VPC pages](https://www.commsology.com/platforms/platform9/). <!-- ev: p9-vjailbreak-changes -->

### Guests, public address, load balancer and features

A guest on its own VLAN attachment resolved the private DNS zones, and reached the Platform9 management VSI, vCenter, ESXi, the host and the internet through the subnet's public gateway. A VPC machine reached the guest on TCP 22, so traffic works both ways. <!-- ev: p9-reach -->

A VPC floating IP on the guest's virtual network interface worked, and the guest saw the client's real source address. A VPC private load balancer with two guests as IP members worked, with round robin and health checks. <!-- ev: p9-fip-lb -->

A client must be allowed by both layers, the Platform9 tenant security group and the VPC security group. With only the VPC rule the packet reached the host and the guest did not answer. <!-- ev: p9-sg -->

Resize, snapshot and power actions worked on one host. The browser console fails until the browser accepts the host's noVNC certificate on port 6080. DNS as a service stays unavailable until a hypervisor has the DNS role. An overlay network cannot get a gateway through the VLAN network, because it is not an external network. <!-- ev: p9-features -->

Ordering a second bare metal host failed. Twenty profiles in `eu-de-3` returned `cannot_start_capacity`, and the Proxmox lab's second host failed the same way. A second host must be in the same zone as the guest subnet. <!-- ev: p9-second-host -->

## Next steps

- Read the platform limits that apply to every hypervisor: [page 43, plan VBR 13.1 backup on VPC bare metal](43-other-hypervisors-on-vpc.md).
- Read the assessment of the six hypervisors without a run: [page 43b, desk-study hypervisors](43b-desk-study-hypervisors-on-vpc.md).

## Where these come from

- HPE VME and Veeam: [Veeam, VME platform support](https://helpcenter.veeam.com/docs/vbr/userguide/platform_support_hpe_vme.html), [Veeam, VME requirements](https://helpcenter.veeam.com/docs/vbr/userguide/hpe_system_requirements.html), [Veeam, VME limits](https://helpcenter.veeam.com/docs/vbr/userguide/hpe_limitations.html)
- Proxmox: [Automated Installation](https://pve.proxmox.com/wiki/Automated_Installation), [Roadmap](https://pve.proxmox.com/wiki/Roadmap), [Install on Debian 13](https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie), [Storage](https://pve.proxmox.com/wiki/Storage), [kernel.org, ionic](https://docs.kernel.org/networking/device_drivers/ethernet/pensando/ionic.html)
- Veeam and Proxmox: [requirements](https://helpcenter.veeam.com/docs/vbr/userguide/pve_system_requirements.html), [limits](https://helpcenter.veeam.com/docs/vbr/userguide/pve_limitations.html)
- Veeam and Platform9: [UHAPI requirements](https://helpcenter.veeam.com/docs/vbr/userguide/uh_system_requirements.html), [UHAPI limits](https://helpcenter.veeam.com/docs/vbr/userguide/uh_limitations.html)
- Veeam: [What's New, Hypervisor Protection](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html?ver=13)
- Platform9: [Pre-requisites](https://docs.platform9.com/private-cloud-director/getting-started/pre-requisites), the [Platform9 on VPC pages](https://www.commsology.com/platforms/platform9/)
