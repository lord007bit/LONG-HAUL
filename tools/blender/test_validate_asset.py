#!/usr/bin/env python3
"""Negative tests for validate_asset.py: corrupt copies of a known-good GLB
must fail with the expected error. Plain asserts; run: python3 tools/blender/test_validate_asset.py"""
from __future__ import annotations

import json
import struct
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import validate_asset as va  # noqa: E402

GOOD = Path(__file__).resolve().parents[2] / "game/Assets/Probes/milestone/prop_milestone.glb"


def rewrite(mutate) -> Path:
    doc, binchunk = va.read_glb(GOOD)
    mutate(doc)
    js = json.dumps(doc).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binchunk), 0x004E4942) + binchunk
    out = Path(tempfile.mkstemp(suffix=".glb")[1])
    out.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    return out


def expect(mutate, category: str, needle: str) -> None:
    r = va.validate(rewrite(mutate), category)
    assert not r["ok"], f"expected failure containing '{needle}'"
    assert any(needle in e for e in r["errors"]), f"'{needle}' not in {r['errors']}"
    print(f"ok  rejects: {needle}")


def visual_mesh(d: dict) -> int:
    return next(n["mesh"] for n in d["nodes"] if n.get("name") == "prop_milestone_body-col")


def main() -> int:
    assert va.validate(GOOD, "prop")["ok"], "known-good asset must pass"
    print("ok  accepts the known-good probe")
    expect(lambda d: d["nodes"][0].__setitem__("name", "BadName"), "prop", "lower snake case")
    expect(lambda d: d["materials"][0].__setitem__("name", "Wood"), "prop", "M_<surface>_<variant>")
    expect(lambda d: d["meshes"][d["nodes"][0]["mesh"]].__setitem__("name", "Cube.001"), "prop", "expected '")
    expect(lambda d: d["asset"].__setitem__("version", "1.0"), "prop", "asset.version")
    expect(lambda d: d["nodes"][0].__setitem__("name", "prop_milestone_wheel"), "prop", "treats as the 'wheel' import hint")
    expect(lambda d: d["nodes"][0].__setitem__("name", "prop_milestone_occ_01"), "prop", "treats as the 'occ' import hint")

    def tris_over(d):
        # Claim a huge index count on one primitive (validator reads accessor counts).
        acc = d["meshes"][visual_mesh(d)]["primitives"][0]["indices"]
        d["accessors"][acc]["count"] = 3 * 6000
    expect(tris_over, "prop", "LOD0 triangles")

    def extra_materials(d):
        for i in range(3):
            d["materials"].append({"name": f"M_extra_{i}"})
            m = d["meshes"][visual_mesh(d)]
            m["primitives"].append(dict(m["primitives"][0], material=len(d["materials"]) - 1))
    expect(extra_materials, "prop", "materials 5 > 2")

    def bad_image(d):
        png = b"\x89PNG\r\n\x1a\n" + struct.pack(">I4sII", 13, b"IHDR", 300, 256) + b"\x00" * 9
        d.setdefault("images", []).append({"name": "T_milestone_albedo", "bufferView": len(d["bufferViews"])})
        d["bufferViews"].append({"buffer": 0, "byteOffset": 0, "byteLength": len(png)})
        PNG_HOLDER.append(png)
    PNG_HOLDER: list[bytes] = []
    # Image blobs are read from the BIN chunk: prepend a PNG header at offset 0.
    doc, binchunk = va.read_glb(GOOD)
    bad_image(doc)
    for bv in doc["bufferViews"][:-1]:
        bv["byteOffset"] = bv.get("byteOffset", 0) + 64
    blob = PNG_HOLDER[0] + b"\x00" * (64 - len(PNG_HOLDER[0])) + binchunk
    doc["buffers"][0]["byteLength"] = len(blob)
    js = json.dumps(doc).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob
    out = Path(tempfile.mkstemp(suffix=".glb")[1])
    out.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    r = va.validate(out, "prop")
    assert any("powers of two" in e for e in r["errors"]), r["errors"]
    print("ok  rejects: non-power-of-two texture (300×256)")
    print("test_validate_asset: all passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
