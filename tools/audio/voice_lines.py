#!/usr/bin/env python3
"""Recorded voice lines: lint the slot and export recording scripts.

The game plays res://Assets/Audio/Voice/<lang>/<KEY>.<ogg|wav|mp3> for a
spoken line when it exists, with the text as the subtitle (VoiceLines,
docs/production/voice-recording-guide.md). This tool keeps that folder honest
and gives voice actors their script.

    python3 tools/audio/voice_lines.py check            # lint (tools/test.sh)
    python3 tools/audio/voice_lines.py coverage         # recorded / voiceable per language
    python3 tools/audio/voice_lines.py script --lang en --speaker char.datta > datta_en.csv
    python3 tools/audio/voice_lines.py script --lang hi --radio > rj_hi.csv

check fails (exit 1) on:
  * a file whose name is not a voiceable key (typo, removed line, not spoken);
  * a language folder that is not a two/three-letter code;
  * a format other than ogg / wav / mp3, or an empty file;
  * two files for one key and language (e.g. KEY.ogg and KEY.wav);
  * a voice.json that is not valid, or names an unknown speaker id;
  * an .ogg / .mp3 that is not imported as non-looping (a line must end).
Voiceable keys: dialogue lines (DLG_ rows whose _speaker is a character)
and the radio hosts' lines (rj_keys in game/Data/Audio/radio.json,
WorldText.csv). Phone messages are texts and are not voiced.
"""
from __future__ import annotations

import argparse
import csv
import io
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
VOICE = GAME / "Assets" / "Audio" / "Voice"
MASTER = GAME / "Data" / "Localization" / "MasterText.csv"
WORLD = GAME / "Data" / "Localization" / "WorldText.csv"
RADIO = GAME / "Data" / "Audio" / "radio.json"
EXTS = {".ogg", ".wav", ".mp3"}
LANG_RE = re.compile(r"^[a-z]{2,3}$")
IGNORED = {".import", ".md", ".uid"}


def _rows(path: Path) -> list[dict]:
    return list(csv.DictReader(io.StringIO(path.read_text(encoding="utf-8"))))


def voiceable() -> dict[str, dict]:
    """key -> {speaker, en, context, note, max, kind}."""
    out: dict[str, dict] = {}
    for r in _rows(MASTER):
        k, spk = r["keys"], r.get("_speaker", "").strip()
        # Phone messages (MSG_) are texts on the phone screen, not voiced.
        if spk.startswith("char.") and k.startswith("DLG_") and not k.startswith("DLG_SPEAKER_"):
            out[k] = {"speaker": spk, "en": r["en"], "context": r.get("_context_note", ""),
                      "note": r.get("_translator_note", ""), "max": r.get("_max_length", ""),
                      "kind": "dialogue"}
    world = {r["keys"]: r for r in _rows(WORLD)}
    radio = json.loads(RADIO.read_text(encoding="utf-8"))
    for st in radio.get("stations", []):
        for k in st.get("rj_keys", []):
            r = world.get(k, {})
            out[k] = {"speaker": "rj." + st["id"], "en": r.get("en", ""), "context": r.get("_context_note", ""),
                      "note": r.get("_translator_note", ""), "max": r.get("_max_length", ""), "kind": "radio",
                      "station_language": st.get("language", ""), "tracks": list(st.get("tracks", []))}
    return out


def speakers(keys: dict[str, dict]) -> set[str]:
    return {v["speaker"] for v in keys.values()}


def recordings() -> list[Path]:
    if not VOICE.is_dir():
        return []
    return sorted(p for p in VOICE.rglob("*") if p.is_file() and p.suffix not in IGNORED and p.name != "voice.json")


