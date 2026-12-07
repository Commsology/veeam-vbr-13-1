#!/usr/bin/env bash
# iops-create-vms.sh [COUNT]
# Create COUNT (16) VMs iops-01.. in namespace vbr-iops. Each has a cirros root disk cloned from one
# golden DataVolume and an 8 GiB Block data disk filled with distinct random data (dd from /dev/urandom)
# BEFORE the VM starts, so Veeam compression and dedup cannot shrink it.
# Status: run on a lab cluster on 2026-11-17. The namespace label and SCC lines were run by hand during that run, not from this script.
# Exit codes: 0 done, 2 a cluster limit was reached, 3 a step did not finish.
# Env: NS (vbr-iops), SC, DATA_GIB (8), ODF_MAX (70), MEM_MAX (80), CPU_MAX (85), POD_MAX (90), MEM_REQ (128Mi)
set -uo pipefail
COUNT=${1:-16}
NS=${NS:-vbr-iops}
SC=${SC:-ocs-storagecluster-ceph-rbd-virtualization}
DATA_GIB=${DATA_GIB:-8}
ODF_MAX=${ODF_MAX:-70}; MEM_MAX=${MEM_MAX:-80}; CPU_MAX=${CPU_MAX:-85}; POD_MAX=${POD_MAX:-90}
MEM_REQ=${MEM_REQ:-128Mi}
OC="oc --request-timeout=30s"

odf_pct() {
  $OC -n openshift-storage get cephcluster -o json |
    jq -r '.items[0].status.ceph.capacity | (.bytesUsed/.bytesTotal*100*100|floor)/100'
}
limits_check() {
  local bad=0 odf n mem cpu notready evicted pods podmax
  odf=$(odf_pct)
  echo "ODF raw use: ${odf}% (limit ${ODF_MAX}%)"
  awk -v a="$odf" -v b="$ODF_MAX" 'BEGIN{exit !(a>=b)}' && { echo "LIMIT: ODF use"; bad=1; }
  for n in $($OC get nodes -o name); do
    mem=$($OC describe "$n" | awk '/Allocated resources/{f=1} f&&$1=="memory"{gsub(/[()%]/,"",$3); print $3; exit}')
    cpu=$($OC describe "$n" | awk '/Allocated resources/{f=1} f&&$1=="cpu"{gsub(/[()%]/,"",$3); print $3; exit}')
    pods=$($OC describe "$n" | awk '/^Non-terminated Pods:/{gsub(/[()]/,"",$3); print $3}')
    podmax=$($OC get "$n" -o jsonpath='{.status.allocatable.pods}')
    echo "${n#node/}: memory requests ${mem}% (limit ${MEM_MAX}%), cpu requests ${cpu}% (limit ${CPU_MAX}%), pods ${pods} of ${podmax} (limit ${POD_MAX}%)"
    [ $((pods * 100 / podmax)) -ge "$POD_MAX" ] && { echo "LIMIT: pod count on $n"; bad=1; }
    [ "$mem" -ge "$MEM_MAX" ] && { echo "LIMIT: memory requests on $n"; bad=1; }
    [ "$cpu" -ge "$CPU_MAX" ] && { echo "LIMIT: cpu requests on $n"; bad=1; }
  done
  notready=$($OC get nodes --no-headers | grep -vc ' Ready')
  [ "$notready" -gt 0 ] && { echo "LIMIT: $notready node(s) not Ready"; bad=1; }
  evicted=$($OC get pods -A --no-headers --field-selector status.phase=Failed 2>/dev/null | grep -c Evicted)
  echo "Evicted pods in the cluster: $evicted"
  [ "$evicted" -gt 0 ] && { echo "LIMIT: evicted pods"; bad=1; }
  return $bad
}

limits_check || exit 2
$OC get ns "$NS" >/dev/null 2>&1 || $OC create namespace "$NS"
# the fill pods run as root to write to the raw block device: label the namespace and grant the anyuid SCC
$OC label ns "$NS" --overwrite pod-security.kubernetes.io/enforce=privileged pod-security.kubernetes.io/warn=privileged pod-security.kubernetes.io/audit=privileged
$OC adm policy add-scc-to-user anyuid -z default -n "$NS" >/dev/null

if ! $OC -n "$NS" get dv iops-golden >/dev/null 2>&1; then
  cat <<YAML | $OC apply -f -
