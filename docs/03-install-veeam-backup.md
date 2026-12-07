# Install Veeam Backup & Replication 13.1 on the VSI
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Download the Veeam Backup & Replication 13.1.2.57 ISO onto the VSI, check its hash, install it silently over WinRM, and confirm the build and the service.

![The workstation downloads the Veeam Backup & Replication 13.1 ISO onto the VSI and runs a silent install over WinRM. The installed Veeam server runs on the VSI with the evaluation licence file.](../images/overview/03-install-veeam-backup.drawio.svg)

Diagram: the workstation that drives the install over WinRM and the Veeam server it installs on the VSI. [Download the editable SVG](../images/overview/03-install-veeam-backup.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. Veeam Backup & Replication 13.1.2.57, installed in Step 4 and checked in Step 5.

## What you will learn

- How to download the 20 GB installer onto the VSI and check it against the hash on the My Account page.
- How to run Veeam's silent installer with an answer file as a detached task.
- How to confirm the build, the service and the licence after the install.

## Terms used in this page

- **ISO**: a disk image file. Windows mounts it as a drive so the installer can run from it.
- **Answer file**: an XML file that gives the silent installer every setting, so it asks no questions.
- **Silent install**: an install that runs without a wizard.
- **Scheduled task**: a Windows task. The install runs as one so that it keeps running if the WinRM session ends.

## Pass conditions

- `bash scripts/04-fetch-artifacts.sh verify` ends with `ISO verified` and the size 20331913216.
- `bash scripts/04-check-vbr.sh` ends with `OK`, build `13.1.2.57`, the service running and the evaluation licence installed.

## Before you begin

- The VSI from [Provision the VSI for Veeam Backup & Replication on ROVS](01-provision-the-vsi.md), with drive E: formatted.
- A Veeam account with the 13.1 evaluation licence file. Save the licence file in `state/`. This guide uses the file name `veeam_data_platform_premium_evaluation_1000.lic`, or set `VEEAM_LICENSE_FILE`.
- The public ISO link from the My Account downloads page, under Veeam Backup & Replication 13.1, build 13.1.2.57.

## Step 1: Download the ISO onto the VSI

Start the download on the VSI so the 20 GB file does not pass through your workstation. The script uses the link in `VEEAM_ISO_URL`, or its built-in default for this build.

```bash
bash scripts/04-fetch-artifacts.sh start
bash scripts/04-fetch-artifacts.sh wait
```

The `start` command registers a task on the VSI that downloads the file to `E:\Install\VeeamBackup_13.1.2.57.iso`. The `wait` command prints the progress every 20 seconds and ends when the task reports exit code 0. <!-- ev: fetch-script -->

The ISO file is `VeeamBackup&Replication_13.1.2.57_20261105.iso` and is 20,331,913,216 bytes. The download ran at about 350 MB/s on the VSI. <!-- ev: iso-download -->

## Step 2: Check the size and the hash

```bash
bash scripts/04-fetch-artifacts.sh verify
```

The My Account page shows only the first and last four characters of the SHA-256 hash, `659b` and `3eae`. The script compares the file size and both ends of the hash that the VSI computes. Both ends matched. <!-- ev: iso-verify -->

## Step 3: Copy the licence file to the VSI

```bash
bash scripts/04-fetch-artifacts.sh licence
```

The script copies the file to `E:\Install\veeam.lic` and prints its size in bytes. It never prints the licence content. <!-- ev: licence-copy -->

## Step 4: Run the silent install

Run the install script. It is safe to run again, because it stops if the build is already installed.

```bash
bash scripts/04-install-vbr.sh
```

The script does these things in order: <!-- ev: install-script -->

1. Mounts the ISO on the VSI and finds its drive letter.
2. Fills the licence path into the answer file `scripts/lib/answerfiles/vbr-answerfile.xml`.
3. Uploads the wrapper `scripts/lib/ps/install-vbr.ps1` and the answer file to `C:\vbr-install`.
4. Registers a scheduled task that runs as Administrator and starts it. Veeam's silent installer does not run as LocalSystem, and the task keeps running if WinRM drops.
5. Polls `C:\vbr-install\status.txt` every 10 seconds, for up to 50 minutes, until it shows `DONE 0` or `DONE 3010`.
6. Reads the installed version and the `VeeamBackupSvc` service status.

The answer file installs the bundled PostgreSQL as the configuration database, puts the guest file system catalog in `E:\VBRCatalog` and the Instant Recovery cache in `E:\IRCache`, and leaves out the AWS, Azure, Google Cloud and Kasten plug-ins. <!-- ev: answer-file -->

The installer exited with code 0 after 39 minutes, from 13:20 to 13:59. <!-- ev: install-run -->

## Step 5: Check the install

```bash
bash scripts/04-check-vbr.sh
```

The script reads the package version, the `VeeamBackupSvc` status and the licence. The output ends with `OK` and the line `VBR 13.1.2.57 installed, service running, evaluation licence installed`. The licence reads `Valid Evaluation 2026-12-10`, with type Evaluation and edition Enterprise Plus. <!-- ev: install-check -->

The `Veeam.Backup.PowerShell` module in 13.1.2.57 needs PowerShell 7.6 or later. Windows PowerShell 5.1 refuses to import it and reports that it requires a minimum Windows PowerShell version of 7.6. The installer provides `C:\Program Files\PowerShell\7\pwsh.exe`, and the scripts of this guide that call the module run under it. <!-- ev: pwsh-7 -->

In the Veeam console, the main menu (the three lines at the top left) has **License**. It shows the status `Valid`, the type `Evaluation` and the expiry date.

![The License window of the Veeam console: status Valid, type Evaluation, package Premium, 1000 instances, expiry 12/10/2026.](../images/vbr-console/03-licence.png)

## Next steps

- [Deploy the Veeam KubeVirt Proxy into the ROVS cluster](04-deploy-the-plug-in.md)

## Where these come from

- [System Requirements for the Backup Server](https://helpcenter.veeam.com/docs/vbr/userguide/system_requirements_backup_server.html)
