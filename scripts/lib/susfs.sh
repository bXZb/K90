#!/usr/bin/env bash
# SUSFS checkout helper shared by 02-kernelsu (10_ patch) and 03-susfs.
# Source after lib/common.sh.

if [[ -n "${K90_SUSFS_LOADED:-}" ]]; then
  return 0
fi
K90_SUSFS_LOADED=1

ensure_susfs_checkout() {
  local ref="${SUSFS_REF_FINAL:-HEAD}"
  require_cmd git

  if [[ ! -d "${SUSFS_DIR}/.git" ]]; then
    rm -rf "${SUSFS_DIR}"
    mkdir -p "${THIRD_PARTY_DIR}"
    git clone --quiet --depth=30 --branch "${SUSFS_BRANCH}" "${SUSFS_REPO}" "${SUSFS_DIR}" \
      || die "failed to clone susfs from ${SUSFS_REPO}"
  else
    local current_url
    current_url="$(git -C "${SUSFS_DIR}" remote get-url origin 2>/dev/null || true)"
    if [[ -n "${current_url}" && "${current_url}" != "${SUSFS_REPO}" ]]; then
      log "switching susfs remote: ${current_url} -> ${SUSFS_REPO}"
      git -C "${SUSFS_DIR}" remote set-url origin "${SUSFS_REPO}"
    fi
  fi

  if [[ -n "${ref}" && "${ref}" != "HEAD" ]]; then
    checkout_commit_flexible "${SUSFS_DIR}" "${ref}" "${SUSFS_BRANCH}" \
      || die "failed to fetch susfs commit ${ref}"
    log "susfs4ksu pinned @ $(git -C "${SUSFS_DIR}" rev-parse --short HEAD)"
  else
    git -C "${SUSFS_DIR}" fetch --quiet --depth=1 origin "${SUSFS_BRANCH}" \
      || die "failed to fetch susfs branch ${SUSFS_BRANCH}"
    git -C "${SUSFS_DIR}" checkout -q -B "${SUSFS_BRANCH}" FETCH_HEAD
    log "susfs4ksu HEAD @ $(git -C "${SUSFS_DIR}" rev-parse --short HEAD)"
  fi
}
