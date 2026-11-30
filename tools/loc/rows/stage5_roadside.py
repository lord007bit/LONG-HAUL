"""Stage 5 carry-over 5: roadside events (puncture / breakdown prompts) and
the roadside-fix input action.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage5_roadside.py
Row: (key, en, context, tone, max_length).
"""
ROWS = [
    ("HUD_ROADSIDE_PUNCTURE", "Puncture! Stop and press {key} to fit the spare wheel.", "Toast when a tyre fails on the road; {key} is the key name", "neutral", 70),
    ("HUD_ROADSIDE_BREAKDOWN", "Breakdown: {part} failed. Stop and press {key} for a roadside fix.", "Toast when a part fails on the road; {part} translated, {key} the key name", "neutral", 80),
    ("HUD_ROADSIDE_STOP_FIRST", "Stop the truck first.", "Toast: roadside fix while moving", "neutral", 40),
    ("HUD_ROADSIDE_NOTHING", "Nothing to fix at the roadside.", "Toast: roadside fix with no failure", "neutral", 50),
    ("HUD_ROADSIDE_LIMP", "{part} needs a workshop. Drive on carefully (Roadside Rescue skill allows a temporary fix).", "Toast: no roadside skill; {part} translated", "neutral", 100),
    ("HUD_ROADSIDE_FIXED", "{part} fixed at the roadside ({minutes} min).", "Toast after a roadside fix; {part} translated", "neutral", 60),
    ("SET_ACTION_ROADSIDE_FIX", "Roadside fix", "Input action name in key rebinding", "neutral", 20),
]
