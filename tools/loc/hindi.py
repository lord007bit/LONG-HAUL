#!/usr/bin/env python3
"""Hindi column tools (Stage L, localization-architecture section 11).

MasterText.csv and WorldText.csv are the single source of truth: each row has
an 'en' cell, a 'hi' cell and a hidden '_hi_src' cell (a short hash of the
English the Hindi was translated from, so tools/loc/loc_lint.py can report a
Hindi cell as stale when the English changes later).

    python3 tools/loc/hindi.py apply BATCH.py [BATCH.py ...]
        BATCH.py defines HI = {"KEY": "हिन्दी पाठ", ...}. Writes each 'hi' cell
        and stamps '_hi_src' with the current English.
    python3 tools/loc/hindi.py status
        Coverage, stale and missing counts per key family.
    python3 tools/loc/hindi.py todo [PREFIX ...] [--limit N]
        Rows without (current) Hindi, as tab-separated key / English / notes.
    python3 tools/loc/hindi.py export-review OUT.csv [PREFIX ...]
        A review sheet for the native-speaker review (D-9): one row per line
        with area, English, Hindi, context, speaker, tone and notes, plus two
        empty columns, 'your_hindi' and 'your_comment'. UTF-8 with a BOM so
        Excel shows Devanagari; Google Sheets and LibreOffice open it as is.
    python3 tools/loc/hindi.py import-review IN.csv [--dry-run]
        Applies every non-empty 'your_hindi' cell (placeholders and BBCode are
        checked first) and prints every 'your_comment' so it can be answered.
"""
from __future__ import annotations

import csv
import hashlib
import io
import re
import runpy
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
LOC = ROOT / "game" / "Data" / "Localization"
MASTER = LOC / "MasterText.csv"
WORLD = LOC / "WorldText.csv"
PLACEHOLDER_RE = re.compile(r"\{([^{}]*)\}")
TAG_RE = re.compile(r"\[(/?)([a-z_]+)(=[^\]]*)?\]")

# Review-sheet area names per key family (what a reviewer sees in the game).
AREAS = {
    "UI": "Menus and common buttons", "SET": "Settings", "HUD": "Driving HUD", "PERF": "Performance overlay",
    "MAP": "Places and map", "CON": "Contracts", "JOB": "Job board", "RES": "Delivery results",
    "CARGO": "Cargo", "VEH": "Trucks", "GAR": "Garage", "DLR": "Dealer", "WSH": "Workshop",
    "UPG": "Upgrades", "COS": "Customisation", "SHOP": "Workshop tiers", "RPG": "Skills and progression",
    "SKL": "Skills screen", "PRF": "Driver profile", "ACH": "Achievements", "BIZ": "Business",
    "FIN": "Finance and ledger", "ERR": "Error messages", "FMT": "Number and time formats",
    "DLG": "Story dialogue", "MSG": "Phone messages", "QST": "Quests (journal)", "STORY": "Story journal",
    "STY": "Story screens", "EVT": "World events", "END": "Endings", "PHOTO": "Photo mode",
    "SYSTEM": "System messages", "WORLD": "In-world text (signs, radio)", "NAME": "People's names (drivers)",
}


def hi_hash(en: str) -> str:
    return hashlib.sha1(en.encode("utf-8")).hexdigest()[:8]


def _read(path: Path) -> tuple[list[str], list[list[str]], str]:
    raw = path.read_text(encoding="utf-8")
    table = list(csv.reader(io.StringIO(raw, newline="")))
    return table[0], table[1:], raw


def _write_master(header: list[str], rows: list[list[str]]) -> None:
    out = io.StringIO()
    csv.writer(out, lineterminator="\n").writerows([header] + rows)
    MASTER.write_text(out.getvalue(), encoding="utf-8")


def _write_world(changed: dict[str, list[str]]) -> None:
    """WorldText.csv is hand-edited: only changed lines are re-quoted."""
    lines = WORLD.read_text(encoding="utf-8").rstrip("\n").split("\n")
    for i, line in enumerate(lines[1:], 1):
        if not line:
            continue
        key = next(csv.reader([line]))[0]
        if key in changed:
            buf = io.StringIO()
            csv.writer(buf, lineterminator="").writerow(changed[key])
            lines[i] = buf.getvalue()
    WORLD.write_text("\n".join(lines) + "\n", encoding="utf-8")


def tables() -> list[tuple[Path, list[str], list[list[str]]]]:
    out = []
    for path in (MASTER, WORLD):
        header, rows, _ = _read(path)
        out.append((path, header, rows))
    return out


def problems(en: str, hi: str) -> list[str]:
    """Placeholder and BBCode parity (the same checks loc_lint makes)."""
    out = []
    if sorted(PLACEHOLDER_RE.findall(en)) != sorted(PLACEHOLDER_RE.findall(hi)):
        out.append(f"placeholders {sorted(PLACEHOLDER_RE.findall(hi))} != {sorted(PLACEHOLDER_RE.findall(en))}")
    if sorted(m.group(0) for m in TAG_RE.finditer(en)) != sorted(m.group(0) for m in TAG_RE.finditer(hi)):
        out.append("BBCode tags differ from the English")
    return out


