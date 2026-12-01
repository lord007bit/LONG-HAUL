#!/usr/bin/env python3
"""LONG HAUL asset export (asset-repository-plan §5.3). Headless bpy 5.3.

  python3.13 tools/blender/export_glb.py <in.blend> <out.glb> [--budget-tris N] [--max-materials N]
  python3.13 tools/blender/export_glb.py --sample NAME <out.glb>   # build + export a Stage 1 sample
  python3.13 tools/blender/export_glb.py --truck ID|all [out.glb|-] [--preview p.png --view cab]
      production truck models from trucks.json (truck_models.py, Stage 6 D1)
      NAME: milestone (prop + import-hint probe), truck_greybox, road_straight,
            Stage 2 kit: bld_*, prop_*, veg_*, traffic_* (see STAGE2_SAMPLES)
            Stage 6 yard buildings: bld_yard_* (yard_buildings.py; --preview p.png renders a still)

Validates naming conventions (objects `<category>_<asset>_<part>` lower snake
case, optional Godot hint suffix; meshes `<object>_mesh`; materials
`M_<surface>_<variant>`), applies transforms, enforces triangle/material
budgets, then exports binary glTF 2.0 with a fixed preset (+Y up, tangents,
no cameras/lights). Exit 1 on any validation error (nothing is written).
"""
from __future__ import annotations

import argparse
import json
import math
import os
import re
import sys
from pathlib import Path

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


# Surface response by material family (name substring -> roughness,
# metallic). First match wins; anything else is a matte 0.8 dielectric.
_SURFACE = (
    ("asphalt", 0.92, 0.0), ("rubber", 0.9, 0.0), ("bark", 0.95, 0.0), ("leaf", 0.8, 0.0),
    ("wood", 0.85, 0.0), ("plaster", 0.9, 0.0), ("stone", 0.85, 0.0), ("canopy", 0.6, 0.0),
    ("galv", 0.45, 0.8), ("shutter", 0.55, 0.6), ("tin", 0.5, 0.6), ("metal", 0.5, 0.7),
    ("sign", 0.5, 0.0), ("brand", 0.45, 0.0), ("paint", 0.45, 0.0), ("trim", 0.6, 0.0),
)


def surface_for(name: str) -> tuple[float, float]:
    low = name.lower()
    for key, rough, metal in _SURFACE:
        if key in low:
            return rough, metal
    return 0.8, 0.0


def _mat(name: str, rgb: tuple[float, float, float]):
    """A Principled BSDF material: the glTF exporter reads Base Color /
    Roughness / Metallic from the node tree, not the viewport colour, so a
    material with only diffuse_color shipped as flat 0.8 grey (Stage 8 E1,
    item-e-audit V1). diffuse_color is kept for the viewport / previews."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    rough, metal = surface_for(name)
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*rgb, 1.0)
    m.roughness = rough
    m.metallic = metal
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
    """Greybox cab + chassis of the starter rigid truck at real scale: Tata
    LPT 1109 (4200 wb) brochure, the same numbers as trucks.json lp1109 -
    L 7575, W 2270, H 2527 mm, front overhang 1180, cab 1750, track
    1800 (front) / 1690 (rear, duals), wheel r 0.49 m, deck height 1.25 m.
    Origin: ground level at mid-wheelbase (TruckBody's axle frame; TruckVisual
    drops it to the ground). Blender -Y is the truck's front so that it faces
    +Z in Godot (glTF +Y-up conversion maps Blender -Y to glTF +Z).
    Node names are a contract with TruckVisual and test_import_hints: _cab
    takes the paint, _wheel_* and the hull are stripped (physics wheels are
    ray contacts), _deck is replaced by the spec-driven body when one is
    fitted."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    paint = _mat("M_paint_orange", (0.77, 0.38, 0.23))
    metal = _mat("M_metal_dark", (0.12, 0.12, 0.13))
    deck = _mat("M_wood_deck", (0.12, 0.42, 0.27))
    rubber = _mat("M_rubber_black", (0.03, 0.03, 0.03))
    wb, r = 4.2, 0.49
    length, width, height = 7.575, 2.27, 2.527
    front_oh, cab_len, deck_h, body_len = 1.18, 1.75, 1.25, 5.1
    track_f, track_r = 1.80, 1.69
    front_y = -(wb / 2 + front_oh)                    # bumper (Blender -Y = front)
    rear_y = front_y + length
    cab_floor = 0.65
    _cube("truck_lp1109_cab", (width, cab_len, height - cab_floor),
          (0, front_y + cab_len / 2, (height + cab_floor) / 2), paint)
    rail_top = deck_h - 0.14
    _cube("truck_lp1109_chassis", (0.86, length - 0.2, 0.26), (0, (front_y + 0.2 + rear_y) / 2, rail_top - 0.13), metal)
    body_front = rear_y - body_len
    _cube("truck_lp1109_deck", (width, body_len, 0.12), (0, (body_front + rear_y) / 2, deck_h - 0.06), deck)
    for side, sx in (("l", -1.0), ("r", 1.0)):
        _cyl(f"truck_lp1109_wheel_f{side}", r, 0.24, (sx * track_f / 2, -wb / 2, r), rubber)
        _cyl(f"truck_lp1109_wheel_r{side}", r, 0.50, (sx * track_r / 2, wb / 2, r), rubber)
    _cube("truck_lp1109_hull-convcolonly", (width, length, height - 0.3),
          (0, (front_y + rear_y) / 2, (height + 0.3) / 2))   # convex physics hull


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



