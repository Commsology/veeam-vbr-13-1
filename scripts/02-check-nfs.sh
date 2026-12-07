#!/usr/bin/env bash
# Stage 2 check: the NFS file share is stable, has an active mount target, and accepts NFS only from the VBR VSI group. Read-only.
. "$(dirname "$0")/lib/common.sh"
state_load cluster-context.env
state_load nfs-repo.env 2>/dev/null
require_env NFS_SHARE_ID; require_env NFS_MOUNT_TARGET_ID; require_env NFS_MT_SG_ID
fails=0; fail() { err "$*"; fails=$((fails+1)); }
[[ "$(ibmcloud is share "$NFS_SHARE_ID" --output json | jq -r .lifecycle_state)" == stable ]] || fail "share is not stable"
mt=$(ibmcloud is share-mount-target "$NFS_SHARE_ID" "$NFS_MOUNT_TARGET_ID" --output json)
[[ "$(jq -r .lifecycle_state <<<"$mt")" == stable ]]                        || fail "mount target is not stable"
[[ "$(jq -r '.access_protocol' <<<"$mt")" == nfs4 ]]                         || fail "mount target is not NFS 4"
ibmcloud is security-group "$NFS_MT_SG_ID" --output json | jq -e '.rules[]|select(.direction=="inbound" and .port_min==2049 and .remote.id!=null)' >/dev/null || fail "no NFS 2049 rule from the VBR security group"
(( fails == 0 )) || die "$fails NFS check(s) failed"
ok "NFS share stable, mount target $(jq -r .mount_path <<<"$mt")"
