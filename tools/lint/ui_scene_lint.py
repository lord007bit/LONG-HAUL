#!/usr/bin/env python3
"""UI hybrid-pattern lint (ui-ux-plan §5.2). Layouts, static elements and
reusable widgets are .tscn scenes. GDScript only instantiates, populates and
updates dynamic content. Rules:

  1. game/UI/** and game/Game/App/** scripts must not build Controls in code:
     they may not call <GodotControlType>.new() or add_theme_constant_override,
     because spacing and structure belong to scenes.
  2. A kit class (any game/UI script that declares a *SCENE constant) is
     never created with .new() anywhere in game/, tests included. Use the
     class's static create(), which instantiates its scene.
  3. Every kit script that extends a Control type declares `const SCENE` and
     a `static func create(`; some *SCENE constant must name a scene rooted on
     the script (normally `const SCENE`). Exceptions: the abstract ScreenBase and the
     non-Control helpers.
  4. Every res://...tscn path named in a UI script exists. The scene named by
     a script's own SCENE / CONFIRM_SCENE / MAP_SCENE constant has that script
     on its root node.
  5. Every UI scene's ext_resources exist, and every name in a node_paths list
     has a matching NodePath assignment.

Run with --self-test to check the rules against built-in bad samples.
Exit 1 on findings."""
from __future__ import annotations

import re
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT_CONTROL_TYPES = (
    "Control|Container|HBoxContainer|VBoxContainer|BoxContainer|HFlowContainer|VFlowContainer|"
    "GridContainer|MarginContainer|CenterContainer|PanelContainer|ScrollContainer|AspectRatioContainer|"
    "SplitContainer|HSplitContainer|VSplitContainer|TabContainer|Panel|Label|RichTextLabel|Button|"
    "CheckBox|CheckButton|OptionButton|MenuButton|LinkButton|TextureButton|LineEdit|TextEdit|HSlider|"
    "VSlider|SpinBox|ProgressBar|TextureProgressBar|TextureRect|ColorRect|NinePatchRect|HSeparator|"
    "VSeparator|ItemList|Tree|Timer|CanvasLayer"
)
CODE_LAYOUT = [
    (re.compile(r"(?<![\w.])(%s)\.new\(" % GODOT_CONTROL_TYPES), "Control built in code; put it in a .tscn scene"),
    (re.compile(r"\badd_theme_constant_override\("), "spacing override in code; set theme_override_constants in the scene"),
]
NON_SCENE_CLASSES = {"ScreenBase", "Kit", "ThemeFactory", "UiTokens", "GalleryFixtures"}
OWN_SCENE_CONSTS = ("SCENE", "CONFIRM_SCENE", "MAP_SCENE")
SCENE_CONST_RE = re.compile(r'^const\s+(\w*SCENE)\s*:\s*String\s*=\s*"(res://[^"]+\.tscn)"', re.M)
CLASS_RE = re.compile(r"^class_name\s+(\w+)", re.M)
EXTENDS_RE = re.compile(r"^extends\s+(\w+)", re.M)


def strip_comments(src: str) -> str:
    out = []
    for line in src.splitlines():
        # Drop '#' comments that are not inside a string literal (good enough
        # for this code base: strings never contain '#').
        if "#" in line and line.count('"') % 2 == 0:
            line = line[: line.index("#")]
        out.append(line)
    return "\n".join(out)


def res_to_path(game: Path, res: str) -> Path:
    return game / res.replace("res://", "")


def root_uses(tscn: Path, script_res: str) -> bool:
    """True if the root node of `tscn` has `script_res` attached."""
    if not tscn.exists():
        return False
    text = tscn.read_text(encoding="utf-8")
    ids = dict(re.findall(r'\[ext_resource type="Script" path="([^"]+)" id="([^"]+)"\]', text))
    sid = ids.get(script_res)
    parts = text.split("\n[node ", 2)
    root_block = parts[1].split("\n\n")[0] if len(parts) > 1 else ""
    return sid is not None and f'script = ExtResource("{sid}")' in root_block


