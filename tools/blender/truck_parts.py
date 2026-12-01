"""bmesh part kit for the production trucks and bodies (Stage 8 C).

Parts are built straight into bmesh (no bpy.ops, no scene objects until the
final join), so a model of 100k+ triangles made of thousands of parts builds
in seconds. Every part is UV-mapped into a named region of one of the shared
2K sheets (tools/art/truck_textures.py -> truck_art_layout.json):

  sheet "truck_atlas"  exterior trim sheet   (material M_truck_atlas)
  sheet "truck_cabin"  interior sheet        (material M_truck_cabin)
  sheet "truck_decals" truck-art decals      (material M_truck_decals)

UV modes: "box" (per-face dominant-axis projection, fitted to the region),
"x"/"y"/"z" (planar along an axis, fitted), "point" (the region centre:
flat colour, for tiny parts), "lathe" (u around, v along the profile).

Frame (same as truck_models.py): Blender -Y is the truck's front, +X its
left, Z up.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bmesh  # type: ignore
import bpy  # type: ignore
from mathutils import Matrix, Vector  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
SHARED = ROOT / "game" / "Assets" / "Trucks" / "_shared"
LAYOUT = json.loads((SHARED / "truck_art_layout.json").read_text())
SIZE = LAYOUT["size"]
INSET = LAYOUT["pad"] + 2

SHEET_OF_MAT = {"atlas": "truck_atlas", "cabin": "truck_cabin", "decals": "truck_decals", "paint": "truck_atlas",
                "glass": "truck_atlas", "body_paint": "truck_atlas"}


def region_uv(sheet: str, name: str, inset: int = INSET) -> tuple[float, float, float, float]:
    """(u0, v0, u1, v1) of a region in Blender UV space (v up)."""
    x0, y0, x1, y1 = LAYOUT["sheets"][sheet][name]
    return ((x0 + inset) / SIZE, 1.0 - (y1 - inset) / SIZE, (x1 - inset) / SIZE, 1.0 - (y0 + inset) / SIZE)


def has_region(sheet: str, name: str) -> bool:
    return name in LAYOUT["sheets"].get(sheet, {})


# ---------------------------------------------------------------- materials
def _image(name: str, colour: bool):
    path = SHARED / f"{name}.png"
    img = bpy.data.images.get(name) or bpy.data.images.load(str(path))
    img.name = name
    if not colour:
        img.colorspace_settings.name = "Non-Color"
    return img


def _textured(mat_name: str, sheet: str, alpha: bool = False, normal: bool = True):
    m = bpy.data.materials.new(mat_name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = _image(f"T_{sheet}_albedo", True)
    nt.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    if alpha:
        nt.links.new(ta.outputs["Alpha"], bsdf.inputs["Alpha"])
        try:
            m.surface_render_method = "DITHERED"
        except (AttributeError, TypeError):
            pass
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = _image(f"T_{sheet}_orm", False)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    if normal and (SHARED / f"T_{sheet}_normal.png").exists():
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = _image(f"T_{sheet}_normal", False)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def _flat(mat_name: str, rgba, rough: float, alpha: float = 1.0):
    m = bpy.data.materials.new(mat_name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = rgba
    bsdf.inputs["Roughness"].default_value = rough
    if alpha < 1.0:
        bsdf.inputs["Alpha"].default_value = alpha
        try:
            m.surface_render_method = "BLENDED"
        except (AttributeError, TypeError):
            pass
    m.diffuse_color = rgba[:3] + (alpha,)
    return m


def materials() -> dict:
    """Material set. Godot replaces each by name at run time
    (TruckMaterials): the GLBs carry no images, the 2K sheets are shared."""
    return {
        "paint": _flat("M_paint_cab", (0.55, 0.15, 0.06, 1.0), 0.35),
        "body_paint": _flat("M_paint_body", (0.55, 0.20, 0.08, 1.0), 0.45),
        "atlas": _textured("M_truck_atlas", "truck_atlas"),
        "cabin": _textured("M_truck_cabin", "truck_cabin"),
        "decals": _textured("M_truck_decals", "truck_decals", alpha=True, normal=False),
        "glass": _flat("M_glass_tint", (0.10, 0.14, 0.16, 1.0), 0.05, 0.3),
    }


# --------------------------------------------------------------------- kit
def _xf(rot=(0.0, 0.0, 0.0), loc=(0.0, 0.0, 0.0)) -> Matrix:
    return Matrix.Translation(Vector(loc)) @ Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ \
        Matrix.Rotation(rot[0], 4, "X")


AXIS_ROT = {"z": (0.0, 0.0, 0.0), "x": (0.0, math.pi / 2, 0.0), "y": (math.pi / 2, 0.0, 0.0)}


class Kit:
    """Accumulates parts per output group (one material per group)."""

    def __init__(self, mats: dict) -> None:
        self.mats = mats
        self.bms: dict[str, bmesh.types.BMesh] = {}
        self.group_mat: dict[str, str] = {}
        self._tmp = bpy.data.meshes.new("kit_tmp")

    # ------------------------------------------------------------ plumbing
    def _uv(self, bm, region: str | None, sheet: str, mode: str) -> None:
        uvl = bm.loops.layers.uv.verify()
        if region is None or not has_region(sheet, region):
            for f in bm.faces:
                for lp in f.loops:
                    lp[uvl].uv = (0.001, 0.001)
            return
        u0, v0, u1, v1 = region_uv(sheet, region)
        if mode == "point":
            c = ((u0 + u1) / 2, (v0 + v1) / 2)
            for f in bm.faces:
                for lp in f.loops:
                    lp[uvl].uv = c
            return
        raw = []
        for f in bm.faces:
            n = f.normal
            if mode in ("x", "y", "z"):
                ax = "xyz".index(mode)
            else:
                ax = max(range(3), key=lambda i: abs(n[i]))
            a, b = [(1, 2), (0, 2), (0, 1)][ax]
            for lp in f.loops:
                co = lp.vert.co
                raw.append((lp, co[a] * (1 if (ax != 0 or n[0] >= 0) else -1), co[b]))
        if mode == "lathe":
            return
        us = [r[1] for r in raw]
        vs = [r[2] for r in raw]
        du = max(us) - min(us) or 1.0
        dv = max(vs) - min(vs) or 1.0
        mu, mv = min(us), min(vs)
        for lp, u, v in raw:
            lp[uvl].uv = (u0 + (u - mu) / du * (u1 - u0), v0 + (v - mv) / dv * (v1 - v0))

    def add(self, group: str, bm, mat: str = "atlas", region: str | None = None, uv: str = "box",
            smooth: float | None = None, uv_done: bool = False, keep_shading: bool = False):
        """Merges a finished part bmesh into `group`. smooth: auto-smooth
        angle in degrees (None = flat)."""
        if not uv_done:
            self._uv(bm, region, SHEET_OF_MAT.get(mat, "truck_atlas"), uv)
        if not keep_shading:
            for f in bm.faces:
                f.smooth = smooth is not None
        if smooth is not None and not keep_shading:
            lim = math.radians(smooth)
            for e in bm.edges:
                if len(e.link_faces) == 2:
                    e.smooth = e.calc_face_angle(0.0) < lim
                else:
                    e.smooth = False
        bm.normal_update()
        self._tmp.clear_geometry()
        bm.to_mesh(self._tmp)
        bm.free()
        dst = self.bms.get(group)
        if dst is None:
            dst = self.bms[group] = bmesh.new()
            self.group_mat[group] = mat
        elif self.group_mat[group] != mat:
            raise ValueError(f"group {group}: material {mat} != {self.group_mat[group]}")
        dst.from_mesh(self._tmp)

    def move(self, src: str, dst: str, matrix) -> None:
        """Transforms everything in group `src` and merges it into `dst`."""
        bm = self.bms.pop(src)
        mat = self.group_mat.pop(src)
        bmesh.ops.transform(bm, matrix=matrix, verts=bm.verts)
        self.add(dst, bm, mat, uv_done=True, smooth=None, keep_shading=True)

    def tris(self, group: str | None = None) -> int:
        groups = [group] if group else list(self.bms)
        n = 0
        for g in groups:
            for f in self.bms[g].faces:
                n += len(f.verts) - 2
        return n

    def join(self, group: str, name: str, hide: bool = False):
        bm = self.bms.pop(group, None)
        if bm is None:
            return None
        me = bpy.data.meshes.new(name.split("-")[0] + "_mesh")
        bm.to_mesh(me)
        bm.free()
        me.materials.append(self.mats[self.group_mat[group]])
        o = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(o)
        return o

    # ---------------------------------------------------------- primitives
    def box(self, group, size, centre, region=None, mat="atlas", rot=(0, 0, 0), bevel=0.0, segs=2, uv="box",
            smooth=None):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        sx, sy, sz = (max(abs(v), 0.002) for v in size)
        bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)
        if bevel > 0.0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, min(sx, sy, sz) * 0.45), segments=segs,
                            profile=0.5, affect="EDGES", clamp_overlap=True)
            if smooth is None:
                smooth = 40.0
        bmesh.ops.transform(bm, matrix=_xf(rot, centre), verts=bm.verts)
        self.add(group, bm, mat, region, uv, smooth)

    def span(self, group, x0, x1, y0, y1, z0, z1, region=None, mat="atlas", bevel=0.0, segs=2, uv="box"):
        self.box(group, (x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), region, mat,
                 bevel=bevel, segs=segs, uv=uv)

    def cyl(self, group, r, depth, centre, axis="z", region=None, mat="atlas", segs=16, r2=None, caps=True,
            uv="box", smooth=50.0, rot=None):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=segs, radius1=r,
                              radius2=r if r2 is None else r2, depth=depth)
        bmesh.ops.transform(bm, matrix=_xf(rot or AXIS_ROT[axis], centre), verts=bm.verts)
        self.add(group, bm, mat, region, uv, smooth)

    def lathe(self, group, profile, centre, axis="z", region=None, mat="atlas", segs=24, uv="box", smooth=50.0,
              cap0=False, cap1=False, a0=0.0, a1=2 * math.pi, rot=None):
        """Surface of revolution. profile: [(radius, height), ...] along the
        axis. Full turn by default (a0..a1 for partial)."""
        bm = bmesh.new()
        full = abs(a1 - a0 - 2 * math.pi) < 1e-6
        n_ang = segs if full else segs + 1
        rings = []
        for (r, h) in profile:
            ring = []
            for i in range(n_ang):
                a = a0 + (a1 - a0) * i / segs
                ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, h)))
            rings.append(ring)
        for j in range(len(rings) - 1):
            p, q = rings[j], rings[j + 1]
            for i in range(segs):
                i2 = (i + 1) % n_ang
                try:
                    bm.faces.new((p[i], p[i2], q[i2], q[i]))
                except ValueError:
                    pass
        if full:
            for ring, flip in ((rings[0], True), (rings[-1], False)):
                if (flip and cap0) or (not flip and cap1):
                    if ring[0].co.xy.length > 1e-6:
                        bm.faces.new(list(reversed(ring)) if flip else ring)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if axis == "xr":
            m = Matrix.Translation(Vector(centre)) @ Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        else:
            m = _xf(rot or AXIS_ROT[axis], centre)
        bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
        self.add(group, bm, mat, region, uv, smooth)

    def tube(self, group, pts, r, region=None, mat="atlas", segs=10, caps=True, smooth=60.0, uv="box"):
        """Round tube along a polyline (hoses, rails, handles, arms)."""
        bm = bmesh.new()
        P = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(P):
            t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
            up = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
            u = t.cross(up).normalized()
            v = t.cross(u).normalized()
            ring = [bm.verts.new(p + (u * math.cos(2 * math.pi * k / segs) + v * math.sin(2 * math.pi * k / segs)) * r)
                    for k in range(segs)]
            rings.append(ring)
        for a, b in zip(rings, rings[1:]):
            for k in range(segs):
                bm.faces.new((a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]))
        if caps:
            bm.faces.new(list(reversed(rings[0])))
            bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        self.add(group, bm, mat, region, uv, smooth)

    def beam(self, group, a, b, thick, region=None, mat="atlas", bevel=0.0, depth=None):
        a, b = Vector(a), Vector(b)
        d = b - a
        L = d.length
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(thick, depth or thick, L), verts=bm.verts)
        if bevel:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bevel, thick * 0.45), segments=2, profile=0.5,
                            affect="EDGES", clamp_overlap=True)
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        bmesh.ops.transform(bm, matrix=Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4(), verts=bm.verts)
        self.add(group, bm, mat, region, "box", 40.0 if bevel else None)

    def prism(self, group, poly, depth, centre=(0, 0, 0), axis="x", region=None, mat="atlas", bevel=0.0, segs=2,
              uv="box", smooth=None):
        """Extrudes a 2D polygon [(a, b), ...] by `depth` along `axis`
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
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segs, profile=0.5, affect="EDGES",
                            clamp_overlap=True)
            smooth = smooth or 40.0
        # Triangulate n-gon caps (concave outlines must not render as fans).
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(centre)), verts=bm.verts)
        self.add(group, bm, mat, region, uv, smooth)

    def grid(self, group, w, h, nu, nv, fn, region=None, mat="atlas", uv="box", smooth=60.0, both=False):
        """Displaced grid: fn(u, v) -> (x, y, z) world point for u, v in 0..1
        (curtains, cushions, mattresses, tarpaulins)."""
        bm = bmesh.new()
        vs = [[bm.verts.new(fn(i / nu, j / nv)) for i in range(nu + 1)] for j in range(nv + 1)]
        uvl = bm.loops.layers.uv.verify()
        for j in range(nv):
            for i in range(nu):
                bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
        if region is not None and has_region(SHEET_OF_MAT.get(mat, "truck_atlas"), region):
            u0, v0, u1, v1 = region_uv(SHEET_OF_MAT.get(mat, "truck_atlas"), region)
            idx = {v: (i, j) for j, row in enumerate(vs) for i, v in enumerate(row)}
            for f in bm.faces:
                for lp in f.loops:
                    i, j = idx[lp.vert]
                    lp[uvl].uv = (u0 + (u1 - u0) * i / nu, v0 + (v1 - v0) * j / nv)
            self.add(group, bm, mat, None, uv, smooth, uv_done=True)
        else:
            self.add(group, bm, mat, region, uv, smooth)

    def quad(self, group, corners, region, mat="decals", flip_u=False):
        """One decal quad: corners (bottom-left, bottom-right, top-right,
        top-left) as seen from its front; UVs = the whole region."""
        bm = bmesh.new()
        vs = [bm.verts.new(c) for c in corners]
        f = bm.faces.new(vs)
        uvl = bm.loops.layers.uv.verify()
        u0, v0, u1, v1 = region_uv(SHEET_OF_MAT[mat], region)
        if flip_u:
            u0, u1 = u1, u0
        for lp, uv_ in zip(f.loops, ((u0, v0), (u1, v0), (u1, v1), (u0, v1))):
            lp[uvl].uv = uv_
        self.add(group, bm, mat, None, uv_done=True)

    def decal_side(self, group, region, x, y0, y1, z0, z1, flip_u=False):
        """Decal on a plane of constant X, readable from outside (+X side
        faces +X; the right side, x < 0, faces -X)."""
        if x >= 0:      # left side of the truck: front is -Y, so reading left->right runs +Y..-Y
            c = [(x, y1, z0), (x, y0, z0), (x, y0, z1), (x, y1, z1)]
        else:
            c = [(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]
        self.quad(group, c, region, flip_u=flip_u)

    def decal_end(self, group, region, y, x0, x1, z0, z1, facing=1):
        """Decal on a plane of constant Y. facing=+1: seen from the rear
        (+Y), -1: from the front (-Y)."""
        if facing > 0:
            c = [(x1, y, z0), (x0, y, z0), (x0, y, z1), (x1, y, z1)]
        else:
            c = [(x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)]
        self.quad(group, c, region)

    def decal_strip_side(self, group, region, x, y0, y1, z0, z1):
        """Tileable border along a side: one pattern period per quad."""
        h = z1 - z0
        x0_, y0_, x1_, y1_ = LAYOUT["sheets"]["truck_decals"][region]
        period = h * (x1_ - x0_) / max(y1_ - y0_, 1)
        n = max(1, round((y1 - y0) / period))
        step = (y1 - y0) / n
        for i in range(n):
            self.decal_side(group, region, x, y0 + i * step, y0 + (i + 1) * step, z0, z1)

    def decal_strip_end(self, group, region, y, x0, x1, z0, z1, facing=1):
        h = z1 - z0
        rx0, ry0, rx1, ry1 = LAYOUT["sheets"]["truck_decals"][region]
        period = h * (rx1 - rx0) / max(ry1 - ry0, 1)
        n = max(1, round((x1 - x0) / period))
        step = (x1 - x0) / n
        for i in range(n):
            self.decal_end(group, region, y, x0 + i * step, x0 + (i + 1) * step, z0, z1, facing)


# ---------------------------------------------------------- shared assemblies
def tyre(k: Kit, group: str, r: float, w: float, centre, side: int = 1, segs: int = 48, lugs: bool = True,
         rib: bool = False) -> None:
    """Truck tyre about the X axis at `centre`: lathe carcass with bulged
    sidewalls and shoulder, lug blocks on the crown, sidewall disc mapped to
    the moulded-lettering tile. `side` = +1 outer face towards +X."""
    cx, cy, cz = centre
    rim_r = r * 0.62
    hw = w / 2
    prof = [(rim_r, -hw * 0.80), (rim_r * 1.02, -hw * 0.88), (rim_r * 1.06, -hw * 0.94), (r * 0.72, -hw * 0.995),
            (r * 0.78, -hw * 1.0), (r * 0.84, -hw * 0.995), (r * 0.90, -hw * 0.97), (r * 0.93, -hw * 0.93),
            (r * 0.955, -hw * 0.86), (r * 0.966, -hw * 0.78), (r * 0.972, -hw * 0.70), (r * 0.975, -hw * 0.5),
            (r * 0.975, -hw * 0.15), (r * 0.975, hw * 0.15), (r * 0.975, hw * 0.5), (r * 0.972, hw * 0.70),
            (r * 0.966, hw * 0.78), (r * 0.955, hw * 0.86), (r * 0.93, hw * 0.93), (r * 0.90, hw * 0.97),
            (r * 0.84, hw * 0.995), (r * 0.78, hw * 1.0), (r * 0.72, hw * 0.995), (rim_r * 1.06, hw * 0.94),
            (rim_r * 1.02, hw * 0.88), (rim_r, hw * 0.80)]
    k.lathe(group, prof, centre, "x", "rubber", segs=segs, smooth=55.0)
    # Sidewall discs (thin annulus faces carrying the lettering texture).
    for s in (-1, 1):
        ring = [(rim_r * 1.05, 0.0), (r * 0.80, 0.0)]
        bm = bmesh.new()
        n = segs
        inner = [bm.verts.new((s * hw * 1.002, math.cos(2 * math.pi * i / n) * ring[0][0], math.sin(2 * math.pi * i / n) * ring[0][0])) for i in range(n)]
        outer = [bm.verts.new((s * hw * 1.002, math.cos(2 * math.pi * i / n) * ring[1][0], math.sin(2 * math.pi * i / n) * ring[1][0])) for i in range(n)]
        uvl = bm.loops.layers.uv.verify()
        u0, v0, u1, v1 = region_uv("truck_atlas", "tyre_sidewall")
        for i in range(n):
            j = (i + 1) % n
            f = bm.faces.new((inner[i], inner[j], outer[j], outer[i]) if s > 0 else (outer[i], outer[j], inner[j], inner[i]))
            for lp in f.loops:
                y, z = lp.vert.co.y, lp.vert.co.z
                lp[uvl].uv = (u0 + (0.5 + y / (2 * r) * s) * (u1 - u0), v0 + (0.5 + z / (2 * r)) * (v1 - v0))
        bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(centre)), verts=bm.verts)
        k.add(group, bm, "atlas", uv_done=True, smooth=None)
    if lugs:
        n = segs // 2 if not rib else segs
        for i in range(n):
            a = 2 * math.pi * (i + 0.25) / n
            for row in ((-1, 1) if not rib else (0,)):
                lw = w * (0.38 if not rib else 0.10)
                off = row * w * 0.22 + (row * w * 0.05 * (1 if i % 2 else -1) if not rib else 0)
                rr = r - 0.009
                bl = 2 * math.pi * r / n * (0.55 if not rib else 0.8)
                xf = (Matrix.Translation((cx + off, cy + math.cos(a) * rr, cz + math.sin(a) * rr)) @
                      Matrix.Rotation(a - math.pi / 2, 4, "X") @ Matrix.Rotation(math.radians(18 * row), 4, "Z"))
                # Block split by a sipe into two bevelled halves (rounded
                # edges catch the light like moulded rubber).
                for half in ((-1, 1) if not rib and segs >= 56 else (0,)):
                    bm = bmesh.new()
                    bmesh.ops.create_cube(bm, size=1.0)
                    hl = lw * (0.47 if half else 1.0)
                    bmesh.ops.scale(bm, vec=(hl, bl, 0.018), verts=bm.verts)
                    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.0045, segments=1, profile=0.5, affect="EDGES",
                                    clamp_overlap=True)
                    bmesh.ops.translate(bm, vec=(half * lw * 0.265, 0.0, 0.0), verts=bm.verts)
                    bmesh.ops.transform(bm, matrix=xf, verts=bm.verts)
                    k.add(group, bm, "atlas", "rubber", "point", smooth=45.0)


