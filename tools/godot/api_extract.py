#!/usr/bin/env python3
"""Extracts API facts from a Godot source checkout's class reference XML
(doc/classes + modules/*/doc_classes) for the .skills/godot-4.7.2-api
reference and the deprecated-API lint.

  tools/godot/api_extract.py --src /tmp/gdbuild/godot-4.7.2-stable deprecated > tools/lint/godot_4.7.2_deprecated.json
  tools/godot/api_extract.py --src ... members Control Button        # list members of classes
  tools/godot/api_extract.py --src ... has Class member              # exit 0 if member exists
  tools/godot/api_extract.py --src ... index > tools/lint/godot_4.7.2_api_index.json
      compact name index (class → inherits + member names; enums) used by
      tools/godot/verify_api_notes.py, so the notes can be verified without
      the engine source (e.g. in CI).
"""
from __future__ import annotations

import argparse
import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def class_files(src: Path) -> dict[str, Path]:
    out: dict[str, Path] = {}
    for p in list((src / "doc" / "classes").glob("*.xml")) + list(src.glob("modules/*/doc_classes/*.xml")):
        out[p.stem] = p
    return out


def load(path: Path) -> ET.Element:
    return ET.parse(path).getroot()


def members(root: ET.Element) -> dict[str, list[dict]]:
    res: dict[str, list[dict]] = {"methods": [], "members": [], "signals": [], "constants": []}
    for kind, tag, item in (("methods", "methods", "method"), ("members", "members", "member"),
                            ("signals", "signals", "signal"), ("constants", "constants", "constant")):
        sect = root.find(tag)
        if sect is None:
            continue
        for e in sect.findall(item):
            d = {"name": e.get("name")}
            if e.get("deprecated") is not None:
                d["deprecated"] = (e.get("deprecated") or "").strip()
            if kind == "members":
                d["type"] = e.get("type")
            if kind == "constants" and e.get("enum"):
                d["enum"] = e.get("enum")
            res[kind].append(d)
    return res


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, type=Path)
    ap.add_argument("cmd", choices=["deprecated", "members", "has", "count", "index"])
    ap.add_argument("args", nargs="*")
    a = ap.parse_args()
    files = class_files(a.src)
    if a.cmd == "count":
        print(len(files))
        return 0
    if a.cmd == "index":
        idx: dict[str, dict] = {}
        for name, path in sorted(files.items()):
            root = load(path)
            m = members(root)
            names = sorted({d["name"] for k in ("methods", "members", "signals", "constants") for d in m[k]})
            enums = sorted({d["enum"] for d in m["constants"] if d.get("enum")})
            idx[name] = {"i": root.get("inherits") or "", "m": names, "e": enums}
        # Settings defined in source but not in the class reference (e.g. GLOBAL_DEF_INTERNAL),
        # and importer option names (ImportOption(PropertyInfo(type, "name"...))).
        import re as _re
        gdef = _re.compile(r'GLOBAL_DEF[A-Z_]*\(\s*(?:PropertyInfo\([^,]+,\s*)?"([a-z0-9_/.]+)"')
        iopt = _re.compile(r'ImportOption\(\s*PropertyInfo\([^,]+,\s*"([a-z0-9_/]+)"')
        src_settings: set[str] = set()
        import_opts: set[str] = set()
        for f in list(a.src.glob("core/**/*.cpp")) + list(a.src.glob("main/**/*.cpp")) + list(a.src.glob("scene/**/*.cpp")) \
                + list(a.src.glob("servers/**/*.cpp")) + list(a.src.glob("modules/**/*.cpp")) + list(a.src.glob("editor/**/*.cpp")):
            t = f.read_text(encoding="utf-8", errors="replace")
            src_settings.update(gdef.findall(t))
            if "/import/" in str(f) or "importer" in f.name:
                import_opts.update(iopt.findall(t))
        json.dump({"engine": "4.7.2-stable",
                   "settings_src": sorted(src_settings), "import_options": sorted(import_opts), "commit": "ed1daf0bf001b61586d9930840f2f1394092c079",
                   "classes": idx}, sys.stdout, separators=(",", ":"), sort_keys=True)
        return 0
    if a.cmd == "deprecated":
        live: set[str] = set()
        for name, path in files.items():
            for v in members(load(path)).values():
                live.update(d["name"] for d in v if "deprecated" not in d)
        out = {"godot_version": (a.src / "version.py").read_text().split("\n")[:6] if (a.src / "version.py").exists() else [],
               "classes": {}, "deprecated_classes": {}}
        for name, path in sorted(files.items()):
            root = load(path)
            if root.get("deprecated") is not None:
                out["deprecated_classes"][name] = (root.get("deprecated") or "").strip()
            m = members(root)
            dep = {k: {d["name"]: d["deprecated"] for d in v if "deprecated" in d} for k, v in m.items()}
            dep = {k: v for k, v in dep.items() if v}
            if dep:
                out["classes"][name] = dep
        dep_names = {n for c in out["classes"].values() for k in c.values() for n in k}
        out["ambiguous_names"] = sorted(dep_names & live)
        json.dump(out, sys.stdout, indent=1, sort_keys=True, ensure_ascii=False)
        print()
        return 0
    if a.cmd == "members":
        for cls in a.args:
            m = members(load(files[cls]))
            print(f"## {cls} (inherits {load(files[cls]).get('inherits')})")
            for k, v in m.items():
                print(f"  {k}: " + ", ".join(d["name"] + ("†" if "deprecated" in d else "") for d in v))
        return 0
    if a.cmd == "has":
        cls, member = a.args
        if cls not in files:
            return 1
        m = members(load(files[cls]))
        return 0 if any(d["name"] == member for v in m.values() for d in v) else 1
    return 1


if __name__ == "__main__":
    sys.exit(main())
