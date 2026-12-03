"""LONG HAUL Stage 8 E3 (audit V4): seven low-poly Indian road traffic vehicles,
built headless in bpy on bmesh (600-1,500 visual triangles each).

Replaces the Stage 2 two-box blockouts in game/Assets/Traffic/ while keeping
every downstream contract intact:
  * One merged MeshInstance3D (`<name>_body`, mesh `<name>_body_mesh`), no
    GLB colliders (TrafficSystem binds pooled BoxShape3D bodies to the nearest
    agents), so each class still renders from a single MultiMesh in <= 2 draw
    calls across the whole road.
  * Two materials / two surfaces:
      0  `M_paint_body`      glossy body shell, tinted per MultiMesh instance
                             (`TrafficSystem._tinted_mesh`)
      1  `M_traffic_palette` 64x64 albedo + ORM + emission palette (tyres,
                             rims, glazing, grilles, chrome, tarpaulin,
                             MSRTC cream band, Bajaj yellow cowl, sugarcane,
                             riders, and emissive head / amber / tail lamps)
  * Exact real-world AABB (`KitDims.ASSETS`): Blender -Y is front (Godot +Z),
    +X is left (Godot +X), Z >= 0 up, centred on X = 0 and Y = 0 so the mesh
    lines up with TrafficSystem's kinematic BoxShape3D.
"""
from __future__ import annotations

import math
from pathlib import Path

import bpy  # type: ignore
import bmesh  # type: ignore
from mathutils import Matrix, Vector  # type: ignore

import palette_kit  # type: ignore

ROOT = Path(__file__).resolve().parents[2]

# Exact KitDims.ASSETS envelopes: (width_x, length_y, height_z) in metres.
DIMS: dict[str, tuple[float, float, float]] = {
    "traffic_car_hatch": (1.735, 3.845, 1.530),
    "traffic_auto_rickshaw": (1.300, 2.635, 1.700),
    "traffic_two_wheeler": (0.720, 2.000, 1.750),
    "traffic_bicycle": (0.600, 1.780, 1.700),
    "traffic_bus_state": (2.600, 11.000, 3.200),
    "traffic_truck_tenwheel": (2.500, 9.450, 3.300),
    "traffic_tractor_trolley": (2.300, 8.200, 3.050),
}
TRI_MIN = 600
TRI_MAX = 1500

# (name, sRGB albedo, roughness, metallic, sRGB emission)
PALETTE: list[tuple[str, tuple[float, float, float], float, float, tuple[float, float, float]]] = [
    ("rubber", (0.035, 0.035, 0.038), 0.92, 0.0, (0.0, 0.0, 0.0)),
    ("rim_silver", (0.68, 0.70, 0.73), 0.32, 0.75, (0.0, 0.0, 0.0)),
    ("rim_steel", (0.46, 0.48, 0.50), 0.45, 0.70, (0.0, 0.0, 0.0)),
    ("rim_yellow", (0.90, 0.70, 0.12), 0.42, 0.25, (0.0, 0.0, 0.0)),
    ("trim_black", (0.06, 0.062, 0.068), 0.65, 0.0, (0.0, 0.0, 0.0)),
    ("plastic_grey", (0.20, 0.21, 0.23), 0.72, 0.0, (0.0, 0.0, 0.0)),
    ("chassis", (0.08, 0.08, 0.085), 0.58, 0.35, (0.0, 0.0, 0.0)),
    ("grille", (0.09, 0.095, 0.10), 0.48, 0.25, (0.0, 0.0, 0.0)),
    ("chrome", (0.86, 0.88, 0.90), 0.16, 0.95, (0.0, 0.0, 0.0)),
    ("glass", (0.09, 0.13, 0.17), 0.06, 0.35, (0.0, 0.0, 0.0)),
    ("lamp_head", (0.98, 0.97, 0.90), 0.08, 0.0, (1.00, 0.95, 0.80)),
    ("lamp_amber", (1.00, 0.55, 0.05), 0.18, 0.0, (0.75, 0.34, 0.02)),
    ("lamp_tail", (0.85, 0.06, 0.05), 0.15, 0.0, (1.00, 0.08, 0.05)),
    ("plate_white", (0.93, 0.93, 0.91), 0.45, 0.0, (0.0, 0.0, 0.0)),
    ("plate_yellow", (0.96, 0.78, 0.10), 0.45, 0.0, (0.0, 0.0, 0.0)),
    ("auto_yellow", (0.96, 0.74, 0.06), 0.38, 0.05, (0.0, 0.0, 0.0)),
    ("canopy_black", (0.07, 0.068, 0.062), 0.88, 0.0, (0.0, 0.0, 0.0)),
    ("msrtc_cream", (0.90, 0.85, 0.72), 0.45, 0.05, (0.0, 0.0, 0.0)),
    ("wood_deck", (0.40, 0.27, 0.15), 0.86, 0.0, (0.0, 0.0, 0.0)),
    ("taj_ochre", (0.88, 0.54, 0.10), 0.48, 0.05, (0.0, 0.0, 0.0)),
    ("tarp_blue", (0.12, 0.34, 0.62), 0.78, 0.0, (0.0, 0.0, 0.0)),
    ("trolley_red", (0.54, 0.17, 0.13), 0.68, 0.20, (0.0, 0.0, 0.0)),
    ("cane_green", (0.34, 0.50, 0.20), 0.88, 0.0, (0.0, 0.0, 0.0)),
    ("cane_gold", (0.62, 0.54, 0.26), 0.88, 0.0, (0.0, 0.0, 0.0)),
    ("seat_vinyl", (0.14, 0.12, 0.11), 0.72, 0.0, (0.0, 0.0, 0.0)),
    ("cloth_dark", (0.15, 0.18, 0.24), 0.90, 0.0, (0.0, 0.0, 0.0)),
    ("cloth_tan", (0.62, 0.56, 0.46), 0.88, 0.0, (0.0, 0.0, 0.0)),
    ("skin", (0.46, 0.31, 0.22), 0.78, 0.0, (0.0, 0.0, 0.0)),
    ("helmet", (0.12, 0.13, 0.15), 0.25, 0.15, (0.0, 0.0, 0.0)),
    ("tape_red", (0.82, 0.08, 0.06), 0.32, 0.0, (0.30, 0.02, 0.02)),
    ("sign_board", (0.12, 0.14, 0.12), 0.40, 0.0, (0.18, 0.22, 0.12)),
    ("tank_alu", (0.72, 0.74, 0.76), 0.36, 0.85, (0.0, 0.0, 0.0)),
]
CELL = {row[0]: i for i, row in enumerate(PALETTE)}
GRID, CELL_PX = 8, 8
TEX_PX = GRID * CELL_PX
AXIS_ROT = {"z": (0.0, 0.0, 0.0), "x": (0.0, math.pi / 2, 0.0), "y": (math.pi / 2, 0.0, 0.0)}


def cell_uv(name: str) -> tuple[float, float]:
    i = CELL[name]
    return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)


