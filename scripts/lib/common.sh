#!/usr/bin/env bash
# Shared helpers for the VBR evaluation scripts.
# Source this from every script: . "$(dirname "$0")/lib/common.sh"

set -euo pipefail

# --- logging -----------------------------------------------------------------
log()  { printf '\033[36m[%(%H:%M:%S)T] %s\033[0m\n' -1 "$*" >&2; }
ok()   { printf '\033[32m[%(%H:%M:%S)T] OK  %s\033[0m\n' -1 "$*" >&2; }
warn() { printf '\033[33m[%(%H:%M:%S)T] WARN %s\033[0m\n' -1 "$*" >&2; }
err()  { printf '\033[31m[%(%H:%M:%S)T] ERR %s\033[0m\n' -1 "$*" >&2; }
die()  { err "$*"; exit 1; }

# --- prerequisite checks -----------------------------------------------------
require_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

require_env() {
  local var="$1"
  [[ -n "${!var:-}" ]] || die "required env var not set: $var (source .env)"
}

# --- state files -------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
STATE_DIR="$REPO_ROOT/state"
mkdir -p "$STATE_DIR"

# Persist a KEY=value pair into a state file. Overwrites a prior value for KEY.
state_put() {
  local file="$1" key="$2" value="$3"
  local path="$STATE_DIR/$file"
  touch "$path"
  if grep -q "^export ${key}=" "$path" 2>/dev/null; then
    sed -i.bak "/^export ${key}=/d" "$path" && rm -f "${path}.bak"
  fi
  printf 'export %s=%q\n' "$key" "$value" >> "$path"
  chmod 600 "$path"
}

# Load a state file (no-op if missing).
state_load() {
  local file="$1"
  local path="$STATE_DIR/$file"
  [[ -f "$path" ]] && . "$path" || true
}
