# Check VBR security with the Veeam ONE Threat Center

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

The Veeam ONE Threat Center scored the lab, listed VBR's 38 security checks and the malware found in a Hyper-V backup, and followed one fixed check.

Time: 30 minutes.

![Architecture diagram: on the VBR server vbr131-ga-srv-01 in my-vpc, VBR's Security & Compliance analyser ran 38 checks, 20 passed and 18 not implemented; after Linux hosts were set to be trusted only by known keys, a rerun gave 22 passed and 16 not implemented. Veeam ONE data collection read 22 and 16 through the REST API after a collection started through the API. The drill-down report Backup Security & Compliance showed 16 not implemented, while the Threat Center scorecard tile, 41.3% High Risk, still showed 20 and 18 after 14 minutes. VBR malware detection, from the test files of page 59, marked 2 of 28 restore points of vbr-hv-win01 infected and 8 suspicious, shown in the Malware Detection report and the Threat Center widgets with RPO anomalies, SLA compliance of 83.72% and no Intelligent Diagnostics issues.](../images/overview/veeam-one-threat-center.drawio.svg)

Diagram: where the Threat Center's numbers come from. [Download the editable SVG](../images/overview/veeam-one-threat-center.drawio.svg). It opens in draw.io.

## Terms used in this page

- **Veeam Threat Center**: the home page of the Veeam ONE Web Client. It scores the backup estate and shows malware detections, RPO anomalies and SLA compliance.
- **Data Platform Scorecard**: the Threat Center's overall score, the average of four parts: platform security compliance, data recovery health, data protection status and backup immutability.
- **Security & Compliance analyser**: a VBR feature that checks the backup server and VBR settings against a fixed list of 38 security settings, once a day and on demand.
- **Intelligent Diagnostics**: Veeam ONE's matching of VBR logs against known issues, with remediation when a match is found.

## Pass conditions

- The Threat Center shows the VBR server's security checks and the malware detections from VBR.
- A check fixed on VBR shows as passed in Veeam ONE.

## Before you begin

- Veeam ONE with VBR added as a data source ([page 68](68-veeam-one-setup.md)).
- Malware events in VBR. Here they come from the ransomware test files in `vbr-hv-win01` on [page 59](59-hyper-v-copy-malware.md).

## Step 1: Read the Threat Center

Sign in to the Web Client; the **Threat Center** is the first page. The lab scored 41.3%, **High Risk**:

![Veeam Threat Center: Data Platform Scorecard 41.3% High Risk with Platform Security Compliance 52.6%, Data Recovery Health 64.3%, Data Protection Status 23.1%, Backup Immutability Status 25%; Malware Detections 2 infected and 8 suspicious restore points; RPO Anomalies; SLA Compliance 83.72%](../images/veeam-one/72-threat-center.png)

The score is low because this is a test lab: most VMs on the shared Hyper-V cluster have no backup, only two repositories are immutable, and the server keeps services that the security checks want off. The widget settings show what the scorecard is made of:

![Edit Widget: Platform Security Compliance, Data Recovery Health, Data Protection Status, Backup Immutability Status; infrastructure objects Veeam Backup & Replication](../images/veeam-one/72-scorecard-widget-settings.png)

<!-- ev: threat-overview -->

## Step 2: List the VBR security checks

The REST API returns the checks Veeam ONE read from VBR:

```powershell
# $h is the token header from page 68, step 5
$tok = Invoke-RestMethod https://localhost:1239/api/token -Method Post -SkipCertificateCheck -Body @{grant_type='password'; username='VBR131-GA-SRV-0\Administrator'; password=$pw}
$h = @{Authorization = "Bearer $($tok.access_token)"}
Invoke-RestMethod https://localhost:1239/api/v2.3/vbr/backupServers/bestPractices -SkipCertificateCheck -Headers $h
```

There are 38 checks in two groups: 16 for the backup server's operating system and 22 for VBR's own settings. Twenty passed. Among the 18 not implemented are WinRM and Remote Desktop still running, no MFA for the backup console, no encrypted configuration backup, and unknown Linux servers trusted automatically. WinRM and Remote Desktop are how this lab is run, so those two stay as they are. <!-- ev: threat-checks -->

## Step 3: Fix one check and rerun the analyser

Set VBR to accept only Linux servers whose keys are already known, then run the analyser:

```powershell
Set-VBRLinuxTrustedHostPolicy -Type KnownHosts
Start-VBRSecurityComplianceAnalyzer
Get-VBRSecurityComplianceAnalyzerResults | Group-Object Status
```

```text
Count Name
----- ----
   22 Ok
   16 Violation
```

Two checks changed from the previous daily run: `ManualLinuxHostAuthentication`, from the policy change, and `ImmutableOrOfflineMediaPresence`, because the immutable Object Storage repository of [page 67](67-cos-immediate-copy-capacity-encryption.md) was added since. <!-- ev: threat-fix -->

## Step 4: See the change in Veeam ONE

Start a data collection through the REST API, so Veeam ONE does not wait for its schedule:

```powershell
Invoke-WebRequest https://localhost:1239/api/v2.3/dataCollection/start -Method Post -SkipCertificateCheck -Headers $h -ContentType 'application/json' -Body '{}'
```

Within a minute, the best practices endpoint returned 22 passed and 16 not implemented. In the Threat Center, the details icon of **Platform Security Compliance** opens the **Backup Security & Compliance** report, which showed 16 not implemented:

![Backup Security & Compliance report: Total backup servers 1, Not implemented 1; Missed Security & Compliance Checks: Not implemented 16](../images/veeam-one/72-security-compliance-summary.png)

The scorecard tile itself still showed 20 passed and 18 not implemented 14 minutes later, and showed 57.9% (22 of 38) about 55 minutes after the change, with the overall score up from 41.3% to 42.6%. Read the report, not the tile, right after a change:

![Threat Center later: Data Platform Scorecard 42.6%, Platform Security Compliance 57.9%](../images/veeam-one/72-scorecard-refreshed.png) <!-- ev: threat-fix -->

## Step 5: Look at the malware detections

In **Malware Detections**, choose **View Details**. The **Malware Detection** report counts 20 analysed workloads and 28 analysed restore points; 2 restore points are infected and 8 suspicious:

![Malware Detection report: Malware-analyzed workloads 20, infected 1, suspicious 1; restore points 28, infected 2, suspicious 8](../images/veeam-one/72-malware-detection.png)

**Report Data** names the workload: `vbr-hv-win01`, whose backups hold the Locky test files from page 59:

![Malware Details - Workloads: vbr-hv-win01 with 8 restore points at 100% anomalies, suspicious, and 4 restore points at 50%, infected](../images/veeam-one/72-malware-data.png)

<!-- ev: threat-malware -->

## Step 6: Check Intelligent Diagnostics

Choose **Intelligent Diagnostics** under **Monitoring**. It was on for the one VBR server and had found no critical issue in the last month:

![Intelligent Diagnostics: Detected Critical Issues 0 of 0, Backup Servers with Disabled Intelligent Diagnostics 0 of 1, Alarms by Day all zero](../images/veeam-one/72-intelligent-diagnostics.png)

<!-- ev: threat-diagnostics -->

## What was found

- **The Threat Center reads VBR's own security analyser**, so a fix made in VBR shows in Veeam ONE after the next analysis and data collection.
- **The drill-down report updates before the scorecard tile.** The tile kept the old counts for at least 14 minutes and had refreshed after about 55.
- **Malware events from VBR's scans appear per workload and restore point**, with the infected and suspicious counts.
- **Some checks conflict with how a server is run.** Turning off WinRM and Remote Desktop would pass two checks and stop remote administration.

## Limits of this test

- The child alarms of `Backup server security & compliance state` stayed at 18 during the test; when they clear was not checked.
- Intelligent Diagnostics updates its known-issue package from the internet; the update was not run.

## Next steps

- Clean up: set the Linux host policy back with `Set-VBRLinuxTrustedHostPolicy -Type All` if other tests need new Linux servers trusted automatically.
- Next: notifications and features that need an outside service.
- Back to [page 71](71-veeam-one-business-view.md) for Business View.

## Where these come from

- [About Veeam ONE Monitor](https://helpcenter.veeam.com/docs/one/monitor/about.html)