def _xf(rot=(0.0, 0.0, 0.0), loc=(0.0, 0.0, 0.0)) -> Matrix:
    return (
        Matrix.Translation(Vector(loc))
        @ Matrix.Rotation(rot[2], 4, "Z")
        @ Matrix.Rotation(rot[1], 4, "Y")
        @ Matrix.Rotation(rot[0], 4, "X")
    )


def _materials() -> tuple[bpy.types.Material, bpy.types.Material]:
    paint = bpy.data.materials.new("M_paint_body")
    paint.use_nodes = True
    bsdf = paint.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.90, 0.90, 0.90, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.42
    bsdf.inputs["Metallic"].default_value = 0.12
    paint.diffuse_color = (0.90, 0.90, 0.90, 1.0)

    lin = palette_kit._srgb_to_linear
    albedo = bpy.data.images.new("T_traffic_palette_albedo", TEX_PX, TEX_PX, alpha=False)
    orm = bpy.data.images.new("T_traffic_palette_orm", TEX_PX, TEX_PX, alpha=False)
    orm.colorspace_settings.name = "Non-Color"
    emis = bpy.data.images.new("T_traffic_palette_emission", TEX_PX, TEX_PX, alpha=False)
    a_px = [0.0] * (TEX_PX * TEX_PX * 4)
    o_px = [0.0] * (TEX_PX * TEX_PX * 4)
    e_px = [0.0] * (TEX_PX * TEX_PX * 4)
    for y in range(TEX_PX):
        for x in range(TEX_PX):
            i = (y // CELL_PX) * GRID + (x // CELL_PX)
            k = (y * TEX_PX + x) * 4
            if i < len(PALETTE):
                _n, rgb, rough, metal, em = PALETTE[i]
            else:
                rgb, rough, metal, em = (1.0, 0.0, 1.0), 1.0, 0.0, (0.0, 0.0, 0.0)
            a_px[k : k + 4] = [lin(rgb[0]), lin(rgb[1]), lin(rgb[2]), 1.0]
            o_px[k : k + 4] = [1.0, rough, metal, 1.0]
            e_px[k : k + 4] = [lin(em[0]), lin(em[1]), lin(em[2]), 1.0]
    albedo.pixels.foreach_set(a_px)
    orm.pixels.foreach_set(o_px)
    emis.pixels.foreach_set(e_px)
    albedo.pack()
    orm.pack()
    emis.pack()

    pal = bpy.data.materials.new("M_traffic_palette")
    pal.use_nodes = True
    nt = pal.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = albedo
    ta.interpolation = "Closest"
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = orm
    to.interpolation = "Closest"
    te = nt.nodes.new("ShaderNodeTexImage")
    te.image = emis
    te.interpolation = "Closest"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(to.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nt.links.new(te.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.6
    return paint, pal


class TrafficKit:
    """Single-bmesh builder writing into two material slots:
    slot 0 = M_paint_body (cell=None), slot 1 = M_traffic_palette (named cell)."""

    def __init__(self) -> None:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.paint_mat, self.pal_mat = _materials()
        self.bm = bmesh.new()
        self._tmp = bpy.data.meshes.new("traffic_tmp")

    def _emit(self, bm: bmesh.types.BMesh, cell: str | None, smooth: float | None = None) -> None:
        uvl = bm.loops.layers.uv.verify()
        mi = 0 if cell is None else 1
        uv = (0.5, 0.5) if cell is None else cell_uv(cell)
        for f in bm.faces:
            f.material_index = mi
            f.smooth = smooth is not None
            for lp in f.loops:
                lp[uvl].uv = uv
        if smooth is not None:
            lim = math.radians(smooth)
            for e in bm.edges:
                e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < lim
        bm.normal_update()
        self._tmp.clear_geometry()
        bm.to_mesh(self._tmp)
        bm.free()
        self.bm.from_mesh(self._tmp)

    def box(self, size, centre, cell: str | None = None, rot=(0.0, 0.0, 0.0), bevel: float = 0.0, segs: int = 1,
            smooth: float | None = None) -> None:
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        sx, sy, sz = (max(abs(v), 0.002) for v in size)
        bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
        if bevel > 0.0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(sx, sy, sz) * 0.45),
                            segments=segs, profile=0.5, affect="EDGES", clamp_overlap=True)
            if smooth is None:
                smooth = 38.0
        bmesh.ops.transform(bm, matrix=_xf(rot, centre), verts=bm.verts)
        self._emit(bm, cell, smooth)

    def span(self, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float,
             cell: str | None = None, bevel: float = 0.0, segs: int = 1, smooth: float | None = None) -> None:
        self.box((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
                 cell, bevel=bevel, segs=segs, smooth=smooth)

    def mirror_box(self, x: float, size, y: float, z: float, cell: str | None = None,
                   rot=(0.0, 0.0, 0.0), bevel: float = 0.0) -> None:
        for s in (-1.0, 1.0):
            r = (rot[0], rot[1] * s, rot[2] * s)
            self.box(size, (s * x, y, z), cell, rot=r, bevel=bevel)

    def cyl(self, r: float, depth: float, centre, axis: str = "x", cell: str | None = "rubber",
            segs: int = 12, r2: float | None = None, caps: bool = True, smooth: float | None = 48.0,
            rot=None) -> None:
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=segs, radius1=r,
                              radius2=r if r2 is None else r2, depth=depth)
        bmesh.ops.transform(bm, matrix=_xf(rot or AXIS_ROT[axis], centre), verts=bm.verts)
        self._emit(bm, cell, smooth)

    def beam(self, a, b, thick: float, cell: str | None = "trim_black", depth: float | None = None) -> None:
        va, vb = Vector(a), Vector(b)
        d = vb - va
        if d.length < 1e-5:
            return
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(thick, depth or thick, d.length), verts=bm.verts)
        q = Vector((0.0, 0.0, 1.0)).rotation_difference(d.normalized())
        bmesh.ops.transform(bm, matrix=Matrix.Translation((va + vb) / 2) @ q.to_matrix().to_4x4(), verts=bm.verts)
        self._emit(bm, cell, None)

    def prism(self, poly: list[tuple[float, float]], depth: float, centre=(0.0, 0.0, 0.0), axis: str = "x",
              cell: str | None = None, bevel: float = 0.0, segs: int = 1, smooth: float | None = None) -> None:
        """Extrudes 2D polygon [(a, b), ...] by `depth` along `axis`
        (axis x: polygon in Y-Z; y: in X-Z; z: in X-Y)."""
        bm = bmesh.new()
        h = depth / 2
        lo, hi = [], []
        for a, b in poly:
            if axis == "x":
                lo.append(bm.verts.new((-h, a, b)))
                hi.append(bm.verts.new((h, a, b)))
            elif axis == "y":
                lo.append(bm.verts.new((a, -h, b)))
                hi.append(bm.verts.new((a, h, b)))
            else:
                lo.append(bm.verts.new((a, b, -h)))
                hi.append(bm.verts.new((a, b, h)))
        n = len(poly)
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
        bm.faces.new(list(reversed(lo)))
        bm.faces.new(hi)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0.0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segs, profile=0.5,
                            affect="EDGES", clamp_overlap=True)
            smooth = smooth or 38.0
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(centre)), verts=bm.verts)
        self._emit(bm, cell, smooth)

    def loft_x(self, sections: list[tuple[float, float, float, float]], cell: str | None = None,
               smooth: float | None = 32.0) -> None:
        """Lofts rectangular cross-sections [(y, half_w, z_lo, z_hi), ...]
        along Y so bonnets, cabs and roofs taper cleanly in both plan and side."""
        bm = bmesh.new()
        rings = []
        for y, hw, zlo, zhi in sections:
            rings.append([
                bm.verts.new((-hw, y, zlo)),
                bm.verts.new((hw, y, zlo)),
                bm.verts.new((hw, y, zhi)),
                bm.verts.new((-hw, y, zhi)),
            ])
        for a, b in zip(rings, rings[1:]):
            for i in range(4):
                j = (i + 1) % 4
                bm.faces.new((a[i], a[j], b[j], b[i]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._emit(bm, cell, smooth)

    def wheel(self, x: float, y: float, r: float, w: float, rim_cell: str = "rim_silver",
              segs: int = 10, dual: bool = False) -> None:
        """Low-poly tyre + stepped rim + hub cap, bottom touching z = 0."""
        offsets = (-w * 0.56, w * 0.56) if dual else (0.0,)
        sgn = -1.0 if x < 0 else 1.0
        for dx in offsets:
            cx = x + dx
            self.cyl(r, w, (cx, y, r), "x", "rubber", segs=segs)
            self.cyl(r * 0.62, w * 1.03, (cx, y, r), "x", rim_cell, segs=max(6, segs - 2))
        out_x = x + (offsets[0] if x < 0 else offsets[-1]) + sgn * (w * 0.52)
        self.cyl(r * 0.24, 0.03, (out_x, y, r), "x", "trim_black", segs=6)

    def cycle_wheel(self, y: float, r: float, tyre_w: float, segs: int = 16) -> None:
        """Thin spoked-look wheel for two-wheelers and bicycles (ring + hub + cross spokes)."""
        bm = bmesh.new()
        ri = r - tyre_w * 1.15
        hw = tyre_w * 0.5
        rings = []
        for rad, x in ((r, -hw), (r, hw), (ri, hw * 0.75), (ri, -hw * 0.75)):
            rings.append([bm.verts.new((x, y + math.cos(2 * math.pi * i / segs) * rad,
                                        r + math.sin(2 * math.pi * i / segs) * rad)) for i in range(segs)])
        for k in range(4):
            a, b = rings[k], rings[(k + 1) % 4]
            for i in range(segs):
                j = (i + 1) % segs
                bm.faces.new((a[i], a[j], b[j], b[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self._emit(bm, "rubber", 48.0)
        # Rim band inside the tyre + hub + 4 spoke bars.
        self.cyl(ri * 0.16, tyre_w * 1.4, (0.0, y, r), "x", "rim_silver", segs=8)
        for k in range(4):
            ang = k * math.pi / 4
            dy, dz = math.cos(ang) * ri * 0.96, math.sin(ang) * ri * 0.96
            self.beam((0.0, y - dy, r - dz), (0.0, y + dy, r + dz), 0.014, "rim_silver")

    def finish(self, name: str) -> dict:
        bmesh.ops.triangulate(self.bm, faces=[f for f in self.bm.faces if len(f.verts) > 4])
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(f"{name}_body_mesh")
        self.bm.to_mesh(me)
        self.bm.free()
        bpy.data.meshes.remove(self._tmp)
        me.materials.append(self.paint_mat)
        me.materials.append(self.pal_mat)
        obj = bpy.data.objects.new(f"{name}_body", me)
        bpy.context.scene.collection.objects.link(obj)
        me.calc_loop_triangles()
        tris = len(me.loop_triangles)
        xs = [v.co.x for v in me.vertices]
        ys = [v.co.y for v in me.vertices]
        zs = [v.co.z for v in me.vertices]
        meas = (max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
        ref = DIMS[name]
        for ax, m, r in zip(("w", "l", "h"), meas, ref):
            tol = max(r * 0.045, 0.05)
            if abs(m - r) > tol:
                raise ValueError(f"{name}: {ax}={m:.3f} m outside {r:.3f} ± {tol:.3f} m")
        if min(zs) < -0.02:
            raise ValueError(f"{name}: bottom z={min(zs):.3f} m below ground")
        if not (TRI_MIN <= tris <= TRI_MAX):
            raise ValueError(f"{name}: {tris} tris outside target [{TRI_MIN}, {TRI_MAX}]")
        return {"name": name, "tris": tris, "size": tuple(round(v, 3) for v in meas)}


# --------------------------------------------------------- 1. compact hatchback
def build_traffic_car() -> dict:
    """Maruti Swift class hatchback: 1.735 x 3.845 x 1.530 m."""
    k = TrafficKit()
    # Sculpted lower body + sloped bonnet + tapered greenhouse (paint).
    k.loft_x([
        (-1.90, 0.72, 0.24, 0.62),
        (-1.68, 0.82, 0.21, 0.76),
        (-1.05, 0.855, 0.20, 0.88),
        (0.00, 0.86, 0.20, 0.91),
        (1.15, 0.85, 0.21, 0.93),
        (1.76, 0.80, 0.24, 0.90),
        (1.90, 0.72, 0.28, 0.86),
    ], cell=None, smooth=35.0)
    k.loft_x([
        (-0.92, 0.74, 0.87, 0.92),
        (-0.38, 0.69, 0.89, 1.46),
        (0.55, 0.68, 0.90, 1.49),
        (1.32, 0.65, 0.90, 1.45),
        (1.72, 0.62, 0.88, 0.96),
    ], cell=None, smooth=35.0)
    # Roof spoiler lip + shark-fin aerial reaching h = 1.530 m.
    k.box((1.22, 0.18, 0.05), (0.0, 1.38, 1.47), cell=None, bevel=0.01)
    k.prism([(-0.08, 1.48), (0.09, 1.47), (0.06, 1.530)], 0.04, (0.0, 1.12, 0.0), "x", "trim_black")

    # Glazing: raked windscreen, rear screen, side daylight openings + B-pillars.
    k.box((1.30, 0.70, 0.04), (0.0, -0.64, 1.18), "glass", rot=(0.66, 0.0, 0.0))
    k.box((1.18, 0.56, 0.04), (0.0, 1.52, 1.18), "glass", rot=(-0.72, 0.0, 0.0))
    for s in (-1.0, 1.0):
        k.prism([(-0.78, 0.92), (-0.34, 1.40), (0.14, 1.42), (0.14, 0.92)], 0.03, (s * 0.705, 0.0, 0.0), "x", "glass")
        k.prism([(0.22, 0.92), (0.22, 1.42), (1.16, 1.39), (1.42, 0.93)], 0.03, (s * 0.695, 0.0, 0.0), "x", "glass")
        k.box((0.035, 0.09, 0.48), (s * 0.71, 0.18, 1.16), "trim_black")
        # Wing mirrors (exact w = 1.735 m across tips: ±0.8675).
        k.box((0.06, 0.05, 0.04), (s * 0.76, -0.42, 0.96), "trim_black")
        k.box((0.135, 0.10, 0.085), (s * 0.80, -0.40, 0.99), cell=None, bevel=0.012)
        # Door handles + sill trim.
        k.box((0.025, 0.13, 0.03), (s * 0.86, 0.02, 0.80), "chrome")
        k.box((0.025, 0.13, 0.03), (s * 0.855, 0.76, 0.82), "chrome")
        k.box((0.05, 1.65, 0.06), (s * 0.83, 0.05, 0.22), "trim_black")

    # Bumpers, grille, number plates (exact l = 3.845 m: y in [-1.9225, +1.9225]).
    k.box((1.52, 0.14, 0.22), (0.0, -1.8525, 0.34), "trim_black", bevel=0.02)
    k.box((0.88, 0.06, 0.19), (0.0, -1.89, 0.56), "grille")
    k.box((0.84, 0.04, 0.03), (0.0, -1.905, 0.61), "chrome")
    k.box((0.46, 0.03, 0.10), (0.0, -1.9075, 0.36), "plate_white")
    k.box((1.50, 0.15, 0.24), (0.0, 1.8475, 0.36), "trim_black", bevel=0.02)
    k.box((0.46, 0.03, 0.10), (0.0, 1.9075, 0.52), "plate_white")
    k.box((0.32, 0.03, 0.025), (0.0, 1.38, 1.44), "lamp_tail")  # high-mount brake lamp

    # Emissive headlamps, amber corners & rear tail-lamp clusters.
    k.mirror_box(0.62, (0.26, 0.22, 0.12), -1.76, 0.68, "lamp_head", rot=(0.15, 0.0, -0.22), bevel=0.015)
    k.mirror_box(0.73, (0.08, 0.12, 0.09), -1.70, 0.69, "lamp_amber", bevel=0.01)
    k.mirror_box(0.64, (0.24, 0.18, 0.18), 1.80, 0.78, "lamp_tail", bevel=0.015)
    k.mirror_box(0.60, (0.12, 0.04, 0.07), -1.89, 0.30, "lamp_head")  # fog lamps

    # Dark wheel wells + 4 wheels (segs=14).
    for wy in (-1.22, 1.24):
        k.mirror_box(0.70, (0.28, 0.68, 0.42), wy, 0.36, "trim_black")
        for s in (-1.0, 1.0):
            k.wheel(s * 0.75, wy, 0.305, 0.195, "rim_silver", segs=14)
    return k.finish("traffic_car_hatch")


# ----------------------------------------------------------- 2. auto-rickshaw
def build_traffic_auto() -> dict:
    """Bajaj RE passenger three-wheeler: 1.300 x 2.635 x 1.700 m.
    Lower tub uses M_paint_body (green or black); cowl/frame use auto_yellow."""
    k = TrafficKit()
    # Front mudguard + nose apron + lower rear passenger/engine tub (paint).
    k.box((0.20, 0.46, 0.22), (0.0, -1.0875, 0.34), cell=None, bevel=0.02)
    k.loft_x([
        (-1.02, 0.30, 0.28, 0.78),
        (-0.68, 0.56, 0.22, 0.84),
        (-0.22, 0.62, 0.22, 0.72),
    ], cell=None, smooth=32.0)
    k.loft_x([
        (-0.24, 0.62, 0.22, 0.72),
        (0.55, 0.64, 0.22, 0.82),
        (1.18, 0.63, 0.24, 0.92),
        (1.30, 0.58, 0.28, 0.88),
    ], cell=None, smooth=30.0)
    # Iconic yellow upper cowl, windscreen surround & waist stripe.
    k.loft_x([
        (-0.96, 0.34, 0.78, 0.96),
        (-0.66, 0.56, 0.82, 1.04),
        (-0.52, 0.57, 0.98, 1.56),
    ], cell="auto_yellow", smooth=28.0)
    k.mirror_box(0.635, (0.03, 1.42, 0.10), 0.48, 0.80, "auto_yellow")
    # Windscreen glass + central wiper + side grab pillars.
    k.box((0.98, 0.04, 0.48), (0.0, -0.60, 1.27), "glass", rot=(0.22, 0.0, 0.0))
    k.beam((0.0, -0.63, 1.48), (0.08, -0.69, 1.12), 0.02, "trim_black")
    for s in (-1.0, 1.0):
        k.beam((s * 0.56, -0.54, 0.98), (s * 0.58, -0.46, 1.58), 0.035, "auto_yellow")
        k.beam((s * 0.60, 0.25, 0.80), (s * 0.60, 0.25, 1.60), 0.03, "trim_black")
        k.beam((s * 0.59, 1.14, 0.88), (s * 0.57, 1.10, 1.58), 0.035, "trim_black")
        # Side mirrors reaching ±0.650 m (w = 1.300 m).
        k.beam((s * 0.56, -0.58, 1.16), (s * 0.63, -0.60, 1.22), 0.018, "trim_black")
        k.box((0.04, 0.09, 0.11), (s * 0.63, -0.60, 1.24), "trim_black")

    # Curved black soft-top canvas hood + rear hood flap (h = 1.700 m).
    k.loft_x([
        (-0.56, 0.56, 1.55, 1.64),
        (-0.15, 0.61, 1.58, 1.700),
        (0.65, 0.61, 1.58, 1.695),
        (1.16, 0.58, 1.52, 1.62),
    ], cell="canopy_black", smooth=36.0)
    k.prism([(1.12, 1.56), (1.26, 0.92), (1.20, 0.92), (1.08, 1.54)], 1.14, (0.0, 0.0, 0.0), "x", "canopy_black")
    k.box((0.68, 0.03, 0.26), (0.0, 1.19, 1.28), "glass", rot=(-0.22, 0.0, 0.0))

    # Interior: floorboard, driver saddle + handlebar, passenger bench.
    k.span(-0.56, 0.56, -0.55, 1.05, 0.24, 0.30, "chassis")
    k.box((0.34, 0.32, 0.12), (0.0, -0.30, 0.64), "seat_vinyl", bevel=0.02)
    k.cyl(0.03, 0.34, (0.0, -0.30, 0.45), "z", "trim_black", segs=8)
    k.beam((-0.26, -0.52, 0.92), (0.26, -0.52, 0.92), 0.028, "trim_black")
    k.beam((0.0, -0.66, 0.32), (0.0, -0.52, 0.92), 0.04, "trim_black")
    k.box((1.08, 0.42, 0.16), (0.0, 0.68, 0.58), "seat_vinyl", bevel=0.02)
    k.box((1.08, 0.12, 0.40), (0.0, 0.92, 0.82), "seat_vinyl", bevel=0.02)

    # Bumpers, engine vent grille, yellow commercial plates, emissive lights.
    k.box((0.36, 0.06, 0.10), (0.0, -1.2875, 0.28), "trim_black")
    k.box((1.16, 0.08, 0.10), (0.0, 1.2775, 0.30), "trim_black")
    k.box((0.62, 0.04, 0.24), (0.0, 1.295, 0.56), "grille")
    k.box((0.34, 0.03, 0.09), (0.0, 1.3025, 0.38), "plate_yellow")
    k.box((0.30, 0.03, 0.08), (0.0, -1.03, 0.50), "plate_yellow")
    k.cyl(0.085, 0.06, (0.0, -1.02, 0.66), "y", "lamp_head", segs=12)
    k.mirror_box(0.44, (0.09, 0.06, 0.07), -0.82, 0.72, "lamp_amber", bevel=0.01)
    k.mirror_box(0.46, (0.14, 0.06, 0.09), 1.29, 0.66, "lamp_tail", bevel=0.01)

    # Three wheels: steered front single + two rear wheels with mudflaps.
    k.wheel(0.0, -1.00, 0.21, 0.115, "rim_steel", segs=14)
    for s in (-1.0, 1.0):
        k.wheel(s * 0.55, 0.88, 0.21, 0.12, "rim_steel", segs=14)
        k.box((0.15, 0.02, 0.18), (s * 0.55, 1.12, 0.18), "rubber")
    return k.finish("traffic_auto_rickshaw")


# ----------------------------------------------------- 3. commuter motorcycle
def _rider(k: TrafficKit, hip_y: float, hip_z: float, grip_x: float, grip_y: float, grip_z: float,
           peg_x: float, peg_y: float, peg_z: float, top_z: float, shirt_cell: str | None,
           helmet: bool) -> None:
    """Low-poly seated rider/cyclist peaking at `top_z`."""
    lean = -0.20 if helmet else -0.26
    torso_h = 0.48
    sh_y = hip_y - math.sin(-lean) * torso_h * 0.8
    sh_z = hip_z + 0.28 + torso_h * 0.45
    k.box((0.32, 0.22, torso_h), (0.0, (hip_y + sh_y) / 2, hip_z + 0.28), shirt_cell,
          rot=(lean, 0.0, 0.0), bevel=0.04)
    k.box((0.29, 0.22, 0.14), (0.0, hip_y + 0.03, hip_z + 0.05), "cloth_dark", bevel=0.03)
    for s in (-1.0, 1.0):
        knee = (s * max(peg_x, 0.11), (hip_y + peg_y) / 2 - 0.14, (hip_z + peg_z) / 2 + 0.10)
        k.beam((s * 0.10, hip_y, hip_z + 0.03), knee, 0.11, "cloth_dark")
        k.beam(knee, (s * peg_x, peg_y, peg_z + 0.05), 0.095, "cloth_dark")
        k.box((0.08, 0.17, 0.06), (s * peg_x, peg_y - 0.04, peg_z + 0.02), "trim_black")
        elbow = (s * (grip_x * 0.72), (sh_y + grip_y) / 2 + 0.04, (sh_z + grip_z) / 2 - 0.04)
        k.beam((s * 0.16, sh_y, sh_z), elbow, 0.08, shirt_cell)
        k.beam(elbow, (s * grip_x, grip_y, grip_z), 0.068, "skin" if not helmet else shirt_cell)
    head_y = sh_y - 0.05
    k.cyl(0.055, 0.09, (0.0, head_y, sh_z + 0.08), "z", "skin", segs=8)
    if helmet:
        hr = 0.13
        hz = top_z - hr
        k.box((0.23, 0.26, hr * 2), (0.0, head_y - 0.01, hz), "helmet", bevel=0.07, segs=2, smooth=45.0)
        k.box((0.20, 0.05, 0.09), (0.0, head_y - 0.13, hz + 0.01), "glass", bevel=0.015)
    else:
        hr = 0.105
        hz = top_z - hr
        k.box((0.18, 0.21, hr * 1.7), (0.0, head_y, hz - 0.02), "skin", bevel=0.05, segs=1, smooth=45.0)
        k.box((0.19, 0.22, 0.09), (0.0, head_y + 0.01, top_z - 0.045), "trim_black", bevel=0.03, segs=1)


def build_traffic_two_wheeler() -> dict:
    """Hero Splendor+ class commuter motorcycle + rider: 0.720 x 2.000 x 1.750 m."""
    k = TrafficKit()
    # Two 18-inch alloy/spoked wheels spanning y in [-0.98, +0.96]; fenders reach ±1.000 m.
    k.cycle_wheel(-0.67, 0.305, 0.09, segs=16)
    k.cycle_wheel(0.65, 0.305, 0.10, segs=16)
    # Front mudguard + bikini headlamp cowl + teardrop tank + side/tail cowls (paint).
    k.box((0.13, 0.38, 0.08), (0.0, -0.81, 0.58), cell=None, rot=(0.35, 0.0, 0.0), bevel=0.02)
    k.box((0.22, 0.20, 0.26), (0.0, -0.63, 0.94), cell=None, rot=(0.24, 0.0, 0.0), bevel=0.025)
    k.loft_x([
        (-0.46, 0.11, 0.74, 0.92),
        (-0.26, 0.165, 0.72, 0.97),
        (0.02, 0.12, 0.72, 0.88),
    ], cell=None, smooth=36.0)
    k.box((0.20, 0.36, 0.14), (0.0, 0.22, 0.68), cell=None, bevel=0.02)
    k.box((0.17, 0.34, 0.11), (0.0, 0.74, 0.80), cell=None, bevel=0.02)

    # Frame, telescopic forks, engine, chrome exhaust, stepped seat, saree guard, carrier.
    for s in (-1.0, 1.0):
        k.beam((s * 0.08, -0.67, 0.305), (s * 0.09, -0.52, 0.98), 0.032, "chrome")
        k.beam((s * 0.09, 0.65, 0.305), (s * 0.09, 0.42, 0.74), 0.028, "rim_silver")
        k.beam((s * 0.08, 0.15, 0.42), (s * 0.09, 0.65, 0.305), 0.035, "chassis")
    k.box((0.20, 0.30, 0.26), (0.0, -0.14, 0.46), "rim_steel", bevel=0.02)
    k.cyl(0.045, 0.72, (0.13, 0.42, 0.34), "y", "chrome", segs=10)  # right-side silencer (-X/+X -> +X kerb)
    k.box((0.23, 0.68, 0.12), (0.0, 0.36, 0.83), "seat_vinyl", bevel=0.03)
    k.box((0.22, 0.22, 0.03), (0.0, 0.88, 0.84), "trim_black")
    k.box((0.02, 0.34, 0.24), (0.13, 0.56, 0.56), "trim_black")  # Indian saree guard
    k.box((0.13, 0.18, 0.26), (0.0, 0.91, 0.54), "rubber", rot=(-0.38, 0.0, 0.0))
    k.box((0.18, 0.025, 0.09), (0.0, 0.9875, 0.64), "plate_white")

    # Handlebar (exact w = 0.720 m across bar-ends: ±0.360) + mirrors + emissive lamps.
    k.beam((-0.360, -0.48, 1.04), (0.360, -0.48, 1.04), 0.026, "chrome")
    for s in (-1.0, 1.0):
        k.beam((s * 0.26, -0.48, 1.05), (s * 0.31, -0.50, 1.18), 0.014, "trim_black")
        k.box((0.09, 0.03, 0.06), (s * 0.31, -0.50, 1.19), "trim_black")
        k.box((0.045, 0.045, 0.04), (s * 0.15, -0.64, 0.90), "lamp_amber")
        k.box((0.045, 0.045, 0.04), (s * 0.12, 0.90, 0.76), "lamp_amber")
    k.box((0.15, 0.04, 0.12), (0.0, -0.73, 0.92), "lamp_head", bevel=0.01)
    k.box((0.12, 0.04, 0.07), (0.0, 0.93, 0.79), "lamp_tail", bevel=0.01)

    _rider(k, hip_y=0.22, hip_z=0.88, grip_x=0.30, grip_y=-0.48, grip_z=1.04,
           peg_x=0.15, peg_y=-0.04, peg_z=0.34, top_z=1.750, shirt_cell="cloth_tan", helmet=True)
    return k.finish("traffic_two_wheeler")


# -------------------------------------------------------- 4. roadster bicycle
def build_traffic_bicycle() -> dict:
    """28-inch Indian roadster bicycle + cyclist: 0.600 x 1.780 x 1.700 m.
    Cyclist shirt uses M_paint_body so riders wear varied colours."""
    k = TrafficKit()
    # Two 28-inch wheels (r = 0.355) at y = ±0.535 -> exact l = 1.780 m (-0.890..+0.890).
    k.cycle_wheel(-0.535, 0.355, 0.045, segs=16)
    k.cycle_wheel(0.535, 0.355, 0.045, segs=16)

    # Diamond tubular frame, fork, rear carrier, mudguards, saddle, crank + pedals.
    head_lo, head_hi = (0.0, -0.43, 0.66), (0.0, -0.39, 0.88)
    bb = (0.0, 0.05, 0.34)
    seat_top = (0.0, 0.22, 0.86)
    k.beam(head_lo, head_hi, 0.026, "trim_black")
    k.beam(head_hi, seat_top, 0.022, "trim_black")
    k.beam(head_lo, bb, 0.024, "trim_black")
    k.beam(bb, seat_top, 0.024, "trim_black")
    for s in (-1.0, 1.0):
        k.beam((s * 0.04, -0.535, 0.355), head_lo, 0.02, "trim_black")
        k.beam(bb, (s * 0.045, 0.535, 0.355), 0.018, "trim_black")
        k.beam(seat_top, (s * 0.045, 0.535, 0.355), 0.016, "trim_black")
    # Carrier rack + mudguards + chainwheel + pedals.
    k.box((0.15, 0.38, 0.025), (0.0, 0.54, 0.74), "trim_black")
    k.beam((0.0, 0.70, 0.74), (0.0, 0.535, 0.355), 0.016, "trim_black")
    k.box((0.06, 0.30, 0.03), (0.0, -0.56, 0.72), "trim_black", rot=(0.2, 0.0, 0.0))
    k.box((0.06, 0.34, 0.03), (0.0, 0.66, 0.68), "trim_black", rot=(-0.45, 0.0, 0.0))
    k.cyl(0.09, 0.018, (0.04, 0.05, 0.34), "x", "rim_steel", segs=10)
    for s, dz in ((-1.0, 0.12), (1.0, -0.12)):
        k.beam((s * 0.05, 0.05, 0.34), (s * 0.09, 0.05, 0.34 + dz), 0.016, "rim_steel")
        k.box((0.08, 0.06, 0.02), (s * 0.12, 0.05, 0.34 + dz), "rubber")

    # Saddle, swept handlebar (exact w = 0.600 m: ±0.300), dynamo headlamp & rear red reflector.
    k.box((0.17, 0.24, 0.06), (0.0, 0.24, 0.93), "seat_vinyl", bevel=0.02)
    k.beam(head_hi, (0.0, -0.37, 1.00), 0.022, "chrome")
    k.beam((-0.300, -0.34, 1.01), (0.300, -0.34, 1.01), 0.022, "chrome")
    k.cyl(0.035, 0.05, (0.0, -0.45, 0.78), "y", "lamp_head", segs=8)
    k.box((0.05, 0.025, 0.05), (0.0, 0.875, 0.56), "lamp_tail")

    _rider(k, hip_y=0.22, hip_z=0.95, grip_x=0.25, grip_y=-0.34, grip_z=1.01,
           peg_x=0.12, peg_y=0.05, peg_z=0.26, top_z=1.700, shirt_cell=None, helmet=False)
    return k.finish("traffic_bicycle")


# --------------------------------------------------- 5. state transport bus
def build_traffic_bus() -> dict:
    """MSRTC 'Lal Pari' 11 m state transport bus: 2.600 x 11.000 x 3.200 m.
    M_paint_body takes MSRTC red; M_traffic_palette supplies the cream roof/band."""
    k = TrafficKit()
    # Main red coach shell (paint) + cream waist band + curved cream roof crown.
    k.loft_x([
        (-5.42, 1.20, 0.42, 2.74),
        (-5.18, 1.25, 0.38, 2.82),
        (5.15, 1.25, 0.40, 2.82),
        (5.42, 1.21, 0.44, 2.76),
    ], cell=None, smooth=25.0)
    k.mirror_box(1.255, (0.02, 10.20, 0.16), 0.0, 1.66, "msrtc_cream")
    k.loft_x([
        (-5.30, 1.18, 2.80, 2.94),
        (-4.70, 1.24, 2.82, 3.04),
        (4.70, 1.24, 2.82, 3.04),
        (5.30, 1.18, 2.80, 2.94),
    ], cell="msrtc_cream", smooth=34.0)

    # Rooftop luggage carrier rack reaching exact h = 3.200 m.
    k.span(-1.02, 1.02, -1.80, 4.40, 3.04, 3.09, "trim_black")
    for s in (-1.0, 1.0):
        k.beam((s * 1.02, -1.80, 3.18), (s * 1.02, 4.40, 3.18), 0.04, "rim_steel")
    for ry in (-1.80, 0.20, 2.30, 4.40):
        k.beam((-1.02, ry, 3.18), (1.02, ry, 3.18), 0.04, "rim_steel")

    # Split raked windscreen, illuminated destination board, rear window, 7 side windows/side.
    for s in (-1.0, 1.0):
        k.box((1.04, 0.05, 0.92), (s * 0.56, -5.41, 2.18), "glass", rot=(0.08, 0.0, 0.0))
    k.box((0.06, 0.06, 0.94), (0.0, -5.43, 2.18), "trim_black")
    k.box((1.62, 0.06, 0.24), (0.0, -5.39, 2.78), "sign_board")
    k.box((1.96, 0.05, 0.72), (0.0, 5.41, 2.22), "glass")
    for i in range(7):
        wy = -3.85 + i * 1.28
        for s in (-1.0, 1.0):
            if s > 0 and i == 0:
                # Left (+X) passenger entry doorway (Indian LHT kerb side).
                k.box((0.06, 0.92, 1.96), (1.23, wy, 1.48), "trim_black")
                k.box((0.04, 0.76, 1.06), (1.25, wy, 1.90), "glass")
            else:
                k.box((0.04, 1.04, 0.82), (s * 1.255, wy, 2.16), "glass")
                k.box((0.05, 1.08, 0.05), (s * 1.26, wy, 1.74), "rim_silver")

    # Heavy bumpers (exact l = 11.000 m: ±5.500), slatted grille, West-Coast mirrors (±1.300 m).
    k.box((2.48, 0.16, 0.30), (0.0, -5.420, 0.52), "trim_black", bevel=0.02)
    k.box((2.48, 0.16, 0.30), (0.0, 5.420, 0.54), "trim_black", bevel=0.02)
    k.box((1.56, 0.05, 0.48), (0.0, -5.44, 1.08), "grille")
    for gz in (0.94, 1.08, 1.22):
        k.box((1.50, 0.03, 0.035), (0.0, -5.46, gz), "chrome")
    k.box((0.52, 0.03, 0.12), (0.0, -5.485, 0.52), "plate_yellow")
    k.box((0.52, 0.03, 0.12), (0.0, 5.485, 0.56), "plate_yellow")
    for s in (-1.0, 1.0):
        k.beam((s * 1.20, -5.28, 2.24), (s * 1.28, -5.36, 2.24), 0.025, "trim_black")
        k.box((0.04, 0.14, 0.34), (s * 1.280, -5.36, 2.08), "trim_black")  # reaches ±1.300 m

    # Emissive headlamps, amber turn/marker lamps & vertical rear tail clusters.
    k.mirror_box(0.96, (0.30, 0.06, 0.16), -5.44, 0.92, "lamp_head")
    k.mirror_box(1.12, (0.14, 0.06, 0.14), -5.42, 1.14, "lamp_amber")
    k.mirror_box(0.96, (0.12, 0.05, 0.07), -5.34, 2.92, "lamp_amber")
    k.mirror_box(1.06, (0.20, 0.06, 0.46), 5.44, 1.16, "lamp_tail")
    k.box((2.10, 0.03, 0.06), (0.0, 5.44, 0.78), "tape_red")

    # Wheel arches + steered single front wheels & dual rear wheels (r = 0.50).
    for wy, dual, wx in ((-3.55, False, 1.06), (3.10, True, 0.95)):
        k.mirror_box(1.00, (0.48, 1.22, 0.62), wy, 0.60, "chassis")
        for s in (-1.0, 1.0):
            k.wheel(s * wx, wy, 0.50, 0.26, "rim_steel", segs=10, dual=dual)
    return k.finish("traffic_bus_state")


# -------------------------------------------------- 6. 10-wheeler goods truck
def build_traffic_truck() -> dict:
    """Indian 10-wheeler wooden-bodied highway carrier: 2.500 x 9.450 x 3.300 m."""
    k = TrafficKit()
    # Chassis frame rails, fuel tank, battery box, rear underrun bar.
    for s in (-1.0, 1.0):
        k.span(s * 0.44 - 0.06, s * 0.44 + 0.06, -4.55, 4.62, 0.66, 0.92, "chassis")
    k.cyl(0.26, 1.15, (0.86, -1.35, 0.72), "y", "tank_alu", segs=12)
    k.box((0.46, 0.55, 0.34), (-0.86, -1.45, 0.74), "trim_black")
    k.box((2.20, 0.10, 0.14), (0.0, 4.675, 0.52), "chassis")
    k.box((2.16, 0.03, 0.07), (0.0, 4.710, 0.52), "tape_red")

    # Cab shell (paint) + Indian wooden 'taj' crown + split windscreen + bumper/grille.
    k.loft_x([
        (-4.60, 1.14, 0.88, 2.52),
        (-4.42, 1.20, 0.86, 2.66),
        (-2.72, 1.20, 0.86, 2.66),
    ], cell=None, smooth=24.0)
    k.loft_x([
        (-4.66, 1.18, 2.64, 2.98),
        (-4.35, 1.22, 2.66, 3.16),
        (-2.74, 1.20, 2.66, 2.94),
    ], cell="taj_ochre", smooth=20.0)
    k.box((2.10, 0.05, 0.16), (0.0, -4.67, 2.86), "sign_board")
    for s in (-1.0, 1.0):
        k.box((0.96, 0.05, 0.72), (s * 0.54, -4.59, 2.12), "glass", rot=(0.10, 0.0, 0.0))
        k.box((0.04, 0.78, 0.64), (s * 1.205, -3.92, 2.08), "glass")
        k.beam((s * 1.16, -4.44, 2.18), (s * 1.23, -4.50, 2.18), 0.025, "trim_black")
        k.box((0.04, 0.14, 0.32), (s * 1.230, -4.50, 2.02), "trim_black")  # ±1.250 m
    k.box((2.42, 0.18, 0.32), (0.0, -4.635, 0.66), "trim_black", bevel=0.02)  # front -4.725 m
    k.box((1.66, 0.06, 0.58), (0.0, -4.62, 1.32), "grille")
    for gz in (1.14, 1.32, 1.50):
        k.box((1.58, 0.03, 0.04), (0.0, -4.65, gz), "chrome")
    k.box((0.50, 0.03, 0.12), (0.0, -4.710, 0.64), "plate_yellow")
    k.box((0.50, 0.03, 0.12), (0.0, 4.710, 0.86), "plate_yellow")

    # Wooden cargo deck + painted lower sideboards + slatted upper planks + arched blue tarpaulin (h=3.300 m).
    k.span(-1.24, 1.24, -2.56, 4.70, 0.92, 1.08, "wood_deck")
    k.span(-1.24, 1.24, -2.56, 4.70, 1.08, 1.92, None)
    k.span(-1.23, 1.23, -2.56, 4.68, 1.92, 2.58, "wood_deck")
    for i in range(7):
        ry = -2.30 + i * 1.12
        k.mirror_box(1.240, (0.04, 0.08, 1.50), ry, 1.80, "chassis")  # exact w = 2.500 m (±1.250)
    k.loft_x([
        (-2.54, 1.21, 2.56, 3.16),
        (-1.80, 1.22, 2.58, 3.300),
        (3.90, 1.22, 2.58, 3.300),
        (4.68, 1.20, 2.56, 3.14),
    ], cell="tarp_blue", smooth=38.0)

    # Emissive headlamps, cab brow amber markers, and rear tail lamps.
    k.mirror_box(0.92, (0.28, 0.06, 0.16), -4.64, 1.06, "lamp_head")
    k.mirror_box(1.08, (0.12, 0.06, 0.12), -4.62, 1.26, "lamp_amber")
    for mx in (-0.75, 0.0, 0.75):
        k.box((0.10, 0.05, 0.06), (mx, -4.66, 3.04), "lamp_amber")
    k.mirror_box(0.96, (0.28, 0.06, 0.16), 4.70, 0.86, "lamp_tail")

    # 3 axles = 10 tyres (front singles + tandem rear duals) + rear mudflaps.
    for s in (-1.0, 1.0):
        k.wheel(s * 1.00, -3.45, 0.50, 0.28, "rim_steel", segs=10, dual=False)
        k.wheel(s * 0.94, 1.95, 0.50, 0.26, "rim_steel", segs=9, dual=True)
        k.wheel(s * 0.94, 3.30, 0.50, 0.26, "rim_steel", segs=9, dual=True)
        k.box((0.52, 0.03, 0.42), (s * 0.94, 4.05, 0.36), "rubber")
    return k.finish("traffic_truck_tenwheel")


# ----------------------------------------------- 7. farm tractor + cane trolley
def build_traffic_tractor() -> dict:
    """45 hp agricultural tractor + 2-wheel sugarcane trolley: 2.300 x 8.200 x 3.050 m."""
    k = TrafficKit()
    # Tractor front bumper/weight (-4.100 m), engine belly, tapered painted bonnet & rear mudguards.
    k.box((0.76, 0.16, 0.24), (0.0, -4.020, 0.56), "chassis")
    k.span(-0.32, 0.32, -3.95, -1.55, 0.44, 0.86, "chassis")
    k.loft_x([
        (-3.92, 0.32, 0.84, 1.34),
        (-3.55, 0.36, 0.86, 1.42),
        (-2.45, 0.40, 0.86, 1.46),
    ], cell=None, smooth=28.0)
    k.box((0.58, 0.05, 0.42), (0.0, -3.93, 1.08), "grille")
    k.cyl(0.045, 0.82, (-0.28, -3.15, 1.82), "z", "trim_black", segs=6)  # vertical exhaust stack
    k.cyl(0.11, 0.10, (0.24, -3.05, 1.62), "z", "trim_black", segs=8)     # air pre-cleaner
    for s in (-1.0, 1.0):
        k.box((0.40, 1.12, 0.10), (s * 0.74, -1.85, 1.48), cell=None)
        k.box((0.40, 0.10, 0.52), (s * 0.74, -2.36, 1.24), cell=None)
        k.cyl(0.09, 0.08, (s * 0.44, -3.86, 1.12), "y", "lamp_head", segs=8)

    # Steering column, operator seat, seated driver + ROPS canopy frame.
    k.beam((0.0, -2.42, 1.38), (0.0, -2.18, 1.66), 0.045, "trim_black")
    k.cyl(0.19, 0.03, (0.0, -2.16, 1.68), "y", "trim_black", segs=8, rot=(1.05, 0.0, 0.0))
    k.box((0.46, 0.42, 0.12), (0.0, -1.78, 1.34), "seat_vinyl")
    _rider(k, hip_y=-1.78, hip_z=1.38, grip_x=0.16, grip_y=-2.16, grip_z=1.66,
           peg_x=0.22, peg_y=-2.28, peg_z=0.78, top_z=2.34, shirt_cell="cloth_tan", helmet=False)
    for s in (-1.0, 1.0):
        k.beam((s * 0.62, -1.52, 1.48), (s * 0.62, -1.52, 2.52), 0.05, "chassis")
    k.box((1.36, 1.08, 0.06), (0.0, -1.82, 2.54), "auto_yellow")

    # Tractor wheels: front steered (r=0.38) + huge lugged rear tyres (r=0.72).
    k.beam((-0.68, -3.58, 0.38), (0.68, -3.58, 0.38), 0.09, "chassis")
    for s in (-1.0, 1.0):
        k.wheel(s * 0.68, -3.58, 0.38, 0.20, "rim_yellow", segs=9)
        k.wheel(s * 0.76, -1.85, 0.72, 0.38, "rim_yellow", segs=12)

    # A-frame drawbar hitch + 2-wheel steel cane trolley (w = 2.300 m, rear +4.100 m, cane peak 3.050 m).
    k.beam((0.0, -1.35, 0.68), (-0.42, -0.05, 0.78), 0.09, "chassis")
    k.beam((0.0, -1.35, 0.68), (0.42, -0.05, 0.78), 0.09, "chassis")
    k.span(-1.12, 1.12, -0.10, 4.08, 0.82, 0.98, "chassis")
    k.span(-1.13, 1.13, -0.10, 4.08, 0.98, 2.12, "trolley_red")
    for i in range(6):
        ry = 0.05 + i * 0.78
        k.mirror_box(1.135, (0.03, 0.07, 1.14), ry, 1.55, "chassis")  # exact w = 2.300 m (±1.150)

    # Stacked sugarcane load (alternating green & golden cane bundles peaking at 3.050 m).
    k.loft_x([
        (-0.22, 1.10, 2.08, 2.66),
        (0.35, 1.14, 2.10, 2.98),
        (3.55, 1.14, 2.10, 3.050),
        (4.100, 1.08, 2.08, 2.70),
    ], cell="cane_green", smooth=30.0)
    for cx, cz, cell in ((-0.62, 2.86, "cane_gold"), (0.0, 2.94, "cane_green"), (0.62, 2.84, "cane_gold")):
        k.cyl(0.22, 4.16, (cx, 1.96, cz - 0.12), "y", cell, segs=6)

    # Trolley rear bumper, yellow plate, reflective tape & emissive tail lamps.
    k.box((2.10, 0.08, 0.12), (0.0, 4.060, 0.66), "chassis")
    k.box((2.04, 0.03, 0.06), (0.0, 4.090, 0.66), "tape_red")
    k.box((0.46, 0.03, 0.11), (0.0, 4.090, 0.88), "plate_yellow")
    k.mirror_box(0.88, (0.22, 0.05, 0.12), 4.080, 0.88, "lamp_tail")
    for s in (-1.0, 1.0):
        k.wheel(s * 0.95, 2.15, 0.48, 0.28, "rim_steel", segs=10)
    return k.finish("traffic_tractor_trolley")


BUILDERS = {
    "traffic_car_hatch": build_traffic_car,
    "traffic_auto_rickshaw": build_traffic_auto,
    "traffic_two_wheeler": build_traffic_two_wheeler,
    "traffic_bicycle": build_traffic_bicycle,
    "traffic_bus_state": build_traffic_bus,
    "traffic_truck_tenwheel": build_traffic_truck,
    "traffic_tractor_trolley": build_traffic_tractor,
}
