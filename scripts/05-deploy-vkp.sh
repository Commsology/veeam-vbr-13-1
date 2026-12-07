#!/usr/bin/env bash
# Stage 5a: install the Veeam KubeVirt Proxy (VKP) with Helm and tell it which snapshot class to use.
# Source: https://helpcenter.veeam.com/docs/vbr/userguide/vkp_install_proxy.html (13.1.2.57). Needs oc 4.20+ and Helm 4.1+.
. "$(dirname "$0")/lib/common.sh"
state_load cluster-context.env
require_cmd oc; require_cmd helm
NS="${VKP_NAMESPACE:-vkp}"
[[ "$(oc config current-context | cut -d/ -f1)" == "$CLUSTER_NAME" ]] || die "oc context is not $CLUSTER_NAME: refusing to write"

helm repo add veeamrepo https://charts.veeam.com/ --force-update >/dev/null
helm repo update veeamrepo >/dev/null
if helm status vkp -n "$NS" >/dev/null 2>&1; then
  ok "release vkp already installed in $NS"
else
  helm install vkp veeamrepo/vkp --namespace "$NS" --set eula.accept=true --create-namespace >/dev/null
  ok "installed vkp in $NS"
fi
oc wait --for=condition=Ready pods --all -n "$NS" --timeout=300s >/dev/null
ok "VKP pods ready"

# Tell VKP which snapshot class to use for volumes of this storage class.
oc annotate storageclass "$BLOCK_STORAGE_CLASS" "vkp.veeam.com/volume-snapshot-class=$SNAPSHOT_CLASS" --overwrite >/dev/null
ok "$BLOCK_STORAGE_CLASS -> $SNAPSHOT_CLASS"

host=$(oc get route -n "$NS" -o jsonpath='{.items[0].spec.host}')
token=$(oc get secret vkp-token -n "$NS" -o jsonpath='{.data.token}' | base64 -d)
[[ -n "$host" && -n "$token" ]] || die "route or token missing"
state_put vkp.env VKP_HOST "$host"
state_put vkp.env VKP_TOKEN "$token"
ok "route $host; token saved to state/vkp.env (not printed)"
