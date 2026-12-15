#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/common.sh
. "$(dirname "$0")/../lib/common.sh"
LOG_TAG="sync"

WORKDIR="${GKI_DIR}"
BRANCH="${GKI_MANIFEST_BRANCH}"
KERNEL_TAG="${GKI_KERNEL_TAG}"
JOBS="${SYNC_JOBS:-4}"

require_cmd repo git python3
mkdir -p "${WORKDIR}"
cd "${WORKDIR}"

repo init --depth=1 \
  -u https://android.googlesource.com/kernel/manifest \
  -b "${BRANCH}"

# The monthly manifest often points kernel/common at an android15-6.6-YYYY-MM
# head. AOSP later moves those heads to deprecated/, which makes repo sync fail
# with "couldn't find remote ref". Rewrite the manifest revision if needed.
MANIFEST="${WORKDIR}/.repo/manifests/default.xml"
if [[ -f "${MANIFEST}" ]]; then
  common_rev="$(
    python3 - "${MANIFEST}" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
for pat in (
    r'path="common"[^>]*revision="([^"]+)"',
    r'name="kernel/common"[^>]*revision="([^"]+)"',
    r'revision="([^"]+)"[^>]*path="common"',
    r'revision="([^"]+)"[^>]*name="kernel/common"',
):
    m = re.search(pat, text)
    if m:
        print(m.group(1))
        break
PY
  )"
  if [[ -n "${common_rev}" && "${common_rev}" != deprecated/* && "${common_rev}" != refs/* ]]; then
    if ! git ls-remote --exit-code --heads \
        https://android.googlesource.com/kernel/common "${common_rev}" >/dev/null 2>&1; then
      if git ls-remote --exit-code --heads \
          https://android.googlesource.com/kernel/common "deprecated/${common_rev}" >/dev/null 2>&1; then
        log "rewrite kernel/common ${common_rev} -> deprecated/${common_rev}"
        python3 - "${MANIFEST}" "${common_rev}" <<'PY'
import sys
path, old = sys.argv[1], sys.argv[2]
text = open(path, encoding="utf-8").read()
open(path, "w", encoding="utf-8").write(
    text.replace(f'revision="{old}"', f'revision="deprecated/{old}"')
)
PY
      fi
    fi
  fi
fi

repo sync -c --no-tags --fail-fast -j"${JOBS}"

git -C common fetch --depth=1 \
  https://android.googlesource.com/kernel/common "tag" "${KERNEL_TAG}"
git -C common checkout --detach FETCH_HEAD

awk '/^VERSION|^PATCHLEVEL|^SUBLEVEL/{print}' common/Makefile | paste -sd. -
git -C common log -1 --oneline
log "AOSP GKI synced at ${KERNEL_TAG}"
