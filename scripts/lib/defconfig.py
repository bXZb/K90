#!/usr/bin/env python3
"""Idempotently merge Kconfig fragments into gki_defconfig."""
from pathlib import Path
import re
import sys


ACTIVE_RE = re.compile(r"^(CONFIG_[A-Za-z0-9_]+)=(.*)$")
NOT_SET_RE = re.compile(r"^# (CONFIG_[A-Za-z0-9_]+) is not set$")


def parse_entry(line: str):
    stripped = line.strip()
    if not stripped:
        return None
    match = ACTIVE_RE.match(stripped)
    if match:
        return match.group(1), stripped
    match = NOT_SET_RE.match(stripped)
    if match:
        return match.group(1), stripped
    return None


def main() -> None:
    if len(sys.argv) < 3:
        raise SystemExit("usage: defconfig.py <gki_defconfig> <fragment>...")

    defconfig = Path(sys.argv[1])
    fragments = [Path(arg) for arg in sys.argv[2:]]
    lines = defconfig.read_text(encoding="utf-8").splitlines()

    index = {}
    for idx, line in enumerate(lines):
        entry = parse_entry(line)
        if entry:
            index[entry[0]] = idx

    changed = 0
    for fragment in fragments:
        for raw in fragment.read_text(encoding="utf-8").splitlines():
            entry = parse_entry(raw)
            if not entry:
                continue
            key, normalized = entry
            if key in index:
                idx = index[key]
                if lines[idx] != normalized:
                    lines[idx] = normalized
                    changed += 1
            else:
                lines.append(normalized)
                index[key] = len(lines) - 1
                changed += 1

    if changed:
        defconfig.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"    defconfig: {changed} line(s) updated from {len(fragments)} fragment(s)")


if __name__ == "__main__":
    main()
