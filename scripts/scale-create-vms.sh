#!/usr/bin/env bash
# scale-create-vms.sh FIRST LAST
# Create VMs scale-001..scale-NNN in namespace vbr-scale, each cloned from one golden 1 GiB
# PVC (CSI clone, thin), then check the safety limits. Run it in steps of 25.
# Exit codes: 0 all created and limits clear, 2 a limit was reached, 3 VMs did not reach Running.
# Env: NS (vbr-scale), SC, ODF_MAX (70), MEM_MAX (80), CPU_MAX (85), POD_MAX (90), MEM_REQ (128Mi)
set -uo pipefail
FIRST=${1:?first index}; LAST=${2:?last index}
NS=${NS:-vbr-scale}
SC=${SC:-ocs-storagecluster-ceph-rbd-virtualization}
ODF_MAX=${ODF_MAX:-70}; MEM_MAX=${MEM_MAX:-80}; CPU_MAX=${CPU_MAX:-85}; POD_MAX=${POD_MAX:-90}
MEM_REQ=${MEM_REQ:-128Mi}
OC="oc --request-timeout=30s"

odf_pct() {
  $OC -n openshift-storage get cephcluster -o json |
    jq -r '.items[0].status.ceph.capacity | (.bytesUsed/.bytesTotal*100*100|floor)/100'
}

# prints one line per node: name memory-request% cpu-request%, and returns 1 when a limit is reached
limits_check() {
  local bad=0 odf n mem cpu notready evicted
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

if ! $OC get ns "$NS" >/dev/null 2>&1; then $OC create namespace "$NS"; fi

# the golden PVC: cirros imported once from a container image
if ! $OC -n "$NS" get dv scale-golden >/dev/null 2>&1; then
  cat <<YAML | $OC apply -f -
apiVersion: cdi.kubevirt.io/v1beta1
kind: DataVolume
metadata: { name: scale-golden, namespace: $NS }
spec:
  source: { registry: { url: "docker://quay.io/kubevirt/cirros-container-disk-demo" } }
  storage:
    storageClassName: $SC
    volumeMode: Block
    accessModes: [ReadWriteMany]
    resources: { requests: { storage: 1Gi } }
YAML
  $OC -n "$NS" wait dv/scale-golden --for=condition=Ready --timeout=600s || exit 3
fi

limits_check || exit 2

start=$(date +%s)
for i in $(seq "$FIRST" "$LAST"); do
  n=$(printf 'scale-%03d' "$i")
  cat <<YAML
apiVersion: kubevirt.io/v1
kind: VirtualMachine
metadata: { name: $n, namespace: $NS, labels: { app: vbr-scale } }
spec:
  runStrategy: Always
  dataVolumeTemplates:
    - metadata: { name: $n-root }
      spec:
        source: { pvc: { name: scale-golden, namespace: $NS } }
        storage:
          storageClassName: $SC
          volumeMode: Block
          accessModes: [ReadWriteMany]
          resources: { requests: { storage: 1Gi } }
  template:
    metadata: { labels: { app: vbr-scale } }
    spec:
      domain:
        cpu: { cores: 1 }
        resources: { requests: { memory: $MEM_REQ } }
        devices:
          disks: [ { name: root, disk: { bus: virtio } } ]
          interfaces: [ { name: default, masquerade: {} } ]
      networks: [ { name: default, pod: {} } ]
      volumes: [ { name: root, dataVolume: { name: $n-root } } ]
---
YAML
done | $OC apply -f - | tail -1

for t in $(seq 1 90); do
  running=$($OC -n "$NS" get vmi --no-headers 2>/dev/null | grep -c Running)
  want=$LAST
  [ "$running" -ge "$want" ] && break
  sleep 10
done
echo "Running VMIs: $running of $LAST after $(( $(date +%s) - start )) s"
limits_check; rc=$?
[ "$running" -lt "$LAST" ] && exit 3
exit $((rc ? 2 : 0))
