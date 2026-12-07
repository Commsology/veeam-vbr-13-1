#!/usr/bin/env bash
# Stage 5b check: the Veeam Plug-in for KubeVirt is installed on the VBR server and its service runs. Read-only.
. "$(dirname "$0")/lib/common.sh"
. "$(dirname "$0")/lib/winrm.sh"
pkg=$(winrm_cmd "(Get-Package -EA SilentlyContinue | Where-Object Name -like '*KubeVirt*' | Select-Object -First 1 | ForEach-Object { \$_.Name + ' ' + \$_.Version })" 2>/dev/null | tr -d '\r')
svc=$(winrm_cmd "(Get-Service | Where-Object { \$_.Name -like '*Kbv*' -or \$_.DisplayName -like '*KubeVirt*' } | ForEach-Object { \$_.Name + '=' + \$_.Status }) -join ','" 2>/dev/null | tr -d '\r\n')
[[ "$pkg" == *13.1.0.431* ]] || die "plug-in package is '${pkg:-not installed}', expected 13.1.0.431"
[[ "$svc" == *Running* ]]    || die "no running plug-in service (found: '${svc:-none}')"
ok "plug-in installed: $pkg; services: $svc"