# --------------------------------------------------------------- Stage 2 kit
# Greybox-plus samples for the open world (stage-0 report section 10 assets:
# Marathwada building kit, road furniture, signage, vegetation, traffic v1).
# Each asset is merged into ONE visual object (one surface per material, so
# <= 2 draw calls) plus an optional collision-only hull. Blender -Y is the
# front of vehicles (faces +Z in Godot), Z is up, 1 unit = 1 m.

def _join(name: str, objs: list):
    """Merge `objs` into one object called `name` (mesh `<name>_mesh`)."""
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    o.data.name = name.split("-")[0] + "_mesh"
    return o


def _cone(name: str, r1: float, r2: float, depth: float, loc, mat=None, segments: int = 12, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth, location=loc, vertices=segments, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.name = name + "_mesh"
    if mat is not None:
        o.data.materials.append(mat)
    return o


def _blob(name: str, radius: float, loc, mat, subdiv: int = 2, squash: float = 0.8):
    bpy.ops.mesh.primitive_ico_sphere_add(radius=radius, location=loc, subdivisions=subdiv)
    o = bpy.context.active_object
    o.name = name
    o.data.name = name + "_mesh"
    o.scale = (1.0, 1.0, squash)
    o.data.materials.append(mat)
    return o


def _tri(name: str, side: float, depth: float, centre, mat):
    """Flat equilateral triangle prism, apex up (+Z), normal along -Y, centred
    on its centroid (Blender Z-up)."""
    import bmesh  # type: ignore
    h = side * 0.8660254
    cx, cy, cz = centre
    pts = [(-side / 2, -h / 3), (side / 2, -h / 3), (0.0, 2 * h / 3)]
    me = bpy.data.meshes.new(name + "_mesh")
    bm = bmesh.new()
    front = [bm.verts.new((cx + x, cy - depth / 2, cz + z)) for x, z in pts]
    back = [bm.verts.new((cx + x, cy + depth / 2, cz + z)) for x, z in pts]
    bm.faces.new(front[::-1])
    bm.faces.new(back)
    for i in range(3):
        j = (i + 1) % 3
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    me.materials.append(mat)
    return o


def _hull(name: str, size, loc):
    return _cube(name + "-convcolonly", size, loc)


def build_house_flat() -> None:
    """Marathwada single-storey house: lime-washed load-bearing walls, flat RCC
    roof with parapet, external stair, Sintex-style water tank, dark openings."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wall = _mat("M_plaster_lime", (0.86, 0.82, 0.70))
    dark = _mat("M_trim_dark", (0.16, 0.14, 0.13))
    parts = [_cube("a", (8.0, 10.0, 3.2), (0, 0, 1.6), wall),
             _cube("b", (8.2, 10.2, 0.2), (0, 0, 3.3), wall)]
    for x in (-4.0, 4.0):
        parts.append(_cube("c", (0.15, 10.2, 0.8), (x, 0, 3.8), wall))
    for y in (-5.0, 5.0):
        parts.append(_cube("d", (8.2, 0.15, 0.8), (0, y, 3.8), wall))
    for k in range(6):  # external stair along the right wall
        parts.append(_cube("e", (1.0, 0.6, 0.5 * (k + 1)), (4.6, 3.0 - k * 0.6, 0.25 * (k + 1)), wall))
    for x in (-2.4, 2.4):
        parts.append(_cube("w", (1.2, 0.1, 1.2), (x, -5.02, 1.7), dark))
    parts.append(_cube("door", (1.1, 0.1, 2.1), (0, -5.02, 1.05), dark))
    parts.append(_cyl("tank", 0.6, 1.2, (-2.5, 2.5, 4.0), dark, rot=(0, 0, 0), segments=12))
    _join("bld_house_flat_body", parts)
    _hull("bld_house_flat_hull", (8.0, 10.0, 3.6), (0, 0, 1.8))


def build_shop_row() -> None:
    """Two-storey shop row on a town main road: three rolling-shutter shops,
    upper residence with balconies, tin awnings."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    wall = _mat("M_plaster_ochre", (0.80, 0.62, 0.36))
    metal = _mat("M_shutter_metal", (0.38, 0.40, 0.42))
    parts = [_cube("a", (12.0, 8.0, 6.4), (0, 0, 3.2), wall), _cube("p", (12.2, 8.2, 0.7), (0, 0, 6.75), wall)]
    for i in range(3):
        x = -4.0 + i * 4.0
        parts.append(_cube("s", (3.2, 0.12, 2.6), (x, -4.02, 1.3), metal))
        parts.append(_cube("aw", (3.6, 1.2, 0.06), (x, -4.6, 3.0), metal))
        parts.append(_cube("bal", (3.0, 0.9, 0.1), (x, -4.45, 3.6), wall))
        parts.append(_cube("win", (1.6, 0.1, 1.3), (x, -4.02, 4.7), metal))
    _join("bld_shop_row_body", parts)
    _hull("bld_shop_row_hull", (12.0, 8.0, 6.8), (0, 0, 3.4))


def build_dhaba() -> None:
    """Highway dhaba: open tin-roofed shed on steel posts, counter and tandoor
    block, charpai cots in front."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    tin = _mat("M_tin_roof", (0.55, 0.57, 0.58))
    wood = _mat("M_wood_charpai", (0.45, 0.30, 0.16))
    parts = [_cube("roof", (14.0, 9.0, 0.08), (0, 0, 3.4), tin)]
    parts[0].rotation_euler = (0.06, 0, 0)
    for x in (-6.8, -2.3, 2.3, 6.8):
        for y in (-4.3, 4.3):
            parts.append(_cyl("post", 0.08, 3.4, (x, y, 1.7), tin, rot=(0, 0, 0), segments=8))
    parts.append(_cube("counter", (6.0, 1.0, 1.0), (0, 3.4, 0.5), wood))
    parts.append(_cube("kitchen", (14.0, 0.2, 3.0), (0, 4.5, 1.5), tin))
    parts.append(_cyl("tandoor", 0.5, 0.9, (4.5, 3.0, 0.45), tin, rot=(0, 0, 0), segments=12))
    for i in range(6):
        x = -6.0 + i * 2.4
        parts.append(_cube("cot", (0.9, 1.9, 0.08), (x, -1.0, 0.45), wood))
        for dx in (-0.4, 0.4):
            for dy in (-0.9, 0.9):
                parts.append(_cube("leg", (0.06, 0.06, 0.45), (x + dx, -1.0 + dy, 0.22), wood))
    _join("bld_dhaba_body", parts)
    _hull("bld_dhaba_hull", (14.0, 1.2, 3.0), (0, 4.4, 1.5))
    # Posts and roof collide too (trucks park alongside the open shed).
    for x in (-6.8, -2.3, 2.3, 6.8):
        _cube(f"bld_dhaba_post{int(x * 10 + 100)}-colonly", (0.16, 0.16, 3.4), (x, -4.3, 1.7))
    _cube("bld_dhaba_roof-colonly", (14.0, 9.0, 0.3), (0, 0, 3.4))


def build_crash_barrier() -> None:
    """W-beam crash barrier, 4 m module (IRC metal beam), galvanised posts."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    galv = _mat("M_metal_galv", (0.70, 0.72, 0.74))
    paint = _mat("M_paint_black", (0.08, 0.08, 0.08))
    parts = [_cube("rail", (0.06, 4.0, 0.31), (0, 0, 0.6), galv), _cube("rail2", (0.04, 4.0, 0.08), (0.03, 0, 0.6), galv)]
    for y in (-1.0, 1.0):
        parts.append(_cube("post", (0.15, 0.1, 0.9), (0.12, y, 0.45), galv))
    parts.append(_cube("reflector", (0.02, 0.1, 0.06), (-0.04, 0, 0.64), paint))
    _join("prop_crash_barrier_body-col", parts)


def build_toll_booth() -> None:
    """Toll plaza lane module: booth, canopy slice, island kerb and boom
    barrier (FASTag lane). One module per lane; the plaza repeats it."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    white = _mat("M_paint_white", (0.92, 0.92, 0.9))
    red = _mat("M_paint_red", (0.75, 0.12, 0.10))
    parts = [_cube("booth", (1.6, 2.4, 2.6), (0, 0, 1.55), white), _cube("island", (1.9, 8.0, 0.25), (0, 0, 0.125), white),
             _cube("canopy", (4.6, 9.0, 0.6), (1.5, 0, 6.2), white), _cube("col", (0.5, 0.5, 6.0), (0, 3.2, 3.0), white),
             _cube("col2", (0.5, 0.5, 6.0), (0, -3.2, 3.0), white), _cube("fascia", (4.62, 9.02, 0.25), (1.5, 0, 5.85), red),
             _cube("boom", (3.2, 0.08, 0.08), (2.4, -3.8, 1.0), red), _cube("roof", (1.7, 2.5, 0.12), (0, 0, 2.9), red)]
    _join("prop_toll_booth_body", parts)
    _hull("prop_toll_booth_hull", (1.9, 8.0, 3.0), (0, 0, 1.5))


def build_fuel_canopy() -> None:
    """Fuel station forecourt: canopy on four columns, two dispensers on
    islands (fictional brand; colours set in Godot)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    white = _mat("M_paint_white", (0.92, 0.92, 0.9))
    brand = _mat("M_brand_primary", (0.10, 0.35, 0.65))
    parts = [_cube("canopy", (14.0, 9.0, 0.8), (0, 0, 5.6), white), _cube("fascia", (14.05, 9.05, 0.4), (0, 0, 5.6), brand)]
    for x in (-4.0, 4.0):
        for y in (-2.5, 2.5):
            parts.append(_cube("col", (0.4, 0.4, 5.2), (x, y, 2.6), white))
        parts.append(_cube("island", (1.2, 4.0, 0.2), (x, 0, 0.1), white))
        parts.append(_cube("disp", (0.8, 0.5, 1.8), (x, 0, 1.1), brand))
    _join("prop_fuel_canopy_body", parts)
    # Collision matches the structure: 7.2 m clear between columns for the
    # forecourt lane and 5.2 m clear under the canopy (> 3.8 m legal height).
    for x in (-4.0, 4.0):
        sx = "l" if x < 0 else "r"
        _hull(f"prop_fuel_canopy_island{sx}", (1.2, 4.0, 2.0), (x, 0, 1.0))
        for y in (-2.5, 2.5):
            sy = "f" if y < 0 else "b"
            _hull(f"prop_fuel_canopy_col{sx}{sy}", (0.4, 0.4, 5.2), (x, y, 2.6))
    _hull("prop_fuel_canopy_slab", (14.0, 9.0, 0.8), (0, 0, 5.6))


def build_sign_board() -> None:
    """IRC direction sign: green retro-reflective board (3.0 x 1.8 m) on two
    galvanised posts. Destination text is added in Godot (Label3D from
    WorldText.csv, decision D-13)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    green = _mat("M_sign_green", (0.05, 0.40, 0.20))
    galv = _mat("M_metal_galv", (0.70, 0.72, 0.74))
    parts = [_cube("board", (3.0, 0.06, 1.8), (0, 0, 3.1), green)]
    for x in (-1.1, 1.1):
        parts.append(_cyl("post", 0.05, 4.0, (x, 0.08, 2.0), galv, rot=(0, 0, 0), segments=8))
    _join("prop_sign_board_body", parts)
    _hull("prop_sign_board_hull", (2.4, 0.2, 2.2), (0, 0.08, 1.1))


def build_sign_warning() -> None:
    """IRC cautionary sign: red-bordered white triangle (900 mm) on a post."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    red = _mat("M_sign_red", (0.80, 0.10, 0.10))
    white = _mat("M_sign_white", (0.95, 0.95, 0.95))
    # Apex-up equilateral triangles facing -Y (traffic): 900 mm outer side
    # (IRC 67, highways), white field inset by the red border.
    outer = _tri("outer", 0.9, 0.03, (0, 0, 2.39), red)
    inner = _tri("inner", 0.62, 0.03, (0, -0.012, 2.39), white)
    post = _cyl("post", 0.04, 2.2, (0, 0.03, 1.1), white, rot=(0, 0, 0), segments=8)
    _join("prop_sign_warning_body", [outer, inner, post])


def build_neem_tree() -> None:
    """Neem tree (Azadirachta indica): short trunk, broad rounded crown."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bark = _mat("M_bark_brown", (0.30, 0.22, 0.15))
    leaf = _mat("M_leaf_neem", (0.22, 0.42, 0.16))
    # Mature roadside neem (KitDims.neem): 12 m tall, ~10 m crown, 0.7 m
    # trunk with ~4 m clear bole (placement scales 0.7-1.3).
    parts = [_cone("trunk", 0.35, 0.25, 6.0, (0, 0, 3.0), bark, segments=10)]
    for dx, dy, dz, r in ((0, 0, 9.0, 4.2), (2.5, 0.9, 7.6, 2.6), (-2.4, -1.0, 7.7, 2.7), (0.6, -2.4, 7.4, 2.5), (-0.8, 2.3, 7.8, 2.6)):
        parts.append(_blob("crown", r, (dx, dy, dz), leaf, subdiv=2, squash=0.72))
    _join("veg_neem_tree_body", parts)
    _cube("veg_neem_tree_trunk-colonly", (0.7, 0.7, 4.0), (0, 0, 2.0))


def build_babul_shrub() -> None:
    """Babul / prosopis scrub typical of Deccan field edges."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bark = _mat("M_bark_dark", (0.22, 0.17, 0.12))
    leaf = _mat("M_leaf_dry", (0.40, 0.45, 0.20))
    parts = [_cone("stem", 0.08, 0.05, 1.2, (0, 0, 0.6), bark, segments=6)]
    for dx, dy, dz, r in ((0, 0, 1.5, 1.2), (0.7, 0.3, 1.2, 0.8), (-0.6, -0.4, 1.3, 0.9)):
        parts.append(_blob("bush", r, (dx, dy, dz), leaf, subdiv=1, squash=0.55))
    _join("veg_babul_shrub_body", parts)


def _wheels(parts: list, mat, positions, r: float, w: float) -> None:
    for (x, y) in positions:
        parts.append(_cyl("wheel", r, w, (x, y, r), mat, segments=12))


def build_traffic_car() -> None:
    """Compact hatchback (fictional), ~3.8 x 1.7 x 1.5 m. Body paint is
    near-white so Godot can tint each instance."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_trim_dark", (0.06, 0.07, 0.08))
    # KitDims.car: Maruti Swift class 3845 x 1735 x 1530 mm.
    parts = [_cube("lower", (1.735, 3.845, 0.75), (0, 0, 0.62), body), _cube("cabin", (1.55, 2.2, 0.54), (0, 0.25, 1.26), body),
             _cube("glass", (1.57, 2.0, 0.38), (0, 0.25, 1.27), dark), _cube("bumper", (1.735, 0.12, 0.25), (0, -1.86, 0.4), dark)]
    _wheels(parts, dark, [(-0.75, -1.2), (0.75, -1.2), (-0.75, 1.25), (0.75, 1.25)], 0.3, 0.2)
    _join("traffic_car_hatch_body", parts)


def build_traffic_auto() -> None:
    """Auto-rickshaw (three-wheeler): yellow-green livery set in Godot."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_canopy_black", (0.05, 0.05, 0.05))
    # KitDims.auto: Bajaj RE class 2635 x 1300 x 1700 mm.
    parts = [_cube("tub", (1.3, 2.1, 0.6), (0, 0.35, 0.55), body), _cube("nose", (0.6, 0.6, 0.9), (0, -0.9, 0.7), body),
             _cube("canopy", (1.3, 2.42, 0.08), (0, 0.19, 1.66), dark), _cube("frame", (1.28, 0.05, 0.9), (0, -0.85, 1.2), dark)]
    _wheels(parts, dark, [(0, -1.0), (-0.6, 0.9), (0.6, 0.9)], 0.22, 0.12)
    _join("traffic_auto_rickshaw_body", parts)


