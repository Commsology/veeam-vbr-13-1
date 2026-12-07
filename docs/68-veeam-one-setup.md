# Install Veeam ONE 13.1 to monitor VBR and Hyper-V

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

Veeam ONE 13.1 installed unattended on the VBR server and collected data from VBR and a Hyper-V failover cluster within minutes of adding them.

Time: 75 minutes, including a 4.8 GB download and two restarts of the VBR server.

![Architecture diagram: in my-vpc, the VBR server vbr131-ga-srv-01 (10.251.0.4) runs Veeam Backup & Replication 13.1.2.57 and Veeam ONE 13.1.0.7940 side by side. Veeam ONE keeps its monitoring database VeeamONE in a SQL Server 2017 Express instance VEEAMSQL2017 installed from the Veeam ONE ISO, and its reporting database VeeamONEWarehouse in the PostgreSQL 17 server that VBR installed. Veeam ONE monitors VBR, where it adds the Veeam Analytics service, and the Hyper-V failover cluster S2D-BM-CLUSTER in my-hyperv-vpc, with two hosts and 14 VMs. Two items needed a workaround: an Edge policy on the server so the Web Client signs in as the current Windows user, and credentials created through the REST API because the API has no call to add a server.](../images/overview/veeam-one-setup.drawio.svg)

