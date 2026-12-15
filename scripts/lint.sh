#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${ROOT}"

mapfile -t sh_files < <(find scripts -type f -name '*.sh' | sort)
for file in "${sh_files[@]}"; do
  bash -n "${file}"
done
echo "ok: bash -n (${#sh_files[@]} files)"

python3 -m py_compile scripts/lib/*.py
echo "ok: py_compile"

if command -v shellcheck >/dev/null 2>&1; then
  shellcheck -x -P SCRIPTDIR "${sh_files[@]}"
  echo "ok: shellcheck"
else
  echo "skip: shellcheck not installed"
fi
