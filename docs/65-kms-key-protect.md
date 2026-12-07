# Connect VBR to IBM Key Protect as a key management server

<!-- evidence: executed where=vbr131-ga-srv-01 date=2026-11-28 -->

VBR 13.1 cannot use IBM Key Protect as its key management server: Key Protect refuses VBR's first KMIP request, so no backup can be encrypted with its keys.

Time: 30 minutes, most of it creating the Key Protect instance, adapter and certificates.

![Architecture diagram: in my-vpc, eu-de-3, the VBR server vbr131-ga-srv-01 adds a KMS server from the console and with Add-VBRKMSServer, using the client certificate CN=vbr131-ga-srv-01-kmip and the server certificate DigiCert Global Root G2. A grey box says Veeam requires a KMS that meets the KMIP 1.4 baseline and asymmetric key lifecycle server profiles with RSA key pairs. A green arrow labelled mTLS, TCP 5696 goes to the IBM Key Protect instance vbr131-kp in eu-de, where the KMIP adapter vbr131-kmip, profile native_1.0, with the root key vbr131-kmip-root and the registered client certificate, supports Symmetric Key objects only and the operations Create, Locate, Get, Get Attributes, Add Attribute, Activate, Revoke, Destroy and Discover Versions. A red arrow labelled Query refused goes to a red box: the reply to the KMIP Query request is "operation is not supported", no KMS server is added and no KMIP objects are created.](../images/overview/kms-key-protect.drawio.svg)

Diagram: the KMIP connection from the VBR server to Key Protect, and where it is refused. [Download the editable SVG](../images/overview/kms-key-protect.drawio.svg). It opens in draw.io.

## Terms used in this page

- **KMS (key management server)**: a server that creates and stores encryption keys for other systems. VBR can use one, instead of a password, to protect the encryption keys it generates for each backup.
- **KMIP (Key Management Interoperability Protocol)**: the OASIS standard protocol between a client and a KMS. It runs over TLS on TCP 5696, and both sides present certificates (mutual TLS).
- **KMIP adapter**: the Key Protect object that accepts KMIP connections. It holds the client certificates allowed to connect and a root key that protects the keys the adapter creates.
- **Asymmetric key lifecycle server**: a KMIP profile in which the server creates and manages public and private key pairs, such as RSA keys.

## Pass conditions

- VBR lists Key Protect as a KMS server, and a backup job encrypts its backup with a key from it.
- If VBR refuses Key Protect, the page records the refusal and its cause.

## Before you begin

- The VBR server from [page 1](01-provision-the-vsi.md), with outbound access to `eu-de.kms.cloud.ibm.com` on TCP 5696. The VBR server reached both the public and the private Key Protect endpoints on that port.
- `ibmcloud` with the `key-protect` plugin, and `openssl`.

## Step 1: Create a Key Protect instance, a root key and a KMIP adapter

```bash
ibmcloud resource service-instance-create vbr131-kp kms tiered-pricing eu-de
ibmcloud kp key create vbr131-kmip-root -i <instance GUID>
ibmcloud kp kmip adapter-create -i <instance GUID> -n vbr131-kmip -k <root key ID> -p native_1.0 -d "VBR 13.1 KMS test"
```

The adapter was created with the profile `native_1.0`. Key Protect's KMIP page lists one supported object type, Symmetric Key, and nine operations: Create, Locate, Get, Get Attributes, Add Attribute, Activate, Revoke, Destroy and Discover Versions. <!-- ev: kms-kp-setup -->

## Step 2: Create a client certificate and register it with the adapter

```bash
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj "/CN=vbr131-ga-srv-01-kmip" -keyout vbr-kmip-client.key -out vbr-kmip-client.pem
ibmcloud kp kmip cert-create -i <instance GUID> -a vbr131-kmip -n vbr131-ga-srv-01 -c @vbr-kmip-client.pem
openssl pkcs12 -export -inkey vbr-kmip-client.key -in vbr-kmip-client.pem -out vbr-kmip-client.pfx
```

Copy the PFX file to the VBR server and import it into the computer's certificate store with an exportable private key:

```powershell
Import-PfxCertificate -FilePath E:\Automation\vbr-kmip-client.pfx -CertStoreLocation Cert:\LocalMachine\My -Password $pfxPassword -Exportable
```

