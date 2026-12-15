#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
# shellcheck source=../lib/patches.sh
. "${LIBS_DIR}/patches.sh"
# shellcheck source=../lib/susfs.sh
. "${LIBS_DIR}/susfs.sh"
LOG_TAG="susfs"

load_build_env
require_cmd git patch cp
[[ -d "${KERNEL_ROOT}" ]] || die "kernel tree not found at ${KERNEL_ROOT}; run 'scripts/build.sh sync' first"

ensure_susfs_checkout

cp -a "${SUSFS_DIR}/kernel_patches/fs/." "${KERNEL_ROOT}/fs/"
cp -a "${SUSFS_DIR}/kernel_patches/include/linux/." "${KERNEL_ROOT}/include/linux/"

cd "${KERNEL_ROOT}"
apply_patch "${SUSFS_DIR}/kernel_patches/50_add_susfs_in_gki-android15-6.6.patch" --forward --fuzz=3

# SYSVIPC moves task_struct fields and breaks vendor kABI CRCs without this patch.
apply_patch "${CONFIGS_DIR}/patches/sysvipc-kabi-6_7_8.patch" --forward

log "SUSFS and SYSVIPC kABI patches applied"
