"""Stage 8 C: regional truck-art decal sets (garage > customise > decal).

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage8_truck_art.py
    python3 tools/loc/hindi.py apply tools/loc/rows/stage8_truck_art.py

Each set paints the headboard, the side medallions, the border strips and the
rear slogan in one region's style (indian-authenticity-reference §2.3). The
Hindi below was reviewed and set by the project owner (2026-12-01); do not
reword without the owner's review.
"""
NOTE = "A full truck-art set: headboard, side medallions, border strips and rear slogan painted in this region's style."
ROWS = [
    ("COS_DECAL_ART_NORTHERN", "Northern truck art", "Truck decal / painted slogan", "neutral", 24, NOTE),
    ("COS_DECAL_ART_RAJASTHANI", "Rajasthani truck art", "Truck decal / painted slogan", "neutral", 24, NOTE),
    ("COS_DECAL_ART_MAHARASHTRIAN", "Maharashtrian truck art", "Truck decal / painted slogan", "neutral", 24, NOTE),
    ("COS_DECAL_ART_SOUTHERN", "Southern truck art", "Truck decal / painted slogan", "neutral", 24, NOTE),
]

HI = {
    "COS_DECAL_ART_NORTHERN": "उत्तर भारत की ट्रक आर्ट",
    "COS_DECAL_ART_RAJASTHANI": "राजस्थानी ट्रक आर्ट",
    "COS_DECAL_ART_MAHARASHTRIAN": "महाराष्ट्र की ट्रक आर्ट",
    "COS_DECAL_ART_SOUTHERN": "दक्षिण भारत की ट्रक आर्ट",
}
