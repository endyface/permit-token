#!/usr/bin/env python3
"""Dump the PermitToken ABI into build/permit-token.json via solc."""

import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "PermitToken.sol"
OUT = ROOT / "build" / "permit-token.json"


def main() -> int:
    if not SOURCE.exists():
        print(f"missing source: {SOURCE}", file=sys.stderr)
        return 2
    raw = subprocess.run(
        ["solc", "--abi", str(SOURCE)],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    abi = json.loads(raw[raw.index("[") :])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(abi, indent=2) + "\n", encoding="utf-8")
    print(f"{len(abi)} entries -> {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
