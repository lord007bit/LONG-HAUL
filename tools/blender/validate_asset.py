#!/usr/bin/env python3
"""LONG HAUL asset validator (asset-repository-plan §5.2, §5.3, §5.3.4).

Inspects an exported binary glTF (.glb) without Blender or Godot, so it runs
anywhere (sandbox, CI, artist machines):

  python3 tools/blender/validate_asset.py <asset.glb> --category prop [--json out.json]
  python3 tools/blender/validate_asset.py --all game/Assets      # every *.glb, category from path

Checks
  naming     objects  <category>_<asset>_<part>[-hint]  (lower snake case)
             meshes   <object>_mesh
             materials M_<surface>_<variant>
             images   T_<asset>_<map>  map ∈ albedo|normal|orm|emission|mask
  budgets    visual LOD0 triangles and materials per §5.2 (Recommended tier)
  textures   power-of-two sizes, ≤ max resolution for the category
  gate       draw-call estimate (surfaces), collision complexity, VRAM estimate
Exit 1 when any error is found. Warnings never fail.
"""
from __future__ import annotations

import argparse
import json
import re
import struct
import sys
from pathlib import Path

HINTS = ("colonly", "convcolonly", "convcol", "col", "navmesh", "occonly", "occ",
         "noimp", "rigid", "vehicle", "wheel", "vcol", "alpha")
NON_VISUAL = {"colonly", "convcolonly", "navmesh", "occonly", "noimp"}
COLLISION = {"col", "colonly", "convcol", "convcolonly"}
OBJ_RE = re.compile(r"^[a-z][a-z0-9]*(_[a-z0-9]+)+(-(" + "|".join(HINTS) + r"))?$")
MAT_RE = re.compile(r"^M_[a-z0-9]+(_[a-z0-9]+)*$")
IMG_RE = re.compile(r"^T_[a-z0-9]+(_[a-z0-9]+)*_(albedo|normal|orm|emission|mask)$")

# §5.2 Recommended tier. max_tris = upper bound of the LOD0 range; materials
# from the §5.3 naming rules (≤ 4 per hero part, ≤ 2 per kit piece).
# Road kit budgets (asset-repository-plan §5.2.1, user-directed 2026-11-29):
# far below the 8k building module, ≤ 2 shared materials, ≤ 2 surfaces
# (one merged mesh, one surface per material = 2 draw calls per instance),
# no unique textures, UVs giving 512-1024 px/m against the shared 2048 px
# tiling/trim sets.
BUDGETS: dict[str, dict] = {
    "truck_exterior": {"max_tris": 150_000, "max_materials": 4, "max_tex": 2048},
    "truck_interior": {"max_tris": 120_000, "max_materials": 4, "max_tex": 2048},
    "body":           {"max_tris": 40_000,  "max_materials": 4, "max_tex": 2048},
    "traffic":        {"max_tris": 25_000,  "max_materials": 2, "max_tex": 1024},
    "building_kit":   {"max_tris": 8_000,   "max_materials": 2, "max_tex": 1024},
    # Stage 8 D: one-off story landmarks (a whole plot as one asset, one per tile at most).
    "landmark":       {"max_tris": 30_000,  "max_materials": 2, "max_tex": 1024},
    "road_kit":       {"max_tris": 1_000,   "max_materials": 2, "max_tex": 2048, "max_surfaces": 2,
                       "shared_textures_only": True, "texel_px_per_m": (512.0, 1024.0), "texel_ref_px": 2048},
    "road_junction":  {"max_tris": 3_000,   "max_materials": 2, "max_tex": 2048, "max_surfaces": 2,
                       "shared_textures_only": True, "texel_px_per_m": (512.0, 1024.0), "texel_ref_px": 2048},
    "prop":           {"max_tris": 5_000,   "max_materials": 2, "max_tex": 1024},
    "vegetation":     {"max_tris": 15_000,  "max_materials": 2, "max_tex": 1024},
}
# Directory name under game/Assets → category (for --all).
DIR_CATEGORY = {"Trucks": "truck_exterior", "Bodies": "body", "Traffic": "traffic",
                "Buildings": "building_kit", "Landmarks": "landmark", "Roads": "road_kit", "RoadJunctions": "road_junction",
                "Props": "prop", "Probes": "prop", "Vegetation": "vegetation"}
TEXEL_TOLERANCE = 0.01          # 1 % slack on the texel-density band
CONVEX_VERTEX_WARN = 256        # guideline for convex collision hulls
COLLISION_SHAPES_WARN = 16
MAX_SURFACES_WARN = 8           # draw calls per instance



