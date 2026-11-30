"""LONG HAUL production truck models (Stage 6 D1), built headless in bpy from
game/Data/Vehicles/trucks.json so the art can never drift from the physics.

One builder covers the whole roster (N1 mini truck to N3D tractors): a cab-over
shell made of real panels with thickness (the cab camera sees walls, not culled
back faces), glass, exterior trim, chassis, an interior with seats, dashboard,
gauges and sleeper bunk, and the wheels for previews. Proportions come from
the catalog dims, the seat point and the axle list; style choices (round or
rectangular lamps, two-piece windscreen, analogue or digital dash, sleeper,
stack exhaust on tractors) come from the catalog year, dash and cab fields.

Materials (asset-repository-plan §5.3, <= 4 per truck):
  M_paint_cab     the cab shell; TruckVisual overrides it with the paint colour
  M_truck_palette everything opaque that is not paint: a 64 x 64 palette
                  texture (8 x 8 texel cells, so mips stay exact down to 8 px)
                  plus a matching ORM texture for roughness and metal
  M_glass_tint    windscreen and windows; TruckVisual swaps in a transparent
                  material at run time

Objects (a contract with TruckVisual and the asset tests):
  truck_<id>_cab        paint shell                 (painted at run time)
  truck_<id>_glass      glazing                     (made transparent)
  truck_<id>_trim       exterior trim + chassis
  truck_<id>_interior   cab interior                (replaces the greybox seat/dash)
  truck_<id>_deck       flat deck (rigids)          (replaced by the fitted body)
  truck_<id>_wheel_set  tyres and rims              (stripped: physics wheels animate)
  truck_<id>_hull-convcolonly   convex hull         (stripped)

Frame: Blender -Y is the truck's front (Godot +Z), +X is the truck's left
(Godot +X), Z up, origin at ground level at mid effective wheelbase (the
TruckSpec.wheelbase_m definition), so TruckVisual can drop it in unchanged.
Right-hand drive: the driver sits at -X.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bpy  # type: ignore
import bmesh  # type: ignore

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
def load_trucks() -> dict[str, dict]:
    data = json.loads(TRUCKS_JSON.read_text())
    return {t["id"]: t for t in data["trucks"]}


def effective_wheelbase(t: dict) -> float:
    """TruckSpec.wheelbase_m: GVW-weighted mean offset of the non-steered axles."""
    num = den = 0.0
    for a in t["axles"]:
        if not a["steer"]:
            w = max(float(a["gvw_kg"]), 1.0)
            num += float(a["offset"]) * w
            den += w
    return num / den if den > 0.0 else 0.0


def truck_ids() -> list[str]:
    return list(load_trucks().keys())


# -------------------------------------------------------------------- build
def build_truck(truck_id: str) -> dict:
    """Builds truck `truck_id` into an empty scene; returns the key layout
    numbers (for the export report and the tests)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    t = load_trucks()[truck_id]
    d = t["dims"]
    k = Kit(_materials())
    P = f"truck_{truck_id}"

    cls = t["class"]
    mini = cls == "N1"
    heavy = cls.startswith("N3")
    tractor = t.get("fifth_wheel") is not None
    sleeper = "sleeper" in t.get("cab", "")
    old = int(t.get("year_intro", 2010)) < 2008
    digital = t.get("dash", "analogue") == "digital"

    L, W, H = float(d["length"]), float(d["width"]), float(d["height"])
    foh, cab_len = float(d["front_overhang"]), float(d["cab_length"])
    deck_h = float(d["deck_height"])
    body_len = float(d.get("body_length", 0.0))
    r = float(t["tyre"]["radius"])
    tyre_w = float(t["tyre"]["width"])
    sx, sy, sz = (float(v) for v in t["seat"])
    wb = effective_wheelbase(t)

    y0 = -(wb / 2 + foh)                    # bumper front
    rear_y = y0 + L
    axle_y = [y0 + foh + float(a["offset"]) for a in t["axles"]]
    y_fa = axle_y[0]

    th = 0.035                              # panel thickness
    cr = 0.06 if mini else 0.09             # front corner radius
    bump_d = 0.06 if mini else 0.18         # bumper depth ahead of the cab face
    y0f = y0 + bump_d                       # cab front face
    y1 = y0 + cab_len                       # cab back
    zf = sy - 0.85                          # cab floor
    zb = max(min(2 * r + 0.06, zf - 0.05), r + 0.1)   # cab shell bottom
    zw = sy - 0.30                          # beltline (side window sill)
    zws = sy - 0.38                         # windscreen base
    zwt = min(H - (0.16 if not sleeper else 0.2), sy + 0.75)   # windscreen top
    rake = (0.22 if mini else 0.10) * (zwt - zws)
    bump_lo = max(0.28, 2 * r * 0.5)
    bump_hi = bump_lo + (0.22 if mini else 0.32)
    eye = (-sx, y0 + sz - 0.05, sy + 0.12)
    wheel_behind = max(sz - WHEEL_FROM_SEAT_M, WHEEL_MIN_BEHIND_FRONT_M)
    wheel_c = (-sx, y0 + wheel_behind, sy - 0.12)

    # ------------------------------------------------------------ cab shell
    C = "cab"
    hw = W / 2
    # Front face below the windscreen, between the rounded corners.
    k.span(C, -hw + cr, hw - cr, y0f, y0f + th, bump_hi - 0.02, zws + 0.01, mat="paint")
    for s in (-1, 1):
        k.cyl(C, cr, zw - (bump_hi - 0.02), (s * (hw - cr), y0f + cr, (zw + bump_hi - 0.02) / 2), "z", mat="paint", segs=16)
        # Side below the beltline: ahead of the wheel down to the shell bottom,
        # over the wheel arch only from the arch top.
        x0, x1 = (s * hw - th, s * hw) if s > 0 else (s * hw, s * hw + th)
        arch_f, arch_b = y_fa - r - 0.08, y_fa + r + 0.08
        k.span(C, x0, x1, y0f + cr, min(arch_f, y1), zb - 0.25 if not mini else zb, zw, mat="paint")
        if arch_f < y1:
            k.span(C, x0, x1, arch_f, min(arch_b, y1), max(2 * r + 0.1, zb), zw, mat="paint")
        if arch_b < y1:
            k.span(C, x0, x1, arch_b, y1, zb, zw, mat="paint")
        # Above the beltline: window opening, B-pillar and rear quarter.
        y_door = min(y0f + cab_len * 0.62, y0f + 1.2)
        k.span(C, x0, x1, y_door - 0.06, y1, zw, zwt - 0.05, mat="paint")
        k.span(C, x0, x1, y0f + rake, y1, zwt - 0.05, H - 0.06, mat="paint")
        # A-pillar (raked) from the windscreen base to its top.
        k.beam(C, (s * (hw - 0.045), y0f + 0.045, zws), (s * (hw - 0.045), y0f + 0.045 + rake, zwt), 0.08, mat="paint")
    # Header above the windscreen, roof, back wall.
    k.span(C, -hw, hw, y0f + rake, y0f + rake + th, zwt - 0.01, H - 0.05, mat="paint")
    k.span(C, -hw, hw, y0f + rake, y1, H - 0.07, H, mat="paint", bevel=0.025)
    k.span(C, -hw, hw, y1 - th, y1, zb, H - 0.05, mat="paint")
    # Floor pan under the cab (closes the shell from below).
    k.span(C, -hw + th, hw - th, y0f + th, y1 - th, zf - 0.06, zf - 0.03, mat="paint")

    # ------------------------------------------------------------- glazing
    G = "glass"
    ws_len = math.hypot(zwt - zws, rake)
    ws_ang = math.atan2(rake, zwt - zws)
    k.box(G, (W - 0.16, 0.012, ws_len), (0, y0f + 0.03 + rake / 2, (zws + zwt) / 2), mat="glass", rot=(-ws_ang, 0, 0))
    for s in (-1, 1):
        y_door = min(y0f + cab_len * 0.62, y0f + 1.2)
        k.span(G, s * (hw - th * 0.6) - 0.006, s * (hw - th * 0.6) + 0.006, y0f + 0.08, y_door - 0.06, zw, zwt - 0.05, mat="glass")

    # ------------------------------------------------------- exterior trim
    T = "trim"
    # Bumper with the yellow commercial number plate let into it.
    k.span(T, -hw, hw, y0 + 0.012, y0f + 0.02, bump_lo, bump_hi, "trim_black", bevel=0.02)
    k.span(T, -0.26, 0.26, y0, y0 + 0.014, bump_lo + 0.06, bump_lo + 0.18, "plate_yellow")
    # Grille with chrome slats and the badge.
    gz0, gz1 = bump_hi + 0.04, zws - 0.06
    gw = W * (0.42 if mini else 0.56)
    k.span(T, -gw / 2, gw / 2, y0f - 0.015, y0f + 0.005, gz0, gz1, "grille")
    n_slats = 3 if mini else 5
    for i in range(n_slats):
        z = gz0 + (gz1 - gz0) * (i + 0.5) / n_slats
        k.span(T, -gw / 2 + 0.02, gw / 2 - 0.02, y0f - 0.03, y0f - 0.012, z - 0.012, z + 0.012, "chrome")
    k.span(T, -0.14, 0.14, y0f - 0.04, y0f - 0.02, gz1 - 0.07, gz1 - 0.01, "chrome")
    # Headlamps (round on the older generation), indicators, fog lamps.
    lamp_z = bump_hi + 0.10
    for s in (-1, 1):
        lx = s * (hw - (0.17 if mini else 0.26))
        if old:
            k.cyl(T, 0.105, 0.03, (lx, y0f - 0.012, lamp_z), "y", "chrome", segs=20)
            k.cyl(T, 0.09, 0.03, (lx, y0f - 0.02, lamp_z), "y", "lamp_clear", segs=20)
        else:
            lw = 0.22 if mini else 0.34
            k.span(T, lx - lw / 2 - 0.015, lx + lw / 2 + 0.015, y0f - 0.02, y0f + 0.002, lamp_z - 0.085, lamp_z + 0.085, "trim_black")
            k.span(T, lx - lw / 2, lx + lw / 2, y0f - 0.03, y0f - 0.01, lamp_z - 0.07, lamp_z + 0.07, "lamp_clear")
        k.span(T, s * (hw - 0.02) - 0.03, s * (hw - 0.02) + 0.03, y0f + cr * 0.4, y0f + cr * 0.4 + 0.12, lamp_z - 0.04, lamp_z + 0.04, "lamp_amber")
        if not mini:
            k.cyl(T, 0.05, 0.04, (s * (hw - 0.30), y0 + 0.021, bump_lo + 0.12), "y", "lamp_clear", segs=12)
    # Outside sun visor over the windscreen (common on Indian trucks), kept behind the bumper line.
    vis = min(0.26, y0f + rake - y0 - 0.02)
    if not mini and vis > 0.05:
        k.box(T, (W - 0.12, vis, 0.025), (0, y0f + rake - vis / 2, zwt + 0.04), "trim_black", rot=(math.radians(-8), 0, 0))
    # Roof marker lamps on the header face.
    if heavy:
        for i in range(5):
            x = -hw * 0.6 + i * hw * 0.3
            k.span(T, x - 0.04, x + 0.04, y0f + rake - 0.025, y0f + rake, H - 0.13, H - 0.08, "lamp_amber")
    # Mirrors on arms from the A-pillars.
    mh = 0.18 if mini else (0.42 if heavy else 0.32)
    for s in (-1, 1):
        base = (s * hw, y0f + 0.10 + rake * 0.3, zw + 0.12)
        tip = (s * (hw + (0.14 if mini else 0.24)), y0f + 0.10 + rake * 0.3, zw + 0.12 + mh * 0.3)
        k.beam(T, base, tip, 0.025, "steel")
        mx = tip[0] + s * 0.03
        k.span(T, mx - 0.03, mx + 0.03, tip[1] - 0.10, tip[1] + 0.10, tip[2] - mh * 0.15, tip[2] + mh * 0.85, "trim_black", bevel=0.01)
        k.span(T, mx - 0.022, mx + 0.022, tip[1] + 0.10, tip[1] + 0.112, tip[2] - mh * 0.12, tip[2] + mh * 0.82, "mirror")
    # Steps ahead of the front wheel (behind it if there is no room).
    sy0, sy1 = y0f + 0.12, y_fa - r - 0.06
    if sy1 - sy0 < 0.25:
        sy0, sy1 = y_fa + r + 0.06, y1 - 0.04
    if not mini and sy1 - sy0 >= 0.2:
        for s in (-1, 1):
            xo = s * (hw - 0.02)
            xi = s * (hw - 0.24)
            levels = [z for z in (zb - 0.28, zb - 0.62) if z > 0.3]
            for z in levels:
                k.span(T, min(xo, xi), max(xo, xi), sy0, sy1, z - 0.02, z + 0.02, "tread_plate")
            if levels:
                for yy in (sy0 + 0.01, sy1 - 0.01):
                    k.span(T, min(xo, xi) if s < 0 else max(xo, xi) - 0.02, (min(xo, xi) + 0.02) if s < 0 else max(xo, xi),
                           yy - 0.01, yy + 0.01, levels[-1] - 0.02, zb, "chassis")
    # Front mudguards (the upper half is hidden by the cab).
    for a_i, a in enumerate(t["axles"]):
        dual = bool(a["dual"])
        tw = tyre_w * (2.0 if dual else 1.0) + (0.04 if dual else 0.0)
        for s in (-1, 1):
            x = s * float(a["track"]) / 2
            if a_i == 0 or a["steer"] and axle_y[a_i] < y1 + r:
                k.arch(T, (x, axle_y[a_i], r), r + 0.05, r + 0.08, tw + 0.06, math.radians(-15), math.radians(195), "trim_black")
    # Rear mudguards over the rear axle group and mud flaps behind it.
    rear_axles = [i for i, a in enumerate(t["axles"]) if not a["steer"]]
    if rear_axles:
        ya, yb = axle_y[rear_axles[0]] - r - 0.06, axle_y[rear_axles[-1]] + r + 0.06
        a_last = t["axles"][rear_axles[-1]]
        dual = bool(a_last["dual"])
        tw = tyre_w * (2.0 if dual else 1.0) + (0.04 if dual else 0.0)
        gz = min(2 * r + 0.08, deck_h - 0.18)
        for s in (-1, 1):
            x = s * float(a_last["track"]) / 2
            k.span(T, x - tw / 2 - 0.04, x + tw / 2 + 0.04, ya, yb, gz, gz + 0.025, "trim_black")
            k.span(T, x - tw / 2 - 0.02, x + tw / 2 + 0.02, yb - 0.01, yb + 0.005, max(0.22, r * 0.45), gz, "rubber")
    # Side underrun guards between the axle groups (N3 rigids).
    if heavy and not tractor and rear_axles:
        ga, gb = y1 + 0.3, axle_y[rear_axles[0]] - r - 0.12
        if gb - ga > 0.5:
            for s in (-1, 1):
                x = s * (hw - 0.06)
                for z in (0.55, 0.85):
                    k.span(T, x - 0.02, x + 0.02, ga, gb, z - 0.05, z + 0.05, "steel")
    # Rear underrun protection (RUPD) with red/white retro-reflective tape, tail lamps.
    rz = 0.5
    k.span(T, -hw + 0.1, hw - 0.1, rear_y - 0.13, rear_y - 0.01, rz - 0.06, rz + 0.06, "chassis")
    n_tape = 8
    for i in range(n_tape):
        x0 = -hw + 0.1 + (W - 0.2) * i / n_tape
        x1 = -hw + 0.1 + (W - 0.2) * (i + 1) / n_tape
        k.span(T, x0, x1, rear_y - 0.012, rear_y, rz - 0.04, rz + 0.04, "tape_red" if i % 2 == 0 else "tape_white")
    for s in (-1, 1):
        k.beam(T, (s * 0.43, rear_y - 0.07, rz), (s * 0.43, rear_y - 0.07, deck_h - 0.27), 0.06, "chassis")
    lamp_bar_z = deck_h - 0.32 if not tractor else 0.95
    k.span(T, -hw + 0.08, hw - 0.08, rear_y - 0.10, rear_y - 0.02, lamp_bar_z - 0.05, lamp_bar_z + 0.05, "chassis")
    for s in (-1, 1):
        x = s * (hw - 0.22)
        k.span(T, x - 0.12, x + 0.12, rear_y - 0.02, rear_y, lamp_bar_z - 0.04, lamp_bar_z + 0.04, "lamp_red")
        k.span(T, x - s * 0.16 - 0.04, x - s * 0.16 + 0.04, rear_y - 0.02, rear_y, lamp_bar_z - 0.04, lamp_bar_z + 0.04, "lamp_amber")
    k.span(T, -0.26, 0.26, rear_y - 0.02, rear_y, lamp_bar_z - 0.20, lamp_bar_z - 0.08, "plate_yellow")

    # -------------------------------------------------------------- chassis
    rail_top = deck_h - 0.14
    rail_h = 0.18 if mini else 0.26
    rail_x = 0.36 if mini else 0.43
    for s in (-1, 1):
        k.span(T, s * rail_x - 0.045, s * rail_x + 0.045, y0f + 0.3, rear_y - 0.13, rail_top - rail_h, rail_top, "chassis")
    yy = y0f + 0.6
    while yy < rear_y - 0.4:
        k.span(T, -rail_x, rail_x, yy - 0.04, yy + 0.04, rail_top - rail_h + 0.04, rail_top - 0.04, "chassis")
        yy += 1.1
    # Space between the cab and the first rear wheel for tanks and boxes.
    gap0 = y1 + 0.12
    gap1 = (axle_y[rear_axles[0]] - r - 0.10) if rear_axles else rear_y - 0.5
    # Fuel tank on the left (+X), battery box on the right, both on brackets.
    tank_len = min(max(float(t.get("fuel_tank_l", 150)) / 1000.0 / 0.30, 0.45), max(gap1 - gap0, 0.3))
    tz0 = max(0.42, rail_top - rail_h - 0.55)
    tank_h = min(0.55, rail_top - rail_h - tz0 + 0.05) if not mini else 0.3
    tx0, tx1 = hw - 0.12 - (0.55 if not mini else 0.35), hw - 0.12
    k.span(T, tx0, tx1, gap0, gap0 + tank_len, tz0, tz0 + tank_h, "tank_alu", bevel=0.06, segs=3)
    for f in (0.2, 0.8):
        yb = gap0 + tank_len * f
        k.span(T, tx0 - 0.01, tx1 + 0.01, yb - 0.02, yb + 0.02, tz0 - 0.01, tz0 + tank_h + 0.01, "chassis")
    k.cyl(T, 0.06, 0.04, ((tx0 + tx1) / 2, gap0 + tank_len * 0.5, tz0 + tank_h + 0.02), "z", "chrome", segs=12)
    if not mini:
        bx0 = -hw + 0.14
        k.span(T, bx0, bx0 + 0.5, gap0, gap0 + min(0.6, gap1 - gap0), tz0 + 0.05, tz0 + 0.42, "trim_black", bevel=0.02)
        # Air tanks between the rails.
        for s in (-1, 1):
            k.cyl(T, 0.11, min(0.9, gap1 - gap0 + 0.4), (s * 0.18, (gap0 + gap1) / 2 + 0.3, rail_top - rail_h - 0.13), "y", "chassis", segs=12)
    # Exhaust: vertical stack behind the cab on tractors, under-floor silencer otherwise.
    if tractor:
        ex = -(hw - 0.28)
        k.cyl(T, 0.075, H - 0.08 - 1.0, (ex, y1 + 0.16, (H - 0.08 + 1.0) / 2), "z", "exhaust", segs=14)
        k.cyl(T, 0.10, 1.0, (ex, y1 + 0.16, H - 0.65), "z", "chrome", segs=14)
    elif not mini:
        k.cyl(T, 0.16, 0.8, (-(rail_x + 0.22), gap0 + 0.5, rail_top - rail_h - 0.1), "y", "exhaust", segs=14)
        k.cyl(T, 0.045, 0.4, (-(rail_x + 0.22), gap0 + 1.05, rail_top - rail_h - 0.1), "y", "exhaust", segs=10)
    # Tractor catwalk (tread plate) and the trailer air and electric lines.
    if tractor:
        fw = t["fifth_wheel"]
        fw_y = (wb / 2 - float(fw["offset"])) * -1.0      # Godot z -> Blender y
        k.span(T, -0.55, 0.55, y1 + 0.32, min(fw_y - 0.7, y1 + 1.1), rail_top, rail_top + 0.03, "tread_plate")
        for i, cell in enumerate(("hose_red", "hose_blue", "trim_black")):
            k.cyl(T, 0.02, max(zb - rail_top, 0.3), (-0.2 + i * 0.2, y1 + 0.08, (zb + rail_top) / 2 + 0.2), "z", cell, segs=8)
    # Rear axle housings and differential, front beam axle.
    for i, ay in enumerate(axle_y):
        a = t["axles"][i]
        k.cyl(T, 0.07, float(a["track"]) - 0.2, (0, ay, r), "x", "chassis", segs=10)
        if a["drive"]:
            k.cyl(T, 0.2, 0.3, (0, ay, r), "x", "chassis", segs=14)
        # Leaf springs under the rails.
        for s in (-1, 1):
            k.span(T, s * rail_x - 0.04, s * rail_x + 0.04, ay - 0.6, ay + 0.6, r + 0.07, min(r + 0.17, rail_top - rail_h), "chassis")

    # ------------------------------------------------------------- interior
    I = "interior"
    ix0, ix1 = -hw + th, hw - th
    k.span(I, ix0, ix1, y0f + th, y1 - th, zf - 0.03, zf, "trim_black")                     # floor mat
    k.span(I, -0.36, 0.36, y0f + 0.40, min(y1 - 0.1, y0f + 0.40 + cab_len * 0.5), zf, zf + (0.22 if mini else 0.36), "dash", bevel=0.03)  # engine tunnel
    # Dashboard: shallow in front of the steering wheel, deeper on the passenger side.
    wheel_front = wheel_c[1] - 0.13
    dd = min(max(wheel_front - 0.02 - (y0f + th), 0.06), 0.45)
    dz0, dz1 = zws - 0.30, zws + 0.02
    k.span(I, ix0, 0.0, y0f + th, y0f + th + dd, dz0, dz1, "dash", bevel=0.02)
    k.span(I, 0.0, ix1, y0f + th, y0f + th + min(0.42, dd + 0.18), dz0, dz1, "dash", bevel=0.02)
    # Instrument binnacle facing the driver.
    bx = -sx
    by1 = y0f + th + dd
    k.span(I, bx - 0.26, bx + 0.26, by1 - 0.12, by1, dz1, dz1 + 0.10, "dash", bevel=0.015)
    if digital:
        k.box(I, (0.42, 0.012, 0.10), (bx, by1 + 0.003, dz1 - 0.02), "screen", rot=(math.radians(-15), 0, 0))
    else:
        for gx in (-0.11, 0.11):
            k.cyl(I, 0.055, 0.012, (bx + gx, by1 + 0.004, dz1 - 0.02), "y", "gauge_face", segs=16)
            k.cyl(I, 0.06, 0.008, (bx + gx, by1 + 0.0, dz1 - 0.02), "y", "chrome", segs=16)
    # Centre stack with the music system (a fixture of Indian truck cabs).
    k.span(I, -0.16, 0.16, y0f + th + dd, y0f + th + dd + 0.10, dz0 - 0.16, dz0 + 0.18, "dash", bevel=0.01)
    k.span(I, -0.10, 0.10, y0f + th + dd + 0.10, y0f + th + dd + 0.11, dz0 + 0.02, dz0 + 0.10, "screen" if digital else "gauge_face")
    # Steering column (the wheel itself is built and animated by TruckVisual).
    col_dir = (0.0, -math.cos(math.radians(30)), -math.sin(math.radians(30)))
    # Ends at the dashboard face: short-nosed cabs have little room.
    col_len = max(min(0.45, (wheel_c[1] - (y0f + th + 0.03)) / -col_dir[1]), 0.08)
    k.beam(I, wheel_c, (wheel_c[0], wheel_c[1] + col_dir[1] * col_len, wheel_c[2] + col_dir[2] * col_len), 0.06, "dash")
    # Pedals.
    for i, px in enumerate((-0.14, 0.0, 0.14)):
        x = -sx + px
        k.box(I, (0.07 if i else 0.06, 0.02, 0.10), (x, y0f + 0.24, zf + 0.14), "steel", rot=(math.radians(-25), 0, 0))
    # Seats: driver bucket seat, two-seat bench for the co-driver and helper.
    seat_y = y0 + sz
    for x, wdt in ((-sx, 0.5), (sx * 0.85, 0.72 if not mini else 0.5)):
        k.span(I, x - wdt / 2, x + wdt / 2, seat_y - 0.18, seat_y + 0.34, sy - 0.51, sy - 0.40, "seat_vinyl", bevel=0.03)
        k.box(I, (wdt, 0.10, 0.62), (x, seat_y + 0.40, sy - 0.10), "seat_vinyl", rot=(math.radians(-10), 0, 0), bevel=0.03)
        k.span(I, x - wdt / 2 + 0.06, x + wdt / 2 - 0.06, seat_y - 0.10, seat_y + 0.26, zf, sy - 0.51, "trim_black")   # pedestal
        if x < 0:
            k.span(I, x - 0.14, x + 0.14, seat_y + 0.44, seat_y + 0.52, sy + 0.24, sy + 0.42, "seat_vinyl", bevel=0.02)
    # Gear lever on the tunnel, inboard of the driver.
    gl = (-sx + 0.36, seat_y - 0.16)
    tun = zf + (0.22 if mini else 0.36)
    k.cyl(I, 0.012, 0.38, (gl[0], gl[1], tun + 0.19), "z", "steel", segs=8)
    k.cyl(I, 0.03, 0.06, (gl[0], gl[1], tun + 0.40), "z", "trim_black", segs=10)
    # Sleeper bunk against the back wall.
    if sleeper:
        bunk_d = min(0.62, y1 - th - (seat_y + 0.50))
        if bunk_d > 0.25:
            k.span(I, ix0, ix1, y1 - th - bunk_d, y1 - th, zf + 0.50, zf + 0.62, "fabric", bevel=0.02)
            k.span(I, ix0 + 0.03, ix1 - 0.03, y1 - th - bunk_d + 0.03, y1 - th - 0.02, zf + 0.62, zf + 0.72, "liner_beige", bevel=0.03)
    # Linings: headliner, back wall, door cards.
    k.span(I, ix0, ix1, y0f + rake + th, y1 - th, H - 0.09, H - 0.07, "liner_beige")
    k.span(I, ix0, ix1, y1 - th - 0.012, y1 - th, zf, H - 0.09, "liner_beige")
    for s in (-1, 1):
        xi = s * (hw - th)
        k.span(I, min(xi, xi - s * 0.02), max(xi, xi - s * 0.02), y0f + 0.15, y1 - th, zf + 0.05, zw - 0.02, "liner_beige")
        k.span(I, min(xi, xi - s * 0.05), max(xi, xi - s * 0.05), y0f + 0.25, y0f + 0.25 + min(0.5, cab_len * 0.3), zw - 0.10, zw - 0.06, "dash")  # arm rest
    # Inside sun visors and the decorative fringe along the windscreen header.
    for x in (-sx, sx):
        k.span(I, x - 0.25, x + 0.25, y0f + rake + 0.04, y0f + rake + 0.26, zwt - 0.06, zwt - 0.04, "dash")
    n = 14
    for i in range(n):
        x0 = -hw + 0.2 + (W - 0.4) * i / n
        k.span(I, x0, x0 + (W - 0.4) / n - 0.01, y0f + rake + 0.035, y0f + rake + 0.045, zwt - 0.13, zwt - 0.02,
               "fringe_red" if i % 2 == 0 else "fringe_gold")

    # ----------------------------------------------------------------- deck
    if not tractor and body_len > 0.0:
        k.span("deck", -hw, hw, rear_y - body_len, rear_y - 0.13, deck_h - 0.12, deck_h, "wood_deck")

    # --------------------------------------------------------------- wheels
    Wh = "wheels"
    for i, a in enumerate(t["axles"]):
        dual = bool(a["dual"])
        tr = float(a["track"]) / 2
        for s in (-1, 1):
            offs = [0.0] if not dual else [tyre_w / 2 + 0.02, -(tyre_w / 2 + 0.02)]
            for o in offs:
                x = s * tr + s * o
                k.cyl(Wh, r, tyre_w, (x, axle_y[i], r), "x", "rubber", segs=24)
                k.cyl(Wh, r * 0.62, tyre_w + 0.01, (x, axle_y[i], r), "x", "rim", segs=16)
            k.cyl(Wh, r * 0.22, 0.04, (s * (tr + (tyre_w + 0.04 if dual else tyre_w / 2)), axle_y[i], r), "x", "chrome", segs=12)

    # ----------------------------------------------------------------- join
    k.join(C, f"{P}_cab")
    k.join(G, f"{P}_glass")
    k.join(T, f"{P}_trim")
    k.join(I, f"{P}_interior")
    k.join("deck", f"{P}_deck")
    k.join(Wh, f"{P}_wheel_set")
    hull = bpy.data.meshes.new(f"{P}_hull_mesh")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= W
        v.co.y = v.co.y * L + (y0 + rear_y) / 2
        v.co.z = v.co.z * (H - 0.3) + (H + 0.3) / 2
    bm.to_mesh(hull)
    bm.free()
    ho = bpy.data.objects.new(f"{P}_hull-convcolonly", hull)
    bpy.context.scene.collection.objects.link(ho)
    return {"id": truck_id, "front_y": y0, "rear_y": rear_y, "eye": eye, "wheel": wheel_c, "wheelbase": wb,
            "zws": zws, "zwt": zwt, "dash_top": dz1 + 0.10}
