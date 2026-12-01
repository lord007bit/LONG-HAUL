#!/usr/bin/env python3
"""LONG HAUL localization lint (localization-architecture §9).

Checks game/Data/Localization/MasterText.csv and WorldText.csv against the
code base:
  * file is UTF-8 without BOM; exact header; unique, well-formed keys
  * every String ID used in GDScript or set on a node in a .tscn scene
    (&"KEY" literals + declared dynamic families), or stored in the world
    data (game/Data/World/*.json), exists in the master file
                                                  -> error
  * keys in the file but never referenced         -> warning (or --strict error)
  * no empty English text (except META_ rows)
  * Hindi (Stage L, localization-architecture section 11): every active row
    has a 'hi' cell (100 % coverage); '_hi_src' matches the current English
    (else the Hindi is stale); the same {placeholders} and BBCode tags as the
    English; Devanagari text, with Latin only for model codes and the
    allowlist below (no unintended English in Hindi mode)
  * placeholders are {snake_case}; BBCode tags balanced; _max_length respected
  * metadata: _context_note and _tone on every row; DLG_/MSG_ rows name a
    character _speaker (char.<id>) that has a DLG_SPEAKER_ row
Exit code 1 on any error. Usage: tools/loc/loc_lint.py [--strict] [--list-used]
"""
from __future__ import annotations

import csv
import io
import os
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
LOC = GAME / "Data" / "Localization"
MASTER = LOC / "MasterText.csv"
WORLD = LOC / "WorldText.csv"
MASTER_HEADER = ["keys", "en", "hi", "_context_note", "_speaker", "_tone", "_max_length", "_translator_note", "_hi_src"]
WORLD_HEADER = ["keys", "en", "hi", "_context_note", "_max_length", "_translator_note", "_hi_src"]
KEY_RE = re.compile(r"^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$")
DATA_KEY_RE = re.compile(r'"((?:MAP|WORLD|SIGN)_[A-Z0-9]+(?:_[A-Z0-9]+)*)"')
VEH_KEY_RE = re.compile(r'"((?:VEH|CARGO|COS|SHOP|UPG)_[A-Z0-9]+(?:_[A-Z0-9]+)*)"')
CAREER_KEY_RE = re.compile(r'"((?:RPG|ACH|CON|QST|DLG|CARGO|IND|ECO|STY|STORY|MSG|EVT|END|MAP)_[A-Z0-9]+(?:_[A-Z0-9]+)*)"')
BIZ_KEY_RE = re.compile(r'"(BIZ_[A-Z0-9_]+)"')
LITERAL_RE = re.compile(r'&"([A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+)"')
PLACEHOLDER_RE = re.compile(r"\{([^{}]*)\}")
TAG_RE = re.compile(r"\[(/?)([a-z_]+)(=[^\]]*)?\]")
# Set only while a translation pass is in progress: missing 'hi' cells are
# then warnings, not errors. The gate never sets it.
HI_PARTIAL = os.environ.get("LH_HI_PARTIAL") == "1"
DEVANAGARI_RE = re.compile(r"[\u0900-\u097F]")
LATIN_WORD_RE = re.compile(r"[A-Za-z][A-Za-z0-9.+\-/]*")
# Latin that may stay Latin in Hindi text (glossary.md, "Kept in Latin"): the
# game's brand name and engineering codes/units that Indian Hindi media and
# dashboards print in Latin. Tokens containing a digit (LP1109, 4x2, F3) and
# single capital letters (keyboard keys W/S, gear letters N and R) are always
# allowed: they are printed on the keyboard and the gear knob.
HI_LATIN_ALLOW = {"LONG", "HAUL", "English", "Esc"}
SINGLE_KEY_RE = re.compile(r"^[A-Z](/[A-Z])*$")


def hi_hash(en: str) -> str:
    """'_hi_src': the English a Hindi cell was translated from (short SHA-1)."""
    import hashlib
    return hashlib.sha1(en.encode("utf-8")).hexdigest()[:8]


def _tags(text: str) -> list[str]:
    return sorted(m.group(0) for m in TAG_RE.finditer(text))


def _placeholders(text: str) -> list[str]:
    return sorted(m.group(1) for m in PLACEHOLDER_RE.finditer(text))


