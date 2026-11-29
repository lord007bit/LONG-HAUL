#!/usr/bin/env python3
"""LONG HAUL asset export (asset-repository-plan §5.3). Headless bpy 5.3.

  python3.13 tools/blender/export_glb.py <in.blend> <out.glb> [--budget-tris N] [--max-materials N]
  python3.13 tools/blender/export_glb.py --sample NAME <out.glb>   # build + export a Stage 1 sample
      NAME: milestone (prop + import-hint probe), truck_greybox, road_straight

Validates naming conventions (objects `<category>_<asset>_<part>` lower snake
case, optional Godot hint suffix; meshes `<object>_mesh`; materials
`M_<surface>_<variant>`), applies transforms, enforces triangle/material
budgets, then exports binary glTF 2.0 with a fixed preset (+Y up, tangents,
no cameras/lights). Exit 1 on any validation error (nothing is written).
"""
from __future__ import annotations

import argparse
import json
import re
import sys

import bpy  # type: ignore

# Godot 4.7.2 scene import hints (verified in resource_importer_scene.cpp _teststr):
HINTS = ("colonly", "convcolonly", "convcol", "col", "navmesh", "occonly", "occ", "noimp", "rigid", "vehicle", "wheel", "vcol", "alpha")
OBJ_RE = re.compile(r"^[a-z][a-z0-9]*(_[a-z0-9]+)+(-(" + "|".join(HINTS) + r"))?$")
MAT_RE = re.compile(r"^M_[a-z0-9]+(_[a-z0-9]+)*$")
PRESET = dict(
    export_format="GLB", export_apply=True, export_yup=True, use_selection=False, use_visible=False,
    export_materials="EXPORT", export_tangents=True, export_normals=True, export_texcoords=True,
    export_extras=True, export_cameras=False, export_lights=False, export_animations=True,
    export_draco_mesh_compression_enable=False,
)


def tri_count(obj) -> int:
    me = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh_clear()
    return n


def validate(budget_tris: int, max_materials: int) -> tuple[list[str], dict]:
    errors: list[str] = []
    report: dict = {"objects": {}, "total_tris_visual": 0, "materials": []}
    mats: set[str] = set()
    for obj in bpy.data.objects:
        if obj.type not in {"MESH", "EMPTY", "ARMATURE"}:
            continue
        name = obj.name.replace(".", "_")
        if not OBJ_RE.match(name):
            errors.append(f"object '{obj.name}': expected <category>_<asset>_<part>[-hint] in lower snake case")
        if obj.type != "MESH":
            continue
        if obj.data.name != f"{obj.name.split('-')[0]}_mesh":
            errors.append(f"mesh '{obj.data.name}' of '{obj.name}': expected '{obj.name.split('-')[0]}_mesh'")
        tris = tri_count(obj)
        hint = obj.name.split("-")[1] if "-" in obj.name else ""
        visual = hint not in ("colonly", "convcolonly", "navmesh", "occonly", "noimp")
        report["objects"][obj.name] = {"tris": tris, "hint": hint, "visual": visual}
        if visual:
            report["total_tris_visual"] += tris
        for slot in obj.material_slots:
            if slot.material is None:
                continue
            if not MAT_RE.match(slot.material.name):
                errors.append(f"material '{slot.material.name}': expected M_<surface>_<variant>")
            if visual:
                mats.add(slot.material.name)
        if any(abs(s - 1.0) > 1e-6 for s in obj.scale) and obj.parent is None:
            report.setdefault("applied_scale", []).append(obj.name)
    report["materials"] = sorted(mats)
    if report["total_tris_visual"] > budget_tris:
        errors.append(f"triangle budget exceeded: {report['total_tris_visual']} > {budget_tris}")
    if len(mats) > max_materials:
        errors.append(f"material budget exceeded: {len(mats)} > {max_materials}")
    return errors, report


def apply_transforms() -> None:
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            bpy.context.view_layer.objects.active = obj
            for o in bpy.context.selected_objects:
                o.select_set(False)
            obj.select_set(True)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def _mat(name: str, rgb: tuple[float, float, float]):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*rgb, 1.0)
    return m


