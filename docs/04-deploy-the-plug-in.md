# Deploy the Veeam KubeVirt Proxy into the ROVS cluster
<!-- evidence: executed where=my-rovs-cluster date=2026-11-10 -->

Install the Veeam KubeVirt Proxy with Helm in its own namespace, name the snapshot class for the block storage, and read the route that Veeam connects to.

![The Veeam server connects to the route of the Veeam KubeVirt Proxy. The proxy runs as the pod vkp in the namespace vkp on the ROVS cluster, installed with Helm from the workstation.](../images/overview/04-deploy-the-plug-in.drawio.svg)

Diagram: the proxy pod, its route and the Veeam server that connects to it. [Download the editable SVG](../images/overview/04-deploy-the-plug-in.drawio.svg). It opens in draw.io.

Grey labels were set up before this page. Bold labels are created on this page.

1. The proxy pod, installed in Step 1.
2. The route that Veeam connects to, read in Step 3.

## What you will learn

- How to install the proxy with the Veeam Helm chart.
- How to name the volume snapshot class for the cluster's block storage class.
- Which objects the chart creates, and what you must not change afterwards.

## Terms used in this page

- **Helm chart**: a package of Kubernetes objects that `helm install` creates in the cluster.
- **VKP**: Veeam KubeVirt Proxy. A pod in the protected cluster that processes backup workloads and starts the data mover pods.
- **Storage class**: a cluster object that names the storage driver and settings for new volumes.
- **Volume snapshot class**: a cluster object that names the storage driver and settings used to take a snapshot of a volume.
- **Route**: an OpenShift object that publishes a service on a host name.

## Pass conditions

- `bash scripts/05-deploy-vkp.sh` ends with `OK` and shows the route host name.
- `bash scripts/05-check-vkp.sh` ends with `OK`: the proxy runs, its route answers, and the storage class names its snapshot class.
- `oc get pods -n vkp` shows one `vkp-` pod `1/1` and `Running`.

## Before you begin

- The cluster values from Step 1 of [Provision the VSI for Veeam Backup & Replication on ROVS](01-provision-the-vsi.md), in `state/cluster-context.env`.
- The OpenShift CLI `oc` 4.20 or later and Helm 4.1 or later on your workstation. Veeam names these versions. The lab run used Helm 4.3.1. <!-- ev: tool-versions -->
- A cluster-admin login. The chart creates cluster-scoped objects.

## Step 1: Install the proxy

Run the script. It refuses to write if the `oc` context is not the cluster in `CLUSTER_NAME`. It is safe to run again.

```bash
source .env
bash scripts/05-deploy-vkp.sh
```

The script does these things in order: <!-- ev: deploy-script -->

1. Adds the Veeam Helm repository `https://charts.veeam.com/` as `veeamrepo`.
2. Installs the chart `veeamrepo/vkp` as the release `vkp` in the namespace `vkp`, accepting the licence agreement with `--set eula.accept=true` and creating the namespace.
3. Waits up to 300 seconds for all pods in `vkp` to be ready.
4. Annotates the storage class with the snapshot class (Step 2).
5. Reads the route host name and the proxy token, and saves them in `state/vkp.env`. The script does not print the token.

The GA chart repository is `https://charts.veeam.com/`, and the chart is `vkp` version 1.0.3. After the script, one `vkp-` pod is `1/1` and `Running` in namespace `vkp`. <!-- ev: chart-version -->

## Step 2: Name the snapshot class

The proxy needs a volume snapshot class for each storage class that holds the VM disks. Veeam says to annotate the storage class when more than one snapshot class exists for the volumes you protect. The script runs this command with the classes from the preflight: <!-- ev: annotate-doc -->

```bash
oc annotate storageclass ocs-storagecluster-ceph-rbd-virtualization \
  vkp.veeam.com/volume-snapshot-class=ocs-storagecluster-rbdplugin-snapclass --overwrite
```

The annotation sits on the storage class in the GA release. The Beta annotated the snapshot class. The lab cluster also has a snapshot class that belongs to another backup product, so the annotation names the class that the proxy uses. <!-- ev: annotate-lab -->

## Step 3: Read the connection details

The script saves the route and the token. To read the route yourself, run:

```bash
oc get route -n vkp
```

The output lists one route named `vkp` with the host name `vkp-vkp.<cluster-id>.eu-de.containers.appdomain.cloud` and service `vkp`. You enter this host name in the Veeam console in [Register the ROVS cluster and the repositories in Veeam](06-register-the-cluster-and-repositories.md). <!-- ev: route-lab -->

The token is in the secret `vkp-token`, and Veeam documents this command to read it: <!-- ev: token-doc -->

```bash
oc get secret vkp-token -n vkp -o jsonpath='{.data.token}' | base64 -d
```

Do not paste the token into a page, a ticket or a shell history that others read.

## Step 4: Check the proxy

```bash
bash scripts/05-check-vkp.sh
```

The script passes when at least one pod in `vkp` exists and all are ready, a route exists and `https://<route>/` answers with any HTTP status, and the storage class annotation equals the snapshot class. The output ends with `OK` and the line `VKP running in vkp`, the route and the class pair. <!-- ev: check-vkp -->

In the OpenShift web console, **Workloads > Pods** with the project `vkp` selected shows the same pod with the status `Running`.

![The Pods page of the OpenShift web console, project vkp, with one pod vkp-659c95d495-76mhk, status Running, ready 1/1.](../images/openshift/04-vkp-pod.png)

## What the chart creates

The chart creates the service account `vkp` in the namespace `vkp`, the cluster role and cluster role binding `vkp-vkp`, and the security context constraints `vkp-vkp-scc`. The constraints do not allow privileged containers. <!-- ev: chart-objects -->

Do not delete the namespace, and do not change the service account or the service resources in it. VBR loses its connection to the cluster if you do, and you must add the cluster again. <!-- ev: dont-delete-ns -->

## Next steps

- [Install the Veeam plug-in on the backup server](05-install-the-plug-in-on-the-server.md)

## Where these come from

- [Installing Veeam KubeVirt Proxy](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_install_proxy.html)
- [Permissions](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_permissions.html)
- [Considerations and Limitations](https://helpcenter.veeam.com/docs/vbr/userguide/vkp_limitations.html)
