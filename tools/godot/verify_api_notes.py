#!/usr/bin/env python3
"""Verifies .skills/godot-4.7.2-api/*.md against Godot 4.7.2 (godot-api-
reference-strategy §3, §5). "Verified content only" is enforced, not promised:

  tokens   every backticked API token is checked against the committed 4.7.2
           name index (tools/lint/godot_4.7.2_api_index.json, generated from
           the engine's class XML by api_extract.py index):
             `Class`               class exists (or is a LONG HAUL / GUT class)
             `Class.member`        member exists on the class or an ancestor
             `Class.Enum`          enum exists
             `a/b/c` settings      ProjectSettings member exists ("/*" = prefix)
             `✗Name`               REMOVED API: must NOT exist in 4.7.2
  tags     [RUN] lines cite an existing repo test/probe/tool path;
           [SRC] lines cite an engine source path (checked for existence when
           --src is given) or a repo path; [DOC] (unverified) is allowed only
           under "## Pending" in API_VERIFICATION.md;
           every table data row in the topical notes carries a tag.

  python3 tools/godot/verify_api_notes.py [--src /path/to/godot-4.7.2-src]
Exit 1 on any finding.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
NOTES = ROOT / ".skills" / "godot-4.7.2-api"
INDEX = ROOT / "tools" / "lint" / "godot_4.7.2_api_index.json"
REQUIRED = ["INDEX.md", "VERSION_LOCK.md", "PHYSICS_API.md", "RENDERING_API.md", "SUBVIEWPORT_API.md",
            "UI_CONTROL_API.md", "INPUT_API.md", "ASSET_IMPORT_API.md", "TESTING_API.md", "API_VERIFICATION.md"]
TAG_RE = re.compile(r"\[(RUN|SRC|XML|DOC)\]")
TICK_RE = re.compile(r"`([^`]+)`")
SETTING_ROOTS = {"application", "audio", "debug", "display", "editor", "filesystem", "gui", "input",
                 "input_devices", "internationalization", "layer_names", "navigation", "network", "physics",
                 "rendering", "threading", "xr", "accessibility", "animation", "dotnet", "memory", "compression"}
ENGINE_SRC_RE = re.compile(r"\b((?:core|scene|servers|modules|editor|main|drivers|platform|thirdparty|doc)/[\w./-]+\.(?:cpp|h|xml|py))\b")
REPO_PATH_RE = re.compile(r"\b((?:game|tools|docs|\.github)/[\w./@-]+\.(?:gd|py|sh|md|json|tscn|csv|yml))\b")
IDENT_RE = re.compile(r"^@?[A-Za-z_][A-Za-z0-9_]*$")


def our_classes() -> set[str]:
    """LONG HAUL class_names and autoload singletons (project.godot)."""
    out: set[str] = set()
    proj = (ROOT / "game" / "project.godot").read_text(encoding="utf-8")
    sect = proj.split("[autoload]", 1)[1].split("\n[", 1)[0] if "[autoload]" in proj else ""
    out.update(re.findall(r"^(\w+)=", sect, re.M))
    for gd in (ROOT / "game").rglob("*.gd"):
        m = re.search(r"^class_name\s+(\w+)", gd.read_text(encoding="utf-8", errors="replace"), re.M)
        if m:
            out.add(m.group(1))
    return out


class Index:
    def __init__(self) -> None:
        d = json.loads(INDEX.read_text(encoding="utf-8"))
        self.classes: dict[str, dict] = d["classes"]
        # Documented settings, settings defined in source (GLOBAL_DEF*), importer options.
        self.settings: set[str] = set(self.classes["ProjectSettings"]["m"]) | set(d.get("settings_src", [])) \
            | set(d.get("import_options", []))

    def has_class(self, c: str) -> bool:
        return c in self.classes

    def has_member(self, c: str, m: str) -> bool:
        seen = 0
        while c and c in self.classes and seen < 32:
            info = self.classes[c]
            if m in info["m"] or m in info["e"]:
                return True
            c = info["i"]
            seen += 1
        # Object members are reachable from every class.
        return m in self.classes["Object"]["m"]

    def has_setting(self, s: str) -> bool:
        if s.endswith("/*"):
            pre = s[:-1]
            return any(x.startswith(pre) for x in self.settings)
        return s in self.settings


def check_token(tok: str, idx: Index, ours: set[str]) -> str | None:
    t = tok.strip()
    if t.startswith("✗"):
        name = t[1:].split("(")[0]
        if "." in name:
            c, m = name.split(".", 1)
            return f"`{t}` is marked removed but {c}.{m} exists in 4.7.2" if idx.has_class(c) and idx.has_member(c, m) else None
        return f"`{t}` is marked removed but exists in 4.7.2" if idx.has_class(name) else None
    if re.search(r"\.(cpp|h|py|gd|sh|md|json|xml|tscn|tres|csv|glb)$", t) or t.startswith(("res://", "user://")):
        return None
    if "/" in t and " " not in t and t.split("/")[0] in SETTING_ROOTS and re.match(r"^[a-z0-9_./*]+$", t):
        return None if idx.has_setting(t) else f"unknown project setting / importer option `{t}`"
    core = t[:-2] if t.endswith("()") else t
    if "." in core and " " not in core and "/" not in core:
        parts = core.split(".")
        c = parts[0]
        if idx.has_class(c):
            m = parts[1]
            if not IDENT_RE.match(m):
                return None
            if not idx.has_member(c, m):
                return f"`{t}`: {c} has no member '{m}' in 4.7.2"
            if len(parts) > 2 and IDENT_RE.match(parts[2]) and parts[2].isupper() and not idx.has_member(c, parts[2]):
                return f"`{t}`: {c} has no constant '{parts[2]}'"
            return None
        if c in ours or c[:1].islower():
            return None
        if re.match(r"^[A-Z][A-Za-z0-9]+[a-z][A-Za-z0-9]*$", c) and len(parts) == 2 and IDENT_RE.match(parts[1]):
            return f"`{t}`: unknown class '{c}'"
        return None
    if IDENT_RE.match(core) and re.match(r"^[A-Z][a-z]+[A-Z0-9][A-Za-z0-9]*$", core):
        if idx.has_class(core) or core in ours:
            return None
        return f"`{t}`: unknown class (not in 4.7.2, not a LONG HAUL class)"
    return None


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", type=Path, help="Godot 4.7.2 source checkout (enables [SRC] path existence checks)")
    ap.add_argument("--notes", type=Path, default=NOTES, help="notes directory (tests use a copy)")
    ap.add_argument("--audit", type=Path, help="audit API tokens in third-party skill markdown under this dir (report only)")
    a = ap.parse_args(argv)
    notes: Path = a.notes
    if a.audit:
        return audit(a.audit)
    idx = Index()
    ours = our_classes()
    findings: list[str] = []
    tagged = 0
    for name in REQUIRED:
        if not (notes / name).exists():
            findings.append(f"missing required file {name}")
    for md in sorted(notes.glob("*.md")):
        in_pending = False
        topical = md.name not in ("INDEX.md", "API_VERIFICATION.md")
        for ln, line in enumerate(md.read_text(encoding="utf-8").splitlines(), 1):
            where = f"{md.name}:{ln}"
            if line.startswith("## "):
                in_pending = line.lower().startswith("## pending")
            # Tags count only in table rows (claims); prose may mention tags. INDEX.md only defines them.
            tags = TAG_RE.findall(line) if line.startswith("|") and md.name != "INDEX.md" else []
            tagged += len(tags)
            for tok in TICK_RE.findall(line):
                err = check_token(tok, idx, ours)
                if err:
                    findings.append(f"{where}: {err}")
            if "DOC" in tags and not (md.name == "API_VERIFICATION.md" and in_pending):
                findings.append(f"{where}: [DOC] (unverified) outside API_VERIFICATION.md ## Pending")
            if "RUN" in tags:
                paths = REPO_PATH_RE.findall(line)
                if not paths:
                    findings.append(f"{where}: [RUN] without a repo test/probe path")
                for p in paths:
                    if not (ROOT / p).exists():
                        findings.append(f"{where}: [RUN] evidence path does not exist: {p}")
            if "SRC" in tags:
                eng = ENGINE_SRC_RE.findall(line)
                repo = REPO_PATH_RE.findall(line)
                if not eng and not repo:
                    findings.append(f"{where}: [SRC] without a source path")
                if a.src:
                    for p in eng:
                        if not (a.src / p).exists():
                            findings.append(f"{where}: [SRC] engine path not in 4.7.2 source: {p}")
                for p in repo:
                    if not (ROOT / p).exists():
                        findings.append(f"{where}: [SRC] repo path does not exist: {p}")
            is_row = line.startswith("|") and not re.match(r"^\|[\s|:-]+\|?$", line)
            if topical and is_row and not tags:
                # Header rows (first row of a table) carry no tag; detect by the next line being a separator.
                findings.append(f"{where}: table row without a verification tag") if not _is_header(md, ln) else None
    for f in findings:
        print(f)
    print(f"verify_api_notes: {len(findings)} findings, {tagged} tagged claims checked"
          + ("" if a.src else " (engine paths not checked: no --src)"))
    return 1 if findings else 0


def audit(root: Path) -> int:
    """Token check over third-party skills (e.g. .skills/awesome-gamedev-agent-skills):
    prints every API name that does not exist in 4.7.2. Code blocks are included."""
    idx = Index()
    ours = our_classes()
    total = bad = 0
    for md in sorted(root.rglob("*.md")):
        n = 0
        for ln, line in enumerate(md.read_text(encoding="utf-8").splitlines(), 1):
            for tok in TICK_RE.findall(line):
                total += 1
                err = check_token(tok, idx, ours)
                if err:
                    n += 1
                    print(f"{md.relative_to(root)}:{ln}: {err}")
        bad += n
    print(f"audit: {bad} unknown API names in {total} backticked tokens under {root}")
    return 0


_lines_cache: dict[Path, list[str]] = {}


def _is_header(md: Path, ln: int) -> bool:
    lines = _lines_cache.setdefault(md, md.read_text(encoding="utf-8").splitlines())
    return ln < len(lines) and re.match(r"^\|[\s|:-]+\|?$", lines[ln]) is not None


if __name__ == "__main__":
    sys.exit(main())
