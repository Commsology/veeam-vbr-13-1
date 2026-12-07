#!/usr/bin/env bash
# Stage 3 check: the COS bucket exists with versioning and object lock on. Read-only.
. "$(dirname "$0")/lib/common.sh"
state_load cos.env 2>/dev/null
require_env COS_BUCKET_NAME; require_env COS_REGION; require_env COS_INSTANCE_CRN
ibmcloud cos config crn --crn "$COS_INSTANCE_CRN" --force >/dev/null 2>&1 || true
fails=0; fail() { err "$*"; fails=$((fails+1)); }
ibmcloud cos bucket-head --bucket "$COS_BUCKET_NAME" --region "$COS_REGION" >/dev/null 2>&1 || fail "bucket $COS_BUCKET_NAME not found"
v=$(ibmcloud cos bucket-versioning-get --bucket "$COS_BUCKET_NAME" --region "$COS_REGION" --output json 2>/dev/null | jq -r '.Status // empty')
[[ "$v" == Enabled ]] || fail "versioning is '${v:-off}', expected Enabled"
l=$(ibmcloud cos object-lock-configuration-get --bucket "$COS_BUCKET_NAME" --region "$COS_REGION" --output json 2>/dev/null | jq -r '.ObjectLockConfiguration.ObjectLockEnabled // empty')
[[ "$l" == Enabled ]] || fail "object lock is '${l:-off}', expected Enabled"
(( fails == 0 )) || die "$fails COS check(s) failed"
ok "bucket $COS_BUCKET_NAME: versioning and object lock enabled"