def is_blender_default_material(m: dict) -> bool:
    """True for a material exported with Blender's default Principled values
    and no texture: the sign of a material whose colour was set only in the
    viewport (diffuse_color), which ships as flat grey (item-e-audit V1)."""
    pbr = m.get("pbrMetallicRoughness", {})
    if "baseColorTexture" in pbr or "metallicRoughnessTexture" in pbr:
        return False
    base = pbr.get("baseColorFactor", [1.0, 1.0, 1.0, 1.0])
    return (all(abs(c - 0.8) < 1e-3 for c in base[:3]) and abs(pbr.get("roughnessFactor", 1.0) - 0.5) < 1e-3
            and pbr.get("metallicFactor", 1.0) == 0)

def read_glb(path: Path) -> tuple[dict, bytes]:
    data = path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data, 0)
    if magic != b"glTF":
        raise ValueError("not a binary glTF (bad magic)")
    if version != 2:
        raise ValueError(f"glTF container version {version}, expected 2")
    off, doc, binchunk = 12, None, b""
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            doc = json.loads(chunk.decode("utf-8"))
        elif ctype == 0x004E4942:
            binchunk = chunk
        off += 8 + clen
    if doc is None:
        raise ValueError("no JSON chunk")
    return doc, binchunk


def image_size(blob: bytes) -> tuple[int, int] | None:
    if blob[:8] == b"\x89PNG\r\n\x1a\n":
        w, h = struct.unpack(">II", blob[16:24])
        return w, h
    if blob[:2] == b"\xff\xd8":
        i = 2
        while i < len(blob) - 9:
            if blob[i] != 0xFF:
                i += 1
                continue
            marker = blob[i + 1]
            seglen = struct.unpack(">H", blob[i + 2:i + 4])[0]
            if marker in (0xC0, 0xC1, 0xC2):
                h, w = struct.unpack(">HH", blob[i + 5:i + 9])
                return w, h
            i += 2 + seglen
    return None


