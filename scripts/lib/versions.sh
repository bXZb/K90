#!/usr/bin/env bash
# Version/ref resolution for the K90 GKI build. Source after lib/common.sh.

if [[ -n "${K90_VERSIONS_LOADED:-}" ]]; then
  return 0
fi
K90_VERSIONS_LOADED=1

# Verified KernelSU tag <-> susfs commit pairings (CI green + device verified).
paired_susfs() {
  case "$1" in
    v3.3.1) printf '%s' "bd7d199ac87808001127e8a6d076832e2938cf0d" ;;  # run #44/#47/#64
    *) return 1 ;;
  esac
}

resolve_versions() {
  local mode="" ksu_ref="" susfs_ref="HEAD" note=""
  local ksu_tag_in="${KSU_TAG:-}" ksu_commit_in="${KSU_COMMIT:-}"
  local susfs_commit_in="${SUSFS_COMMIT:-}" tmp paired

  if [[ -n "${susfs_commit_in}" ]]; then
    susfs_ref="${susfs_commit_in}"
  fi

  if [[ -n "${ksu_commit_in}" ]]; then
    mode="manual-commit"
    ksu_ref="${ksu_commit_in}"
    if [[ -z "${susfs_commit_in}" ]]; then
      warn "指定了 KSU_COMMIT 但未指定 SUSFS_COMMIT——两者配对未经校验，susfs 将跟随 HEAD。"
    fi
  elif [[ -n "${ksu_tag_in}" ]]; then
    mode="manual-tag"
    ksu_ref="${ksu_tag_in}"
    if [[ -z "${susfs_commit_in}" ]]; then
      if paired="$(paired_susfs "${ksu_tag_in}")"; then
        susfs_commit_in="${paired}"
        susfs_ref="${paired}"
        note="（已验证配对表自动补全）"
      else
        warn "ksu_tag=${ksu_tag_in} 不在已验证配对表且未指定 susfs_commit——susfs 将跟随 HEAD，配对未经校验。"
      fi
    fi
  else
    mode="linked"
    require_cmd git
    tmp="$(mktemp -d)"
    if ! git clone --quiet --depth=30 --branch "${SUSFS_BRANCH}" "${SUSFS_REPO}" "${tmp}/susfs"; then
      rm -rf "${tmp}"
      die "failed to clone susfs from ${SUSFS_REPO}"
    fi
    if [[ -n "${susfs_commit_in}" ]]; then
      if ! checkout_commit_flexible "${tmp}/susfs" "${susfs_commit_in}" "${SUSFS_BRANCH}"; then
        rm -rf "${tmp}"
        die "failed to fetch susfs commit ${susfs_commit_in}"
      fi
      note="（手动 pin）"
    fi
    susfs_ref="$(git -C "${tmp}/susfs" rev-parse HEAD)"
    ksu_ref="$(git -C "${tmp}/susfs" log -30 --format=%B \
      | grep -oE 'tiann/KernelSU/commit/[0-9a-f]{40}' \
      | head -n1 | cut -d/ -f4 || true)"
    rm -rf "${tmp}"
    if [[ -z "${ksu_ref}" ]]; then
      die "susfs 最近 30 条提交里没有 tiann/KernelSU/commit/<sha> 同步点；请用 KSU_TAG / KSU_COMMIT / SUSFS_COMMIT 手动指定"
    fi
  fi

  KSU_REF_FINAL="${ksu_ref}"
  KSU_TAG="${ksu_tag_in}"
  SUSFS_REF_FINAL="${susfs_ref}"
  KSU_RESOLVE_MODE="${mode}"

  set_build_env KSU_REPO "${KSU_REPO}"
  set_build_env SUSFS_REPO "${SUSFS_REPO}"
  set_build_env SUSFS_BRANCH "${SUSFS_BRANCH}"
  set_build_env KSU_REF_FINAL "${KSU_REF_FINAL}"
  set_build_env KSU_TAG "${KSU_TAG}"
  set_build_env SUSFS_REF_FINAL "${SUSFS_REF_FINAL}"
  set_build_env KSU_RESOLVE_MODE "${KSU_RESOLVE_MODE}"

  log "mode=${mode}"
  if [[ "${mode}" == "linked" ]]; then
    log "KernelSU ref : ${KSU_REF_FINAL} (susfs sync point)"
  else
    log "KernelSU ref : ${KSU_REF_FINAL}"
  fi
  log "susfs        : ${SUSFS_REF_FINAL} ${note}"
}
