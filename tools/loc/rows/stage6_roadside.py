"""Stage 6 (A5): breakdown without the Roadside Rescue skill — why no rescue
comes, where the skill is, and the GPS to the nearest workshop.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_roadside.py
Row: (key, en, context, tone, max_length).
"""
ROWS = [
    ("HUD_ROADSIDE_NO_RESCUE", "Breakdown: {part} failed. No roadside rescue: on-the-spot repairs need the {skill} skill ({tree} tree, press {key}). Limp to a workshop.",
     "Toast when a part fails and the player lacks the Roadside Rescue skill; {part}, {skill}, {tree} translated; {key} = key that opens the skill tree", "neutral", 150),
    ("HUD_ROADSIDE_WORKSHOP_GPS", "GPS set to the nearest workshop: {place}, {km} km. It is marked on the map.",
     "Toast after a breakdown: the route now leads to the nearest workshop by driving time; {place} translated", "neutral", 90),
    ("HUD_ROADSIDE_NO_WORKSHOP", "No workshop can be reached by road from here. Get back on a road and try again.",
     "Toast: no route to any workshop (off road)", "neutral", 90),
    ("HUD_ROADSIDE_WORKSHOP_ARRIVED", "Workshop at {place}. Press {key} for the yard and the workshop.",
     "Toast: arrived at the guided workshop town; {key} = garage key", "neutral", 80),
    ("HUD_WORLD_ROUTE_WORKSHOP", "Workshop · {place} · {km} km",
     "HUD route row while guiding to a workshop after a breakdown", "neutral", 36),
]
