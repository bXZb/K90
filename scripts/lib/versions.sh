#!/usr/bin/env bash
# Version/ref resolution for the K90 GKI build. Source after lib/common.sh.
#
# SUSFS is the primary version source:
#   1. SUSFS_REF selects the susfs checkout (empty = official branch HEAD).
#   2. KSU_REF overrides tiann/KernelSU; when empty it is read from the
#      "tiann/KernelSU/commit/<sha>" sync point in the susfs commit log.

if [[ -n "${K90_VERSIONS_LOADED:-}" ]]; then
  return 0
fi
K90_VERSIONS_LOADED=1

resolve_versions() {
  local ksu_ref_in="${KSU_REF:-}" susfs_ref_in="${SUSFS_REF:-}" tmp

  require_cmd git
  tmp="$(mktemp -d)"
  if ! git clone --quiet --depth=30 --branch "${SUSFS_BRANCH}" "${SUSFS_REPO}" "${tmp}/susfs"; then
    rm -rf "${tmp}"
    die "failed to clone susfs from ${SUSFS_REPO}"
  fi

  if [[ -n "${susfs_ref_in}" ]]; then
    if ! checkout_commit_flexible "${tmp}/susfs" "${susfs_ref_in}" "${SUSFS_BRANCH}"; then
      rm -rf "${tmp}"
      die "failed to resolve susfs ref: ${susfs_ref_in}"
    fi
  fi
  SUSFS_REF_FINAL="$(git -C "${tmp}/susfs" rev-parse HEAD)"

  if [[ -n "${ksu_ref_in}" ]]; then
    KSU_REF_FINAL="${ksu_ref_in}"
  else
    KSU_REF_FINAL="$(git -C "${tmp}/susfs" log -30 --format=%B \
      | grep -oE 'tiann/KernelSU/commit/[0-9a-f]{40}' \
      | head -n1 | cut -d/ -f4 || true)"
  fi
  rm -rf "${tmp}"

  if [[ -z "${KSU_REF_FINAL}" ]]; then
    die "susfs ${SUSFS_REF_FINAL} 最近 30 条提交里没有 tiann/KernelSU/commit/<sha> 同步点；请显式填写 ksu_ref"
  fi

  mkdir -p "${OUT_DIR}"
  cat > "${BUILD_ENV_FILE}" <<EOF
KSU_REPO=${KSU_REPO}
SUSFS_REPO=${SUSFS_REPO}
SUSFS_BRANCH=${SUSFS_BRANCH}
KSU_REF_FINAL=${KSU_REF_FINAL}
KSU_TAG=
SUSFS_REF_FINAL=${SUSFS_REF_FINAL}
EOF

  if [[ -z "${ksu_ref_in}" ]]; then
    log "KernelSU ref : ${KSU_REF_FINAL} (susfs sync point)"
  else
    log "KernelSU ref : ${KSU_REF_FINAL}"
  fi
  log "susfs        : ${SUSFS_REF_FINAL}"
}