def build_traffic_two_wheeler() -> None:
    """Commuter motorcycle with rider (the most common vehicle in town)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_trim_dark", (0.06, 0.06, 0.06))
    # KitDims.two_wheeler: Hero Splendor+ class 2000 x 720 mm (handlebar),
    # 1.236 m wheelbase; seated rider to ~1.75 m.
    parts = [_cube("frame", (0.3, 1.3, 0.35), (0, 0, 0.6), body), _cube("tank", (0.32, 0.5, 0.2), (0, -0.2, 0.85), body),
             _cube("bar", (0.72, 0.05, 0.05), (0, -0.5, 1.02), dark), _cube("carrier", (0.25, 0.4, 0.05), (0, 0.8, 0.8), dark),
             _cube("rider", (0.42, 0.35, 0.6), (0, 0.15, 1.15), dark), _blob("helmet", 0.14, (0, 0.05, 1.61), dark, subdiv=1, squash=1.0)]
    _wheels(parts, dark, [(0, -0.62), (0, 0.62)], 0.3, 0.1)
    _join("traffic_two_wheeler_body", parts)


def build_traffic_bicycle() -> None:
    """28-inch roadster bicycle with rider (KitDims.bicycle: ~1.78 m long,
    0.6 m handlebar, ~1.7 m with the seated rider)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_trim_dark", (0.06, 0.06, 0.06))
    parts = [_cube("frame", (0.06, 1.0, 0.06), (0, 0, 0.62), body), _cube("seatpost", (0.05, 0.05, 0.4), (0, 0.25, 0.8), body),
             _cube("fork", (0.05, 0.05, 0.55), (0, -0.52, 0.7), body), _cube("bar", (0.6, 0.04, 0.04), (0, -0.48, 1.02), dark),
             _cube("rider", (0.4, 0.3, 0.6), (0, 0.15, 1.25), dark), _blob("head", 0.12, (0, 0.05, 1.58), dark, subdiv=1, squash=1.0)]
    _wheels(parts, dark, [(0, -0.54), (0, 0.54)], 0.35, 0.05)
    _join("traffic_bicycle_body", parts)