With a non-exportable private key, the console's certificate wizard stops with `Failed to assign certificate to Veeam Backup Server: The requested operation is not supported.` <!-- ev: kms-vbr-cert -->

![Manage Certificate wizard: Failed to assign certificate to Veeam Backup Server, the requested operation is not supported](../images/vbr-console/65-kms-client-cert-not-exportable.png)

Key Protect's server certificate is issued under DigiCert Global Root G2. Save that root certificate as a PEM file on the VBR server for the next step.

## Step 3: Add Key Protect as a KMS server

In the console, open the main menu, then **Credentials & Passwords** > **Key Management Servers**.

![Main menu, Credentials and Passwords submenu with Key Management Servers](../images/vbr-console/65-kms-menu.png)

The list is empty.

![Key Management Servers dialog with an empty list and the Add button](../images/vbr-console/65-kms-servers-empty.png)

Click **Add**, enter `eu-de.kms.cloud.ibm.com`, port `5696`, the DigiCert root as the server certificate (import it from the PEM file) and `vbr131-ga-srv-01-kmip` from the certificate store as the client certificate.

![Add KMS Server with server eu-de.kms.cloud.ibm.com, port 5696, server certificate DigiCert Global Root G2 and client certificate vbr131-ga-srv-01-kmip](../images/vbr-console/65-kms-add-filled.png)

Click **OK**. After about 15 seconds the console shows `operation is not supported`, and the server is not added. <!-- ev: kms-vbr-refused -->

![Error dialog: operation is not supported](../images/vbr-console/65-kms-not-supported.png)

PowerShell gives the same result, for both the public and the private endpoint:

```powershell
Add-VBRKMSServer -Name 'eu-de.kms.cloud.ibm.com' -Port 5696 -CACertificate $ca -ClientCertificate $client
```

```text
operation is not supported
```

The VBR log shows where the refusal comes from. VBR connected, sent a KMIP Query request to learn the server's profile, and Key Protect answered with an error:

```text
[CKmsServiceKmipClient] Getting server info for 'KMS server [Endpoint: eu-de.kms.cloud.ibm.com, port: 5696]'...
Error (1)    operation is not supported (Veeam.Kms.Kmip.Protocol.Exceptions.KmipApiException)
   at Veeam.Kms.Kmip.Protocol.KmipClient.QueryAsync(CancellationToken cancellationToken)
```

Query is not one of the nine operations Key Protect supports. <!-- ev: kms-vbr-refused -->

## What was found

- **VBR 13.1 cannot add IBM Key Protect as a KMS server.** The mutual TLS connection works; Key Protect refuses VBR's KMIP Query request with `operation is not supported`, and VBR then stops.
- **The mismatch goes beyond the Query request.** Veeam's KMS requirements page asks for the KMIP 1.4 baseline and asymmetric key lifecycle server profiles, and for decryption a basic cryptographic server with OAEP padding. Key Protect's KMIP adapter supports symmetric keys only.
- **Key Protect's KMIP support targets VMware vSphere and vSAN encryption**, which use symmetric keys. Veeam names Thales CipherTrust Manager, Fortanix Data Security Manager and IBM Security Guardium Key Lifecycle Manager as tested KMS products.
- **The client certificate must have an exportable private key** for the console wizard to accept it.

## Limits of this test

- IBM Hyper Protect Crypto Services and a self-managed Guardium Key Lifecycle Manager on a VSI were not tried.
- No backup job was created, because no KMS server could be added.

## Next steps

- Clean up: delete the KMIP adapter `vbr131-kmip`, the root key `vbr131-kmip-root` and the Key Protect instance `vbr131-kp`, remove the certificate `CN=vbr131-ga-srv-01-kmip` from the VBR server's store, and delete `E:\Automation\vbr-kmip-client.pfx` and `E:\Automation\digicert-root-g2.pem`.
- Back to [page 64](64-hyper-v-to-vpc.md) for a Hyper-V backup moved to IBM Cloud VPC.

## Where these come from

- [Key Management System Keys](https://helpcenter.veeam.com/docs/vbr/userguide/kms.html)
- [How KMS Works](https://helpcenter.veeam.com/docs/vbr/userguide/kms_how_it_works.html)
- [Adding KMS Server](https://helpcenter.veeam.com/docs/vbr/userguide/kms_add_server.html)
