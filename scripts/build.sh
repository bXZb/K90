#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=lib/common.sh
. "$(dirname "$0")/lib/common.sh"

usage() {
  cat <<'EOF'
Usage: scripts/build.sh <command> [options]

Commands:
  plan [--github-summary]  Resolve KernelSU/SUSFS refs into out/build.env
  deps                     Install build dependencies (requires root/sudo)
  sync                     Sync AOSP GKI and pin the manifest tag
  kernelsu                 Checkout KernelSU, apply 10_, integrate driver
  susfs                    Apply SUSFS kernel patches and SYSVIPC kABI patch
  config                   Merge defconfig fragments and apply GKI tuning
  build                    Build kernel_aarch64_dist with bazel
  pack                     Pack the AnyKernel3 zip
  all                      plan -> sync -> kernelsu -> susfs -> config -> build -> pack
  lint                     Syntax-check shell and Python scripts

Env overrides: KSU_TAG, KSU_COMMIT, SUSFS_COMMIT, KSU_REPO, SUSFS_REPO,
  SUSFS_BRANCH, LTO, BUILD_JOBS, AOSP_DIST, SYNC_JOBS, SCMVERSION_SUFFIX
EOF
}

cmd_plan() {
  LOG_TAG="plan"
  local summary=0
  if [[ "${1:-}" == "--github-summary" ]]; then
    summary=1
  fi
  # shellcheck source=lib/versions.sh
  . "${LIBS_DIR}/versions.sh"
  resolve_versions
  if [[ "${summary}" -eq 1 ]]; then
    write_github_summary
  fi
  export_build_env_to_github
}

ensure_plan() {
  [[ -f "${BUILD_ENV_FILE}" ]] || cmd_plan
}

run_step() {
  local step="$1"
  shift
  bash "${STEPS_DIR}/${step}" "$@"
}

install_deps() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    die "dependency installation requires root; run 'sudo scripts/build.sh deps'"
  fi
  run_step 00-deps.sh
}

case "${1:-help}" in
  plan)
    shift
    cmd_plan "$@"
    ;;
  deps)
    install_deps
    ;;
  sync)
    run_step 01-sync.sh
    ;;
  kernelsu)
    ensure_plan
    run_step 02-kernelsu.sh
    ;;
  susfs)
    ensure_plan
    run_step 03-susfs.sh
    ;;
  config)
    run_step 04-config.sh
    ;;
  build)
    run_step 05-build.sh
    ;;
  pack)
    ensure_plan
    run_step 06-pack.sh
    ;;
  all)
    cmd_plan
    run_step 01-sync.sh
    run_step 02-kernelsu.sh
    run_step 03-susfs.sh
    run_step 04-config.sh
    run_step 05-build.sh
    run_step 06-pack.sh
    ;;
  lint)
    bash "${SCRIPTS_DIR}/lint.sh"
    ;;
  -h|--help|help)
    usage
    ;;
  *)
    echo "Unknown command: ${1}" >&2
    usage >&2
    exit 1
    ;;
esac