def build_traffic_bus() -> None:
    """State transport bus (red livery set in Godot), 11 x 2.5 x 3.1 m."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_trim_dark", (0.06, 0.07, 0.08))
    # KitDims.bus: 11 m state transport bus at the 2.6 m legal width.
    parts = [_cube("box", (2.58, 11.0, 2.5), (0, 0, 1.75), body), _cube("glass", (2.6, 9.8, 0.8), (0, 0.4, 2.3), dark),
             _cube("wind", (2.3, 0.05, 1.0), (0, -5.51, 2.2), dark), _cube("rack", (2.2, 7.0, 0.15), (0, 0.5, 3.1), dark)]
    _wheels(parts, dark, [(-1.05, -3.6), (1.05, -3.6), (-1.05, 3.0), (1.05, 3.0)], 0.5, 0.35)
    _join("traffic_bus_state_body", parts)


def build_traffic_tractor() -> None:
    """Farm tractor with a cane trolley (Oct-Mar crushing season)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_trim_dark", (0.07, 0.07, 0.06))
    parts = [_cube("bonnet", (0.9, 1.6, 0.8), (0, -1.6, 1.1), body), _cube("seat", (1.2, 0.8, 0.5), (0, -0.4, 1.4), dark),
             _cube("trolley", (2.2, 4.6, 1.4), (0, 3.45, 1.5), body), _cube("cane", (2.3, 4.7, 0.9), (0, 3.45, 2.6), dark),
             _cube("hitch", (0.15, 1.4, 0.15), (0, 0.6, 0.7), dark)]
    # KitDims.tractor: 3.5 m tractor + drawbar + 4.7 m trolley = 8.2 m.
    _wheels(parts, dark, [(-0.6, -1.9), (0.6, -1.9)], 0.4, 0.2)
    _wheels(parts, dark, [(-0.85, -0.4), (0.85, -0.4)], 0.75, 0.4)
    _wheels(parts, dark, [(-1.0, 3.45), (1.0, 3.45)], 0.5, 0.3)
    _join("traffic_tractor_trolley_body", parts)