def check_hindi(where: str, key: str, d: dict, errors: list[str], warnings: list[str]) -> None:
    en, hi = d["en"], d["hi"]
    if not hi.strip():
        (warnings if HI_PARTIAL else errors).append(f"{where}: {key}: no Hindi ('hi' is empty)")
        return
    if hi != hi.strip():
        errors.append(f"{where}: {key}: Hindi has leading/trailing whitespace")
    if d["_hi_src"] != hi_hash(en):
        errors.append(f"{where}: {key}: Hindi is stale (English changed after translation; re-translate, then tools/loc/hindi.py apply)")
    if _placeholders(hi) != _placeholders(en):
        errors.append(f"{where}: {key}: Hindi placeholders {_placeholders(hi)} != English {_placeholders(en)}")
    if _tags(hi) != _tags(en):
        errors.append(f"{where}: {key}: Hindi BBCode tags {_tags(hi)} != English {_tags(en)}")
    check_text(where + " [hi]", key, hi, "", errors)
    visible = PLACEHOLDER_RE.sub(" ", TAG_RE.sub(" ", hi))
    for w in LATIN_WORD_RE.findall(visible):
        if any(ch.isdigit() for ch in w) or w in HI_LATIN_ALLOW or SINGLE_KEY_RE.match(w):
            continue
        errors.append(f"{where}: {key}: Latin word '{w}' in Hindi (translate or transliterate it; see glossary.md)")
        break
    en_words = [w for w in LATIN_WORD_RE.findall(PLACEHOLDER_RE.sub(" ", TAG_RE.sub(" ", en)))
                if not (any(ch.isdigit() for ch in w) or w in HI_LATIN_ALLOW or SINGLE_KEY_RE.match(w))]
    if not DEVANAGARI_RE.search(visible) and en_words and key not in HI_SAME_KEYS:
        errors.append(f"{where}: {key}: Hindi has no Devanagari text")
    max_len = d.get("_max_length", "")
    if max_len.isdigit() and hi_clusters(visible) > int(max_len):
        errors.append(f"{where}: {key}: Hindi {hi_clusters(visible)} visible clusters > _max_length {max_len}")


def hi_clusters(text: str) -> int:
    """Visible width units of Hindi text: characters minus combining marks
    (matras, nukta, anusvara...), and a virama joins two consonants into one."""
    import unicodedata
    return sum(1 for c in text if unicodedata.category(c) not in ("Mn", "Mc")) - text.count("\u094d")


# Hindi deliberately equal to the English: the brand name and the autonym in
# the language list.
HI_SAME_KEYS = {"UI_GAME_TITLE", "SET_LANGUAGE_NAME_EN", "SET_LANGUAGE_NAME_HI"}

# Dynamic key families built at runtime as PREFIX + suffix.upper(). Keep in
# sync with the code sites listed (the lint fails if a site's family is
# missing a key, so additions are caught).
def _career(name: str) -> dict:
    return json.loads((GAME / "Data" / "Career" / name).read_text(encoding="utf-8"))


