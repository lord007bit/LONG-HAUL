#!/usr/bin/env python3
"""Stage L typography QA (localization-architecture §8 and §11 step 12): shape
every Hindi string with HarfBuzz through the game's font chain and fail on
broken text.

The game renders with Godot's TextServerAdvanced (HarfBuzz). This check uses
the same shaper (uharfbuzz) on the same font files, in the same fallback order
as ThemeFactory.build_font(): Noto Sans, then Noto Sans Devanagari, then the
Noto Sans Math arrows subset. Each string is split into runs by the first font
in the chain that has the character, and each run is shaped with its font.

Fails on:
  * a character no font in the chain has (it would draw as tofu);
  * a .notdef glyph in a shaped run;
  * a dotted circle (U+25CC) that HarfBuzz inserted because a matra, virama or
    nukta has no base to attach to (a typing error such as "ि" after a space);
  * a Devanagari run whose shaped advance is zero (nothing would be drawn).

Also shapes the test-only stress strings in
game/Tests/Fixtures/Typography/devanagari_samples.txt (conjuncts, reph, nukta,
matras, mixed scripts), which must shape cleanly too.

    python3 tools/loc/hindi_shaping.py          # needs: pip install -r tools/loc/requirements.txt
    python3 tools/loc/hindi_shaping.py --self-test   # the checker catches broken text
"""
from __future__ import annotations

import csv
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
FONTS = [GAME / "Assets" / "Fonts" / n for n in
         ("NotoSans-Variable.ttf", "NotoSansDevanagari-Variable.ttf", "NotoSansMath-Arrows.ttf")]
TABLES = [GAME / "Data" / "Localization" / n for n in ("MasterText.csv", "WorldText.csv")]
FIXTURE = GAME / "Tests" / "Fixtures" / "Typography" / "devanagari_samples.txt"
DOTTED_CIRCLE = 0x25CC
# Joiners and the like are layout controls: shaped with their neighbours.
CONTROLS = {0x200C, 0x200D, 0x200B, 0xFEFF, 0x0A, 0x0D, 0x09}


def is_deva(cp: int) -> bool:
    return 0x0900 <= cp <= 0x097F or 0xA8E0 <= cp <= 0xA8FF


class Font:
    def __init__(self, path: Path) -> None:
        import uharfbuzz as hb
        self.hb = hb
        self.path = path
        blob = hb.Blob.from_file_path(str(path))
        self.face = hb.Face(blob)
        self.font = hb.Font(self.face)
        self.cmap = set(self.face.unicodes)
        self.dotted_gid = self.font.get_nominal_glyph(DOTTED_CIRCLE)

    def shape(self, text: str):
        buf = self.hb.Buffer()
        buf.add_str(text)
        buf.guess_segment_properties()
        if any(is_deva(ord(c)) for c in text):
            buf.language = "hi"
        self.hb.shape(self.font, buf, {})
        return buf.glyph_infos, buf.glyph_positions


def runs(text: str, chain: list[Font]) -> list[tuple[int, str]] | str:
    """[(font index, run text)], or the first character no font has."""
    out: list[tuple[int, str]] = []
    cur = -1
    buf = ""
    for ch in text:
        cp = ord(ch)
        if cp in CONTROLS or (ch.isspace() and cur >= 0):
            idx = cur if cur >= 0 else 0
        else:
            # Devanagari prefers the Devanagari font even if the Latin font has
            # a few shared marks (danda), so clusters stay in one run.
            idx = next((i for i, f in enumerate(chain) if cp in f.cmap and not (i == 0 and is_deva(cp))), -1)
            if idx < 0:
                return ch
        if idx != cur and buf:
            out.append((cur, buf))
            buf = ""
        cur = idx
        buf += ch
    if buf:
        out.append((cur, buf))
    return out


def check(text: str, chain: list[Font]) -> list[str]:
    problems: list[str] = []
    rs = runs(text, chain)
    if isinstance(rs, str):
        return [f"no font has U+{ord(rs):04X} '{rs}'"]
    for idx, run in rs:
        f = chain[idx]
        infos, poss = f.shape(run)
        for gi in infos:
            if gi.codepoint == 0 and not run[gi.cluster].isspace() and ord(run[gi.cluster]) not in CONTROLS:
                problems.append(f".notdef for '{run[gi.cluster]}' in {f.path.name}")
            if f.dotted_gid and gi.codepoint == f.dotted_gid and DOTTED_CIRCLE not in map(ord, run):
                problems.append(f"broken cluster (dotted circle) near '{run[max(0, gi.cluster - 1):gi.cluster + 2]}'")
        if any(is_deva(ord(c)) for c in run) and sum(p.x_advance for p in poss) <= 0:
            problems.append(f"zero-width Devanagari run '{run}'")
    return problems


def strings() -> list[tuple[str, str]]:
    out: list[tuple[str, str]] = []
    for t in TABLES:
        with t.open(encoding="utf-8", newline="") as fh:
            for r in csv.DictReader(fh):
                if r.get("hi"):
                    out.append((f"{t.name}:{r['keys']}", r["hi"]))
    if FIXTURE.exists():
        for n, line in enumerate(FIXTURE.read_text(encoding="utf-8").splitlines(), 1):
            if line.strip() and not line.startswith("#"):
                out.append((f"{FIXTURE.name}:{n}", line))
    return out


def main() -> int:
    try:
        chain = [Font(p) for p in FONTS]
    except ImportError:
        print("hindi_shaping: uharfbuzz missing (pip install -r tools/loc/requirements.txt)")
        return 2
    if "--self-test" in sys.argv:
        return self_test(chain)
    items = strings()
    errors = 0
    for where, text in items:
        for p in check(text, chain):
            print(f"ERROR {where}: {p}: {text[:80]}")
            errors += 1
    fixture_n = sum(1 for w, _ in items if w.startswith(FIXTURE.name))
    print(f"hindi_shaping: {len(items) - fixture_n} Hindi strings + {fixture_n} fixture lines shaped, {errors} errors")
    return 1 if errors else 0


def self_test(chain: list[Font]) -> int:
    cases = [
        ("ट्रक, क़र्ज़, धर्मकाँटा → पुणे ₹1,25,000।", None),
        ("ट्रक ि", "dotted circle"),          # a matra with no base
        ("ट्रक ्", "dotted circle"),          # a lone virama
        ("ट्रक ☃", "no font"),                # a glyph no font has
    ]
    bad = 0
    for text, want in cases:
        got = check(text, chain)
        ok = (not got) if want is None else any(want in g for g in got)
        bad += 0 if ok else 1
        print(f"{'ok  ' if ok else 'FAIL'} {text!r}: {got or 'clean'}")
    print(f"hindi_shaping self-test: {len(cases) - bad}/{len(cases)} ok")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