def build_traffic_truck() -> None:
    """10-wheeler goods truck with the painted 'Horn OK Please' tailboard
    (decals later), 9.5 x 2.5 x 3.4 m."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    body = _mat("M_paint_body", (0.9, 0.9, 0.9))
    dark = _mat("M_trim_dark", (0.07, 0.07, 0.07))
    # KitDims.truck: 9.45 m 10-wheeler, 2.5 m body (+ tarpaulin).
    parts = [_cube("cab", (2.4, 2.0, 2.2), (0, -3.72, 1.8), body), _cube("deck", (2.5, 6.9, 1.6), (0, 1.27, 1.9), body),
             _cube("chassis", (1.0, 9.2, 0.3), (0, 0.1, 0.75), dark), _cube("wind", (2.2, 0.05, 0.9), (0, -4.73, 2.3), dark),
             _cube("tarp", (2.5, 6.9, 0.6), (0, 1.27, 3.0), dark)]
    _wheels(parts, dark, [(-1.0, -3.3), (1.0, -3.3), (-1.0, 1.6), (1.0, 1.6), (-1.0, 2.9), (1.0, 2.9)], 0.5, 0.45)
    _join("traffic_truck_tenwheel_body", parts)


STAGE2_SAMPLES = {
    "bld_house_flat": (build_house_flat, 8000, 2), "bld_shop_row": (build_shop_row, 8000, 2), "bld_dhaba": (build_dhaba, 8000, 2),
    "prop_crash_barrier": (build_crash_barrier, 5000, 2), "prop_toll_booth": (build_toll_booth, 5000, 2),
    "prop_fuel_canopy": (build_fuel_canopy, 5000, 2), "prop_sign_board": (build_sign_board, 5000, 2),
    "prop_sign_warning": (build_sign_warning, 5000, 2), "veg_neem_tree": (build_neem_tree, 15000, 2),
    "veg_babul_shrub": (build_babul_shrub, 15000, 2), "traffic_car_hatch": (build_traffic_car, 25000, 2),
    "traffic_auto_rickshaw": (build_traffic_auto, 25000, 2), "traffic_two_wheeler": (build_traffic_two_wheeler, 25000, 2),
    "traffic_bus_state": (build_traffic_bus, 25000, 2), "traffic_bicycle": (build_traffic_bicycle, 25000, 2), "traffic_tractor_trolley": (build_traffic_tractor, 25000, 2),
    "traffic_truck_tenwheel": (build_traffic_truck, 25000, 2),
}


# Stage 6 G: Tier-A yard buildings (yard_buildings.py; one palette material).
def _yard_builder(name: str):
    def build() -> None:
        import yard_buildings  # type: ignore  # tools/blender is on sys.path (script dir)
        yard_buildings.BUILDERS[name]()
    return build


STAGE6_YARDS = {name: (_yard_builder(name), 8000, 2)
                for name in ("bld_yard_workshop", "bld_yard_dealer", "bld_yard_depot", "bld_yard_dock")}

SAMPLES = {"milestone": (build_milestone, 5000, 2), "truck_greybox": (build_truck_greybox, 150000, 4),
           "road_straight": (build_road_straight, 1000, 2)}
SAMPLES.update(STAGE2_SAMPLES)
SAMPLES.update(STAGE6_YARDS)

# Stage 8 D: story landmarks and unique roadside buildings (story_buildings.py).
LANDMARK_BUDGET = (30000, 2)     # landmark (validate_asset)
KIT_BUDGET = (8000, 2)           # building_kit


TRUCK_BUDGET = (150000, 4)       # truck_exterior (asset-repository-plan §5.2)
INTERIOR_BUDGET = (120000, 4)    # truck_interior
BODY_BUDGET = (40000, 4)         # body (one file holds the front, mid and rear modules)
# Trucks and bodies share the 2K sheets in game/Assets/Trucks/_shared (one
# copy in the repository): the GLBs carry the materials by name but no
# images, and TruckMaterials binds the sheets at run time. Godot generates
# the tangents on import (ensure_tangents), so they are not stored either.
TRUCK_PRESET = dict(PRESET, export_image_format="NONE", export_tangents=False)


def render_preview(png: str, view: str, info: dict) -> None:
    """Cycles CPU still of the scene for review (no display needed). `view`:
    'three_quarter' (front-left, outside) or 'cab' (from the driver's eye)."""
    from mathutils import Vector  # type: ignore
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = int(os.environ.get("PREVIEW_SAMPLES", "24"))
    res = os.environ.get("PREVIEW_RES", "960x600").split("x")
    scn.render.resolution_x, scn.render.resolution_y = int(res[0]), int(res[1])
    scn.render.filepath = png
    world = bpy.data.worlds.new("preview_world")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.8, 0.9, 1.0)
    world.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    scn.world = world
    sun = bpy.data.objects.new("preview_sun", bpy.data.lights.new("preview_sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    scn.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = "preview_ground-noimp"
    gm = bpy.data.materials.new("M_preview_ground")
    gm.diffuse_color = (0.35, 0.33, 0.3, 1.0)
    ground.data.materials.append(gm)
    for o in bpy.data.objects:
        if o.name.endswith("-convcolonly"):
            o.hide_render = True
    cam = bpy.data.objects.new("preview_cam", bpy.data.cameras.new("preview_cam"))
    scn.collection.objects.link(cam)
    scn.camera = cam
    if view == "cab":
        ex, ey, ez = info["eye"]
        cam.location = Vector((ex, ey, ez))
        target = Vector((ex * 0.6, ey - 10.0, ez - 1.6))
        cam.data.lens = 18
    else:
        length = info["rear_y"] - info["front_y"]
        cam.location = Vector((5.5 + length * 0.35, info["front_y"] - 6.0 - length * 0.3, 2.8))
        target = Vector((0.0, (info["front_y"] + info["rear_y"]) / 2 - length * 0.12, 1.3))
        cam.data.lens = 35
    if os.environ.get("PREVIEW_CAM"):
        # "x,y,z,tx,ty,tz,lens": a review close-up (Blender frame, metres).
        cx, cy, cz, tx, ty, tz, lens = (float(v) for v in os.environ["PREVIEW_CAM"].split(","))
        cam.location, target, cam.data.lens = Vector((cx, cy, cz)), Vector((tx, ty, tz)), lens
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = (target - cam.location).to_track_quat("-Z", "Y")
    bpy.ops.render.render(write_still=True)


def export_truck(truck_id: str, out: str, preview: str = "", view: str = "three_quarter") -> int:
    import truck_models  # type: ignore  # tools/blender is on sys.path (script dir)
    info = truck_models.build_truck(truck_id)
    errors, report = validate(*TRUCK_BUDGET)
    print(json.dumps({"truck": truck_id, "tris": report["total_tris_visual"], "materials": report["materials"]}))
    if errors:
        for e in errors:
            print("ERROR", e)
        return 1
    apply_transforms()
    if out:
        bpy.ops.export_scene.gltf(filepath=out, **TRUCK_PRESET)
        print(f"EXPORTED {out}")
    if preview:
        if view == "cab":
            truck_models.build_interior(truck_id, reset=False)
        render_preview(preview, view, info)
        print(f"PREVIEW {preview}")
    if out:
        # The cab interior: its own file, loaded only for the player's truck.
        truck_models.build_interior(truck_id, reset=True)
        errors, report = validate(*INTERIOR_BUDGET)
        print(json.dumps({"truck_interior": truck_id, "tris": report["total_tris_visual"], "materials": report["materials"]}))
        if errors:
            for e in errors:
                print("ERROR", e)
            return 1
        apply_transforms()
        out_i = out[:-4] + "_interior.glb"
        bpy.ops.export_scene.gltf(filepath=out_i, **TRUCK_PRESET)
        print(f"EXPORTED {out_i}")
    return 0


def export_body(body_id: str, out: str) -> int:
    import truck_bodies  # type: ignore
    info = truck_bodies.build_body(body_id)
    errors, report = validate(*BODY_BUDGET)
    print(json.dumps({"body": body_id, "tris": report["total_tris_visual"], "mid_tris": info["mid_tris"],
                      "materials": report["materials"]}))
    if errors:
        for e in errors:
            print("ERROR", e)
        return 1
    apply_transforms()
    bpy.ops.export_scene.gltf(filepath=out, **TRUCK_PRESET)
    print(f"EXPORTED {out}")
    # Module lengths for TruckVisual's assembly (one file for all bodies).
    mj = Path(out).parent.parent / "body_modules.json"
    mods = json.loads(mj.read_text()) if mj.exists() else {}
    mods[body_id] = {"front_l": info["front_l"], "mid_l": info["mid_l"], "rear_l": info["rear_l"], "h": info["h"]}
    mj.write_text(json.dumps(dict(sorted(mods.items())), indent=1) + "\n")
    return 0


def main() -> int:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    ap = argparse.ArgumentParser()
    ap.add_argument("--sample", choices=sorted(SAMPLES))
    ap.add_argument("--truck", help="catalog id, or 'all' (writes game/Assets/Trucks/truck_<id>/truck_<id>.glb)")
    ap.add_argument("--buildings", help="story landmark / roadside building name, or 'all' (story_buildings.py)")
    ap.add_argument("--body", help="body id or 'all' (writes game/Assets/Bodies/body_<id>/body_<id>.glb)")
    ap.add_argument("--preview", default="", help="with --truck ID or --sample: also render a Cycles still to this PNG")
    ap.add_argument("--view", default="three_quarter", choices=["three_quarter", "cab"])
    ap.add_argument("paths", nargs="*")
    ap.add_argument("--budget-tris", type=int, default=5000)
    ap.add_argument("--max-materials", type=int, default=2)
    a = ap.parse_args(argv)
    if a.truck:
        import truck_models  # type: ignore
        ids = truck_models.truck_ids() if a.truck == "all" else [a.truck]
        rc = 0
        for tid in ids:
            out = a.paths[0] if a.paths else str(truck_models.ROOT / "game" / "Assets" / "Trucks" / f"truck_{tid}" / f"truck_{tid}.glb")
            if a.paths == ["-"]:
                out = ""
            Path(out).parent.mkdir(parents=True, exist_ok=True) if out else None
            rc |= export_truck(tid, out, a.preview if len(ids) == 1 else "", a.view)
        return rc
    if a.buildings:
        import story_buildings  # type: ignore
        names = sorted(story_buildings.BUILDERS) if a.buildings == "all" else [a.buildings]
        rc = 0
        for name in names:
            story_buildings.BUILDERS[name]()
            budget = LANDMARK_BUDGET if name.startswith("lmk_") else KIT_BUDGET
            errors, report = validate(*budget)
            print(json.dumps({"building": name, "tris": report["total_tris_visual"], "materials": report["materials"]}))
            if errors:
                for e in errors:
                    print("ERROR", e)
                rc = 1
                continue
            apply_transforms()
            out = Path(__file__).resolve().parents[2] / "game" / "Assets" / story_buildings.out_dir(name) / f"{name}.glb"
            out.parent.mkdir(parents=True, exist_ok=True)
            bpy.ops.export_scene.gltf(filepath=str(out), **PRESET)
            print(f"EXPORTED {out}")
            if a.preview and len(names) == 1:
                w = 40.0
                render_preview(a.preview, "three_quarter", {"front_y": -w / 2, "rear_y": w / 2})
        return rc
    if a.body:
        import truck_bodies  # type: ignore
        ids = truck_bodies.body_ids() if a.body == "all" else [a.body]
        rc = 0
        for bid in ids:
            out = str(truck_bodies.ROOT / "game" / "Assets" / "Bodies" / f"body_{bid}" / f"body_{bid}.glb")
            Path(out).parent.mkdir(parents=True, exist_ok=True)
            rc |= export_body(bid, out)
        return rc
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
    if a.sample and a.preview:
        render_preview(a.preview, "three_quarter", {"front_y": -12.0, "rear_y": 12.0})
        print(f"PREVIEW {a.preview}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