DYNAMIC = {
    "UI_COMMON_SEVERITY_": ["OK", "WARN", "ERROR", "INFO"],            # toast.gd, component_gallery.gd
    "SET_LANGUAGE_NAME_": ["EN", "HI", "PSEUDO"],                             # settings_screen.gd
    "SET_GRAPHICS_TIER_": ["LOW", "MEDIUM", "HIGH", "ULTRA"],           # SettingsService.GRAPHICS_TIERS
    "SET_AUDIO_": ["MASTER", "MUSIC", "SFX", "VOICE"],                           # SettingsService.AUDIO_BUSES
    "SET_ACTION_": [],  # filled from InputSetup.ACTIONS below (settings lists every action)
    "MAP_POI_DHABA_": [f"{i:02d}" for i in range(1, 17)],               # RoadsidePlanner.DHABA_NAMES
    "DLR_TENURE_": [str(m) for m in json.loads((GAME / "Data" / "Vehicles" / "finance.json").read_text(encoding="utf-8"))["tenures_months"]],  # dealer_screen.gd
    "UPG_EFFECT_": ["FADE_START_ADD", "LIMITER_KMH", "SPRING_MUL", "COOLING_MUL", "LAMP_RANGE_MUL", "FATIGUE_MUL",
                    "BRAKE_WEAR_MUL", "CHASSIS_WEAR_MUL", "ENGINE_WEAR_MUL", "SUSP_WEAR_MUL"],  # FleetViews.upgrade_preview (upgrades.json effects)
    "RPG_EFFECT_": sorted({e.upper() for n in _career("skills.json")["nodes"] + _career("skills.json")["specialisations"]
                           for e in n.get("effects", {})}
                          | {e.upper() for b in _career("progression.json")["backgrounds"] for e in b.get("perk", {})}),  # RpgViews.node_detail / background perks
    "DLG_SPEAKER_": sorted({nd["speaker"].upper() for d in _career("story.json")["dialogues"].values()
                            for nd in d["nodes"].values() if "speaker" in nd}
                           | {m["from"].upper() for m in _career("story.json").get("messages", {}).values()}
                           | {t.upper() for t in _career("story.json").get("rel_tracks", [])}),  # StoryViews (speakers, phone, relationships)
    "CON_VCLASS_": [v["id"].upper() for v in _career("economy.json")["vehicle_classes"]],  # ContractViews.detail
    "RES_BONUS_": ["NIGHT", "RAIN", "GHAT", "ZERO_DAMAGE", "EARLY", "REPEAT", "FIRST_CUSTOMER"],  # ContractViews.result (RpgRules.delivery_xp parts)
    "CON_ROUTE_": ["FASTEST", "SHORTEST", "CHEAPEST"],  # ContractViews.detail (DriveAids.planner_modes)
    "PRF_FATIGUE_": ["OK", "WARN", "SEVERE", "MICROSLEEP"],  # ProfileScreen (RpgRules.fatigue_level)
    # Stage 5 business views (BusinessViews / FleetSim)
    "BIZ_ALERT_": ["FLEET_ACCIDENT", "RAISE_REQUESTED", "DEPOT_SEIZED", "DRIVER_QUIT", "DRIVER_FIRED"],
    "BIZ_CRIT_": ["REGISTERED", "TRUCKS", "DRIVERS", "BUSINESS_REP", "DEPOTS", "DEPOT_REGIONS"],
    "BIZ_STATUS_": ["OFFICE", "LOADING", "UNLOADING", "REST", "BREAK", "PUNCTURE", "BREAKDOWN", "CHECKPOINT", "ACCIDENT", "DROP"],
    "BIZ_DRIVER_": ["IDLE", "ON_TRIP", "TRAINING", "SUSPENDED"],
    "BIZ_CERT_": ["REEFER", "ODC", "TANKER"],
    "BIZ_LOAN_KIND_": ["TRUCK", "WORKING_CAPITAL", "DEPOT"],
    "PHOTO_FILTER_": ["NONE", "WARM", "MONO", "FILM", "VIVID"],  # PhotoModePanel (PhotoMode.FILTERS)
    "HUD_SURFACE_": ["ASPHALT_DRY", "CONCRETE_DRY", "ASPHALT_WORN", "ASPHALT_WET", "GRAVEL", "EARTH_DRY", "MUD", "OIL"],  # TyreModel.SURFACE_MU
}


def _input_actions() -> list[str]:
    """Action names declared in InputSetup.ACTIONS (one `&"name": {` per line)."""
    src = (GAME / "Game" / "Input" / "input_setup.gd").read_text(encoding="utf-8")
    block = src[src.index("const ACTIONS"):]
    block = block[:block.index("\n}\n")]
    return [m.upper() for m in re.findall(r'^\s*&"(\w+)":\s*\{', block, re.M)]


DYNAMIC["SET_ACTION_"] = _input_actions()


def _gd_names(rel: str, const: str) -> list[str]:
    """Upper-cased &"names" of an Array[StringName] constant in a script."""
    src = (GAME / rel).read_text(encoding="utf-8")
    block = src[src.index(f"const {const}"):]
    block = block[:block.index("]\n")]
    return [m.upper() for m in re.findall(r'&"(\w+)"', block)]


# Bank notices (FinanceNotices): BIZ_ALERT_<EVENT> and FIN_TOAST_<EVENT>.
DYNAMIC["BIZ_ALERT_"] = DYNAMIC["BIZ_ALERT_"] + _gd_names("Sim/Business/finance_notices.gd", "ALERT_EVENTS")
DYNAMIC["FIN_TOAST_"] = _gd_names("Sim/Business/finance_notices.gd", "TOAST_EVENTS")


# Settings > Accessibility (Stage 7): SET_ACCESS_<OPTION> per
# SettingsService.ACCESS_TOGGLES and SET_PRESET_<ID> per InputSetup.PRESETS.
def _access_toggles() -> list[str]:
    src = (GAME / "Game" / "Services" / "settings_service.gd").read_text(encoding="utf-8")
    line = next(l for l in src.splitlines() if l.startswith("const ACCESS_TOGGLES"))
    return [m.upper() for m in re.findall(r'"(\w+)"', line)]