def lint(game: Path) -> list[str]:
    findings: list[str] = []
    ui_scripts = sorted((game / "UI").rglob("*.gd"))
    app_scripts = sorted((game / "Game" / "App").rglob("*.gd")) if (game / "Game" / "App").exists() else []
    kit_classes: dict[str, Path] = {}
    control_like: dict[str, str] = {}
    sources: dict[Path, str] = {}
    for p in ui_scripts:
        src = p.read_text(encoding="utf-8")
        sources[p] = src
        m = CLASS_RE.search(src)
        e = EXTENDS_RE.search(src)
        if m and e:
            control_like[m.group(1)] = e.group(1)
        if m and SCENE_CONST_RE.search(src):
            kit_classes[m.group(1)] = p

    # Rule 1
    for p in ui_scripts + app_scripts:
        if "/UI/Theme/" in p.as_posix():
            continue
        code = strip_comments(sources.get(p) or p.read_text(encoding="utf-8"))
        for n, line in enumerate(code.splitlines(), 1):
            for rx, why in CODE_LAYOUT:
                if rx.search(line):
                    findings.append(f"{p.relative_to(game)}:{n}: {why}: {line.strip()}")

    # Rule 2
    if kit_classes:
        new_rx = re.compile(r"(?<![\w.])(%s)\.new\(" % "|".join(sorted(kit_classes)))
        for p in sorted(game.rglob("*.gd")):
            if "/addons/" in p.as_posix():
                continue
            code = strip_comments(p.read_text(encoding="utf-8"))
            for n, line in enumerate(code.splitlines(), 1):
                m = new_rx.search(line)
                if m:
                    findings.append(f"{p.relative_to(game)}:{n}: kit class {m.group(1)} must be created with {m.group(1)}.create(), not .new()")

    # Rule 3
    def is_control(cls: str, seen: int = 0) -> bool:
        base = control_like.get(cls)
        if base is None or seen > 20:
            return cls not in ("RefCounted", "Resource", "Object", "Node", "Node3D", "Node2D")
        return is_control(base, seen + 1)

    for p, src in sources.items():
        if "/UI/Theme/" in p.as_posix():
            continue
        m = CLASS_RE.search(src)
        if not m or m.group(1) in NON_SCENE_CLASSES:
            continue
        cls = m.group(1)
        base = control_like.get(cls, "")
        if base in ("RefCounted", "Resource", "Object") or not is_control(cls):
            continue
        consts = dict((k, v) for k, v in SCENE_CONST_RE.findall(src))
        script_res = "res://" + p.relative_to(game).as_posix()
        if not any(k in consts for k in OWN_SCENE_CONSTS) and not any(
                root_uses(res_to_path(game, v), script_res) for v in consts.values()):
            findings.append(f"{p.relative_to(game)}: {cls} extends a Control but no *SCENE constant names a .tscn rooted on it")
        if "static func create(" not in src:
            findings.append(f"{p.relative_to(game)}: {cls} has no static create() (scene instantiation entry point)")

    # Rule 4
    for p, src in sources.items():
        for name, res in SCENE_CONST_RE.findall(src):
            tscn = res_to_path(game, res)
            if not tscn.exists():
                findings.append(f"{p.relative_to(game)}: {name} -> {res} does not exist")
                continue
            script_res = "res://" + p.relative_to(game).as_posix()
            if name in OWN_SCENE_CONSTS and not root_uses(tscn, script_res):
                findings.append(f"{tscn.relative_to(game)}: root node does not use {script_res}")
        for res in re.findall(r'"(res://UI/[^"]+\.tscn)"', src):
            if not res_to_path(game, res).exists():
                findings.append(f"{p.relative_to(game)}: references missing scene {res}")

    # Rule 5
    for t in sorted(list((game / "UI").rglob("*.tscn")) + list((game / "Game" / "App").rglob("*.tscn"))):
        text = t.read_text(encoding="utf-8")
        for res in re.findall(r'\[ext_resource [^\]]*path="(res://[^"]+)"', text):
            if not res_to_path(game, res).exists():
                findings.append(f"{t.relative_to(game)}: ext_resource {res} does not exist")
        for block in re.findall(r"\[node [^\]]*node_paths=PackedStringArray\(([^)]*)\)[^\]]*\]((?:\n(?!\[).*)*)", text):
            names = re.findall(r'"(\w+)"', block[0])
            for nm in names:
                if not re.search(r"^%s = NodePath\(\"[^\"]+\"\)" % re.escape(nm), block[1], re.M):
                    findings.append(f"{t.relative_to(game)}: node_paths entry '{nm}' has no NodePath assignment")
    return findings


