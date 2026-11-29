#!/usr/bin/env python3
"""Flags hard-coded player-facing strings in GDScript and scenes
(localization-architecture §4). A string literal assigned to a text-bearing
property or passed to a text-bearing call must be empty, a String ID, or
contain no letters (glyphs / numbers such as "●", "▲", "%.1f" are allowed).
Escape hatch: append `# loc-ok: <reason>` to the line.
Exit 1 on findings."""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
TEXT_PROPS = r"(?:text|tooltip_text|placeholder_text|title|dialog_text|ok_button_text|cancel_button_text)"
PATTERNS = [
    re.compile(r"\b" + TEXT_PROPS + r"\s*=\s*\"([^\"]*)\""),
    re.compile(r"\.(?:set_text|add_item|add_tab|set_tab_title|set_item_text|add_check_item|append_text|add_text|push_notification)\(\s*\"([^\"]*)\""),
    re.compile(r"\b(?:Label|Button|RichTextLabel|LineEdit|CheckBox)\.new\(\s*\"([^\"]*)\""),
    re.compile(r"\btr\(\s*\"([^\"]*)\""),
]
TSCN = re.compile(r"^(?:text|tooltip_text|placeholder_text|title) = \"([^\"]*)\"")
KEY_RE = re.compile(r"^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$")
LETTER = re.compile(r"[A-Za-z\u0900-\u097F]")
SKIP_DIRS = ("addons/", "Tests/")


def offending(s: str) -> bool:
    return bool(s) and not KEY_RE.match(s) and bool(LETTER.search(re.sub(r"\\[ntr\\\"]|%[-+ 0#]*\d*(?:\.\d+)?[a-zA-Z]", "", s)))


def main() -> int:
    findings = []
    for p in sorted(GAME.rglob("*")):
        rel = p.relative_to(GAME).as_posix()
        if rel.startswith(SKIP_DIRS) or p.suffix not in (".gd", ".tscn"):
            continue
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            if "# loc-ok:" in line:
                continue
            pats = [TSCN] if p.suffix == ".tscn" else PATTERNS
            for pat in pats:
                for m in pat.finditer(line):
                    if offending(m.group(1)):
                        findings.append(f"{p.relative_to(ROOT)}:{n}: hard-coded text \"{m.group(1)}\"")
    for f in findings:
        print("ERROR", f)
    print(f"hardcoded_lint: {len(findings)} findings")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
