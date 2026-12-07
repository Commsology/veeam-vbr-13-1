# Install the Veeam Plug-in for KubeVirt on the backup server
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Install the Veeam Plug-in for KubeVirt 13.1.0.431 on the Windows backup server with the silent installer, and check that its package and service exist.

![On the Windows backup server, the installer VeeamPluginKubeVirt_13.1.0.431.exe in E:\Install installs the package Veeam Plug-In for KubeVirt UI Extension 13.1.0.431, and the service VeeamKbvSvc runs. The plug-in must match the Veeam KubeVirt Proxy.](../images/overview/05-install-the-plug-in-on-the-server.drawio.svg)

Diagram: the installer, the package and the service on the backup server. [Download the editable SVG](../images/overview/05-install-the-plug-in-on-the-server.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The installer `VeeamPluginKubeVirt_13.1.0.431.exe`, downloaded to `E:\Install` and run silently (Step 1).
2. The package `Veeam Plug-In for KubeVirt UI Extension 13.1.0.431` (Step 2).
3. The service `VeeamKbvSvc`, `Running` (Step 2).

## What you will learn

- How to install the plug-in on the Windows backup server without a wizard.
- How to check the package and the service after the install.
- Which parts of a ROVS backup setup have PowerShell cmdlets in this release.

## Terms used in this page

- **Plug-in**: the Veeam Plug-in for KubeVirt. It lets Veeam Backup & Replication connect to OpenShift Virtualization clusters and protect their VMs.
- **Remote console**: a Veeam console installed on another machine that connects to the backup server.

## Pass conditions

- `bash scripts/06-install-plugin.sh` ends with `OK` and shows the package `Veeam Plug-In for KubeVirt UI Extension 13.1.0.431`.
- `bash scripts/06-check-plugin.sh` ends with `OK` and shows the service `VeeamKbvSvc=Running`.

## Before you begin

- The backup server from [Install Veeam Backup & Replication 13.1 on the VSI](03-install-veeam-backup.md).
- The Veeam KubeVirt Proxy from [Deploy the Veeam KubeVirt Proxy into the ROVS cluster](04-deploy-the-plug-in.md). The versions must match: proxy build 1.x.x with plug-in and Veeam Backup & Replication builds 13.1.x.xxx. <!-- ev: version-compat -->

## Step 1: Install the plug-in

Run the install script. It first checks whether the plug-in is already installed and stops if it is.

```bash
bash scripts/06-install-plugin.sh
```

The script does these things in order: <!-- ev: install-script -->

1. Downloads `VeeamPluginKubeVirt_13.1.0.431.zip` to `E:\Install` on the VSI, unless the file is there already, and extracts it.
2. Stops the Veeam console process on the VSI, if it is running.
3. Registers a scheduled task that runs the installer as Administrator with the options `/silent /accepteula /acceptthirdpartylicenses /acceptlicensingpolicy /acceptrequiredsoftware`.
4. Waits up to 15 minutes for the task to finish and prints its result code.
5. Runs the check script.

Veeam installs the plug-in on a Windows backup server with the `.exe` from the downloaded `.zip`. Its installer offers to install the Microsoft .NET Core Runtime if that is missing. A remote console does not need the plug-in. <!-- ev: install-doc -->

The installer `VeeamPluginKubeVirt_13.1.0.431.exe` ran silently and ended with exit code 0 in about 40 seconds. <!-- ev: install-run -->

## Step 2: Check the install

```bash
bash scripts/06-check-plugin.sh
```

The script reads the installed packages whose name contains `KubeVirt` and the services whose name or display name contains `Kbv` or `KubeVirt`. The package is `Veeam Plug-In for KubeVirt UI Extension 13.1.0.431` and the service `VeeamKbvSvc` is `Running`. <!-- ev: check-plugin -->

## Step 3: Know what has no cmdlets

The `Veeam.Backup.PowerShell` module in 13.1.2.57 has 1,691 cmdlets. None names KubeVirt, OpenShift or KBV. The Veeam user guide pages for the plug-in mention no PowerShell or REST interface. Adding the cluster, creating jobs and restoring VMs are therefore console steps in this guide. <!-- ev: no-cmdlets -->

## Next steps

- [Register the ROVS cluster and the repositories in Veeam](06-register-the-cluster-and-repositories.md)

## Where these come from

- [Version Compatibility](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_sys_req.html)
- [Installing Veeam Plug-in for KubeVirt](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_install_plugin.html)
