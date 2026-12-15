#!/usr/bin/env bash
# Artifact naming helpers for the K90 GKI build. Source after lib/common.sh.

ksu_zip_prefix() {
  local tag="${KSU_TAG:-}"
  if [[ -z "${tag}" && -n "${ROOT:-}" && -d "${ROOT}/gki/common/KernelSU/.git" ]]; then
    tag="$(git -C "${ROOT}/gki/common/KernelSU" describe --tags --exact-match HEAD 2>/dev/null || true)"
  fi
  tag="${tag:-tag}"
  tag="${tag//\//-}"
  printf 'KernelSU-%s' "${tag}"
}

ksu_zip_susfs_mark() {
  printf 'SUSFS-'
}

ksu_kernel_ver_extra() {
  printf 'SUSFS+RFKILL'
}
