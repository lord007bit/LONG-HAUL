#!/usr/bin/env python3
"""Stage 7 release audit (S7-B): licence / provenance and placeholder check.

Licence and provenance (errors, exit 1):
  * every file under game/Assets is of a known kind (glb, png, ogg, ttf, txt,
    md, json, import sidecars);
  * every GLB was exported by the project's Blender pipeline (glTF generator
    "Khronos glTF Blender I/O", tools/blender/export_glb.py), and every PNG
    is a texture extracted from the GLB in the same folder;
  * every folder with .ogg audio has a SOURCE.md that says where it came from;
  * every font has an OFL licence text next to it and a THIRD_PARTY.md row;
  * every addon under game/addons has a THIRD_PARTY.md row;
  * THIRD_PARTY.md's own-asset counts line matches the tree.

Placeholders (testing-strategy §8: S2 unless the user waives them; listed,
exit 1 only with --strict):
  * a truck in trucks.json without its GLB (it would drive as a greybox);
  * a yard role (workshop, dealer, depot, dock) without its building GLB
    (the service would be screen-only);
  * an engine bank whose SOURCE.md says it is rendered, not recorded
    (synth-only engine);
  * dialogue / radio voice lines without recordings (text-only, informative).
Kinds listed in tools/audit/waivers.json are reported as waived (with who and
when) and do not count as open placeholders.

    python3 tools/audit/release_audit.py [--strict] [--json OUT]
"""
from __future__ import annotations

import json
import re
import struct
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
ASSETS = GAME / "Assets"
THIRD_PARTY = ROOT / "THIRD_PARTY.md"
KNOWN_SUFFIXES = {".glb", ".png", ".ogg", ".ttf", ".txt", ".md", ".json", ".import", ".uid"}
BLENDER_GENERATOR = "Khronos glTF Blender I/O"
YARD_ROLES = ["workshop", "dealer", "depot", "dock"]
COUNTS_RE = re.compile(r"<!-- own-asset-counts: (.*?) -->")


def glb_json(path: Path) -> dict:
    b = path.read_bytes()
    if b[:4] != b"glTF":
        raise ValueError("not a binary glTF")
    n = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20:20 + n])


def own_counts() -> dict[str, int]:
    out: dict[str, int] = {}
    for p in ASSETS.rglob("*"):
        if p.is_file() and p.suffix in (".glb", ".png", ".ogg"):
            out[p.suffix[1:]] = out.get(p.suffix[1:], 0) + 1
    return dict(sorted(out.items()))


