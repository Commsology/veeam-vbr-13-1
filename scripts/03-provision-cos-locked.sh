#!/usr/bin/env bash
# Provision the COS instance, bucket, and HMAC credentials used as the VBR
# object-storage repository. Created in the dedicated RG (vbr-131-beta-rg),
# named to convention, using the ibmcloud cloud-object-storage plugin (no aws
# CLI dependency). Idempotent — safe to re-run.
. "$(dirname "$0")/lib/common.sh"

require_cmd jq
state_load cluster-context.env
require_env RESOURCE_GROUP
CLUSTER_REGION="${REGION:-eu-de}"

COS_RG="${COS_RG:-$RESOURCE_GROUP}"
COS_INSTANCE_NAME="${COS_INSTANCE_NAME:-vbr131-ga-cos-01}"
COS_PLAN="${COS_PLAN:-standard}"
COS_DEPLOYMENT="${COS_DEPLOYMENT:-premium-global-deployment-iam}"  # global/standard has two deployments; pick the IAM one
COS_BUCKET_CLASS="${COS_BUCKET_CLASS:-smart}"
hmac_key_name="${COS_HMAC_KEY_NAME:-${COS_INSTANCE_NAME}-hmac}"

ibmcloud target -r "$CLUSTER_REGION" -g "$COS_RG" >/dev/null
acct=$(ibmcloud target --output json | jq -r '.account.guid' | tr -d '-' | cut -c1-8)
COS_BUCKET_NAME="${COS_BUCKET_NAME:-vbr131-ga-repo-${acct}}"

# --- 1. COS instance (global service) ---------------------------------------
log "ensuring COS instance $COS_INSTANCE_NAME in $COS_RG"
cos_crn=$(ibmcloud resource service-instances --service-name cloud-object-storage --output json 2>/dev/null \
  | jq -r --arg n "$COS_INSTANCE_NAME" '.[] | select(.name==$n) | .crn' | head -1)
if [[ -z "$cos_crn" || "$cos_crn" == "null" ]]; then
  ibmcloud resource service-instance-create "$COS_INSTANCE_NAME" \
    cloud-object-storage "$COS_PLAN" global -d "$COS_DEPLOYMENT" -g "$COS_RG" -q >/dev/null
  cos_crn=$(ibmcloud resource service-instance "$COS_INSTANCE_NAME" --output json | jq -r '.[0].crn // .[0].id')
  ok "created COS instance"
else
  ok "COS instance exists"
fi
[[ -n "$cos_crn" && "$cos_crn" != "null" ]] || die "could not resolve COS instance CRN"
state_put cos.env COS_INSTANCE_CRN "$cos_crn"
state_put cos.env COS_INSTANCE_NAME "$COS_INSTANCE_NAME"

# --- 2. HMAC service credential ---------------------------------------------
log "ensuring HMAC service credential $hmac_key_name"
if ! ibmcloud resource service-keys --instance-name "$COS_INSTANCE_NAME" --output json 2>/dev/null \
     | jq -e --arg n "$hmac_key_name" '.[] | select(.name==$n)' >/dev/null; then
  ibmcloud resource service-key-create "$hmac_key_name" Writer \
    --instance-name "$COS_INSTANCE_NAME" --parameters '{"HMAC":true}' >/dev/null
  ok "created HMAC credential"
else
  ok "HMAC credential exists"
fi
hmac=$(ibmcloud resource service-key "$hmac_key_name" --output json | jq '.[0].credentials.cos_hmac_keys')
access_key=$(jq -r '.access_key_id' <<<"$hmac")
secret_key=$(jq -r '.secret_access_key' <<<"$hmac")
[[ -n "$access_key" && "$access_key" != "null" ]] || die "could not read HMAC access_key_id"
state_put cos.env COS_HMAC_ACCESS_KEY "$access_key"
state_put cos.env COS_HMAC_SECRET_KEY "$secret_key"

# --- 3. bucket (via the cloud-object-storage plugin) ------------------------
endpoint="s3.${CLUSTER_REGION}.cloud-object-storage.appdomain.cloud"
log "ensuring bucket $COS_BUCKET_NAME ($COS_BUCKET_CLASS, $CLUSTER_REGION)"
ibmcloud cos config crn --crn "$cos_crn" --force >/dev/null 2>&1 || true
ibmcloud cos config auth --method IAM >/dev/null 2>&1 || true
if ibmcloud cos bucket-head --bucket "$COS_BUCKET_NAME" --region "$CLUSTER_REGION" >/dev/null 2>&1; then
  ok "bucket already exists"
else
  ibmcloud cos bucket-create --bucket "$COS_BUCKET_NAME" \
    --region "$CLUSTER_REGION" --class "$COS_BUCKET_CLASS" >/dev/null
  ok "bucket created"
fi
# Veeam immutability needs S3 Object Lock: versioning first, then object lock. No default retention:
# VBR sets the retention on each object (the immutability period is chosen when the repository is added).
ibmcloud cos bucket-versioning-put --bucket "$COS_BUCKET_NAME" --region "$CLUSTER_REGION" --versioning-configuration '{"Status":"Enabled"}' >/dev/null
ibmcloud cos object-lock-configuration-put --bucket "$COS_BUCKET_NAME" --region "$CLUSTER_REGION" --object-lock-configuration '{"ObjectLockEnabled":"Enabled"}' >/dev/null
ok "versioning and object lock enabled"
state_put cos.env COS_BUCKET_NAME "$COS_BUCKET_NAME"
state_put cos.env COS_S3_ENDPOINT "$endpoint"
state_put cos.env COS_REGION "$CLUSTER_REGION"
ok "COS ready: bucket $COS_BUCKET_NAME at $endpoint (state/cos.env)"
