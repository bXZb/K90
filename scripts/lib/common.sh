#!/usr/bin/env bash
# Shared paths, logging, and build.env helpers for the K90 GKI build scripts.
# Source this file from other scripts; do not execute it directly.

if [[ -n "${K90_COMMON_LOADED:-}" ]]; then
  return 0
fi
K90_COMMON_LOADED=1

set -euo pipefail

COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${COMMON_DIR}/../.." && pwd)"

SCRIPTS_DIR="${ROOT}/scripts"
STEPS_DIR="${SCRIPTS_DIR}/steps"
LIBS_DIR="${SCRIPTS_DIR}/lib"
CONFIGS_DIR="${ROOT}/configs"
OUT_DIR="${ROOT}/out"
GKI_DIR="${ROOT}/gki"
KERNEL_ROOT="${GKI_DIR}/common"
THIRD_PARTY_DIR="${ROOT}/third_party"
SUSFS_DIR="${THIRD_PARTY_DIR}/susfs4ksu"
BUILD_ENV_FILE="${OUT_DIR}/build.env"

export ROOT SCRIPTS_DIR STEPS_DIR LIBS_DIR CONFIGS_DIR OUT_DIR GKI_DIR KERNEL_ROOT
export THIRD_PARTY_DIR SUSFS_DIR BUILD_ENV_FILE

: "${KSU_REPO:=https://github.com/tiann/KernelSU.git}"
: "${SUSFS_REPO:=https://gitlab.com/simonpunk/susfs4ksu.git}"
: "${SUSFS_BRANCH:=gki-android15-6.6}"
: "${GKI_MANIFEST_BRANCH:=common-android15-6.6}"
: "${GKI_KERNEL_TAG:=android15-6.6-2025-03_r15}"
export KSU_REPO SUSFS_REPO SUSFS_BRANCH GKI_MANIFEST_BRANCH GKI_KERNEL_TAG

log()  { printf '[%s] %s\n' "${LOG_TAG:-build}" "$*"; }
warn() { printf '[%s] WARNING: %s\n' "${LOG_TAG:-build}" "$*" >&2; }
die()  { printf '[%s] ERROR: %s\n' "${LOG_TAG:-build}" "$*" >&2; exit 1; }

require_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "${cmd}" >/dev/null 2>&1 || die "missing command: ${cmd}"
  done
}

load_build_env() {
  [[ -f "${BUILD_ENV_FILE}" ]] || die "out/build.env not found; run 'scripts/build.sh plan' first"
  # shellcheck disable=SC1090
  . "${BUILD_ENV_FILE}"
}

set_build_env() {
  local key="$1" value="$2" tmp line replaced=0
  mkdir -p "${OUT_DIR}"
  touch "${BUILD_ENV_FILE}"
  tmp="${BUILD_ENV_FILE}.tmp"
  : > "${tmp}"
  while IFS= read -r line || [[ -n "${line}" ]]; do
    if [[ "${line}" == "${key}="* ]]; then
      printf '%s=%s\n' "${key}" "${value}"
      replaced=1
    else
      printf '%s\n' "${line}"
    fi
  done < "${BUILD_ENV_FILE}" > "${tmp}"
  if [[ "${replaced}" -eq 0 ]]; then
    printf '%s=%s\n' "${key}" "${value}" >> "${tmp}"
  fi
  mv "${tmp}" "${BUILD_ENV_FILE}"
}

github_append_env() {
  [[ -n "${GITHUB_ENV:-}" ]] || return 0
  printf '%s\n' "$1" >> "${GITHUB_ENV}"
}

# Fetch and detach at an arbitrary commit/tag/ref. Full SHAs are fetched
# directly; short SHAs fall back to deepening history before resolving locally.
checkout_commit_flexible() {
  local dir="$1" ref="$2" branch="$3" full
  if git -C "${dir}" fetch --quiet --depth=30 origin "${ref}" 2>/dev/null; then
    git -C "${dir}" checkout -q --detach FETCH_HEAD
    return 0
  fi
  if [[ "${ref}" =~ ^[0-9a-fA-F]{4,40}$ ]]; then
    git -C "${dir}" fetch --quiet --unshallow origin "${branch}" 2>/dev/null \
      || git -C "${dir}" fetch --quiet --deepen=500 origin "${branch}" 2>/dev/null \
      || true
    full="$(git -C "${dir}" rev-parse --verify "${ref}^{commit}" 2>/dev/null || true)"
    if [[ -n "${full}" ]]; then
      git -C "${dir}" checkout -q --detach "${full}"
      return 0
    fi
  fi
  return 1
}

export_build_env_to_github() {
  [[ -n "${GITHUB_ENV:-}" ]] || return 0
  local key value
  for key in KSU_REF_FINAL KSU_TAG SUSFS_REF_FINAL KSU_RESOLVE_MODE; do
    value="${!key:-}"
    github_append_env "${key}=${value}"
  done
}

write_github_summary() {
  [[ -n "${GITHUB_STEP_SUMMARY:-}" ]] || return 0
  {
    echo "### 构建计划"
    echo "| 组件 | 值 |"
    echo "|---|---|"
    echo "| KernelSU ref | \`${KSU_REF_FINAL}\`（${KSU_RESOLVE_MODE}） |"
    echo "| susfs | \`${SUSFS_REPO}\` @ \`${SUSFS_REF_FINAL}\` |"
    echo "| GKI | ${GKI_KERNEL_TAG}（4K） |"
    echo "| LTO / jobs | ${LTO:-thin} / ${BUILD_JOBS:-auto} |"
  } >> "${GITHUB_STEP_SUMMARY}"
}