def _cube(name: str, size: tuple[float, float, float], loc: tuple[float, float, float], mat=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.data.name = name.split("-")[0] + "_mesh"
    o.scale = size
    if mat is not None:
        o.data.materials.append(mat)
    return o


def _cyl(name: str, radius: float, depth: float, loc, mat=None, rot=(0.0, 1.5707963, 0.0), segments: int = 24):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc, rotation=rot, vertices=segments)
    o = bpy.context.active_object
    o.name = name
    o.data.name = name.split("-")[0] + "_mesh"
    if mat is not None:
        o.data.materials.append(mat)
    return o


def build_milestone() -> None:
    """Indian highway milestone (white stone, yellow cap) + probe objects for
    each hint the plan relies on. Blender is Z-up; the exporter converts to +Y."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    white = _mat("M_stone_white", (0.92, 0.92, 0.9))
    yellow = _mat("M_paint_yellow", (0.95, 0.75, 0.1))
    _cube("prop_milestone_body-col", (0.5, 0.25, 0.8), (0, 0, 0.4), white)          # visual + trimesh static collision
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(0, 0, 0.85), segments=24, ring_count=12)
    cap = bpy.context.active_object
    cap.name = "prop_milestone_cap-convcol"                                          # visual + convex collision
    cap.data.name = "prop_milestone_cap_mesh"
    cap.data.materials.append(yellow)
    _cube("prop_milestone_base-colonly", (0.7, 0.4, 0.1), (0, 0, 0.05))              # collision only
    bpy.ops.mesh.primitive_plane_add(size=6.0, location=(0, 0, 0))
    nav = bpy.context.active_object
    nav.name = "prop_milestone_apron-navmesh"                                        # navigation mesh
    nav.data.name = "prop_milestone_apron_mesh"
    _cube("prop_milestone_helper-noimp", (0.1, 0.1, 0.1), (1, 1, 1))                 # excluded


def build_truck_greybox() -> None:
    """Greybox of the starter rigid truck (Sahyadri LP 1109 proportions from
    TruckSpec: wheelbase 4.2 m, track 1.9 m, wheel r 0.49 m). Blender -Y is
    the truck's front so that it faces +Z in Godot (glTF +Y-up conversion maps
    Blender -Y to glTF +Z). Visual wheels only; physics wheels are ray contacts."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint = _mat("M_paint_orange", (0.77, 0.38, 0.23))
    metal = _mat("M_metal_dark", (0.12, 0.12, 0.13))
    deck = _mat("M_wood_deck", (0.12, 0.42, 0.27))
    rubber = _mat("M_rubber_black", (0.03, 0.03, 0.03))
    wb, track, r = 4.2, 1.9, 0.49
    _cube("truck_lp1109_cab", (2.3, 1.8, 2.0), (0, -(wb / 2 + 0.6), r + 1.3), paint)
    _cube("truck_lp1109_chassis", (0.9, wb + 2.6, 0.25), (0, 0.2, r + 0.1), metal)
    _cube("truck_lp1109_deck", (2.3, wb + 0.4, 1.0), (0, 0.9, r + 0.75), deck)
    for side, x in (("l", -track / 2), ("r", track / 2)):
        _cyl(f"truck_lp1109_wheel_f{side}", r, 0.3, (x, -wb / 2, r), rubber)
        _cyl(f"truck_lp1109_wheel_r{side}", r, 0.55, (x, wb / 2, r), rubber)
    _cube("truck_lp1109_hull-convcolonly", (2.3, wb + 2.6, 2.2), (0, 0.2, r + 1.1))   # convex physics hull


