#!/usr/bin/env python3
"""Architecture boundary lint (architecture §6.2):
  * game/Sim/** is engine-light and deterministic: no scene tree, no input,
    no rendering, no translation, no wall clock, no unseeded randomness, no
    autoload access.
  * game/UI/** never mutates sim state directly: no Ledger.post / world.execute
    / ledger._balances; commands go through SimHost.execute.
Exit 1 on findings."""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SIM_FORBIDDEN = [
    (r"\bextends\s+(Node|Node2D|Node3D|Control|CanvasItem)\b", "Sim classes must not be Nodes"),
    (r"\bget_tree\(|\bget_node\(|\$[A-Za-z\"]", "scene-tree access"),
    (r"\b(tr|tr_n|atr)\(|TranslationServer", "translation in Sim (pass keys, format in presentation)"),
    (r"\bInput\.|InputEvent", "input in Sim"),
    (r"\bTime\.get_|OS\.get_ticks|OS\.get_unix|Time\.get_unix", "wall clock in Sim (inject time)"),
    (r"\brandomize\(\)|(?<![\w.])rand[if]\(|(?<![\w.])randf_range\(|(?<![\w.])randi_range\(", "unseeded global RNG"),
    (r"\b(SimHost|LocaleService|SettingsService|SaveService)\b", "autoload access from Sim"),
    (r"\b(RenderingServer|PhysicsServer3D|DisplayServer|AudioServer)\b", "engine server access from Sim"),
    (r"res://(UI|Game)/", "Sim must not load presentation resources"),
]
UI_FORBIDDEN = [
    (r"\.ledger\.post\(|Ledger\.new\(|\._balances", "UI must not mutate the ledger"),
    (r"\bworld\.execute\(", "UI must send commands via SimHost.execute"),
]
RNG_ALLOWED = {"game/Sim/Core/sim_rng.gd"}


def scan(dirpath: Path, rules: list[tuple[str, str]], findings: list[str]) -> None:
    for p in sorted(dirpath.rglob("*.gd")):
        rel = p.relative_to(ROOT).as_posix()
        for n, raw in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            line = re.sub(r"#.*$", "", re.sub(r'"(?:\\.|[^"\\])*"', '""', raw)) if "res://" not in raw else re.sub(r"#.*$", "", raw)
            for pat, why in rules:
                if re.search(pat, line):
                    findings.append(f"{rel}:{n}: {why}: {raw.strip()[:90]}")
            if dirpath.name == "Sim" and "RandomNumberGenerator" in line and rel not in RNG_ALLOWED:
                findings.append(f"{rel}:{n}: RandomNumberGenerator outside SimRng")


def main() -> int:
    findings: list[str] = []
    scan(ROOT / "game" / "Sim", SIM_FORBIDDEN, findings)
    scan(ROOT / "game" / "UI", UI_FORBIDDEN, findings)
    for f in findings:
        print("ERROR", f)
    print(f"boundary_lint: {len(findings)} findings")
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