def _input_presets() -> list[str]:
    src = (GAME / "Game" / "Input" / "input_setup.gd").read_text(encoding="utf-8")
    block = src[src.index("const PRESETS"):]
    block = block[:block.index("\n}\n")]
    return [m.upper() for m in re.findall(r'^\t&"(\w+)":', block, re.M)]


DYNAMIC["SET_ACCESS_"] = _access_toggles()
DYNAMIC["SET_PRESET_"] = _input_presets()


# Person names: LocaleService.person_name() looks up NAME_<PART> for every part
# of a generated driver's name (business.json name pools) and story drivers.
def _name_parts() -> list[str]:
    pools = json.loads((GAME / "Data" / "Business" / "business.json").read_text(encoding="utf-8"))["names"]
    parts = pools["given_m"] + pools["given_f"] + pools["family"]
    for d in _career("story.json")["story_drivers"].values():
        parts += d["name"].split()
    return sorted({p.upper() for p in parts})


DYNAMIC["NAME_"] = _name_parts()


def gd_files() -> list[Path]:
    """GDScript sources and scenes (UI layouts set String IDs as properties)."""
    out = []
    for p in list(GAME.rglob("*.gd")) + list(GAME.rglob("*.tscn")):
        rel = p.relative_to(GAME).as_posix()
        if rel.startswith("addons/") or rel.startswith("Tests/"):
            continue
        out.append(p)
    return sorted(out)


def used_keys() -> dict[str, list[str]]:
    used: dict[str, list[str]] = {}
    for p in gd_files():
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in LITERAL_RE.finditer(line):
                used.setdefault(m.group(1), []).append(f"{p.relative_to(ROOT)}:{n}")
    # World data files (places, corridors, sites, road classes) store keys.
    for p in sorted((GAME / "Data" / "World").glob("*.json")):
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in DATA_KEY_RE.finditer(line):
                used.setdefault(m.group(1), []).append(f"{p.relative_to(ROOT)}:{n}")
    # Vehicle data (roster, bodies, trailers, cargo, upgrades, shops).
    for p in sorted((GAME / "Data" / "Vehicles").glob("*.json")):
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in VEH_KEY_RE.finditer(line):
                used.setdefault(m.group(1), []).append(f"{p.relative_to(ROOT)}:{n}")
    # Career data (skills, progression, contracts, economy, story) stores keys.
    for p in sorted((GAME / "Data" / "Career").glob("*.json")):
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in CAREER_KEY_RE.finditer(line):
                used.setdefault(m.group(1), []).append(f"{p.relative_to(ROOT)}:{n}")
    # Business data (stages, traits, policies, courses, depots, modules, finance).
    for p in sorted((GAME / "Data" / "Business").glob("*.json")):
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in BIZ_KEY_RE.finditer(line):
                used.setdefault(m.group(1), []).append(f"{p.relative_to(ROOT)}:{n}")
    # Audio data (radio stations, music tracks) stores world-text keys.
    for p in sorted((GAME / "Data" / "Audio").glob("*.json")):
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in DATA_KEY_RE.finditer(line):
                used.setdefault(m.group(1), []).append(f"{p.relative_to(ROOT)}:{n}")
    for prefix, suffixes in DYNAMIC.items():
        for s in suffixes:
            used.setdefault(prefix + s, []).append(f"<dynamic {prefix}*>")
    return used


def read_table(path: Path, header: list[str], errors: list[str]) -> list[dict[str, str]]:
    raw = path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        errors.append(f"{path.name}: has a UTF-8 BOM")
        raw = raw[3:]
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as e:
        errors.append(f"{path.name}: not valid UTF-8 ({e})")
        return []
    rows = list(csv.reader(io.StringIO(text, newline="")))
    if not rows:
        errors.append(f"{path.name}: empty")
        return []
    if rows[0] != header:
        errors.append(f"{path.name}: header {rows[0]} != expected {header}")
        return []
    out = []
    for i, r in enumerate(rows[1:], 2):
        if not r or (len(r) == 1 and not r[0]):
            continue
        if len(r) != len(header):
            errors.append(f"{path.name}:{i}: {len(r)} columns, expected {len(header)}")
            continue
        d = dict(zip(header, r))
        d["_line"] = str(i)
        out.append(d)
    return out


