#!/usr/bin/env bash
# Run PowerShell on a Hyper-V host of the hyper-v lab, through the VBR server (the hosts accept WinRM only from inside tgw-de).
# Needs .env (HYPERV_USER, HYPERV_PASSWORD) and the WinRM helpers.
# hv_run <host fqdn> <file.ps1> [name=value ...]   runs the script on the host; each name=value becomes a PowerShell variable $name
# The script is first copied to the VBR server in small pieces, because a WinRM command line is limited to about 8 KB.
. "$SCRIPT_DIR/lib/winrm.sh"
[[ -f "$REPO_ROOT/.env" ]] && { set -a; . "$REPO_ROOT/.env"; set +a; }
require_env HYPERV_USER
require_env HYPERV_PASSWORD
HV_STAGE_DIR='C:\ProgramData\vbr-hv'

hv_wrap() { # hv_wrap <host> <staged .b64 path on the VBR server> [name=value ...]  prints the wrapper script that runs on the VBR server
  local host="$1" staged="$2"; shift 2
  local vars="" kv vars_b64
  for kv in "$@"; do vars+="\$${kv%%=*} = '${kv#*=}'"$'\n'; done
  vars_b64=$(printf '%s' "$vars" | base64 | tr -d '\n')
  cat <<EOF
\$ErrorActionPreference = 'Stop'
\$body = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$vars_b64')) + "\`n" + [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String((Get-Content '$staged' -Raw)))
Remove-Item '$staged' -Force
\$cred = New-Object PSCredential('${HYPERV_USER//\'/\'\'}', (ConvertTo-SecureString '${HYPERV_PASSWORD//\'/\'\'}' -AsPlainText -Force))
if ((Get-Item WSMan:\localhost\Client\TrustedHosts).Value -notlike '*poc-s2d-bm.local*') { Set-Item WSMan:\localhost\Client\TrustedHosts -Value '*.poc-s2d-bm.local' -Force }
Invoke-Command -ComputerName '$host' -Credential \$cred -Authentication Negotiate -ScriptBlock ([ScriptBlock]::Create(\$body))
EOF
}

hv_stage() { # hv_stage <file.ps1>  copies the file to the VBR server as base64 and prints its path there
  local b64 i=0 dst
  b64=$(base64 < "$1" | tr -d '\n')
  dst="$HV_STAGE_DIR\\$(basename "$1").$$.b64"
  winrm_cmd "New-Item -ItemType Directory -Force '$HV_STAGE_DIR' | Out-Null; Set-Content -Path '$dst' -Value '' -NoNewline" >/dev/null
  while (( i < ${#b64} )); do
    winrm_cmd "Add-Content -Path '$dst' -Value '${b64:i:2000}' -NoNewline" >/dev/null
    (( i += 2000 ))
  done
  printf '%s' "$dst"
}

hv_clixml() { # turns PowerShell's serialized error stream into plain "ERROR: ..." lines and drops progress records
  sed -e 's/#< CLIXML//' \
      -e 's|<S S="Error">\([^<]*\)</S>|\nERROR: \1\n|g' \
      -e 's|<Objs [^>]*>||g; s|</Objs>||g; s|<Obj S="progress"[^>]*>.*</Obj>||g' \
      -e 's/_x000D__x000A_//g; s/_x001B_\[[0-9;]*m//g'
}

hv_run() {
  local host="$1" file="$2" tmp staged rc; shift 2
  staged=$(hv_stage "$file")
  tmp=$(mktemp -t hvrun.XXXXXX.ps1)
  hv_wrap "$host" "$staged" "$@" > "$tmp"
  winrm_pwsh_file "$tmp" 2>&1 | tr -d '\r' | hv_clixml | grep -v '^$'; rc=${PIPESTATUS[0]}
  rm -f "$tmp"
  return "$rc"
}

# hv_start <host> <task name> <file.ps1> [name=value ...]   starts a long script on the host as a scheduled task and returns
# hv_wait <host> <task name> [timeout seconds]              waits for it, prints its log, and fails if the script failed
# Use them for anything that runs longer than a few minutes: a long remote session can be cut off and stop the script.
hv_start() {
  local host="$1" task="$2" file="$3" vars="" kv tmp rc; shift 3
  for kv in "$@"; do vars+="\$${kv%%=*} = '${kv#*=}'"$'\n'; done
  tmp=$(mktemp -t hvstart.XXXXXX.ps1)
  { printf "\$TaskName = '%s'\n" "$task"
    printf "\$ScriptB64 = '%s'\n" "$(base64 < "$file" | tr -d '\n')"
    printf "\$VarsB64 = '%s'\n" "$(printf '%s' "$vars" | base64 | tr -d '\n')"
    cat "$SCRIPT_DIR/lib/ps/hv/run-detached.ps1"; } > "$tmp"
  hv_run "$host" "$tmp"; rc=$?
  rm -f "$tmp"
  return "$rc"
}

hv_wait() {
  local host="$1" task="$2" limit="${3:-3600}" waited=0 tmp st
  tmp=$(mktemp -t hvwait.XXXXXX.ps1)
  printf '$d = "C:\\ProgramData\\vbr-hv\\%s"; if (Test-Path "$d.done") { "DONE " + (Get-Content "$d.done") } else { "RUNNING" }\n' "$task" > "$tmp"
  while :; do
    st=$(hv_run "$host" "$tmp" | grep -E '^(DONE|RUNNING)' || true)
    [[ "$st" == DONE* ]] && break
    if (( waited >= limit )); then rm -f "$tmp"; err "$task still running after ${limit}s"; return 1; fi
    sleep 30; (( waited += 30 ))
  done
  printf 'Get-Content "C:\\ProgramData\\vbr-hv\\%s.log" -ErrorAction SilentlyContinue\n' "$task" > "$tmp"
  hv_run "$host" "$tmp" || true
  rm -f "$tmp"
  [[ "$st" == "DONE OK" ]]
}
