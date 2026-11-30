#!/usr/bin/env python3
"""Add or update English rows in game/Data/Localization/MasterText.csv.

Used by data generators (tools/career/gen_career_data.py) and for screen text
row files. A row is (key, en, context, tone, max_length[, translator_note[, speaker]]).
Existing keys keep their position; new keys are appended in the given order.
The CSV round-trips byte-identically (csv module, "\\n" line endings), so the
diff only shows real changes.

    python3 tools/loc/upsert_rows.py rows.py     # rows.py defines ROWS = [...]
"""
from __future__ import annotations

import csv
import io
import runpy
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CSV_PATH = ROOT / "game" / "Data" / "Localization" / "MasterText.csv"
HEADER = ["keys", "en", "_context_note", "_speaker", "_tone", "_max_length", "_translator_note"]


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
        new = [key, en, ctx, speaker or "", tone, str(max_len), note]
        if key in index:
            old = table[index[key]]
            merged = [key, en, ctx, old[3] if speaker is None else speaker, tone, str(max_len), note or old[6]]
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


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    rows = runpy.run_path(sys.argv[1])["ROWS"]
    a, u = upsert(rows)
    print(f"MasterText.csv: {a} added, {u} updated")
