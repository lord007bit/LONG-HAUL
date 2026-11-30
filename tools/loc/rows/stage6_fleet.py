"""Stage 6 (A1): fleet running upkeep.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_fleet.py
Row: (key, en, context, tone, max_length).
"""
ROWS = [
    ("FIN_MEMO_FLEET_UPKEEP", "Fleet truck upkeep (oil, tyres, running repairs)", "Ledger posting memo (finance screen): per-km running upkeep of a company truck", "neutral", 60),
]
