"""Palette-textured modelling kit (Stage 6): boxes, spans, cylinders, beams
and arches, one object per part, joined per group, UV'd to cells of a small
palette texture. It built the Stage 6 trucks; the yard buildings
(yard_buildings.py) and the Stage 8 story and roadside buildings
(story_buildings.py) still use it. The Stage 8 trucks use truck_parts.Kit
(bmesh, 2K sheets) instead.
"""
from __future__ import annotations

import json  # noqa: F401
import math
from pathlib import Path

import bpy  # type: ignore
import bmesh  # type: ignore  # noqa: F401

ROOT = Path(__file__).resolve().parents[2]
TRUCKS_JSON = ROOT / "game" / "Data" / "Vehicles" / "trucks.json"

# Steering wheel placement: the same rule as TruckVisual._interior().
WHEEL_FROM_SEAT_M = 0.42
WHEEL_MIN_BEHIND_FRONT_M = 0.26

# ------------------------------------------------------------------ palette
# name: (sRGB colour, roughness, metallic). Cell index = position in this list.
PALETTE: list[tuple[str, tuple[float, float, float], float, float]] = [
    ("trim_black", (0.05, 0.05, 0.055), 0.6, 0.0),
    ("plastic_grey", (0.24, 0.24, 0.25), 0.7, 0.0),
    ("chrome", (0.86, 0.87, 0.88), 0.15, 1.0),
    ("steel", (0.55, 0.56, 0.58), 0.45, 0.8),
    ("chassis", (0.07, 0.07, 0.075), 0.55, 0.3),
    ("rubber", (0.025, 0.025, 0.025), 0.92, 0.0),
    ("rim", (0.62, 0.63, 0.65), 0.35, 0.7),
    ("lamp_clear", (0.92, 0.94, 0.97), 0.08, 0.0),
    ("lamp_amber", (1.0, 0.55, 0.05), 0.2, 0.0),
    ("lamp_red", (0.78, 0.05, 0.04), 0.2, 0.0),
    ("plate_yellow", (0.96, 0.80, 0.10), 0.45, 0.0),
    ("fabric", (0.17, 0.16, 0.15), 0.95, 0.0),
    ("dash", (0.11, 0.11, 0.115), 0.7, 0.0),
    ("liner_beige", (0.58, 0.52, 0.43), 0.85, 0.0),
    ("gauge_face", (0.02, 0.02, 0.025), 0.3, 0.0),
    ("screen", (0.10, 0.30, 0.45), 0.1, 0.0),
    ("wood_deck", (0.36, 0.25, 0.15), 0.9, 0.0),
    ("tape_white", (0.92, 0.92, 0.9), 0.3, 0.0),
    ("tape_red", (0.80, 0.06, 0.05), 0.3, 0.0),
    ("seat_vinyl", (0.33, 0.12, 0.10), 0.6, 0.0),
    ("tank_alu", (0.76, 0.77, 0.78), 0.35, 0.9),
    ("exhaust", (0.12, 0.11, 0.10), 0.6, 0.5),
    ("grille", (0.08, 0.08, 0.085), 0.5, 0.2),
    ("mirror", (0.62, 0.66, 0.70), 0.05, 1.0),
    ("fringe_red", (0.75, 0.10, 0.12), 0.9, 0.0),
    ("fringe_gold", (0.90, 0.65, 0.12), 0.7, 0.3),
    ("tread_plate", (0.50, 0.51, 0.52), 0.5, 0.85),
    ("hose_red", (0.75, 0.12, 0.08), 0.6, 0.0),
    ("hose_blue", (0.10, 0.25, 0.65), 0.6, 0.0),
]
CELL = {name: i for i, (name, _c, _r, _m) in enumerate(PALETTE)}
GRID = 8          # cells per side
CELL_PX = 8       # texels per cell side
TEX_PX = GRID * CELL_PX


def _srgb_to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def cell_uv(name: str) -> tuple[float, float]:
    i = CELL[name]
    return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)


