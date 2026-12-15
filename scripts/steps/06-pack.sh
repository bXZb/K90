#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
LOG_TAG="pack"

load_build_env
require_cmd awk cp git rsync sed zip
[[ -d "${KERNEL_ROOT}" ]] || die "kernel tree not found at ${KERNEL_ROOT}; run 'scripts/build.sh sync' first"

VARIANT="${AOSP_VARIANT:-aosp-release}"
CHANNEL="${AK3_CHANNEL:-REL}"
DIST="${AOSP_DIST:-${OUT_DIR}/${VARIANT}}"
AK_DIR="${THIRD_PARTY_DIR}/AnyKernel3"
STAGE="${OUT_DIR}/ak3-${VARIANT}"
TEMPLATE="${ROOT}/packaging/anykernel.sh.in"

[[ -f "${DIST}/Image" ]] || die "built Image not found at ${DIST}/Image; run 'scripts/build.sh build' first"
[[ -f "${TEMPLATE}" ]] || die "missing AnyKernel template: ${TEMPLATE}"

zip_prefix() {
  local tag="${KSU_TAG:-}"
  if [[ -z "${tag}" && -d "${KERNEL_ROOT}/KernelSU/.git" ]]; then
    tag="$(git -C "${KERNEL_ROOT}/KernelSU" describe --tags --exact-match HEAD 2>/dev/null || true)"
  fi
  tag="${tag:-tag}"
  tag="${tag//\//-}"
  printf 'KernelSU-%s' "${tag}"
}

KVER="$(awk '/^VERSION =/{v=$3} /^PATCHLEVEL =/{p=$3} /^SUBLEVEL =/{s=$3} END{print v"."p"."s}' \
  "${KERNEL_ROOT}/Makefile")"
ZIP_PREFIX="$(zip_prefix)"
VER="${KVER}+SUSFS+RFKILL+${CHANNEL}"
ZIP_NAME="${AK3_ZIP_NAME:-${ZIP_PREFIX}-annibale-aosp-${KVER}-4k-SUSFS-${CHANNEL}-AnyKernel3.zip}"
KERNEL_STRING="KernelSU GKI ${VER} 4k for REDMI K90 (annibale)"

# WildKernels/AnyKernel3 gki-2.0: zip carries the uncompressed Image only.
rm -rf -- "${AK_DIR}"
git clone --quiet --depth=1 --branch gki-2.0 \
  https://github.com/WildKernels/AnyKernel3.git "${AK_DIR}"

rm -rf -- "${STAGE}"
mkdir -p -- "${STAGE}"
rsync -a --exclude='.git' --exclude='*.zip' "${AK_DIR}/" "${STAGE}/"
rm -f -- "${STAGE}"/Image* "${STAGE}"/*.zip "${STAGE}/banner"
cp -f -- "${DIST}/Image" "${STAGE}/Image"

cp -f -- "${TEMPLATE}" "${STAGE}/anykernel.sh"
escaped="${KERNEL_STRING//&/\\&}"
sed -i "s|@KERNEL_STRING@|${escaped}|" "${STAGE}/anykernel.sh"
if grep -q '@KERNEL_STRING@' "${STAGE}/anykernel.sh"; then
  die "failed to render kernel.string in anykernel.sh"
fi

(
  cd "${STAGE}"
  rm -f -- "${OUT_DIR}/${ZIP_NAME}"
  zip -r9 "${OUT_DIR}/${ZIP_NAME}" . -x '*.git*'
)
log "packed ${OUT_DIR}/${ZIP_NAME}"
