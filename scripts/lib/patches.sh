#!/usr/bin/env bash
# Patch helpers for the K90 GKI build. Source after lib/common.sh.

apply_patch() {
  local patch_file="$1"
  shift
  [[ -f "${patch_file}" ]] || die "patch not found: ${patch_file}"
  log "apply $(basename "${patch_file}") $*"
  patch -p1 --no-backup-if-mismatch "$@" < "${patch_file}"
}
