# Register the ROVS cluster and repositories in Veeam
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Add the ROVS cluster to Veeam Backup & Replication with the proxy route and token, then add the NFS share and the locked object bucket as repositories.

![The Veeam server registers the ROVS cluster through the proxy route and token, and adds two repositories: the NFS share vbr131-ga-nfs-repo and the object bucket vbr131-ga-cos-immutable.](../images/overview/06-register-the-cluster-and-repositories.drawio.svg)

Diagram: the cluster and the two repositories that the Veeam server knows after this page. [Download the editable SVG](../images/overview/06-register-the-cluster-and-repositories.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The cluster, registered in Steps 1 to 4.
2. The NFS repository, added in Step 5.
3. The object storage repository, added in Step 6.

## What you will learn

- How to register an OpenShift Virtualization cluster in the Veeam console.
- How to add an NFS repository and an immutable S3-compatible repository.
- Which error appears when automatic bucket creation is on, and how to clear it.

## Terms used in this page

- **Managed server**: a server that Veeam Backup & Replication controls. The ROVS cluster becomes one.
- **Service account token**: the secret that proves the backup server may call the proxy. It belongs to the service account `vkp`.
- **Gateway server**: the Veeam component that moves data between Veeam and an NFS share. Veeam can choose it automatically.
- **HMAC key**: an access key ID and secret access key pair for an S3-compatible service.

## Pass conditions

- The Apply page of the wizard shows `Successfully registered the Red Hat OpenShift Virtualization cluster` and `Successfully refreshed` for the cluster entities.
- The **Inventory** view lists the cluster `my-rovs-cluster` and its namespaces.
- **Backup Repositories** lists `vbr131-ga-nfs-repo` with 500 GB and `vbr131-ga-cos-immutable` as type S3-compatible.

## Before you begin

- The proxy from [Deploy the Veeam KubeVirt Proxy into the ROVS cluster](04-deploy-the-plug-in.md): its route host name and its token, in `state/vkp.env`.
- The plug-in from [Install the Veeam plug-in on the backup server](05-install-the-plug-in-on-the-server.md).
- The file share and bucket from [Provision NFS and object storage for Veeam backups on ROVS](02-provision-nfs-and-cos.md): the mount path in `state/nfs-repo.env`, and the bucket name, endpoint and HMAC keys in `state/cos.env`.
- A remote desktop session to the VSI, with the Veeam console open. Veeam documents no PowerShell or REST interface for these steps in this release, so all of them are console steps.

## Step 1: Open the Add Server wizard

In the Veeam console, open the **Backup Infrastructure** view. Select **Managed Servers**, click **Add Server** on the ribbon, select **Virtualization Platforms**, and select **Red Hat OpenShift Virtualization**. <!-- ev: wizard-launch -->

![The Virtualization Platforms window of the Add Server wizard in the Veeam console, with Red Hat OpenShift Virtualization in the list.](../images/vbr-console/07-add-server-virtualization-platforms.png)

## Step 2: Enter the route and a name

At the **Name** step, enter the host name of the proxy route in **DNS name or IP address**. Do not use the OpenShift console host name or an IP address, because the plug-in does not support them. Enter a **Friendly name** without spaces. **Max concurrent tasks** shows 4 by default. <!-- ev: wizard-name -->

![The Name step of the New Red Hat OpenShift Virtualization Server wizard, with empty DNS name and Friendly name fields and Max concurrent tasks set to 4.](../images/vbr-console/07-openshift-wizard-name.png)

## Step 3: Enter the token

At the **Credentials** step, add credentials with the user name `vkp` and the token from `state/vkp.env` as the secret. Paste the token yourself. Do not type it into a script. <!-- ev: wizard-credentials -->

After you click **Apply**, the backup server connects to the cluster and checks its TLS certificate. If the certificate is not installed on the backup server, a Certificate Security Alert asks you to continue. <!-- ev: wizard-certificate -->

## Step 4: Apply and check the inventory

Click **Apply**. The page lists two messages with green ticks, `Successfully registered the Red Hat OpenShift Virtualization cluster` and `Successfully refreshed Red Hat OpenShift Virtualization cluster entities`. Click **Next**, then **Finish**. <!-- ev: wizard-apply -->

![The Apply step of the wizard with two green messages: successfully registered the cluster and successfully refreshed its entities.](../images/vbr-console/07-apply-registered.png)

Open the **Inventory** view and expand **Red Hat OpenShift Virtualization**. The cluster `my-rovs-cluster` is listed with its namespaces. <!-- ev: inventory -->

![The Inventory view of the Veeam console with the cluster my-rovs-cluster and its namespaces under Red Hat OpenShift Virtualization.](../images/vbr-console/07-inventory-cluster-namespaces.png)

## Step 5: Add the NFS repository

In **Backup Infrastructure**, select **Backup Repositories** and click **Add Repository**. Select **Network attached storage**, then **NFS share**. Give the repository the name `vbr131-ga-nfs-repo`. For the share, enter the mount path from `state/nfs-repo.env`, which has the form `10.250.0.181:/<share path>`. Leave the gateway server on automatic selection. Click **Populate** to fill the path field, because the field is read-only. <!-- ev: nfs-repo -->

The apply log reports that the components already exist and that the repository is saved. The list shows the capacity 500 GB and the free space 500 GB. <!-- ev: nfs-list -->

VBR then asks `Change the configuration backup location to the newly created repository?` Click **No**. <!-- ev: nfs-config-backup -->

## Step 6: Add the object storage repository

Click **Add Repository** again. Select **Object storage**, then **S3 Compatible**, then **S3 Compatible** again. Use the name `vbr131-ga-cos-immutable`. Then enter these values: <!-- ev: cos-repo -->

- Service point: `https://s3.eu-de.cloud-object-storage.appdomain.cloud`
- Region: `eu-de`
- Credentials: the HMAC access key and secret key from `state/cos.env`. Paste them yourself.

At the **Bucket** step, pick the bucket from the list, create the folder `vbr131` with **New Folder**, and tick **Make backups immutable**.

With automatic bucket provisioning on, **Next** fails with `S3 error ... InvalidLocationConstraint ... Failed to create bucket` and offers to disable automatic provisioning. Click **Yes**. The bucket exists already, so Veeam needs no bucket creation. <!-- ev: cos-autoprovision -->

The repository is created. The list shows type S3-compatible, with capacity and free space `N/A`. <!-- ev: cos-list -->

![The Backup Repositories list with the default repository, the S3-compatible repository vbr131-ga-cos-immutable and the NFS repository vbr131-ga-nfs-repo at 500 GB.](../images/vbr-console/12-repositories-list.png)

## Next steps

- [Deploy test VMs that Veeam can back up on ROVS](07-deploying-test-vms.md)

## Where these come from

- [Step 1. Launch New Red Hat OpenShift Virtualization Server Wizard](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_add_server_launch.html)
- [Step 2. Specify Server Domain Name or IP Address](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_add_server_name.html)
- [Step 3. Enter Credentials](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_server_add_credentials.html)