def check() -> list[str]:
    errors: list[str] = []
    keys = voiceable()
    seen: dict[tuple[str, str], Path] = {}
    for p in recordings():
        rel = p.relative_to(GAME)
        parts = p.relative_to(VOICE).parts
        if len(parts) != 2:
            errors.append(f"{rel}: recordings go in Voice/<lang>/<KEY>.<ext> (no sub-folders)")
            continue
        lang, name = parts
        if not LANG_RE.match(lang):
            errors.append(f"{rel}: '{lang}' is not a language code (en, hi, mr, ...)")
        if p.suffix.lower() not in EXTS:
            errors.append(f"{rel}: use .ogg (preferred), .wav or .mp3")
            continue
        if p.stat().st_size == 0:
            errors.append(f"{rel}: empty file")
        key = p.stem
        if "__" in key:   # per-track RJ take: <RJ KEY>__<track id on that station>
            base, _, track = key.partition("__")
            if base in keys and keys[base]["kind"] == "radio" and track not in keys[base].get("tracks", []):
                errors.append(f"{rel}: '{track}' is not a track on {keys[base]['speaker']}")
            key = base
        if key not in keys:
            errors.append(f"{rel}: '{key}' is not a voiced line (dialogue / phone message / RJ key)")
        if (lang, p.stem) in seen:
            errors.append(f"{rel}: second recording for {p.stem} in '{lang}' (also {seen[(lang, p.stem)].name})")
        seen[(lang, p.stem)] = p
        imp = p.with_name(p.name + ".import")
        if p.suffix.lower() in {".ogg", ".mp3"} and imp.exists() and re.search(r"^loop=true", imp.read_text(encoding="utf-8"), re.M):
            errors.append(f"{rel}: imported with loop=true; a spoken line must not loop")
    man = VOICE / "voice.json"
    if man.exists():
        try:
            m = json.loads(man.read_text(encoding="utf-8"))
        except json.JSONDecodeError as e:
            errors.append(f"Assets/Audio/Voice/voice.json: invalid JSON ({e})")
            m = {}
        if m and int(m.get("version", 0)) != 1:
            errors.append("Assets/Audio/Voice/voice.json: version must be 1")
        fb = m.get("fallback_language", "en")
        if fb and not LANG_RE.match(str(fb)):
            errors.append(f"Assets/Audio/Voice/voice.json: fallback_language '{fb}' is not a language code")
        known = speakers(keys)
        for spk, cfg in (m.get("speakers") or {}).items():
            if spk not in known:
                errors.append(f"Assets/Audio/Voice/voice.json: unknown speaker '{spk}'")
            if not isinstance(cfg, dict) or not isinstance(cfg.get("gain_db", 0), (int, float)):
                errors.append(f"Assets/Audio/Voice/voice.json: speaker '{spk}' needs {{\"gain_db\": number}}")
    return errors


def coverage() -> str:
    keys = voiceable()
    by_lang: dict[str, set[str]] = {}
    for p in recordings():
        parts = p.relative_to(VOICE).parts
        if len(parts) == 2 and p.stem.partition("__")[0] in keys:
            by_lang.setdefault(parts[0], set()).add(p.stem.partition("__")[0])
    kinds = {}
    for v in keys.values():
        kinds[v["kind"]] = kinds.get(v["kind"], 0) + 1
    lines = [f"voiceable lines: {len(keys)} ({', '.join(f'{k} {n}' for k, n in sorted(kinds.items()))}), "
             f"speakers: {len(speakers(keys))}"]
    if not by_lang:
        lines.append("recorded: none (every line is text-only)")
    for lang, got in sorted(by_lang.items()):
        lines.append(f"  {lang}: {len(got)}/{len(keys)} recorded")
    return "\n".join(lines)


def script(lang: str, speaker: str | None, radio_only: bool, missing_only: bool) -> str:
    """A recording script as CSV: file name, speaker, English, context, notes."""
    keys = voiceable()
    have = {p.stem.partition("__")[0] for p in recordings() if p.relative_to(VOICE).parts[0] == lang}
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["file", "speaker", "kind", "en", "context", "translator_note", "max_length", "recorded"])
    for k in sorted(keys):
        v = keys[k]
        if speaker and v["speaker"] != speaker:
            continue
        if radio_only and v["kind"] != "radio":
            continue
        if missing_only and k in have:
            continue
        w.writerow([f"{lang}/{k}.ogg", v["speaker"], v["kind"], v["en"], v["context"], v["note"], v["max"],
                    "yes" if k in have else ""])
    return buf.getvalue()


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("check")
    sub.add_parser("coverage")
    sp = sub.add_parser("script")
    sp.add_argument("--lang", default="en")
    sp.add_argument("--speaker", default=None, help="char.<id> or rj.<station>")
    sp.add_argument("--radio", action="store_true", help="radio hosts only")
    sp.add_argument("--missing", action="store_true", help="lines not yet recorded")
    a = ap.parse_args()
    if a.cmd == "check":
        errs = check()
        for e in errs:
            print("ERROR", e)
        print(f"voice_lines: {len(voiceable())} voiceable lines, {len(recordings())} recordings, {len(errs)} errors")
        return 1 if errs else 0
    if a.cmd == "coverage":
        print(coverage())
        return 0
    sys.stdout.write(script(a.lang, a.speaker, a.radio, a.missing))
    return 0


if __name__ == "__main__":
    sys.exit(main())
