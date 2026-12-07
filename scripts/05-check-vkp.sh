#!/usr/bin/env bash
# Stage 5a check: the Veeam KubeVirt Proxy runs in the cluster, has a route that answers, and the storage class names its snapshot class. Read-only.
. "$(dirname "$0")/lib/common.sh"
state_load cluster-context.env
NS="${VKP_NAMESPACE:-vkp}"
fails=0; fail() { err "$*"; fails=$((fails+1)); }
[[ "$(oc config current-context | cut -d/ -f1)" == "$CLUSTER_NAME" ]] || die "oc context is not $CLUSTER_NAME"
not_ready=$(oc get pods -n "$NS" -o json 2>/dev/null | jq -r '[.items[]|select(.status.phase!="Running" or (.status.containerStatuses|map(.ready)|all|not))]|length')
total=$(oc get pods -n "$NS" --no-headers 2>/dev/null | wc -l | tr -d ' ')
[[ "$total" -ge 1 && "$not_ready" == 0 ]] || fail "VKP pods in $NS: $total found, ${not_ready:-?} not ready"
host=$(oc get route -n "$NS" -o jsonpath='{.items[0].spec.host}' 2>/dev/null || true)
[[ -n "$host" ]] || fail "no route in $NS"
[[ -z "$host" ]] || [[ "$(curl -s -o /dev/null -m 15 -w '%{http_code}' "https://$host/")" != 000 ]] || fail "route https://$host does not answer"
ann=$(oc get sc "$BLOCK_STORAGE_CLASS" -o jsonpath='{.metadata.annotations.vkp\.veeam\.com/volume-snapshot-class}' 2>/dev/null || true)
[[ "$ann" == "$SNAPSHOT_CLASS" ]] || fail "storage class $BLOCK_STORAGE_CLASS annotation is '${ann:-none}', expected $SNAPSHOT_CLASS"
(( fails == 0 )) || die "$fails VKP check(s) failed"
ok "VKP running in $NS, route $host answers, $BLOCK_STORAGE_CLASS uses $SNAPSHOT_CLASS"
