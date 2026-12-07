#!/usr/bin/env bash
# Pure helpers for 00-preflight.sh.

# ocp_version_supported <version>: exit 0 for OpenShift 4.20, 4.21 or 4.22 (Veeam Plug-in for KubeVirt 13.1).
ocp_version_supported() {
  local v=${1#v}
  [[ $v =~ ^4\.([0-9]+)(\.|$) ]] || return 1
  local minor=${BASH_REMATCH[1]}
  (( minor >= 20 && minor <= 22 ))
}

# pick_rbd_class <space-separated names>: print the ODF RBD class to use. Prefers one containing
# "virtualization", then the first other "rbd" name. Cohesity and file classes never match. Prints nothing if none.
pick_rbd_class() {
  local n pick=""
  for n in $1; do
    [[ $n == *cohesity* || $n != *rbd* ]] && continue
    [[ $n == *virtualization* ]] && { printf '%s\n' "$n"; return 0; }
    [[ -z $pick ]] && pick=$n
  done
  [[ -n $pick ]] && printf '%s\n' "$pick"
  return 0
}
