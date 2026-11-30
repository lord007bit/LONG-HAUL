"""Stage L (English + Hindi): new English rows.

ROWS -> MasterText.csv. Language names are autonyms: each language is shown
in its own script in every UI language, so a Hindi reader finds "हिन्दी" in an
English menu and an English reader finds "English" in a Hindi one.
"""
ROWS = [
    ("SET_LANGUAGE_NAME_HI", "हिन्दी", "Language name in Settings > Language; always shown in its own script", "neutral", 20,
     "Autonym: keep हिन्दी in every language, like SET_LANGUAGE_NAME_EN stays English."),
]
