#!/usr/bin/env bash
# Stage 4a: download the VBR 13.1 GA ISO onto the VSI (drive E:) and put the licence file there.
# The ISO link is public and needs no token. It comes from the My Account downloads page ("Download" under
# Veeam Backup & Replication 13.1, build 13.1.2.57). Sign in to your Veeam account to find it.
# Usage: 04-fetch-artifacts.sh start | wait | verify
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/winrm.sh"
ISO_URL="${VEEAM_ISO_URL:-https://download2.veeam.com/VBR/v13/VeeamBackup&Replication_13.1.2.57_20261105.iso}"
ISO_BYTES="${VEEAM_ISO_BYTES:-20331913216}"
# My Account shows only the start and end of the SHA-256 (659b...3eae); verify() checks both ends.
ISO_SHA_HEAD="${VEEAM_ISO_SHA_HEAD:-659b}"; ISO_SHA_TAIL="${VEEAM_ISO_SHA_TAIL:-3eae}"
DEST='E:\Install\VeeamBackup_13.1.2.57.iso'
LIC_LOCAL="${VEEAM_LICENSE_FILE:-$STATE_DIR/veeam_data_platform_premium_evaluation_1000.lic}"

case "${1:-}" in
  start)
    tmp=$(mktemp -t vbrdl.XXXXXX.ps1)
    sed -e "s|__URL__|${ISO_URL//&/\\&}|g" -e "s|__DEST__|${DEST//\\/\\\\}|g" "$SCRIPT_DIR/lib/ps/start-download.ps1" > "$tmp"
    winrm_file "$tmp" | grep -q STARTED || die "could not start the download task"
    rm -f "$tmp"; ok "download started on the VSI" ;;
  wait)
    for _ in $(seq 1 180); do
      st=$(winrm_cmd "if (Test-Path '$DEST.status') { (Get-Content '$DEST.status').Trim() } else { 'RUNNING ' + [math]::Round((Get-Item '$DEST' -EA SilentlyContinue).Length/1GB,2) + ' GB' }" | tr -d '\r\n')
      log "download: $st"; [[ "$st" != RUNNING* ]] && break; sleep 20
    done
    [[ "$st" == 0 ]] || die "download did not finish cleanly (status '$st')" ;;
  verify)
    out=$(winrm_cmd "\$f=Get-Item '$DEST'; \$h=(Get-FileHash '$DEST' -Algorithm SHA256).Hash.ToLower(); \"\$(\$f.Length) \$h\"" | tr -d '\r\n')
    size=${out%% *}; sha=${out##* }
    [[ "$size" == "$ISO_BYTES" ]] || die "size $size, expected $ISO_BYTES"
    [[ "$sha" == "$ISO_SHA_HEAD"* && "$sha" == *"$ISO_SHA_TAIL" ]] || die "SHA-256 $sha does not match ${ISO_SHA_HEAD}...${ISO_SHA_TAIL}"
    state_put stage.env VBR_ISO_PATH "$DEST"; state_put stage.env VBR_ISO_SHA256 "$sha"; state_put stage.env STAGE_STATE verified
    ok "ISO verified: $size bytes, SHA-256 $sha" ;;
  licence|license)
    [[ -f "$LIC_LOCAL" ]] || die "licence file not found: $LIC_LOCAL"
    b64=$(base64 < "$LIC_LOCAL" | tr -d '\n')
    winrm_cmd "New-Item -ItemType Directory -Force -Path E:\\Install | Out-Null; [IO.File]::WriteAllBytes('E:\\Install\\veeam.lic',[Convert]::FromBase64String('$b64')); (Get-Item E:\\Install\\veeam.lic).Length" | tail -1
    state_put stage.env VBR_LICENSE_PATH 'E:\Install\veeam.lic'; ok "licence copied to the VSI" ;;
  *) die "usage: $0 start|wait|verify|licence" ;;
esac
