"""Stage L (English + Hindi): new English rows.

ROWS -> MasterText.csv. Language names are autonyms: each language is shown
in its own script in every UI language, so a Hindi reader finds "हिन्दी" in an
English menu and an English reader finds "English" in a Hindi one.
"""
ROWS = [
    ("SET_LANGUAGE_NAME_HI", "हिन्दी", "Language name in Settings > Language; always shown in its own script", "neutral", 20,
     "Autonym: keep हिन्दी in every language, like SET_LANGUAGE_NAME_EN stays English."),
]


# Person names (Stage L). Generated drivers are named from the pools in
# Data/Business/business.json and story drivers from Data/Career/story.json;
# the save keeps the Latin name and LocaleService.person_name() shows each part
# through NAME_<PART> (so a Hindi screen reads "संतोष पाटिल"). One row per
# distinct part; loc_lint checks every pool part has a row.
import json as _json
from pathlib import Path as _Path

_GAME = _Path(__file__).resolve().parents[3] / "game"


def name_parts() -> list[str]:
    names = _json.loads((_GAME / "Data" / "Business" / "business.json").read_text(encoding="utf-8"))["names"]
    parts: list[str] = []
    for pool in ("given_m", "given_f", "family"):
        parts += names[pool]
    story = _json.loads((_GAME / "Data" / "Career" / "story.json").read_text(encoding="utf-8"))
    for d in story["story_drivers"].values():
        parts += str(d["name"]).split()
    out: list[str] = []
    for p in parts:
        if p and p not in out:
            out.append(p)
    return out


ROWS += [("NAME_" + p.upper(), p, "Part of a person's name (generated or story driver); transliterate", "neutral", 16,
          "Transliterate the name the way the person would write it in Devanagari; keep Marathi ळ where the name has it (काळे, साळुंखे, कांबळे; glossary.md).")
         for p in name_parts()]
