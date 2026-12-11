#!/usr/bin/env python3
"""Line coverage gate for an lcov file (e.g. Flutter's coverage/lcov.info). Standard library only.

Usage: check_coverage.py <lcov.info> <min-percent>
Exit code 1 if the line coverage is below the limit or the file has no lines.
"""
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 2
    path, limit = Path(sys.argv[1]), float(sys.argv[2])
    found = hit = 0
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("LF:"):
            found += int(line[3:])
        elif line.startswith("LH:"):
            hit += int(line[3:])
    if found == 0:
        print(f"{path}: keine Zeilen erfasst", file=sys.stderr)
        return 1
    percent = 100.0 * hit / found
    print(f"Zeilen-Coverage {percent:.1f} % (Grenze {limit:.0f} %)")
    return 0 if percent >= limit else 1


if __name__ == "__main__":
    sys.exit(main())