def rim(k: Kit, group: str, r_tyre: float, w: float, centre, side: int = 1, studs: int = 10, segs: int = 40,
        hub: bool = True) -> None:
    """Steel disc wheel: rim barrel and flanges, dished disc carrying the
    disc texture (hand holes, studs), lug nuts and hub cap."""
    cx, cy, cz = centre
    R = r_tyre * 0.62
    hw = w / 2
    k.lathe(group, [(R * 0.98, -hw * 0.82), (R * 1.03, -hw * 0.86), (R, -hw * 0.78), (R * 0.93, -hw * 0.5),
                    (R * 0.93, hw * 0.5), (R, hw * 0.78), (R * 1.03, hw * 0.86), (R * 0.98, hw * 0.82)],
            centre, "x", "rim", segs=segs, smooth=50.0)
    # Disc: planar-mapped to the rim_disc tile from outside.
    s = side
    disc_x = cx + s * hw * 0.45
    bm = bmesh.new()
    n = segs
    rings = []
    for rr_, dx in ((R * 0.94, 0.0), (R * 0.75, s * 0.012), (R * 0.40, s * 0.030), (R * 0.24, s * 0.034)):
        rings.append([bm.verts.new((disc_x + dx, cy + math.cos(2 * math.pi * i / n) * rr_, cz + math.sin(2 * math.pi * i / n) * rr_))
                      for i in range(n)])
    centre_v = bm.verts.new((disc_x + s * 0.034, cy, cz))
    uvl = bm.loops.layers.uv.verify()
    u0, v0, u1, v1 = region_uv("truck_atlas", "rim_disc")

    def uvof(v):
        return (u0 + (0.5 + (v.co.y - cy) / (2 * R * 0.94) * s) * (u1 - u0), v0 + (0.5 + (v.co.z - cz) / (2 * R * 0.94)) * (v1 - v0))

    faces = []
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            faces.append(bm.faces.new((a[i], a[j], b[j], b[i]) if s > 0 else (b[i], b[j], a[j], a[i])))
    for i in range(n):
        j = (i + 1) % n
        faces.append(bm.faces.new((rings[-1][i], rings[-1][j], centre_v) if s > 0 else (centre_v, rings[-1][j], rings[-1][i])))
    for f in faces:
        for lp in f.loops:
            lp[uvl].uv = uvof(lp.vert)
    k.add(group, bm, "atlas", uv_done=True, smooth=35.0)
    if hub:
        pcd = R * 0.36 / 0.94
        for i in range(studs):
            a = 2 * math.pi * i / studs
            p = (disc_x + s * 0.05, cy + math.cos(a) * pcd, cz + math.sin(a) * pcd)
            k.cyl(group, 0.021, 0.006, (p[0] - s * 0.015, p[1], p[2]), "x", "steel", segs=12, caps=False)
            k.cyl(group, 0.016, 0.03, p, "x", "steel", segs=6, smooth=None)
            k.cyl(group, 0.008, 0.05, (p[0] + s * 0.02, p[1], p[2]), "x", "steel", segs=8)
        k.lathe(group, [(R * 0.20, 0.0), (R * 0.19, 0.03), (R * 0.15, 0.07), (R * 0.08, 0.09), (0.001, 0.095)],
                (disc_x + s * 0.03, cy, cz), "x", "chrome", segs=24, cap0=False,
                rot=(0.0, math.pi / 2 if s > 0 else -math.pi / 2, 0.0))


def wheel_assembly(k: Kit, group: str, r: float, w: float, dual: bool, centre=(0.0, 0.0, 0.0), side: int = 1,
                   segs: int = 48) -> None:
    """One physics wheel's visual (single, or a dual pair) about X."""
    cx, cy, cz = centre
    if dual:
        gap = 0.04
        for o, outer in ((w / 2 + gap / 2, True), (-(w / 2 + gap / 2), False)):
            c = (cx + side * o, cy, cz)
            tyre(k, group, r, w, c, side, segs)
            rim(k, group, r, w, c, side, hub=outer, segs=segs - 8)
    else:
        tyre(k, group, r, w, centre, side, segs, rib=False)
        rim(k, group, r, w, centre, side, segs=segs - 8)