def apply(mapping: dict[str, str], source: str = "") -> int:
    """Writes Hindi cells. Returns the number of errors (unknown keys, parity)."""
    errors = 0
    left = dict(mapping)
    for path, header, rows in tables():
        ki, ei, hi_i, si = 0, header.index("en"), header.index("hi"), header.index("_hi_src")
        changed: dict[str, list[str]] = {}
        for r in rows:
            if not r or r[ki] not in left:
                continue
            text = left.pop(r[ki]).strip()
            bad = problems(r[ei], text)
            if bad:
                print(f"ERROR {source}{r[ki]}: {'; '.join(bad)}")
                errors += 1
                continue
            if r[hi_i] != text or r[si] != hi_hash(r[ei]):
                r[hi_i] = text
                r[si] = hi_hash(r[ei])
                changed[r[ki]] = r
        if changed:
            if path == MASTER:
                _write_master(header, rows)
            else:
                _write_world(changed)
    for k in left:
        print(f"ERROR {source}{k}: unknown key")
        errors += 1
    return errors


def status() -> str:
    total, done, stale = Counter(), Counter(), Counter()
    for _, header, rows in tables():
        ei, hi_i, si = header.index("en"), header.index("hi"), header.index("_hi_src")
        for r in rows:
            if not r or r[0].startswith("META_"):
                continue
            fam = r[0].split("_")[0]
            total[fam] += 1
            if r[hi_i].strip():
                if r[si] == hi_hash(r[ei]):
                    done[fam] += 1
                else:
                    stale[fam] += 1
    lines = [f"{'family':8} {'done':>5} {'stale':>5} {'total':>5}"]
    for fam in sorted(total, key=lambda f: -total[f]):
        lines.append(f"{fam:8} {done[fam]:5} {stale[fam]:5} {total[fam]:5}")
    t, d, s = sum(total.values()), sum(done.values()), sum(stale.values())
    lines.append(f"hindi: {d}/{t} current ({100.0 * d / max(t, 1):.1f} %), {s} stale, {t - d - s} missing")
    return "\n".join(lines)


def todo(prefixes: list[str], limit: int) -> str:
    out = []
    for _, header, rows in tables():
        ix = {h: i for i, h in enumerate(header)}
        for r in rows:
            if not r or r[0].startswith("META_"):
                continue
            if prefixes and not r[0].startswith(tuple(prefixes)):
                continue
            if r[ix["hi"]].strip() and r[ix["_hi_src"]] == hi_hash(r[ix["en"]]):
                continue
            note = " | ".join(x for x in (r[ix["_context_note"]], r[ix.get("_speaker", ix["_context_note"])] if "_speaker" in ix else "",
                                          r[ix["_tone"]] if "_tone" in ix else "", r[ix["_translator_note"]]) if x)
            out.append(f"{r[0]}\t{r[ix['en']]}\t{note}")
            if len(out) >= limit:
                return "\n".join(out)
    return "\n".join(out)


def export_review(out_path: Path, prefixes: list[str]) -> int:
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["key", "area", "english", "hindi", "context", "speaker", "tone", "max_length", "translator_note",
                "your_hindi", "your_comment"])
    n = 0
    rows_out = []
    for _, header, rows in tables():
        ix = {h: i for i, h in enumerate(header)}
        for r in rows:
            if not r or r[0].startswith("META_"):
                continue
            if prefixes and not r[0].startswith(tuple(prefixes)):
                continue
            fam = r[0].split("_")[0]
            rows_out.append([r[0], AREAS.get(fam, fam), r[ix["en"]], r[ix["hi"]], r[ix["_context_note"]],
                             r[ix["_speaker"]] if "_speaker" in ix else "", r[ix["_tone"]] if "_tone" in ix else "",
                             r[ix["_max_length"]], r[ix["_translator_note"]], "", ""])
    order = list(AREAS)
    rows_out.sort(key=lambda x: (order.index(x[0].split("_")[0]) if x[0].split("_")[0] in order else 99,))
    for row in rows_out:
        w.writerow(row)
        n += 1
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text("\ufeff" + buf.getvalue(), encoding="utf-8")
    return n


def import_review(in_path: Path, dry_run: bool) -> int:
    text = in_path.read_text(encoding="utf-8-sig")
    reader = csv.DictReader(io.StringIO(text, newline=""))
    fixes: dict[str, str] = {}
    comments = []
    for row in reader:
        key = (row.get("key") or "").strip()
        if not key:
            continue
        if (row.get("your_hindi") or "").strip():
            fixes[key] = row["your_hindi"].strip()
        if (row.get("your_comment") or "").strip():
            comments.append(f"{key}: {row['your_comment'].strip()}")
    print(f"review: {len(fixes)} corrected lines, {len(comments)} comments")
    for c in comments:
        print("COMMENT", c)
    if dry_run:
        return 0
    return apply(fixes, f"{in_path.name}: ")


def main(argv: list[str]) -> int:
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd, args = argv[1], argv[2:]
    if cmd == "apply":
        errors = 0
        n = 0
        for f in args:
            ns = runpy.run_path(f)
            n += len(ns["HI"])
            errors += apply(ns["HI"], f"{Path(f).name}: ")
        print(f"applied {n - errors} Hindi cells, {errors} errors")
        return 1 if errors else 0
    if cmd == "status":
        print(status())
        return 0
    if cmd == "todo":
        limit = 10 ** 6
        if "--limit" in args:
            i = args.index("--limit")
            limit = int(args[i + 1])
            args = args[:i] + args[i + 2:]
        print(todo(args, limit))
        return 0
    if cmd == "export-review":
        n = export_review(Path(args[0]), args[1:])
        print(f"review sheet: {n} lines -> {args[0]}")
        return 0
    if cmd == "import-review":
        return 1 if import_review(Path(args[0]), "--dry-run" in args) else 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
