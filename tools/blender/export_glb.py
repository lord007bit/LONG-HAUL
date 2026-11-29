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
    (7.0 m carriageway + 1.5 m paved shoulders), left-hand-traffic centre line.
    The deck carries a Blender custom property 'surface' for the tyre model."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    asphalt = _mat("M_asphalt_worn", (0.23, 0.25, 0.27))
    paint = _mat("M_paint_white", (0.95, 0.95, 0.95))
    d = _cube("road_nh2lane_straight20_deck-col", (10.0, 20.0, 0.3), (0, 0, -0.15), asphalt)
    d["surface"] = "asphalt_dry"
    for i in range(4):
        _cube(f"road_nh2lane_straight20_centreline{i}", (0.15, 3.0, 0.01), (0, -7.5 + i * 5.0, 0.005), paint)
    for side, x in (("l", -3.5), ("r", 3.5)):
        _cube(f"road_nh2lane_straight20_edgeline_{side}", (0.15, 20.0, 0.01), (x, 0, 0.005), paint)


SAMPLES = {"milestone": (build_milestone, 5000, 2), "truck_greybox": (build_truck_greybox, 150000, 4),
           "road_straight": (build_road_straight, 8000, 2)}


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
