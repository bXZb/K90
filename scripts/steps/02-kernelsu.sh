#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
# shellcheck source=../lib/patches.sh
. "${LIBS_DIR}/patches.sh"
# shellcheck source=../lib/susfs.sh
. "${LIBS_DIR}/susfs.sh"
LOG_TAG="kernelsu"

load_build_env
require_cmd git patch sed grep
[[ -d "${KERNEL_ROOT}" ]] || die "kernel tree not found at ${KERNEL_ROOT}; run 'scripts/build.sh sync' first"

ref="${KSU_REF_FINAL:?missing KSU_REF_FINAL in out/build.env}"
KSU="${KERNEL_ROOT}/KernelSU"

cd "${KERNEL_ROOT}"
if [[ ! -d KernelSU ]]; then
  if ! git clone --quiet --depth=1 --branch "${ref}" "${KSU_REPO}" KernelSU 2>/dev/null; then
    rm -rf KernelSU
    git clone --quiet --filter=blob:none "${KSU_REPO}" KernelSU
  fi
fi
git -C KernelSU fetch --quiet --depth=1 origin "${ref}"
git -C KernelSU checkout -q --detach FETCH_HEAD
git -C KernelSU reset --hard -q HEAD

if [[ -z "${KSU_TAG:-}" ]]; then
  KSU_TAG="$(git -C KernelSU describe --tags --exact-match HEAD 2>/dev/null || git -C KernelSU rev-parse --short HEAD)"
  set_build_env KSU_TAG "${KSU_TAG}"
  github_append_env "KSU_TAG=${KSU_TAG}"
fi
log "KernelSU ${KSU_TAG} @ $(git -C KernelSU rev-parse --short HEAD)"

# 10_ provides the KernelSU SUSFS Kconfig menu and driver hooks. It is built
# against the same tiann commit declared by susfs's sync-point commit.
ensure_susfs_checkout
cd "${KSU}"
apply_patch "${SUSFS_DIR}/kernel_patches/KernelSU/10_enable_susfs_for_ksu.patch"

# Legacy 10_ fixup (older pinned combinations such as v3.3.1 + bd7d199a):
# extern function pointers were used as booleans, which trips -Werror under
# CONFIG_WERROR. Upstream 10_ no longer contains these patterns.
if grep -q 'if (security_dump_masked_av_fn)' kernel/feature/selinux_hide.c 2>/dev/null; then
  sed -i \
    -e 's/if (security_dump_masked_av_fn)/if ((void *)security_dump_masked_av_fn != NULL)/' \
    -e 's/if (context_struct_compute_av_fn)/if ((void *)context_struct_compute_av_fn != NULL)/' \
    kernel/feature/selinux_hide.c
  log "applied legacy selinux_hide -Werror fixup"
fi

# kernel/Kbuild computes KSU_VERSION from git rev-list. kleaf's sandbox does not
# see KernelSU/.git and would fall back to -DKSU_VERSION=16, breaking version
# gates in userspace tools. Pin the real version before entering the sandbox.
cd "${KSU}"
git fetch --quiet --unshallow --tags 2>/dev/null || true
KSU_COUNT="$(git rev-list --count HEAD 2>/dev/null || echo 0)"
if [[ "${KSU_COUNT}" -ge 2525 ]]; then
  KSU_VER=$((30000 + KSU_COUNT))
else
  KSU_VER="${KSU_VERSION_FALLBACK:-32716}"
  warn "KernelSU git history unavailable (count=${KSU_COUNT}); pinning ${KSU_VER}"
fi
if [[ "${KSU_VER}" -lt 32525 ]]; then
  die "KernelSU version ${KSU_VER} is below the supported minimum 32525"
fi

# Literal Kbuild expression, not shell expansion.
# shellcheck disable=SC2016
grep -qF 'KSU_VERSION=$(shell expr 30000 + $(KSU_GIT_VERSION))' kernel/Kbuild \
  || die "KernelSU Kbuild version expression changed; update 02-kernelsu.sh"
sed -i \
  "s|KSU_VERSION=\$(shell expr 30000 + \$(KSU_GIT_VERSION))|KSU_VERSION=${KSU_VER}|" \
  kernel/Kbuild
sed -i "s|-DKSU_VERSION=16|-DKSU_VERSION=${KSU_VER}|" kernel/Kbuild
if grep -q -- '-DKSU_VERSION=16' kernel/Kbuild; then
  die "failed to pin KernelSU version; Kbuild fallback still present"
fi
grep -q -- "-DKSU_VERSION=${KSU_VER}" kernel/Kbuild \
  || die "pinned KernelSU version not found in Kbuild"
log "KernelSU version pinned: ${KSU_VER} (commits ${KSU_COUNT})"

cd "${KERNEL_ROOT}"
DRIVER_DIR="${KERNEL_ROOT}/drivers"
ln -sf "$(realpath --relative-to="${DRIVER_DIR}" "${KSU}/kernel")" "${DRIVER_DIR}/kernelsu"
# shellcheck disable=SC2016
grep -q "kernelsu" "${DRIVER_DIR}/Makefile" \
  || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "${DRIVER_DIR}/Makefile"
grep -q 'source "drivers/kernelsu/Kconfig"' "${DRIVER_DIR}/Kconfig" \
  || sed -i '/endmenu/i\source "drivers/kernelsu/Kconfig"' "${DRIVER_DIR}/Kconfig"
log "KernelSU driver integrated"
