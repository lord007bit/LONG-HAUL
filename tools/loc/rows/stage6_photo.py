"""Stage 6 (F): photo mode.

    python3 tools/loc/upsert_rows.py tools/loc/rows/stage6_photo.py
"""
ROWS = [
    ("PHOTO_TITLE", "Photo mode", "Photo mode panel title", "neutral", 24),
    ("PHOTO_FOV", "Field of view", "Photo mode slider: camera field of view", "neutral", 18),
    ("PHOTO_ROLL", "Tilt", "Photo mode slider: camera roll (tilts the horizon)", "neutral", 18),
    ("PHOTO_HOUR", "Time of day", "Photo mode slider: lights the sky for another hour (the game clock does not change)", "neutral", 18),
    ("PHOTO_EXPOSURE", "Exposure", "Photo mode slider: image brightness", "neutral", 18),
    ("PHOTO_BLUR", "Background blur", "Photo mode slider: depth-of-field blur around the truck", "neutral", 18),
    ("PHOTO_FILTER", "Filter", "Photo mode dropdown caption: colour filter", "neutral", 18),
    ("PHOTO_FILTER_NONE", "None", "Photo mode filter: no colour change", "neutral", 16),
    ("PHOTO_FILTER_WARM", "Warm", "Photo mode filter: warm, golden tint", "neutral", 16),
    ("PHOTO_FILTER_MONO", "Black and white", "Photo mode filter: monochrome", "neutral", 16),
    ("PHOTO_FILTER_FILM", "Film", "Photo mode filter: contrasty, slightly faded film look", "neutral", 16),
    ("PHOTO_FILTER_VIVID", "Vivid", "Photo mode filter: saturated colours", "neutral", 16),
    ("PHOTO_CAPTURE", "Take photo", "Photo mode button: saves the picture", "neutral", 16),
    ("PHOTO_RESET", "Reset", "Photo mode button: back to the default settings", "neutral", 12),
    ("PHOTO_EXIT", "Close", "Photo mode button: leaves photo mode", "neutral", 12),
    ("PHOTO_HINT", "Move: {move}. Up / down: {up} / {down}, hold {fast} to go faster. Look: drag with the right mouse button. Photo: {photo}. Close: {exit}.",
     "Photo mode key hint ({move} = four key names; others one key name each)", "neutral", 160),
    ("PHOTO_SAVED", "Photo saved: {file}", "Toast after taking a photo ({file} = full file path)", "friendly", 40),
    ("PHOTO_SAVE_FAILED", "The photo could not be saved", "Toast when the photo could not be written", "warning", 40),
    ("SET_ACTION_PHOTO_MODE", "Photo mode", "Settings > Controls: action that opens and closes photo mode", "neutral", 32),
    ("SET_ACTION_PHOTO_CAPTURE", "Photo mode: take photo", "Settings > Controls: action that takes a photo in photo mode", "neutral", 32),
]