def _palette_images():
    """64 x 64 albedo (sRGB) and ORM (linear) images, packed into the .blend."""
    albedo = bpy.data.images.new("T_truck_palette_albedo", TEX_PX, TEX_PX, alpha=False)
    orm = bpy.data.images.new("T_truck_palette_orm", TEX_PX, TEX_PX, alpha=False)
    orm.colorspace_settings.name = "Non-Color"
    a_px = [0.0] * (TEX_PX * TEX_PX * 4)
    o_px = [0.0] * (TEX_PX * TEX_PX * 4)
    for y in range(TEX_PX):
        for x in range(TEX_PX):
            i = (y // CELL_PX) * GRID + (x // CELL_PX)
            k = (y * TEX_PX + x) * 4
            if i < len(PALETTE):
                _n, rgb, rough, metal = PALETTE[i]
            else:
                rgb, rough, metal = (1.0, 0.0, 1.0), 1.0, 0.0      # unused cells: loud magenta
            # Blender stores float pixels linear; the sRGB image converts on save.
            a_px[k:k + 4] = [_srgb_to_linear(rgb[0]), _srgb_to_linear(rgb[1]), _srgb_to_linear(rgb[2]), 1.0]
            o_px[k:k + 4] = [1.0, rough, metal, 1.0]
    albedo.pixels.foreach_set(a_px)
    orm.pixels.foreach_set(o_px)
    albedo.pack()
    orm.pack()
    return albedo, orm


def _materials() -> dict:
    paint = bpy.data.materials.new("M_paint_cab")
    paint.use_nodes = True
    bsdf = paint.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.55, 0.15, 0.06, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.35
    paint.diffuse_color = (0.55, 0.15, 0.06, 1.0)

    pal = bpy.data.materials.new("M_truck_palette")
    pal.use_nodes = True
    nt = pal.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    albedo, orm = _palette_images()
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = albedo
    ta.interpolation = "Closest"
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = orm
    to.interpolation = "Closest"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(to.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])

    glass = bpy.data.materials.new("M_glass_tint")
    glass.use_nodes = True
    bsdf = glass.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.10, 0.14, 0.16, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.05
    bsdf.inputs["Alpha"].default_value = 0.3
    glass.diffuse_color = (0.10, 0.14, 0.16, 0.3)
    try:
        glass.surface_render_method = "BLENDED"
    except (AttributeError, TypeError):
        pass
    return {"paint": paint, "palette": pal, "glass": glass}