def build_road_straight() -> None:
    """Road kit piece: 20 m straight, two-lane national highway cross-section
    (7.0 m carriageway + 1.5 m paved shoulders, 2.5 % crown camber),
    left-hand-traffic dashed centre line (3 m dash / 2 m gap) and edge lines.

    Built to the road_kit budget (asset-repository-plan §5.2.1): ONE merged
    mesh whose deck top is a cross-section strip; the markings are coplanar
    face columns with the paint material (no z-fighting, no bumps), so the
    piece has 2 materials = 2 surfaces = 2 draw calls. Deck-edge skirts hide
    terrain seams. Planar UVs at 4 m per UV unit give 512 px/m with the shared
    2048 px tiling/trim sets. The deck carries a Blender custom property
    'surface' for the tyre model; -col adds the trimesh collider."""
    import bmesh  # type: ignore
    bpy.ops.wm.read_factory_settings(use_empty=True)
    asphalt = _mat("M_asphalt_worn", (0.23, 0.25, 0.27))
    paint = _mat("M_paint_white", (0.95, 0.95, 0.95))
    half, line, edge_x, camber, skirt = 5.0, 0.15, 3.5, 0.025, 0.3
    # Cross-section breaks (Blender X = across the road, Y = along, Z = up).
    xs = [-half, -edge_x - line / 2, -edge_x + line / 2, -line / 2, line / 2, edge_x - line / 2, edge_x + line / 2, half]
    paint_cols = {1, 5}                      # edge lines: paint on every ring interval
    centre_col = 3                           # centre line: paint on dash intervals only
    ys = [-10.0, -9.0, -6.0, -4.0, -1.0, 1.0, 4.0, 6.0, 9.0, 10.0]
    dashes = [(-9.0, -6.0), (-4.0, -1.0), (1.0, 4.0), (6.0, 9.0)]
    uv_m = 4.0                               # metres per UV unit

    def z_of(x: float) -> float:
        return -camber * abs(x)

    me = bpy.data.meshes.new("road_nh2lane_straight20_deck_mesh")
    me.materials.append(asphalt)
    me.materials.append(paint)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    grid = [[bm.verts.new((x, y, z_of(x))) for x in xs] for y in ys]
    bottom = [(bm.verts.new((-half, y, z_of(-half) - skirt)), bm.verts.new((half, y, z_of(half) - skirt))) for y in ys]

    def face(verts, mat: int, uv_fn) -> None:
        f = bm.faces.new(verts)
        f.material_index = mat
        for loop in f.loops:
            loop[uv_layer].uv = uv_fn(loop.vert.co)

    top_uv = lambda co: (co.x / uv_m, co.y / uv_m)          # noqa: E731
    side_uv = lambda co: (co.y / uv_m, co.z / uv_m)         # noqa: E731
    for j in range(len(ys) - 1):
        y0, y1 = ys[j], ys[j + 1]
        dash = any(a <= y0 and y1 <= b for a, b in dashes)
        for i in range(len(xs) - 1):
            mat = 1 if (i in paint_cols or (i == centre_col and dash)) else 0
            # Counter-clockwise seen from above (+Z normal).
            face([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]], mat, top_uv)
        face([grid[j + 1][0], bottom[j + 1][0], bottom[j][0], grid[j][0]], 0, side_uv)          # left skirt (−X)
        face([grid[j][-1], bottom[j][1], bottom[j + 1][1], grid[j + 1][-1]], 0, side_uv)        # right skirt (+X)
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    d = bpy.data.objects.new("road_nh2lane_straight20_deck-col", me)
    bpy.context.scene.collection.objects.link(d)
    d["surface"] = "asphalt_dry"


SAMPLES = {"milestone": (build_milestone, 5000, 2), "truck_greybox": (build_truck_greybox, 150000, 4),
           "road_straight": (build_road_straight, 1000, 2)}


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--sample", choices=sorted(SAMPLES))
    ap.add_argument("paths", nargs="+")
    ap.add_argument("--budget-tris", type=int, default=5000)
    ap.add_argument("--max-materials", type=int, default=2)
    a = ap.parse_args(argv)
    if a.sample:
        builder, a.budget_tris, a.max_materials = SAMPLES[a.sample]
        builder()
        out = a.paths[0]
    else:
        bpy.ops.wm.open_mainfile(filepath=a.paths[0])
        out = a.paths[1]
    errors, report = validate(a.budget_tris, a.max_materials)
    print(json.dumps(report, indent=1))
    if errors:
        for e in errors:
            print("ERROR", e)
        return 1
    apply_transforms()
    bpy.ops.export_scene.gltf(filepath=out, **PRESET)
    print(f"EXPORTED {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
