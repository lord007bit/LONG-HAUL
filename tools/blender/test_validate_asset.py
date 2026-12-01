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
ROAD = Path(__file__).resolve().parents[2] / "game/Assets/Roads/road_nh2lane_straight20/road_nh2lane_straight20.glb"


def rewrite(mutate, src: Path = GOOD) -> Path:
    doc, binchunk = va.read_glb(src)
    mutate(doc)
    js = json.dumps(doc).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(binchunk), 0x004E4942) + binchunk
    out = Path(tempfile.mkstemp(suffix=".glb")[1])
    out.write_bytes(struct.pack("<4sII", b"glTF", 2, 12 + len(body)) + body)
    return out


def expect(mutate, category: str, needle: str, src: Path = GOOD) -> None:
    r = va.validate(rewrite(mutate, src), category)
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
    expect(lambda d: d["materials"][0].__setitem__("pbrMetallicRoughness",
           {"baseColorFactor": [0.8, 0.8, 0.8, 1.0], "metallicFactor": 0, "roughnessFactor": 0.5}),
           "prop", "untouched default")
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

    # --- road kit budget (asset-repository-plan §5.2.1) -----------------------
    b = va.BUDGETS
    assert b["road_kit"]["max_tris"] < b["road_junction"]["max_tris"] < b["building_kit"]["max_tris"], \
        "road pieces must stay below the building-module budget"
    r = va.validate(ROAD, "road_kit")
    assert r["ok"], r["errors"]
    assert r["surfaces"] == 2 and len(r["materials"]) == 2, r
    assert 512 * 0.99 <= r["texel_px_per_m"]["min"] and r["texel_px_per_m"]["max"] <= 1024 * 1.01, r["texel_px_per_m"]
    print(f"ok  accepts the road sample: {r['visual_tris']} tris, {r['surfaces']} surfaces, "
          f"{r['texel_px_per_m']['min']}-{r['texel_px_per_m']['max']} px/m")

    def road_mesh(d: dict) -> dict:
        return d["meshes"][next(n["mesh"] for n in d["nodes"] if "mesh" in n)]

    def extra_surface(d):
        m = road_mesh(d)
        m["primitives"].append(dict(m["primitives"][1]))
    expect(extra_surface, "road_kit", "surfaces 3 > 2", ROAD)

    def road_tris_over(d):
        acc = road_mesh(d)["primitives"][0]["indices"]
        d["accessors"][acc]["count"] = 3 * 1100
    expect(road_tris_over, "road_kit", "LOD0 triangles", ROAD)

    def stretched(d):
        next(n for n in d["nodes"] if "mesh" in n)["scale"] = [2.0, 2.0, 2.0]   # 4× area → 256 px/m
    expect(stretched, "road_kit", "< 512 px/m", ROAD)

    def too_dense(d):
        next(n for n in d["nodes"] if "mesh" in n)["scale"] = [0.25, 0.25, 0.25]  # → 2048 px/m
    expect(too_dense, "road_kit", "> 1024 px/m", ROAD)

    def no_uv(d):
        for p in road_mesh(d)["primitives"]:
            p["attributes"].pop("TEXCOORD_0", None)
    expect(no_uv, "road_kit", "no TEXCOORD_0", ROAD)

    def embedded(d):
        d["images"] = [{"name": "T_road_nh2lane_albedo", "uri": "T_road_nh2lane_albedo.png"}]
    expect(embedded, "road_kit", "shared road material library", ROAD)

    def three_materials(d):
        d["materials"].append({"name": "M_kerb_yellow"})
        m = road_mesh(d)
        m["primitives"][1] = dict(m["primitives"][1], material=len(d["materials"]) - 1)
        m["primitives"].append(dict(m["primitives"][0], material=1))
    expect(three_materials, "road_kit", "materials 3 > 2", ROAD)
    print("test_validate_asset: all passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