apiVersion: cdi.kubevirt.io/v1beta1
kind: DataVolume
metadata: { name: iops-golden, namespace: $NS }
spec:
  source: { registry: { url: "docker://quay.io/kubevirt/cirros-container-disk-demo" } }
  storage:
    storageClassName: $SC
    volumeMode: Block
    accessModes: [ReadWriteMany]
    resources: { requests: { storage: 1Gi } }
YAML
  $OC -n "$NS" wait dv/iops-golden --for=condition=Ready --timeout=600s || exit 3
fi

# data PVCs and the fill jobs (one pod per PVC)
for i in $(seq 1 "$COUNT"); do
  n=$(printf 'iops-%02d' "$i")
  cat <<YAML
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: $n-data, namespace: $NS, labels: { app: vbr-iops } }
spec:
  storageClassName: $SC
  volumeMode: Block
  accessModes: [ReadWriteMany]
  resources: { requests: { storage: ${DATA_GIB}Gi } }
---
apiVersion: batch/v1
kind: Job
metadata: { name: fill-$n, namespace: $NS, labels: { app: vbr-iops-fill } }
spec:
  backoffLimit: 2
  template:
    spec:
      restartPolicy: Never
      containers:
        - name: fill
          image: registry.access.redhat.com/ubi9/ubi-minimal
          command: [sh, -c, "dd if=/dev/urandom of=/dev/xvda bs=4M count=$((DATA_GIB * 256)) oflag=direct && echo filled"]
          resources: { requests: { cpu: 100m, memory: 64Mi } }
          securityContext: { runAsUser: 0, allowPrivilegeEscalation: false, capabilities: { drop: [ALL] } }
          volumeDevices: [ { name: d, devicePath: /dev/xvda } ]
      volumes: [ { name: d, persistentVolumeClaim: { claimName: $n-data } } ]
---
YAML
done | $OC apply -f - | tail -2

for t in $(seq 1 180); do
  done_n=$($OC -n "$NS" get jobs -l app=vbr-iops-fill -o json | jq '[.items[]|select(.status.succeeded==1)]|length')
  failed=$($OC -n "$NS" get jobs -l app=vbr-iops-fill -o json | jq '[.items[]|select((.status.failed//0)>2)]|length')
  echo "fill jobs done: $done_n of $COUNT (failed $failed)"
  [ "$done_n" -ge "$COUNT" ] && break
  [ "$failed" -gt 0 ] && exit 3
  sleep 20
done
[ "$done_n" -ge "$COUNT" ] || exit 3
limits_check || exit 2

start=$(date +%s)
for i in $(seq 1 "$COUNT"); do
  n=$(printf 'iops-%02d' "$i")
  cat <<YAML
apiVersion: kubevirt.io/v1
kind: VirtualMachine
metadata: { name: $n, namespace: $NS, labels: { app: vbr-iops } }
spec:
  runStrategy: Always
  dataVolumeTemplates:
    - metadata: { name: $n-root }
      spec:
        source: { pvc: { name: iops-golden, namespace: $NS } }
        storage:
          storageClassName: $SC
          volumeMode: Block
          accessModes: [ReadWriteMany]
          resources: { requests: { storage: 1Gi } }
  template:
    metadata: { labels: { app: vbr-iops } }
    spec:
      domain:
        cpu: { cores: 1 }
        resources: { requests: { memory: $MEM_REQ } }
        devices:
          disks:
            - { name: root, disk: { bus: virtio } }
            - { name: data, disk: { bus: virtio } }
          interfaces: [ { name: default, masquerade: {} } ]
      networks: [ { name: default, pod: {} } ]
      volumes:
        - { name: root, dataVolume: { name: $n-root } }
        - { name: data, persistentVolumeClaim: { claimName: $n-data } }
---
YAML
done | $OC apply -f - | tail -1
for t in $(seq 1 90); do
  running=$($OC -n "$NS" get vmi --no-headers 2>/dev/null | grep -c Running)
  [ "$running" -ge "$COUNT" ] && break
  sleep 10
done
echo "Running VMIs: $running of $COUNT after $(( $(date +%s) - start )) s"
limits_check; rc=$?
[ "$running" -lt "$COUNT" ] && exit 3
exit $((rc ? 2 : 0))
