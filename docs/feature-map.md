# Map Veeam features for ROVS VMs to IBM Cloud VPC services

<!-- evidence: cited -->

Which Veeam features work for ROVS VMs, which IBM Cloud VPC service each uses, and the page of this guide that shows it, with limits and untested features.

![VBR on a Windows VSI backs up ROVS VMs through a proxy pod in the cluster. Backups go to a File Storage for VPC share, a Linux VSI or an Object Storage bucket.](../images/overview/feature-map.drawio.svg)

Diagram: the services that every feature in the tables depends on: the cluster, the VSI and the three repository types. [Download the editable SVG](../images/overview/feature-map.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are the services that the features in the tables depend on; the page creates nothing.

1. The backup server, VBR on a Windows VSI.
2. A File Storage for VPC share, used as an NFS repository.
3. A Linux VSI, used as a repository.
4. An Object Storage bucket, used as a repository.

## Terms used in this page

- **ROVS**: Red Hat OpenShift Virtualization Service on IBM Cloud. A managed OpenShift cluster that runs VMs next to containers.
- **VBR**: Veeam Backup & Replication, the backup server software. In this guide it runs on a Windows VSI.
- **VSI**: virtual server instance, an IBM Cloud VPC virtual machine.
- **Repository**: the place where Veeam stores backup files. Here it is a File Storage for VPC share, a Linux VSI or an Object Storage bucket.
- **Restore point**: one backup of a VM at one moment. A backup chain is the full backup plus the increments that depend on it.
- **Object lock**: an S3 setting on an Object Storage bucket that stops anyone from deleting or changing an object until its retention date passes.
- **CBR**: context-based restrictions, the IBM Cloud rules that limit which network addresses can reach a service, such as the cluster API.
- **Works for ROVS VMs**: Yes means a run of this guide completed it for a ROVS VM. Yes with limits means it completed with the limit named in the cell. No means the console or Veeam does not offer it for ROVS VM backups. Not tested means no page of this guide records a run of it.

## How to read the tables

Veeam protects ROVS VMs with the Veeam Plug-in for KubeVirt. A proxy pod in the cluster takes a volume snapshot of each VM disk, and a data mover pod copies the data to a repository. The backup server runs on a VSI in the cluster's VPC. The VSI, the repository and the network rules are the IBM Cloud services that every row below depends on. [Reference architecture for Veeam backup on ROVS](00-reference-architecture.md) draws the whole design.

Two limits apply to every row. The console is the only way to create and start jobs and restores for ROVS VMs: PowerShell and the REST API could not start a job ([page 40](40-backup-during-cluster-disruptions.md)). The plug-in does not back up vTPM state, persistent EFI variables, Filesystem-mode disks, shared volumes, Secret or ConfigMap disks, or PVC names over 128 characters. The job refuses some of these and silently skips others ([page 36](36-documented-limits.md)).

## Back up

Table 1. Back up features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Backup job with incremental backups: a scheduled job that copies each VM, then only the changed data | VSI for the backup server; File Storage for VPC share (NFS) as repository | Yes. A share created without an IOPS value ran at 100 IOPS and limited the job | [08](08-first-backup-job.md), [02](02-provision-nfs-and-cos.md) |
| Full backups: an active full on demand, or a synthetic full on a schedule | File Storage for VPC share | Yes | [11](11-full-backups.md), [26](26-chains-and-quiescence.md) |
| Namespace job: one job that selects a whole namespace so new VMs join it | VSI | Yes with limits: a new VM joins after a cluster rescan | [14](14-automatic-discovery.md) |
| VeeamZIP: a one-off full backup without a job | VSI; File Storage for VPC share | Yes | [13](13-veeamzip.md) |
| Backup of running, stopped, resized and hot-plugged VMs | ROVS storage snapshots | Yes with limits: a disk hot-plugged and not written to the VM spec is not backed up | [23](23-vms-that-change-during-backup.md), [35](35-vm-matrix.md) |
| Backup of 100 VMs in one job | VSI sizing | Yes. Concurrency follows the server's Max concurrent tasks | [37](37-scale-tests.md), [00a](00a-vsi-sizing-and-why-a-vsi.md) |
| Backup when the cluster is disrupted | ROVS and its storage | Yes with limits: a job fails when the proxy pod ends, and the next run is a full backup | [40](40-backup-during-cluster-disruptions.md) |
| Backup of a VM that a DR hub protects | ROVS | Not tested: the lab has no DR hub | No page |

## Keep copies and retention

Table 2. Copies and retention features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Retention in days: how long restore points are kept | Repository | Yes with limits: days only; the oldest increment is merged into the full at the end of a run | [28](28-retention-health-check-gfs.md) |
| GFS retention: keep selected weekly and monthly fulls longer | Repository | Yes with limits: needs a periodic full; flags are set on full restore points | [16](16-gfs-retention.md), [28](28-retention-health-check-gfs.md) |
| Backup copy to a second repository: a second copy of the backups | File Storage for VPC share, or Object Storage | Yes | [12](12-backup-copy.md), [46](46-backup-copy-to-object-storage.md) |
| Scale-out repository with capacity tier: older backups move to cheap storage | File Storage for VPC share plus Object Storage | Yes: copy and move to Object Storage both work; the move policy moved an inactive chain and deleted it locally | [50](50-scale-out-repository.md), [80](80-sobr-move-capacity-tier.md) |
| Import of backups on a second backup server | Object Storage | Yes with limits: it needs the KubeVirt plug-in, and the Fedora guest did not boot on vSphere | [47](47-import-on-a-second-server.md) |

## Protect backups from deletion and ransomware

Table 3. Protection features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Immutable backups in Object Storage: backups that cannot be deleted before a date | Object Storage with versioning and object lock | Yes with limits: the lock ran 60 days against a 7-day job; the cause is unexplained | [32](32-cos-immutable-backup.md) |
| Backup copy to a locked bucket | Object Storage with object lock | Yes with limits: the bucket cannot be emptied until the lock ends, 30 days beyond the immutability period | [46](46-backup-copy-to-object-storage.md) |
| Hardened repository: a Linux repository whose backups cannot be deleted for a set time | Linux VSI, security groups, IAM | Yes with limits: deleting the VSI deletes the backups, so IAM must limit who can delete it; root on the server can clear the immutable attribute. Hyper-V backups: delete refused, fast-clone synthetic full, restore to another host | [45](45-hardened-repository.md), [81](81-hardened-repository-hyper-v.md) |
| Backup encryption: a password protects the backup data | Repository | Yes with limits: set on the repository; a rescanned backup needs its password; key management server not tried | [49](49-encrypted-backups.md) |
| Four-eyes authorization: a second administrator approves deletions | VSI | Yes with limits: held in the console, refused in PowerShell; a second administrator approved one deletion, rejected another and approved turning it off, in the console only | [48](48-four-eyes-approval.md), [82](82-four-eyes-second-admin.md) |
| Malware detection by inline entropy analysis, during backup | VSI | No. Veeam's inline scan list names no OpenShift Virtualization VMs, and encrypted files raised no alert | [22](22-malware-detection.md) |
| Scan Backup with YARA rules | VSI; a Linux mount server | Yes with limits: needs a Rocky Linux or RHEL mount server and ran on a Windows VM | [21](21-scan-backup.md) |

## Restore

Table 4. Restore features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Entire VM restore to a new name or the original location | VSI; ROVS storage | Yes with limits: a fixed MAC address is not kept | [09](09-restore-entire-vm.md), [29](29-restore-original-location.md), [23](23-vms-that-change-during-backup.md) |
| Restore to another namespace, storage class or network | ROVS storage and network | Yes | [30](30-restore-targets.md) |
| Restore after the namespace is deleted | ROVS | Yes with limits: the namespace must be created first | [34](34-restore-after-namespace-deletion.md) |
| Restore to a second ROVS cluster | VPC network, security groups | Not tested to completion: the second cluster had no network path to the backup server | [30](30-restore-targets.md) |
| Restore guest files: copy single files out of a backup | Linux mount server VSI | Yes with limits: Linux guests only were run; an XFS disk failed on an older mount server | [19](19-restore-guest-files.md), [31](31-restore-mount-linux.md) |
| Publish disks: mount backup disks read-only on a Linux server | Linux VSI | Yes with limits: see the XFS limit above | [17](17-publish-disks.md), [31](31-restore-mount-linux.md) |
| Export disks as VMDK, VHD or VHDX | Linux VSI | Yes | [18](18-export-disks.md) |
| Restore a vSphere VM backup to ROVS | VSI; ROVS | Yes with limits: the disk is on the `sata` bus | [39](39-moves-between-vsphere-and-rovs.md) |
| Instant Recovery of a ROVS backup to vSphere: start the VM from the backup file | VSI; VPC network | Yes with limits: needs a vCenter, open ports and vPower NFS; a ROVS Windows VM had no network adapter | [38](38-vsphere-instant-recovery.md), [39](39-moves-between-vsphere-and-rovs.md) |
| Restore of an encrypted backup | VSI | Yes with limits: needs the password after a rescan | [49](49-encrypted-backups.md) |
| Restore from the capacity tier | Object Storage | Yes, including a moved point with the performance tier unavailable | [50](50-scale-out-repository.md), [80](80-sobr-move-capacity-tier.md) |

## Check backups

Table 5. Backup checking features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Backup file health check: reads the backup files for damage | Repository | Yes | [15](15-health-check.md), [28](28-retention-health-check-gfs.md) |
| Secure Restore: scans a backup before a restore | VSI; a Linux mount server | Yes with limits: scanned the EFI partition only on a btrfs guest | [51](51-secure-restore-and-content-scan.md) |
| SureBackup content scan | VSI; a Linux mount server | Yes with limits: same btrfs limit, and the job still ended `Success` | [51](51-secure-restore-and-content-scan.md) |
| SureBackup full recoverability test: starts the VM in a virtual lab | None | No. Veeam offers only the content scan mode for these backups | [36](36-documented-limits.md) |
| Malware status in the REST API | VSI | Yes with limits: it reports the stored status and scans nothing | [51](51-secure-restore-and-content-scan.md) |

## Secure the backup server

Table 6. Backup server security features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Console MFA: a second sign-in factor | VSI | Yes with limits: it blocks PowerShell and REST for covered users, so scripts need a service account | [44](44-console-mfa-and-roles.md) |
| Roles: limit what each user may do | VSI | No for ROVS scope: OpenShift Virtualization is not in a role's workload lists | [44](44-console-mfa-and-roles.md) |
| Network rules for the backup server and repositories | Security groups, File Storage for VPC mount target | Yes | [00](00-reference-architecture.md), [01](01-provision-the-vsi.md) |
| Access to the cluster API | CBR zone | Yes. The first call failed until the client address was in the zone | [00a](00a-vsi-sizing-and-why-a-vsi.md) |
| Security & Compliance Analyzer: checks the server against a hardening list | VSI | Yes. Four checks showed Not implemented on the lab server | [22](22-malware-detection.md) |
| Configuration backup: saves the Veeam settings | Object Storage with object lock | Yes with limits: Veeam requires encryption first; MFA switched the job off | [33](33-config-backup-and-recovery.md), [44](44-console-mfa-and-roles.md) |

## Operate and automate

Table 7. Operations features

| Veeam feature | IBM Cloud service it uses | Works for ROVS VMs | Page |
|---|---|---|---|
| Job management: edit, disable, clone and delete jobs and backups | VSI | Yes | [25](25-job-management.md) |
| Guest quiescence: freeze the guest file system before the snapshot | ROVS (QEMU guest agent) | Yes with limits: one option; Linux guests with the agent running | [26](26-chains-and-quiescence.md) |
| Email, SNMP and syslog notifications | VSI; a mail or SNMP server | Not tested: the settings were read, and no server was configured | [27](27-notifications.md) |
| PowerShell and REST API: automate Veeam | VSI | No for jobs: `Start-VBRJob` failed and REST returned `Specify job of supported platform type.` Reads and restore-point publish worked | [40](40-backup-during-cluster-disruptions.md), [42](42-vkp-operations.md) |
| Proxy permissions, licences, upgrade and removal | ROVS | Yes with limits: the cluster role has more verbs than Veeam lists; deleted VMs hold licences for 31 days | [42](42-vkp-operations.md) |

## Features that do not apply or were not tested

Table 8. Features without a working result for ROVS VMs

| Veeam feature | Status | Reason |
|---|---|---|
| Instant Recovery to ROVS | No | The console asks for a registered VMware, Hyper-V or Nutanix host and offers no OpenShift Virtualization target ([page 20](20-instant-recovery.md)). |
| Guest processing and application-aware processing | No | Veeam documents no guest processing for the plug-in, and the job wizard has no such step ([page 36](36-documented-limits.md)). A backup is crash-consistent, or file-system-consistent for a Linux guest whose QEMU guest agent runs with quiescence on. Veeam cannot make it application-consistent or truncate SQL Server or Oracle logs through the plug-in ([page 26](26-chains-and-quiescence.md)). |
| SureBackup full recoverability | No | Veeam names only the content scan mode ([page 36](36-documented-limits.md)). |
| Inline malware scan | No | The plug-in is not on Veeam's list of scanned platforms ([page 22](22-malware-detection.md)). |
| Restore directly from tape | No | Veeam states that a ROVS VM must first be restored from tape to a repository. No tape was used ([page 36](36-documented-limits.md)). |
| Replication and continuous data protection (CDP) | No | Veeam's documentation lists neither for the plug-in. CDP copies VMware vSphere VMs, and Universal CDP copies machines, to a vSphere host or cluster, so no CDP target is an OpenShift cluster ([Universal CDP](https://helpcenter.veeam.com/docs/vbr/userguide/universal_cdp.html)). The 13.1 [What's New](https://helpcenter.veeam.com/docs/vbr/wn/hypervisor_protection.html) lists VM replication for other platforms and none for KubeVirt. Veeam's "offsite replication" for OpenShift VMs means backup copy jobs. No run was made, because no job type exists to run. Disaster recovery for ROVS VMs is a restore from a backup copy ([page 52](52-copy-to-second-region.md)). |
| Disaster recovery to a second region | Partly tested | A backup copy in Object Storage in eu-gb was restored without the primary repository ([page 52](52-copy-to-second-region.md)). Running ROVS VMs in a second region needs a ROVS cluster there and was not tested. Hyper-V VMs were replicated from eu-de to a DR host in eu-es, failed over with a re-IP rule to an eu-es address that the VBR server reached, and failed back ([page 76](76-hyper-v-dr-second-region.md)). |
| Veeam Software Appliance on a VSI | Not tested | VPC rejected its 256 GiB Hyper-V disk as a custom image ([page 41](41-appliance-as-vsi.md)). |

## Veeam ONE monitoring features

Table 9. Veeam ONE features

| Veeam feature | Status | Reason |
|---|---|---|
| Veeam ONE monitoring | Tested | Veeam ONE 13.1 installed unattended on the VBR server, using VBR's PostgreSQL for its reporting database, and collected data from VBR and a Hyper-V failover cluster ([page 68](68-veeam-one-setup.md)). The REST API reads data but cannot add a server. A custom alarm on a Hyper-V VM counter fired, and a remediation script ran automatically with alarm arguments ([page 84](84-veeam-one-custom-alarms.md)). |
| Veeam ONE alarms and remediation | Tested | Hyper-V event alarms and VBR job alarms fired, an alarm was resolved through the REST API, and a Run script action ran after approval ([page 69](69-veeam-one-alarms.md)). No predefined alarm watches the Hyper-V heartbeat. |
| Veeam ONE reports | Tested | Protected VMs, Job History and Active Checkpoints ran for VBR and Hyper-V, and a scheduled report was saved to a folder as a PDF, with a script after it ([page 70](70-veeam-one-reports.md)). Email delivery needs an SMTP server. |
| Veeam ONE Business View | Tested | A category with a naming rule grouped the 6 Hyper-V test VMs automatically, and a report scoped to the group listed only them ([page 71](71-veeam-one-business-view.md)). |
| Veeam ONE Threat Center | Tested | The Threat Center scored the lab, listed VBR's 38 security checks and the malware in a Hyper-V backup, and a check fixed in VBR showed as passed in the drill-down report; the scorecard tile lagged ([page 72](72-veeam-one-threat-center.md)). |
| Veeam ONE notifications and Veeam Intelligence | Tested, ServiceNow not tested | An alarm reached lab email, SNMP and syslog receivers, syslog also carried the audit trail, and Veeam Intelligence basic mode answered a product question ([page 73](73-veeam-one-notifications.md)). ServiceNow needs an instance. |

## Hyper-V backup and restore features

Table 10. Hyper-V backup and restore features

| Veeam feature | Status | Reason |
|---|---|---|
| Instant Recovery to Hyper-V, Nutanix or Proxmox | Partly tested | A Hyper-V host is registered and a Linux VM was recovered to it with Instant Recovery and migrated to production storage ([page 54](54-hyper-v-restores.md)). No Nutanix or Proxmox host was registered. A full VM restore to a second Hyper-V host with network mapping answered SSH there ([page 66](66-hyper-v-guest-network.md)). Instant Recovery of a Windows and a Linux VM with network adapters connected and mapped, and live migration of the Windows VM to production, worked ([page 78](78-hyper-v-instant-recovery-network.md)). |
| Hyper-V VMs on SMB 3 storage, off-host backup proxy | Partly tested | A non-clustered Linux VM on an SMB 3 share was backed up through its host and through an off-host proxy (both full runs about 3 minutes) and restored to the share. The proxy host had to be added to VBR as a Windows server as well as a Hyper-V server ([page 56](56-hyper-v-smb3-offhost.md)). A Scale-Out File Server role on the Hyper-V cluster was added to VBR as an SMB3 cluster, and a VM on its continuously available share was backed up on-host (2.6 minutes) and through an off-host proxy in another region (4.5 minutes); the cluster's own nodes could not write to that share, so the VM ran on a host outside the cluster ([page 83](83-hyper-v-sofs-offhost.md)). |
| Application-aware processing and guest file indexing of Hyper-V VMs | Partly tested | A Windows VM with no network was backed up application-aware with guest file indexing through PowerShell Direct, and a deleted guest file was restored to it the same way ([page 57](57-hyper-v-application-aware.md)). With SQL Server 2025 Express in a Windows guest, the application-aware backup truncated the transaction log, and Veeam Explorer for SQL Server exported the database from the backup with every row ([page 79](79-hyper-v-sql-server.md)); a restore straight into the guest over the network was not tested. Over a guest network, a Linux VM was also backed up application-aware over SSH once `hv_vss_daemon` was installed in the guest ([page 66](66-hyper-v-guest-network.md)). |
| VeeamZIP, quick backup, virtual disk restore and Linux file restore of Hyper-V VMs | Partly tested | A VeeamZIP and a quick backup of a Hyper-V VM worked, and one disk was restored as a VHDX file in 14 seconds ([page 58](58-hyper-v-disk-zip-quick.md)). A Linux helper host VSI mounted a Linux VM's backup and listed its files, but the copy out failed: a Windows target is refused, and a managed Linux target needs EPEL packages that a VSI with no internet access cannot download. Over a guest network, a deleted Linux file was restored into the VM, with the backup mounted on the VM itself ([page 66](66-hyper-v-guest-network.md)). |
| Backup copy with GFS, malware detection, YARA scan and secure restore of Hyper-V backups | Partly tested | A backup copy kept the first copy as a weekly GFS point, the guest index scan flagged planted ransomware files, a YARA rule found a marker file, and a secure restore aborted on the match ([page 59](59-hyper-v-copy-malware.md)). Windows Defender on the VBR server blocked the EICAR file in the mounted backup, so Veeam Threat Hunter reported no threats; the KB1999 exclusions were not tested. |
| SCVMM as the source of Hyper-V hosts | Tested | VBR added an SCVMM 2025 server after TCP 443 from SCVMM to VBR was opened, installed three Veeam services and .NET 10 on it, listed its cluster and hosts a second time with new IDs, and backed up a VM selected through SCVMM as a new full chain ([page 62](62-hyper-v-scvmm.md)). |
| Cross-platform restore between Hyper-V and vSphere | Tested | A Hyper-V backup of a Linux VM ran on vSphere through Instant Recovery and Quick Migration, and a vSphere backup of it ran on Hyper-V through Instant Recovery and migration ([page 63](63-hyper-v-xplat.md)). Full VM restore across platforms is refused. Instant Recovery to vSphere needs NFS from the ESXi hosts to the VBR server. The console wizard ran a vSphere backup on Hyper-V; its helper appliance got no IPv4 address on the default network, so VBR skipped the disk changes after about 10 minutes and the Linux guest still booted ([page 85](85-xplat-console-wizard.md)). |
| Hyper-V VM backup to an IBM Cloud VPC VSI | Tested | A disk exported from a Hyper-V backup became a VPC custom image and a VSI. The guest booted but had no network, because the Ubuntu installer left no netplan file and turned cloud-init off; after a DHCP netplan file was added offline to a copy of the boot volume, the VSI answered SSH with the original account and files ([page 64](64-hyper-v-to-vpc.md)). VBR has no restore target for IBM Cloud VPC. |

## Hyper-V replication and recovery features

Table 11. Hyper-V replication and recovery features

| Veeam feature | Status | Reason |
|---|---|---|
| Replication, planned failover and failback of Hyper-V VMs | Tested | A clustered Linux VM was replicated to a standalone Hyper-V host, failed over with a planned failover (about 2.5 minutes with no VM running) and failed back to the original VM ([page 55](55-hyper-v-replication.md)). A two-VM replica job was seeded from backups, ran application-aware for a Windows and a Linux guest, and failed over to its older restore point; the first undo failed and a second worked ([page 74](74-hyper-v-replica-seeding.md)). A replica failed back to a new VM on another cluster node, and the commit moved three jobs to the new VM; a permanent failover excluded the source from replication and removed the replica's restore points ([page 75](75-hyper-v-permanent-failover-failback.md)). |
| Backups of clustered Hyper-V VMs during node maintenance | Tested | A clustered VM was backed up with its node drained and while it live-migrated during the read, through the on-host proxy of the node that owned it; it was restored to the other node as a new cluster role, and over itself with the role registered again. A restore that kept the VM ID onto the other node left two VMs with one ID ([page 77](77-hyper-v-cluster-node-drain.md)). |
| Failover plans, unplanned failover and re-IP of Hyper-V replicas | Partly tested | A failover plan started two replicas in boot order with a 60-second delay, and an unplanned failover and both undos worked ([page 60](60-hyper-v-failover-plan.md)). Re-IP wrote the new address to the source adapter's registry key, but Windows in the replica used a new adapter device on DHCP, so the new address was not in use. Over a guest network, re-IP changed a fixed 10.10.1.34 to 10.10.1.35 at failover and the replica answered on it; re-IP does not change a DHCP address ([page 66](66-hyper-v-guest-network.md)). |
| SureBackup and SureReplica for Hyper-V | Partly tested | SureBackup booted three VMs from two Hyper-V backup jobs in a simple virtual lab with no proxy appliance; heartbeat and file validation passed ([page 61](61-hyper-v-surebackup.md)). Ping and script tests need a proxy appliance and were skipped. SureReplica is refused: replica machines are not supported by Hyper-V virtual labs. With a proxy appliance and a VPC route that sends the masquerade network to it, heartbeat, ping and validation passed ([page 66](66-hyper-v-guest-network.md)). |

## Encryption and capacity tier features

Table 12. Encryption and capacity tier features

| Veeam feature | Status | Reason |
|---|---|---|
| Encryption with a key from IBM Key Protect | No | VBR cannot add Key Protect as a KMS server: Key Protect refuses VBR's KMIP Query request with `operation is not supported`, and its KMIP adapter supports symmetric keys only, while Veeam requires asymmetric key support ([page 65](65-kms-key-protect.md)). |
| Capacity-tier encryption, immediate backup copy to Object Storage | Tested | An immediate backup copy job, created in the console, copied each new Hyper-V restore point to Object Storage 42 seconds after the backup; a capacity tier copied a backup encrypted with a password key 19 seconds after it ended ([page 67](67-cos-immediate-copy-capacity-encryption.md)). |

## Next steps

- Start with [Reference architecture for Veeam backup on ROVS](00-reference-architecture.md) to see where each service sits.
- Read [Check which ROVS VM settings Veeam backup refuses](36-documented-limits.md) before you plan which VMs to protect.

## Where these come from

- [Solution Architecture](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_architecture.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
- [About File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about)