COMPONENT = {5120: ("b", 1), 5121: ("B", 1), 5122: ("h", 2), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
TYPE_N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read_accessor(doc: dict, binchunk: bytes, index: int) -> list[tuple]:
    """Decodes a glTF accessor from the BIN chunk (no sparse accessors)."""
    acc = doc["accessors"][index]
    fmt, size = COMPONENT[acc["componentType"]]
    n = TYPE_N[acc["type"]]
    bv = doc["bufferViews"][acc["bufferView"]]
    base = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = bv.get("byteStride", size * n)
    return [struct.unpack_from("<" + fmt * n, binchunk, base + i * stride) for i in range(acc["count"])]


def texel_densities(doc: dict, binchunk: bytes, prim: dict, scale: tuple, ref_px: int) -> list[tuple[float, float]]:
    """(px per metre, world area m²) for each triangle of a primitive, for a
    texture of ref_px pixels mapped to one UV unit: ref_px · sqrt(A_uv / A_world)."""
    pos = read_accessor(doc, binchunk, prim["attributes"]["POSITION"])
    uv = read_accessor(doc, binchunk, prim["attributes"]["TEXCOORD_0"])
    pos = [(p[0] * scale[0], p[1] * scale[1], p[2] * scale[2]) for p in pos]
    idx = [i[0] for i in read_accessor(doc, binchunk, prim["indices"])] if "indices" in prim else list(range(len(pos)))
    out: list[tuple[float, float]] = []
    for t in range(0, len(idx) - 2, 3):
        a, b, c = idx[t], idx[t + 1], idx[t + 2]
        e1 = [pos[b][k] - pos[a][k] for k in range(3)]
        e2 = [pos[c][k] - pos[a][k] for k in range(3)]
        cx = (e1[1] * e2[2] - e1[2] * e2[1], e1[2] * e2[0] - e1[0] * e2[2], e1[0] * e2[1] - e1[1] * e2[0])
        aw = 0.5 * (cx[0] ** 2 + cx[1] ** 2 + cx[2] ** 2) ** 0.5
        au = 0.5 * abs((uv[b][0] - uv[a][0]) * (uv[c][1] - uv[a][1]) - (uv[c][0] - uv[a][0]) * (uv[b][1] - uv[a][1]))
        if aw > 1e-6:
            out.append((ref_px * (au / aw) ** 0.5, aw))
    return out


def pow2(n: int) -> bool:
    return n > 0 and (n & (n - 1)) == 0


def validate(path: Path, category: str) -> dict:
    errors: list[str] = []
    warnings: list[str] = []
    budget = BUDGETS[category]
    doc, binchunk = read_glb(path)
    accessors = doc.get("accessors", [])
    meshes = doc.get("meshes", [])
    materials = doc.get("materials", [])
    report: dict = {"file": str(path), "category": category, "generator": doc.get("asset", {}).get("generator", ""),
                    "nodes": {}, "visual_tris": 0, "materials": [], "surfaces": 0, "textures": [],
                    "collision": {"shapes": 0, "max_vertices": 0}, "vram_bytes_estimate": 0,
                "texel_px_per_m": None}
    texel_tris: list[tuple[float, float]] = []
    missing_uv: list[str] = []
    if doc.get("asset", {}).get("version") != "2.0":
        errors.append("asset.version must be 2.0")

    def prim_tris(p: dict) -> int:
        mode = p.get("mode", 4)
        if "indices" in p:
            n = accessors[p["indices"]]["count"]
        else:
            n = accessors[p["attributes"]["POSITION"]]["count"]
        return n // 3 if mode == 4 else 0

    used_mats: set[int] = set()
    for node in doc.get("nodes", []):
        name = node.get("name", "")
        if not OBJ_RE.match(name):
            errors.append(f"node '{name}': expected <category>_<asset>_<part>[-hint] in lower snake case")
        hint = name.split("-", 1)[1] if "-" in name else ""
        # Godot's _teststr also treats "_hint" endings and "$hint" anywhere as
        # hints (after stripping trailing digits/'_'), so a part called e.g.
        # "..._wheel" would silently become a VehicleWheel3D. Reject those.
        stem = name.split("-", 1)[0].rstrip("0123456789_ ")
        accidental = [h for h in HINTS if stem.lower().endswith("_" + h)] + [h for h in HINTS if ("$" + h) in name.lower()]
        if accidental:
            errors.append(f"node '{name}': part name ends in '_{accidental[0]}', which Godot treats as the "
                          f"'{accidental[0]}' import hint; rename the part (hints use '-{accidental[0]}' only)")
        entry: dict = {"hint": hint}
        if "mesh" in node:
            mesh = meshes[node["mesh"]]
            base = name.split("-", 1)[0]
            if mesh.get("name") != f"{base}_mesh":
                errors.append(f"mesh '{mesh.get('name')}' of node '{name}': expected '{base}_mesh'")
            tris = sum(prim_tris(p) for p in mesh.get("primitives", []))
            verts = sum(accessors[p["attributes"]["POSITION"]]["count"] for p in mesh.get("primitives", []))
            entry.update(tris=tris, vertices=verts, surfaces=len(mesh.get("primitives", [])))
            if hint not in NON_VISUAL:
                report["visual_tris"] += tris
                report["surfaces"] += len(mesh.get("primitives", []))
                for p in mesh.get("primitives", []):
                    if "material" in p:
                        used_mats.add(p["material"])
                    if "texel_px_per_m" in budget:
                        if "TEXCOORD_0" not in p.get("attributes", {}):
                            missing_uv.append(name)
                        else:
                            try:
                                texel_tris.extend(texel_densities(doc, binchunk, p, tuple(node.get("scale", (1.0, 1.0, 1.0))),
                                                                  budget["texel_ref_px"]))
                            except (struct.error, KeyError, IndexError) as e:
                                errors.append(f"node '{name}': geometry/UV accessors unreadable ({e})")
            if hint in COLLISION:
                report["collision"]["shapes"] += 1
                report["collision"]["max_vertices"] = max(report["collision"]["max_vertices"], verts)
                if hint.startswith("conv") and verts > CONVEX_VERTEX_WARN:
                    warnings.append(f"convex collision '{name}' has {verts} vertices (> {CONVEX_VERTEX_WARN})")
        if "extras" in node:
            entry["extras"] = node["extras"]
        report["nodes"][name] = entry

    for i, m in enumerate(materials):
        if not MAT_RE.match(m.get("name", "")):
            errors.append(f"material '{m.get('name', '')}': expected M_<surface>_<variant>")
        if is_blender_default_material(m):
            errors.append(f"material '{m.get('name', '')}': Blender's untouched default (0.8 grey, roughness 0.5, "
                          "no texture); set the Principled BSDF Base Color / Roughness (Stage 8 E1 V1)")
    report["materials"] = sorted(materials[i].get("name", "") for i in used_mats)

    for img in doc.get("images", []):
        name = img.get("name", "")
        if not IMG_RE.match(name):
            errors.append(f"image '{name}': expected T_<asset>_<map> (albedo|normal|orm|emission|mask)")
        size = None
        if "bufferView" in img:
            bv = doc["bufferViews"][img["bufferView"]]
            blob = binchunk[bv.get("byteOffset", 0): bv.get("byteOffset", 0) + bv["byteLength"]]
            size = image_size(blob)
        elif "uri" in img:
            warnings.append(f"image '{name}' is external ({img['uri']}); embed textures in the .glb")
        if size:
            w, h = size
            report["textures"].append({"name": name, "w": w, "h": h})
            if not (pow2(w) and pow2(h)):
                errors.append(f"image '{name}' is {w}×{h}: sizes must be powers of two")
            if max(w, h) > budget["max_tex"]:
                errors.append(f"image '{name}' is {w}×{h}: max {budget['max_tex']} for {category}")
            # VRAM estimate: BC7/BC5 ≈ 1 byte per texel, +1/3 for mipmaps.
            report["vram_bytes_estimate"] += int(w * h * 4 / 3)

    if report["visual_tris"] > budget["max_tris"]:
        errors.append(f"LOD0 triangles {report['visual_tris']} > {budget['max_tris']} ({category}, §5.2)")
    if len(report["materials"]) > budget["max_materials"]:
        errors.append(f"materials {len(report['materials'])} > {budget['max_materials']} ({category})")
    if "max_surfaces" in budget and report["surfaces"] > budget["max_surfaces"]:
        errors.append(f"surfaces {report['surfaces']} > {budget['max_surfaces']} ({category}: merge into one mesh, "
                      f"one surface per material)")
    if budget.get("shared_textures_only") and doc.get("images"):
        errors.append(f"{len(doc['images'])} embedded image(s): {category} pieces use the shared road material "
                      f"library (game/Assets/Materials), not per-piece textures")
    if "texel_px_per_m" in budget:
        lo, hi = budget["texel_px_per_m"]
        for n in sorted(set(missing_uv)):
            errors.append(f"node '{n}': no TEXCOORD_0; {category} pieces must be UV-mapped for the shared tiling sets")
        if texel_tris:
            dens = [d for d, _ in texel_tris]
            area = sum(a for _, a in texel_tris)
            report["texel_px_per_m"] = {"min": round(min(dens), 1), "max": round(max(dens), 1),
                                        "area_mean": round(sum(d * a for d, a in texel_tris) / area, 1),
                                        "ref_px": budget["texel_ref_px"]}
            if min(dens) < lo * (1 - TEXEL_TOLERANCE):
                errors.append(f"texel density {min(dens):.0f} px/m < {lo:.0f} px/m at {budget['texel_ref_px']} px "
                              f"({category}: blurry at cab/chase camera distance)")
            if max(dens) > hi * (1 + TEXEL_TOLERANCE):
                errors.append(f"texel density {max(dens):.0f} px/m > {hi:.0f} px/m at {budget['texel_ref_px']} px "
                              f"({category}: texture detail wasted, visible tiling)")
    if report["surfaces"] > MAX_SURFACES_WARN:
        warnings.append(f"{report['surfaces']} surfaces (draw calls per instance) > {MAX_SURFACES_WARN}")
    if report["collision"]["shapes"] > COLLISION_SHAPES_WARN:
        warnings.append(f"{report['collision']['shapes']} collision shapes > {COLLISION_SHAPES_WARN}")
    if not any(e.get("tris") for e in report["nodes"].values()):
        errors.append("no mesh geometry")
    report["errors"] = errors
    report["warnings"] = warnings
    report["ok"] = not errors
    return report


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("path", nargs="?")
    ap.add_argument("--category", choices=sorted(BUDGETS))
    ap.add_argument("--all", metavar="ASSETS_DIR")
    ap.add_argument("--json")
    a = ap.parse_args()
    jobs: list[tuple[Path, str]] = []
    if a.all:
        for glb in sorted(Path(a.all).rglob("*.glb")):
            rel = glb.relative_to(a.all).parts
            cat = DIR_CATEGORY.get(rel[0]) if rel else None
            if cat == "truck_exterior" and glb.stem.endswith("_interior"):
                cat = "truck_interior"      # the cab interior ships as its own file
            if cat is None:
                print(f"ERROR {glb}: no category for directory '{rel[0] if rel else ''}'")
                return 1
            jobs.append((glb, cat))
    elif a.path and a.category:
        jobs.append((Path(a.path), a.category))
    else:
        ap.error("give <asset.glb> --category C, or --all DIR")
    reports = []
    failed = False
    for path, cat in jobs:
        try:
            r = validate(path, cat)
        except (ValueError, KeyError, struct.error) as e:
            r = {"file": str(path), "category": cat, "ok": False, "errors": [f"unreadable: {e}"], "warnings": []}
        reports.append(r)
        status = "OK  " if r["ok"] else "FAIL"
        print(f"{status} {path} [{cat}] tris={r.get('visual_tris', '?')} materials={len(r.get('materials', []))} "
              f"surfaces={r.get('surfaces', '?')} collision={r.get('collision', {}).get('shapes', '?')}")
        for e in r["errors"]:
            print(f"  ERROR {e}")
        for w in r["warnings"]:
            print(f"  warn  {w}")
        failed |= not r["ok"]
    if a.json:
        Path(a.json).write_text(json.dumps(reports, indent=1), encoding="utf-8")
    print(f"validate_asset: {len(reports)} asset(s), {sum(1 for r in reports if not r['ok'])} failed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
