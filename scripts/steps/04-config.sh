#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
LOG_TAG="config"

GKI_DEFCONFIG="${KERNEL_ROOT}/arch/arm64/configs/gki_defconfig"
STAMP="${GKI_DIR}/build/kernel/kleaf/impl/stamp.bzl"

require_cmd python3 git sed grep
[[ -d "${KERNEL_ROOT}" ]] || die "kernel tree not found at ${KERNEL_ROOT}; run 'scripts/build.sh sync' first"

mapfile -t fragments < <(find "${CONFIGS_DIR}/defconfig.d" -maxdepth 1 -type f -name '*.config' | sort)
[[ "${#fragments[@]}" -gt 0 ]] || die "no config fragments found in ${CONFIGS_DIR}/defconfig.d"

log "merging ${#fragments[@]} defconfig fragment(s)"
python3 "${LIBS_DIR}/defconfig.py" "${GKI_DEFCONFIG}" "${fragments[@]}"

if grep -q 'net/rfkill/rfkill\.ko' "${KERNEL_ROOT}/modules.bzl"; then
  sed -i '/net\/rfkill\/rfkill\.ko/d' "${KERNEL_ROOT}/modules.bzl"
  log "removed rfkill.ko from modules.bzl"
fi

sed -i 's/^POST_DEFCONFIG_CMDS=.*/POST_DEFCONFIG_CMDS=""/' "${KERNEL_ROOT}/build.config.gki"

SCMVERSION_SUFFIX="${SCMVERSION_SUFFIX:-g$(git -C "${KERNEL_ROOT}" rev-parse --short=12 HEAD)}"
SCMVERSION_SUFFIX="${SCMVERSION_SUFFIX#-}"
sed -i "s/echo '-maybe-dirty'/echo '-${SCMVERSION_SUFFIX}'/" "${STAMP}"

python3 "${LIBS_DIR}/strip_protected_exports.py" "${KERNEL_ROOT}/BUILD.bazel"
python3 "${LIBS_DIR}/hide_stuff.py" "${KERNEL_ROOT}"
log "GKI tuning applied"