def self_test() -> int:
    """Each bad sample must produce exactly the expected kind of finding."""
    cases = {
        "control_new": ("UI/Components/Data/x.gd", 'class_name X\nextends PanelContainer\nconst SCENE: String = "res://UI/Components/Data/x.tscn"\nstatic func create() -> X:\n\treturn null\nfunc f() -> void:\n\tadd_child(VBoxContainer.new())\n', "Control built in code"),
        "spacing": ("UI/Components/Data/x.gd", 'class_name X\nextends PanelContainer\nconst SCENE: String = "res://UI/Components/Data/x.tscn"\nstatic func create() -> X:\n\treturn null\nfunc f() -> void:\n\tadd_theme_constant_override("separation", 4)\n', "spacing override"),
        "no_scene": ("UI/Components/Data/x.gd", "class_name X\nextends PanelContainer\nfunc f() -> void:\n\tpass\n", "no *SCENE constant"),
        "missing_scene": ("UI/Components/Data/x.gd", 'class_name X\nextends PanelContainer\nconst SCENE: String = "res://UI/Components/Data/nope.tscn"\nstatic func create() -> X:\n\treturn null\n', "does not exist"),
        "kit_new": ("Tests/t.gd", "extends Node\nfunc f() -> void:\n\tvar x = X.new()\n", "must be created with X.create()"),
    }
    good_x = 'class_name X\nextends PanelContainer\nconst SCENE: String = "res://UI/Components/Data/x.tscn"\nstatic func create() -> X:\n\treturn null\n'
    good_tscn = '[gd_scene format=3]\n\n[ext_resource type="Script" path="res://UI/Components/Data/x.gd" id="1"]\n\n[node name="X" type="PanelContainer"]\nscript = ExtResource("1")\n'
    failures = 0
    with tempfile.TemporaryDirectory() as td:
        base = Path(td)
        g = base / "clean"
        (g / "UI/Components/Data").mkdir(parents=True)
        (g / "UI/Components/Data/x.gd").write_text(good_x)
        (g / "UI/Components/Data/x.tscn").write_text(good_tscn)
        clean = lint(g)
        if clean:
            print("self-test: clean sample produced findings:", clean)
            failures += 1
        for name, (rel, src, expect) in cases.items():
            g = base / name
            (g / "UI/Components/Data").mkdir(parents=True)
            (g / "UI/Components/Data/x.gd").write_text(good_x)
            (g / "UI/Components/Data/x.tscn").write_text(good_tscn)
            target = g / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(src)
            f = lint(g)
            if not any(expect in x for x in f):
                print(f"self-test {name}: expected '{expect}', got {f}")
                failures += 1
        g = base / "bad_paths"
        (g / "UI/Components/Data").mkdir(parents=True)
        (g / "UI/Components/Data/x.gd").write_text(good_x)
        (g / "UI/Components/Data/x.tscn").write_text(good_tscn.replace('[node name="X" type="PanelContainer"]', '[node name="X" type="PanelContainer" node_paths=PackedStringArray("title")]'))
        if not any("has no NodePath" in x for x in lint(g)):
            print("self-test bad_paths: missing NodePath not detected")
            failures += 1
    print(f"ui_scene_lint self-test: {len(cases) + 2 - failures}/{len(cases) + 2} ok")
    return 1 if failures else 0


def main() -> int:
    if "--self-test" in sys.argv:
        return self_test()
    findings = lint(ROOT / "game")
    for f in findings:
        print(f)
    n_tscn = len(list((ROOT / "game" / "UI").rglob("*.tscn")))
    print(f"ui_scene_lint: {n_tscn} UI scenes, {len(findings)} finding(s)")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
