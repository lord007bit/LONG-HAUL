"""Stage 6 (A3): Vidarbha & Khandesh freight sites (fictional operators,
real district economies).

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_vidarbha.py
Row: (key, en, context, tone, max_length).
"""
C = "Freight site name (fictional operator, real district)"
ROWS = [
    ("MAP_SITE_AMRAVATI_COTTON", "Amravati Cotton Market", C, "neutral", 32),
    ("MAP_SITE_AKOLA_DAL_OIL", "Akola Dal & Oil Mills", C, "neutral", 32),
    ("MAP_SITE_HINGANGHAT_SPINNING", "Hinganghat Spinning Mill", C, "neutral", 32),
    ("MAP_SITE_WARDHA_STEEL", "Wardha Steel Works", C, "neutral", 32),
    ("MAP_SITE_KHAMGAON_MANDI", "Khamgaon Cotton & Oil Market", C, "neutral", 32),
    ("MAP_SITE_DHULE_TEXTILE", "Dhule Textile Park", C, "neutral", 32),
]
