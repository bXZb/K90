#!/usr/bin/env python3
"""Remove protected_exports_list from the kernel_aarch64 target in BUILD.bazel."""
from pathlib import Path
import sys


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: strip_protected_exports.py <BUILD.bazel>")

    path = Path(sys.argv[1])
    text = path.read_text(encoding="utf-8")
    start = text.find('"kernel_aarch64":')
    end = text.find('"kernel_aarch64_16k":')
    if start < 0 or end < 0 or end <= start:
        raise SystemExit('could not find "kernel_aarch64" block in BUILD.bazel')

    block = text[start:end]
    filtered = "".join(
        line
        for line in block.splitlines(keepends=True)
        if not ("protected_exports_list" in line and "abi_gki_protected_exports_aarch64" in line)
    )
    if filtered != block:
        path.write_text(text[:start] + filtered + text[end:], encoding="utf-8")
        print("    BUILD.bazel: removed protected_exports_list")
    else:
        print("    BUILD.bazel: protected_exports_list already absent")


if __name__ == "__main__":
    main()
