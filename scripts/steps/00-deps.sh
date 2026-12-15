#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
LOG_TAG="deps"

[[ "${EUID:-$(id -u)}" -eq 0 ]] || die "dependency installation requires root; run 'sudo scripts/build.sh deps'"
require_cmd apt-get
export DEBIAN_FRONTEND=noninteractive

# Runner images can ship stale apt indexes (old debs disappear upstream and
# install fails with 404). Refresh before installing.
log "installing build dependencies"
apt-get update
apt-get install -y --no-install-recommends \
  git git-lfs curl wget unzip zip rsync patch \
  python3 python3-pip python3-setuptools \
  build-essential flex bison bc libssl-dev libelf-dev \
  libncurses-dev dwarves cpio \
  default-jre-headless \
  ca-certificates \
  pkg-config \
  openssl libxml2-utils file xxd \
  lz4 zstd xz-utils
apt-get install -y --no-install-recommends python-is-python3 || true

if ! command -v repo >/dev/null 2>&1; then
  curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo \
    -o /usr/local/bin/repo
  chmod a+x /usr/local/bin/repo
fi
log "dependencies ready"