# ----------------------------------------------------------------- geometry
class Kit:
    """Collects primitives per output group, each with one material and one
    palette cell, then joins every group into one named object."""

    def __init__(self, mats: dict) -> None:
        self.mats = mats
        self.groups: dict[str, list] = {}
        self.group_mat: dict[str, str] = {}

    def _finish(self, o, group: str, mat: str, cell: str | None, bevel: float, segs: int) -> None:
        o.data.materials.append(self.mats[mat])
        if cell is not None and o.data.uv_layers:
            u, v = cell_uv(cell)
            for d in o.data.uv_layers[0].data:
                d.uv = (u, v)
        if bevel > 0.0:
            # Applied here: join() keeps only the active object's modifiers.
            for s in bpy.context.selected_objects:
                s.select_set(False)
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
            m = o.modifiers.new("bevel", "BEVEL")
            m.width = bevel
            m.segments = segs
            m.limit_method = "ANGLE"
            bpy.ops.object.modifier_apply(modifier=m.name)
        self.groups.setdefault(group, []).append(o)
        self.group_mat[group] = mat

    def box(self, group: str, size, centre, cell: str | None = None, mat: str = "palette",
            rot=(0.0, 0.0, 0.0), bevel: float = 0.0, segs: int = 2):
        sx, sy, sz = (max(abs(v), 0.002) for v in size)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=centre, rotation=rot)
        o = bpy.context.active_object
        o.scale = (sx, sy, sz)
        self._finish(o, group, mat, cell, bevel, segs)
        return o

    def span(self, group: str, x0, x1, y0, y1, z0, z1, cell=None, mat="palette", bevel=0.0, segs=2):
        """Axis-aligned box from corner ranges."""
        return self.box(group, (x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
                        cell, mat, bevel=bevel, segs=segs)

    def cyl(self, group: str, r: float, depth: float, centre, axis: str = "z", cell: str | None = None,
            mat: str = "palette", segs: int = 16, r2: float | None = None):
        rot = {"x": (0.0, math.pi / 2, 0.0), "y": (math.pi / 2, 0.0, 0.0), "z": (0.0, 0.0, 0.0)}[axis]
        if r2 is None:
            bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=centre, rotation=rot, vertices=segs)
        else:
            bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=depth, location=centre, rotation=rot, vertices=segs)
        o = bpy.context.active_object
        self._finish(o, group, mat, cell, 0.0, 0)
        return o

    def beam(self, group: str, a, b, thick: float, cell: str | None = None, mat: str = "palette"):
        """Square-section bar from point a to point b."""
        ax, ay, az = a
        bx, by, bz = b
        dx, dy, dz = bx - ax, by - ay, bz - az
        length = math.sqrt(dx * dx + dy * dy + dz * dz)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=((ax + bx) / 2, (ay + by) / 2, (az + bz) / 2))
        o = bpy.context.active_object
        o.scale = (thick, thick, length)
        # Align local Z with (dx, dy, dz).
        o.rotation_mode = "QUATERNION"
        from mathutils import Vector  # type: ignore
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(Vector((dx, dy, dz)).normalized())
        self._finish(o, group, mat, cell, 0.0, 0)
        return o

    def arch(self, group: str, centre, r_in: float, r_out: float, width: float, a0: float, a1: float,
             cell: str, segs: int = 10):
        """Mudguard: ring segment in the Y-Z plane (angles from +Y towards +Z... measured
        from the truck's rear, so 0..pi is the upper half), extruded across X."""
        cx, cy, cz = centre
        me = bpy.data.meshes.new("arch_tmp")
        bm = bmesh.new()
        rings = []
        for i in range(segs + 1):
            t = a0 + (a1 - a0) * i / segs
            c, s = math.cos(t), math.sin(t)
            ring = []
            for r in (r_in, r_out):
                for x in (-width / 2, width / 2):
                    ring.append(bm.verts.new((cx + x, cy + r * c, cz + r * s)))
            rings.append(ring)     # [in-l, in-r, out-l, out-r]
        for i in range(segs):
            p, q = rings[i], rings[i + 1]
            for f in ((p[2], p[3], q[3], q[2]), (p[1], p[0], q[0], q[1]), (p[0], p[2], q[2], q[0]), (p[3], p[1], q[1], q[3])):
                bm.faces.new(f)
        for ring, flip in ((rings[0], False), (rings[-1], True)):
            f = (ring[0], ring[1], ring[3], ring[2])
            bm.faces.new(tuple(reversed(f)) if flip else f)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        uv = bm.loops.layers.uv.new("UVMap")
        u, v = cell_uv(cell)
        for f in bm.faces:
            for lp in f.loops:
                lp[uv].uv = (u, v)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("arch_tmp", me)
        bpy.context.scene.collection.objects.link(o)
        self._finish(o, group, "palette", None, 0.0, 0)
        return o

    def join(self, group: str, name: str):
        objs = self.groups.get(group, [])
        if not objs:
            return None
        for s in bpy.context.selected_objects:
            s.select_set(False)
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        o = bpy.context.active_object
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        o.name = name
        o.data.name = name.split("-")[0] + "_mesh"
        # One material slot per object (joined primitives each brought a slot).
        keep = self.mats[self.group_mat[group]]
        o.data.materials.clear()
        o.data.materials.append(keep)
        for p in o.data.polygons:
            p.material_index = 0
        return o


# ------------------------------------------------------------------ catalog
