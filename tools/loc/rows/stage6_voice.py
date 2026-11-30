"""Stage 6 follow-up: the recorded-voice slot (VoiceLines).

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_voice.py
Row: (key, en, context, tone, max_length).
"""

ROWS = [
    ("SET_AUDIO_VOICE", "Voices", "Audio volume slider: recorded dialogue and radio hosts", "neutral", 20),
]
