#!/usr/bin/env python3
"""Negative tests for verify_api_notes.py: each case corrupts a copy of the
real notes and must be rejected with the expected finding. Proves the notes
gate is not a rubber stamp."""
from __future__ import annotations

import contextlib
import io
import shutil
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import verify_api_notes as v  # noqa: E402

def run(notes: Path) -> tuple[int, str]:
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = v.main(["--notes", str(notes)])
    return rc, buf.getvalue()


def case(name: str, file: str, append: str, needle: str) -> None:
    with tempfile.TemporaryDirectory() as d:
        dst = Path(d) / "n"
        shutil.copytree(v.NOTES, dst)
        with (dst / file).open("a", encoding="utf-8") as f:
            f.write("\n| API | Fact | Tag | Evidence |\n|---|---|---|---|\n" + append)
        rc, out = run(dst)
        assert rc == 1 and needle in out, f"{name}: expected '{needle}', got rc={rc}\n{out}"
        print(f"ok  rejects: {name}")


def main() -> int:
    rc, out = run(v.NOTES)
    assert rc == 0, out
    print("ok  accepts the real notes")
    case("invented member", "PHYSICS_API.md", "| `RigidBody3D.set_tyre_grip` | x | [XML] | `RigidBody3D` |\n", "has no member 'set_tyre_grip'")
    case("Godot 3 class", "PHYSICS_API.md", "| `KinematicBody` | x | [XML] | `Node` |\n", "unknown class")
    case("removed API that exists", "VERSION_LOCK.md", "| `✗Node3D` | x | [XML] | `Node` |\n", "marked removed but exists")
    case("unknown setting", "VERSION_LOCK.md", "| `physics/3d/tyre_model` | x | [XML] | `ProjectSettings` |\n", "unknown project setting")
    case("[DOC] outside Pending", "RENDERING_API.md", "| `Viewport` | x | [DOC] | docs |\n", "[DOC] (unverified) outside")
    case("[RUN] with missing evidence", "INPUT_API.md", "| `Input` | x | [RUN] | `game/Tests/test_missing.gd` |\n", "evidence path does not exist")
    case("[RUN] without evidence", "INPUT_API.md", "| `Input` | x | [RUN] | trust me |\n", "[RUN] without a repo")
    case("untagged row", "TESTING_API.md", "| `GutTest` | x | | |\n", "table row without a verification tag")
    with tempfile.TemporaryDirectory() as d:
        dst = Path(d) / "n"
        shutil.copytree(v.NOTES, dst)
        (dst / "SUBVIEWPORT_API.md").unlink()
        rc, out = run(dst)
        assert rc == 1 and "missing required file SUBVIEWPORT_API.md" in out, out
        print("ok  rejects: missing required file")
    print("test_verify_api_notes: all passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
