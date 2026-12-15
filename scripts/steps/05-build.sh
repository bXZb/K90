#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
LOG_TAG="build"

WORKDIR="${GKI_DIR}"
DIST="${AOSP_DIST:-${OUT_DIR}/aosp-release}"
LTO="${LTO:-thin}"

auto_jobs() {
  local cpus mem_gb jobs
  cpus="$(nproc)"
  mem_gb="$(awk '/MemTotal/{print int($2/1024/1024)}' /proc/meminfo)"
  # thin LTO needs about 4GB per job; leave 4GB for the OS and bazel.
  jobs=$(( (mem_gb - 4) / 4 ))
  [[ "${jobs}" -gt "${cpus}" ]] && jobs="${cpus}"
  [[ "${jobs}" -lt 1 ]] && jobs=1
  echo "${jobs}"
}

if [[ -z "${BUILD_JOBS:-}" || "${BUILD_JOBS}" == "auto" ]]; then
  JOBS="$(auto_jobs)"
else
  JOBS="${BUILD_JOBS}"
fi

[[ -d "${WORKDIR}" ]] || die "gki tree not found at ${WORKDIR}; run 'scripts/build.sh sync' first"
[[ -x "${WORKDIR}/tools/bazel" ]] || die "bazel wrapper missing at ${WORKDIR}/tools/bazel"
require_cmd awk
mkdir -p "${DIST}"
cd "${WORKDIR}"
log "building //common:kernel_aarch64_dist (LTO=${LTO}, jobs=${JOBS})"
tools/bazel run \
  --jobs="${JOBS}" \
  --lto="${LTO}" \
  //common:kernel_aarch64_dist -- --destdir="${DIST}"