def check_text(name: str, key: str, text: str, max_len: str, errors: list[str]) -> None:
    for m in PLACEHOLDER_RE.finditer(text):
        if not re.fullmatch(r"[a-z][a-z0-9_]*", m.group(1)):
            errors.append(f"{name}: {key}: bad placeholder {{{m.group(1)}}} (use {{snake_case}})")
    if text.count("{") != text.count("}"):
        errors.append(f"{name}: {key}: unbalanced braces")
    stack: list[str] = []
    for m in TAG_RE.finditer(text):
        if m.group(1):
            if not stack or stack.pop() != m.group(2):
                errors.append(f"{name}: {key}: unbalanced BBCode [/{m.group(2)}]")
        else:
            stack.append(m.group(2))
    if stack:
        errors.append(f"{name}: {key}: unclosed BBCode {stack}")
    if max_len:
        visible = PLACEHOLDER_RE.sub("", TAG_RE.sub("", text))
        if not max_len.isdigit():
            errors.append(f"{name}: {key}: _max_length '{max_len}' not an integer")
        elif len(visible) > int(max_len):
            errors.append(f"{name}: {key}: {len(visible)} chars > _max_length {max_len}")


SPEAKER_RE = re.compile(r"char\.[a-z][a-z0-9_]*")
SPOKEN_PREFIXES = ("DLG_", "MSG_")


def check_metadata(where: str, key: str, d: dict, errors: list[str]) -> None:
    """localization-architecture section 6: every row has a context note and a
    tone; every dialogue line, choice, speaker name and phone message names its
    character as `char.<id>`, and that character has a DLG_SPEAKER_ name row."""
    if not d["_context_note"].strip():
        errors.append(f"{where}: {key}: missing _context_note")
    if not d["_tone"].strip():
        errors.append(f"{where}: {key}: missing _tone")
    if key.startswith(SPOKEN_PREFIXES):
        sp = d["_speaker"].strip()
        if not SPEAKER_RE.fullmatch(sp):
            errors.append(f"{where}: {key}: _speaker '{sp}' must be a character ID like char.kulwant")
        elif ("DLG_SPEAKER_" + sp[len("char."):].upper()) not in SPEAKER_KEYS:
            errors.append(f"{where}: {key}: speaker {sp} has no DLG_SPEAKER_ name row")


SPEAKER_KEYS: set[str] = set()


def main() -> int:
    strict = "--strict" in sys.argv
    errors: list[str] = []
    warnings: list[str] = []
    used = used_keys()
    if "--list-used" in sys.argv:
        for k in sorted(used):
            print(k)
        return 0
    defined: dict[str, str] = {}
    if MASTER.exists():
        SPEAKER_KEYS.update(d["keys"] for d in read_table(MASTER, MASTER_HEADER, []) if d["keys"].startswith("DLG_SPEAKER_"))
    for path, header in ((MASTER, MASTER_HEADER), (WORLD, WORLD_HEADER)):
        if not path.exists():
            errors.append(f"missing {path.relative_to(ROOT)}")
            continue
        for d in read_table(path, header, errors):
            k = d["keys"]
            where = f"{path.name}:{d['_line']}"
            if not KEY_RE.match(k):
                errors.append(f"{where}: malformed key '{k}'")
                continue
            if k in defined:
                errors.append(f"{where}: duplicate key {k} (also {defined[k]})")
                continue
            defined[k] = where
            if k.startswith("META_"):
                if d["en"]:
                    errors.append(f"{where}: META_ rows must have empty 'en' so they are not imported")
                continue
            if not d["en"].strip():
                errors.append(f"{where}: {k} has empty English text")
            if d["en"] != d["en"].strip():
                errors.append(f"{where}: {k} has leading/trailing whitespace")
            check_text(where, k, d["en"], d.get("_max_length", ""), errors)
            if path == MASTER:
                check_metadata(where, k, d, errors)
            check_hindi(where, k, d, errors, warnings)
    if MASTER.exists():
        first = MASTER.read_text(encoding="utf-8").splitlines()[1:2]
        if not first or not first[0].startswith("META_WORLD_TEXT_TABLE,"):
            errors.append("MasterText.csv: first data row must be META_WORLD_TEXT_TABLE (D-13 link)")
    for k, sites in sorted(used.items()):
        if k not in defined:
            errors.append(f"missing key {k} used at {sites[0]}" + (f" (+{len(sites)-1})" if len(sites) > 1 else ""))
    for k, where in sorted(defined.items()):
        if k not in used and not k.startswith("META_") and not k.startswith("WORLD_"):
            (errors if strict else warnings).append(f"{where}: {k} defined but not referenced in code")
    for w in warnings:
        print("WARN ", w)
    for e in errors:
        print("ERROR", e)
    print(f"loc_lint: {len(defined)} keys defined, {len(used)} referenced, {len(errors)} errors, {len(warnings)} warnings")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