Diagram: Veeam ONE on the VBR server and its two data sources. [Download the editable SVG](../images/overview/veeam-one-setup.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Veeam ONE**: Veeam's monitoring and reporting product for VBR and for vSphere and Hyper-V. It raises alarms, keeps history and builds reports.
- **Data source**: a server Veeam ONE collects data from, here the VBR server and a Hyper-V failover cluster.
- **Veeam Analytics service**: a service Veeam ONE installs on each VBR server it monitors, to collect backup data and run remediation actions.
- **Web Client**: the browser interface of Veeam ONE, on port 1239. It holds the data source settings, dashboards and reports.
- **Veeam ONE Client**: the Windows interface of Veeam ONE, for alarms, the infrastructure tree and Business View.
- **Answer file**: an XML file of installation settings that `Veeam.Silent.Install.exe` reads for an install with no wizard.

## Pass conditions

- Veeam ONE installs on the VBR server with no wizard and uses the existing evaluation licence.
- The VBR server and the Hyper-V failover cluster are added as data sources, and data collection ends `Success` for both.

## Before you begin

- The VBR server `vbr131-ga-srv-01`, with the Hyper-V cluster `S2D-BM-CLUSTER` already registered in VBR ([page 53](53-hyper-v-hosts-and-first-backup.md)).
- At least 30 GB free on the system drive and 16 GB of memory. The server here has 32 GB of memory and 39 GB free on `C:`.
- A licence file that covers Veeam ONE. The VBR evaluation licence `E:\Install\veeam.lic` does; without a file, Veeam ONE installs as Community Edition.
- A desktop session on the server for the Web Client steps.

## Step 1: Download and check the ISO

Download the ISO on the server and compare its SHA256 hash with the value on the Veeam download page:

```powershell
curl.exe -L -s -o E:\Install\VeeamONE_13.1.0.7940.iso https://download2.veeam.com/VONE/v13/VeeamONE_13.1.0.7940.iso
(Get-FileHash E:\Install\VeeamONE_13.1.0.7940.iso -Algorithm SHA256).Hash
Mount-DiskImage E:\Install\VeeamONE_13.1.0.7940.iso
```

The file is 4.77 GB and the hash is `1C97A15EA413378A852B8DE2B5C4A5E0256C622D5A7C6315119A8F1698B53D74`, the published value. The installers on the ISO carry a valid signature from Veeam Software Group GmbH. <!-- ev: vone-download -->

## Step 2: Write the answer file

Copy `Setup\Silent\AnswerFiles\VO\VoAnswerFile_install.xml` from the ISO and set these properties. Remove every optional property you leave empty, as the file's own comments require.

| Property | Value | Why |
|---|---|---|
| `VO_LICENSE_FILE` | `E:\Install\veeam.lic` | The licence that covers Veeam ONE |
| `VO_SERVICE_USER`, `VO_SERVICE_PASSWORD` | `VBR131-GA-SRV-0\Administrator` and its password | The account the Veeam ONE services run under |
| `VO_SQLSERVER_INSTALL` | `1` | Installs SQL Server Express from the ISO for the database `VeeamONE` |
| `VO_POSTGRESQL_INSTALL` | `0` | VBR's PostgreSQL 17 already listens on port 5432 |
| `VO_POSTGRESQL_SERVER` | `localhost:5432` | The reporting database `VeeamONEWarehouse` goes there |
| `VO_INSTALLATION_TYPE` | `0` | Collects backup data and Hyper-V performance data |

Table: answer file properties that differ from the template.

The four `ACCEPT_*` properties are `1`. The answer file holds the service password in plain text, so delete it after the install. <!-- ev: vone-install -->

## Step 3: Run the unattended install

Run the installer as a local administrator, with no VBR job running:

```powershell
F:\Setup\Silent\Veeam.Silent.Install.exe /AnswerFile E:\Install\vone\ans.xml /LogFolder E:\Install\vone\logs
```

The first run installed the prerequisites in 4 minutes and stopped:

```xml
<event id="012" title="Reboot is required to finalize prerequisites installation.">
```

Restart the server and run the same command again. The second run installed SQL Server 2017 Express, the Veeam ONE services, the Web Client and the Veeam ONE Client in 22 minutes, and asked for a second restart:

```xml
<event id="013" title="Reboot is required to finalize the product installation.">
```

After the second restart, Veeam ONE listens on ports 1239, 2714, 2741, 2742 and 2805, and the VBR services start about 6 minutes after boot, because they are set to delayed start. <!-- ev: vone-install -->

## Step 4: Sign in to the Web Client

Open the Veeam ONE Client from the desktop and sign in as the current user. Its first start opens a notification settings wizard; cancel it for now. In the Proactive Support dialog, clear **Receive proactive support** to send no diagnostic data to Veeam. **Add Backup Server** in the client opens the Web Client in Edge.

**Log in as current user** in the Web Client opened a Windows sign-in prompt, because Edge sends Windows credentials only to sites that a policy allows. Allow the server's name, then reopen Edge:

```powershell
$k = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; New-Item $k -Force | Out-Null
Set-ItemProperty $k AuthServerAllowlist 'vbr131-ga-srv-0,localhost'
```

**Log in as current user** then signed in as `VBR131-GA-SRV-0\Administrator`. <!-- ev: vone-webclient -->

## Step 5: Store the credentials through the REST API

The Add Server wizard picks stored credentials. The REST API stores them from a script, so the passwords come from a file and are never typed:

```powershell
$pw = Get-Content '<path to a file that holds the Administrator password>'
$hvpw = Get-Content '<path to a file that holds the Hyper-V domain administrator password>'
$tok = Invoke-RestMethod https://localhost:1239/api/token -Method Post -SkipCertificateCheck -Body @{grant_type='password'; username='VBR131-GA-SRV-0\Administrator'; password=$pw}
$h = @{Authorization = "Bearer $($tok.access_token)"}
$b = @{type='Password'; userName='POC-S2D-BM\Administrator'; password=$hvpw; description='Hyper-V cluster S2D-BM-CLUSTER'} | ConvertTo-Json
Invoke-RestMethod https://localhost:1239/api/v2.3/credentials -Method Post -SkipCertificateCheck -Headers $h -ContentType 'application/json' -Body $b
```

The response carries the new `credentialsId`. Store one credential for the VBR server's local administrator and one for the Hyper-V domain administrator. The API has 298 operations, and none of them adds a server, so the next two steps use the Web Client. <!-- ev: vone-api -->

## Step 6: Add the VBR server

In the Web Client, open **Data Collection Overview**, the **Veeam Backup & Replication** tab, then **Data source** and **Add server**. The wizard offers five server types:

![Add Server dialog: Veeam Backup & Replication, Veeam Backup for Microsoft 365, VMware vSphere, VMware Cloud Director and Microsoft Hyper-V](../images/veeam-one/68-add-server-types.png)

Choose **Veeam Backup & Replication** and enter the server name. **Install Veeam Analytics Service** is on and cannot be cleared:

![Connection step: DNS name vbr131-ga-srv-0, server type Veeam Backup & Replication server, Install Veeam Analytics Service ticked and greyed out, port 443](../images/veeam-one/68-vbr-connection.png)

Select the VBR credential for the Veeam Analytics service. The wizard reports that the server's certificate is not trusted; the certificate is VBR's own self-signed one, so choose **Trust and Continue**:

![Untrusted Certificate dialog: security certificate of the server vbr131-ga-srv-0:443 is not trusted, with Trust and Continue](../images/veeam-one/68-vbr-certificate.png)

Select the same credential for backup monitoring, check the summary and choose **Finish**:

![Summary: vbr131-ga-srv-0, port 443, Veeam Backup & Replication server, Veeam Analytics Service enabled, credential VBR131-GA-SRV-0\Administrator](../images/veeam-one/68-vbr-summary.png)

The server appears with status `Processing`, Veeam Analytics `Installed`, and log analysis and remediation `Enabled`:

![Data Collection Overview: vbr131-ga-srv-0, Windows, Processing, Veeam Analytics Installed, Log Analysis Enabled, Remediation Enabled](../images/veeam-one/68-vbr-processing.png)

<!-- ev: vone-add-vbr -->

## Step 7: Add the Hyper-V failover cluster

Choose **Data source**, **Add server**, then **Microsoft Hyper-V**. The wizard offers an SCVMM server, a failover cluster or a single Hyper-V host. Choose **Failover Cluster**, enter `S2D-BM-CLUSTER.poc-s2d-bm.local` and select the Hyper-V credential. The cluster appears on the **Virtual Infrastructure** tab:

![Virtual Infrastructure tab: S2D-BM-CLUSTER.poc-s2d-bm.local, Hyper-V failover cluster, Processing, monitoring credentials POC-S2D-BM\Administrator](../images/veeam-one/68-hyperv-cluster.png)

<!-- ev: vone-add-hyperv -->

## Step 8: Check the data collection

Read the collection status through the REST API:

```powershell
Invoke-RestMethod https://localhost:1239/api/v2.3/dataCollection/status -SkipCertificateCheck -Headers $h
```

```text
progress status  tasksSuccess tasksWarning tasksFailed
-------- ------  ------------ ------------ -----------
     100 Success            2            0           0
```

Both data sources show `Connected`. Veeam ONE listed the cluster's 2 hosts and 14 VMs, and from VBR 7 VM backup jobs, 4 repositories, the scale-out repository and 10 backup proxies. Seven alarms fired in the first 25 minutes, among them `Potential malware in backups`, `Suspicious incremental backup size` and `Backup server security & compliance state`. The Veeam ONE Client shows the same jobs:

![Veeam ONE Client, Veeam Backup & Replication summary: VM Jobs Status with 12 Success and 1 Warning, Top Repository Servers by Used Space](../images/veeam-one/68-client-vbr-summary.png)

<!-- ev: vone-collect -->

## What was found

- **Veeam ONE and VBR run on one server.** Veeam ONE stored its reporting database in VBR's PostgreSQL 17 server and installed its own SQL Server 2017 Express for the monitoring database.
- **The unattended install needs two restarts**, one after the prerequisites and one after the product.
- **The REST API reads data but adds no server.** Data sources are added in the Web Client; credentials can be stored through the API.
- **The Web Client's "Log in as current user" needs Edge to trust the server name** for Windows sign-in.
- **Veeam ONE installs the Veeam Analytics service on VBR** whenever it adds a VBR server; the option cannot be cleared.

## Limits of this test

- Veeam ONE was installed on the VBR server only. A separate Veeam ONE server was not tested.
- The SCVMM server type was not added; the cluster was added directly.
- The licence is the VBR evaluation licence, which ends on 10 December 2026. Veeam ONE warned of the end date at first sign-in.

## Next steps

- Clean up: uninstall Veeam ONE, the Veeam Analytics service on VBR and the SQL Server instance `VEEAMSQL2017`. Drop the database `VeeamONEWarehouse` from VBR's PostgreSQL server, and delete the Edge policy `AuthServerAllowlist` and the ISO.
- Next, the alarms and Hyper-V monitoring, the reports, Business View and the Threat Center, each on its own page.
- Back to [page 67](67-cos-immediate-copy-capacity-encryption.md) for Object Storage copies.

## Where these come from

- [About Veeam ONE Monitor](https://helpcenter.veeam.com/docs/one/monitor/about.html)
- [About Veeam ONE Reporter](https://helpcenter.veeam.com/docs/one/reporter/about.html)
