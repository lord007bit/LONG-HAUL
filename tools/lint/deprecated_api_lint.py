#!/usr/bin/env python3
"""Fails on use of APIs marked deprecated in the Godot 4.7.2 class reference
(data: tools/lint/godot_4.7.2_deprecated.json, generated from the pinned
source by tools/godot/api_extract.py). Checks:
  * deprecated classes used as identifiers
  * `Class.member` where member is deprecated on that class
  * `.method(` / `.property` where the name is deprecated somewhere and is not
    a live (non-deprecated) name on any class (unambiguous)
Vendored addons are skipped. Exit 1 on findings."""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = json.loads((Path(__file__).parent / "godot_4.7.2_deprecated.json").read_text(encoding="utf-8"))
AMBIG = set(DATA["ambiguous_names"])
QUALIFIED: dict[tuple[str, str], str] = {}
UNAMBIG: dict[str, str] = {}
for cls, kinds in DATA["classes"].items():
    for kind, names in kinds.items():
        for n, note in names.items():
            QUALIFIED[(cls, n)] = note
            if n not in AMBIG and len(n) > 3:
                UNAMBIG[n] = f"{cls}.{n}: {note}"
DEP_CLASSES = DATA["deprecated_classes"]
COMMENT = re.compile(r"#.*$")
STRING = re.compile(r'"(?:\\.|[^"\\])*"')


def main() -> int:
    findings = []
    for p in sorted((ROOT / "game").rglob("*.gd")):
        rel = p.relative_to(ROOT / "game").as_posix()
        if rel.startswith("addons/"):
            continue
        for n, raw in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            line = COMMENT.sub("", STRING.sub('""', raw))
            for m in re.finditer(r"\b([A-Z][A-Za-z0-9]+)\b(?:\.([a-z_A-Z0-9]+))?", line):
                cls, mem = m.group(1), m.group(2)
                if cls in DEP_CLASSES:
                    findings.append(f"{p.relative_to(ROOT)}:{n}: deprecated class {cls}: {DEP_CLASSES[cls][:80]}")
                if mem and (cls, mem) in QUALIFIED:
                    findings.append(f"{p.relative_to(ROOT)}:{n}: deprecated {cls}.{mem}: {QUALIFIED[(cls, mem)][:80]}")
            for m in re.finditer(r"\.([a-z_][a-z0-9_]*)\b", line):
                if m.group(1) in UNAMBIG:
                    findings.append(f"{p.relative_to(ROOT)}:{n}: deprecated {UNAMBIG[m.group(1)][:100]}")
    for f in findings:
        print("ERROR", f)
    print(f"deprecated_api_lint: {len(findings)} findings ({len(QUALIFIED)} deprecated members known)")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