def audit() -> dict:
    errors: list[str] = []
    placeholders: list[dict] = []
    info: list[str] = []
    tp = THIRD_PARTY.read_text(encoding="utf-8")

    for p in sorted(ASSETS.rglob("*")):
        if not p.is_file():
            continue
        rel = p.relative_to(ROOT).as_posix()
        if p.suffix not in KNOWN_SUFFIXES:
            errors.append(f"{rel}: unknown asset kind '{p.suffix}'")
        if p.suffix == ".glb":
            try:
                gen = str(glb_json(p).get("asset", {}).get("generator", ""))
            except (ValueError, json.JSONDecodeError) as e:
                errors.append(f"{rel}: unreadable GLB ({e})")
                continue
            if not gen.startswith(BLENDER_GENERATOR):
                errors.append(f"{rel}: generator '{gen}' is not the project's Blender pipeline")
        if p.suffix == ".png":
            glbs = list(p.parent.glob("*.glb"))
            if not any(p.name.startswith(g.stem + "_") for g in glbs):
                errors.append(f"{rel}: texture without its GLB in the same folder")

    audio_dirs = sorted({p.parent for p in ASSETS.rglob("*.ogg")})
    for d in audio_dirs:
        src = d / "SOURCE.md"
        if not src.exists():
            errors.append(f"{d.relative_to(ROOT).as_posix()}: audio without SOURCE.md")

    for font in sorted((ASSETS / "Fonts").glob("*.ttf")):
        if font.name not in tp:
            errors.append(f"{font.relative_to(ROOT).as_posix()}: no THIRD_PARTY.md row")
        family = font.stem.split("-")[0]
        if not (font.parent / f"OFL-{family}.txt").exists():
            errors.append(f"{font.relative_to(ROOT).as_posix()}: no OFL-{family}.txt licence text")

    addons = GAME / "addons"
    if addons.exists():
        for a in sorted(x for x in addons.iterdir() if x.is_dir()):
            if f"game/addons/{a.name}/" not in tp:
                errors.append(f"game/addons/{a.name}: no THIRD_PARTY.md row")

    counts = own_counts()
    m = COUNTS_RE.search(tp)
    if m is None:
        errors.append("THIRD_PARTY.md: no '<!-- own-asset-counts: ... -->' line")
    else:
        stated = dict(kv.split("=") for kv in m.group(1).split())
        if {k: int(v) for k, v in stated.items()} != counts:
            errors.append(f"THIRD_PARTY.md: own-asset counts {stated} do not match the tree {counts}")

    # Placeholders.
    trucks = json.loads((GAME / "Data/Vehicles/trucks.json").read_text(encoding="utf-8"))["trucks"]
    for t in trucks:
        tid = t["id"]
        if not (ASSETS / f"Trucks/truck_{tid}/truck_{tid}.glb").exists():
            placeholders.append({"kind": "greybox_truck", "id": tid, "severity": "S2"})
    for role in YARD_ROLES:
        if not (ASSETS / f"Buildings/bld_yard_{role}/bld_yard_{role}.glb").exists():
            placeholders.append({"kind": "screen_only_yard", "id": role, "severity": "S2"})
    for t in trucks:
        src = ASSETS / f"Audio/Trucks/{t['id']}/SOURCE.md"
        if not src.exists():
            placeholders.append({"kind": "no_engine_bank", "id": t["id"], "severity": "S2"})
        elif "rendered, not recorded" in src.read_text(encoding="utf-8").lower():
            placeholders.append({"kind": "synth_engine", "id": t["id"], "severity": "S2"})
    voice = ASSETS / "Audio/Voice"
    recordings = len(list(voice.rglob("*.ogg"))) if voice.exists() else 0
    info.append(f"voice recordings: {recordings} (lines without one are text-only, with subtitles)")
    music = ASSETS / "Audio/Music/SOURCE.md"
    if music.exists() and "rendered, not sampled" in music.read_text(encoding="utf-8").lower():
        info.append("music: original, synthesised by tools/audio/render_music.py (not a placeholder rule)")
    info.append("own asset counts: " + " ".join(f"{k}={v}" for k, v in counts.items()))
    waivers = _waivers()
    waived = [dict(p, waiver=waivers[p["kind"]]) for p in placeholders if p["kind"] in waivers]
    placeholders = [p for p in placeholders if p["kind"] not in waivers]
    return {"errors": errors, "placeholders": placeholders, "waived": waived, "info": info, "counts": counts}


def _waivers() -> dict:
    path = Path(__file__).with_name("waivers.json")
    if not path.exists():
        return {}
    return {k: v for k, v in json.loads(path.read_text(encoding="utf-8")).items() if not k.startswith("_")}


def main(argv: list[str]) -> int:
    strict = "--strict" in argv
    out = None
    if "--json" in argv:
        out = Path(argv[argv.index("--json") + 1])
    r = audit()
    for e in r["errors"]:
        print(f"ERROR {e}")
    kinds: dict[str, list[str]] = {}
    for p in r["placeholders"]:
        kinds.setdefault(p["kind"], []).append(p["id"])
    for k, ids in kinds.items():
        print(f"PLACEHOLDER (S2, needs a fix or a waiver) {k}: {len(ids)} ({', '.join(ids)})")
    waived: dict[str, list[str]] = {}
    for p in r["waived"]:
        waived.setdefault(p["kind"], []).append(p["id"])
    for k, ids in waived.items():
        w = r["waived"][[p["kind"] for p in r["waived"]].index(k)]["waiver"]
        print(f"WAIVED {k}: {len(ids)} (by the {w['waived_by']} on {w['date']}, {w['scope']})")
    for i in r["info"]:
        print(f"info  {i}")
    print(f"release_audit: {len(r['errors'])} licence error(s), {len(r['placeholders'])} open placeholder(s), {len(r['waived'])} waived")
    if out is not None:
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(json.dumps(r, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    if r["errors"]:
        return 1
    if strict and r["placeholders"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
