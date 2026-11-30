#!/usr/bin/env python3
"""Add or update English rows in game/Data/Localization/MasterText.csv.

Used by data generators (tools/career/gen_career_data.py) and for screen text
row files. A row is (key, en, context, tone, max_length[, translator_note[, speaker]]).
Existing keys keep their position; new keys are appended in the given order.
The CSV round-trips byte-identically (csv module, "\\n" line endings), so the
diff only shows real changes.

    python3 tools/loc/upsert_rows.py rows.py     # rows.py defines ROWS = [...]

A rows file may also define WORLD_ROWS = [(key, en, context, max_length[,
translator_note])] for WorldText.csv (text heard or seen inside the world:
signs, radio lines; decision D-13).

Stage L: both files carry a 'hi' column and a '_hi_src' column (a hash of the
English the Hindi was translated from). Upserts never touch them: the Hindi is
written by tools/loc/hindi.py. If an upsert changes the English, the stored
hash no longer matches and loc_lint reports the Hindi as stale until it is
re-translated.
"""
from __future__ import annotations

import csv
import io
import runpy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT / "game" / "Data" / "Localization" / "MasterText.csv"
WORLD_PATH = ROOT / "game" / "Data" / "Localization" / "WorldText.csv"
WORLD_HEADER = ["keys", "en", "hi", "_context_note", "_max_length", "_translator_note", "_hi_src"]
HEADER = ["keys", "en", "hi", "_context_note", "_speaker", "_tone", "_max_length", "_translator_note", "_hi_src"]


def upsert(rows: list[tuple], path: Path = CSV_PATH) -> tuple[int, int]:
    raw = path.read_text(encoding="utf-8")
    table = list(csv.reader(io.StringIO(raw, newline="")))
    if table[0] != HEADER:
        raise SystemExit(f"unexpected header {table[0]}")
    index = {r[0]: i for i, r in enumerate(table) if r}
    added = updated = 0
    seen: set[str] = set()
    for r in rows:
        key, en, ctx, tone, max_len = r[0], r[1], r[2], r[3], r[4]
        note = r[5] if len(r) > 5 else ""
        speaker = r[6] if len(r) > 6 else None
        if key in seen:
            raise SystemExit(f"duplicate key in input: {key}")
        seen.add(key)
        new = [key, en, "", ctx, speaker or "", tone, str(max_len), note, ""]
        if key in index:
            old = table[index[key]]
            merged = [key, en, old[2], ctx, old[4] if speaker is None else speaker, tone, str(max_len), note or old[7], old[8]]
            if merged != old:
                table[index[key]] = merged
                updated += 1
        else:
            index[key] = len(table)
            table.append(new)
            added += 1
    out = io.StringIO()
    csv.writer(out, lineterminator="\n").writerows(table)
    path.write_text(out.getvalue(), encoding="utf-8")
    return added, updated


def upsert_world(rows: list[tuple], path: Path = WORLD_PATH) -> tuple[int, int]:
    """Appends new rows and rewrites changed ones; untouched lines keep their
    exact bytes (WorldText.csv is hand-edited, so its quoting is preserved)."""
    raw = path.read_text(encoding="utf-8")
    lines = raw.rstrip("\n").split("\n")
    if next(csv.reader([lines[0]])) != WORLD_HEADER:
        raise SystemExit(f"unexpected header {lines[0]}")
    index = {next(csv.reader([l]))[0]: i for i, l in enumerate(lines) if l}

    def fmt(row: list[str]) -> str:
        out = io.StringIO()
        csv.writer(out, lineterminator="").writerow(row)
        return out.getvalue()

    added = updated = 0
    for r in rows:
        key, en, ctx, max_len = r[0], r[1], r[2], r[3]
        note = r[4] if len(r) > 4 else ""
        if key in index:
            old = next(csv.reader([lines[index[key]]]))
            new = [key, en, old[2], ctx, str(max_len), note or old[5], old[6]]
            if new != old:
                lines[index[key]] = fmt(new)
                updated += 1
        else:
            index[key] = len(lines)
            lines.append(fmt([key, en, "", ctx, str(max_len), note, ""]))
            added += 1
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return added, updated


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    ns = runpy.run_path(sys.argv[1])
    if "ROWS" in ns:
        a, u = upsert(ns["ROWS"])
        print(f"MasterText.csv: {a} added, {u} updated")
    if "WORLD_ROWS" in ns:
        a, u = upsert_world(ns["WORLD_ROWS"])
        print(f"WorldText.csv: {a} added, {u} updated")
