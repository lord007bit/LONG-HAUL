"""LONG HAUL Tier-A yard buildings (Stage 6 G), built headless in bpy.

Replaces the generic two-storey shop row that stood behind every drive-in yard
(Stage 6 C, YardRules) with a building that says what the yard is for:

  bld_yard_workshop  motor garage: open two-bay steel shed with an inspection
                     pit on the service bay, tyre stacks, oil drums, a work
                     bench and tool board, an office on the right, a painted
                     fascia and a marigold toran over the bay
  bld_yard_dealer    truck showroom: glass front with mullions, a display cab
                     inside, an entrance canopy, a brand-neutral fascia
  bld_yard_depot     transport company godown: corrugated cladding on a brick
                     plinth, three rolling shutters (the middle one on the
                     bay, with dock bumpers), office windows, a roof tank
  bld_yard_dock      freight shed with a raised loading dock: an open dock
                     door on the bay with a seal, leveller lip, bumpers,
                     hazard striping and a dock light; goods on the platform

Contract with the game (YardRules, WorldTile):
  * Blender -Y faces the road (Godot +Z); Z up; 1 unit = 1 m; origin on the
    ground at the building centre. WorldTile places it BUILDING_DEPTH (21.6 m)
    from the POI point, so the front wall at y = -5.1 sits on the bay's back
    line (BAY_BACK = 16.5 m): the building is 10.2 m deep.
  * The service bay / dock is centred on x = 0, 3.6 m wide.
  * The fascia front is at y = -5.42 (WorldTile hangs the name sign there at
    the height in FASCIA_Z).
  * One material, M_yard_palette (a 64 x 64 palette texture, 8 x 8 texel cells,
    plus an ORM texture), so each building is one draw call; one box
    collision hull (`-convcolonly`) covering the footprint.
"""
from __future__ import annotations

import math

import bpy  # type: ignore

import palette_kit  # type: ignore  # same directory (tools/blender on sys.path)

HALF_D = 5.1          # front wall at -HALF_D (BAY_BACK), back wall at +HALF_D
FASCIA_Y = -5.42
# Height of the name sign centre on each fascia (WorldTile.YARD_SIGN_Y matches).
FASCIA_Z = {"workshop": 5.3, "dealer": 6.25, "depot": 6.7, "dock": 6.35}

PALETTE: list[tuple[str, tuple[float, float, float], float, float]] = [
    ("wall_cream", (0.90, 0.83, 0.64), 0.9, 0.0),
    ("wall_white", (0.90, 0.89, 0.85), 0.85, 0.0),
    ("brick_red", (0.55, 0.24, 0.16), 0.95, 0.0),
    ("clad_grey", (0.70, 0.72, 0.73), 0.5, 0.6),
    ("clad_blue", (0.16, 0.33, 0.56), 0.5, 0.5),
    ("roof_tin", (0.56, 0.58, 0.59), 0.45, 0.7),
    ("roof_blue", (0.22, 0.40, 0.62), 0.5, 0.5),
    ("steel_dark", (0.17, 0.18, 0.19), 0.55, 0.6),
    ("shutter", (0.48, 0.50, 0.51), 0.45, 0.7),
    ("glass", (0.30, 0.44, 0.52), 0.05, 0.35),
    ("concrete", (0.62, 0.61, 0.58), 0.95, 0.0),
    ("floor_dark", (0.20, 0.19, 0.18), 0.9, 0.0),
    ("floor_tile", (0.80, 0.79, 0.76), 0.25, 0.0),
    ("rubber", (0.03, 0.03, 0.03), 0.92, 0.0),
    ("hazard_yellow", (0.96, 0.76, 0.05), 0.5, 0.0),
    ("sign_yellow", (0.98, 0.80, 0.12), 0.5, 0.0),
    ("sign_red", (0.76, 0.10, 0.08), 0.5, 0.0),
    ("sign_blue", (0.07, 0.24, 0.52), 0.5, 0.0),
    ("sign_green", (0.05, 0.42, 0.22), 0.5, 0.0),
    ("drum_blue", (0.10, 0.30, 0.70), 0.5, 0.3),
    ("drum_red", (0.70, 0.12, 0.08), 0.5, 0.3),
    ("wood", (0.40, 0.28, 0.16), 0.9, 0.0),
    ("jute", (0.72, 0.60, 0.40), 0.95, 0.0),
    ("leaf_green", (0.16, 0.42, 0.12), 0.8, 0.0),
    ("marigold", (0.98, 0.56, 0.04), 0.7, 0.0),
    ("terracotta", (0.70, 0.36, 0.20), 0.9, 0.0),
    ("tank_black", (0.06, 0.06, 0.06), 0.6, 0.0),
    ("lamp", (0.98, 0.97, 0.90), 0.1, 0.0),
    ("paint_cab", (0.80, 0.28, 0.08), 0.35, 0.0),
    ("chrome", (0.86, 0.87, 0.88), 0.15, 1.0),
    # Stage 8 D (story_buildings.py): appended, so the cells above keep their UVs.
    ("tile_roof", (0.62, 0.28, 0.16), 0.85, 0.0),
    ("lime_wash", (0.80, 0.86, 0.90), 0.9, 0.0),
    ("wall_pink", (0.86, 0.60, 0.58), 0.9, 0.0),
    ("wall_green", (0.55, 0.74, 0.55), 0.9, 0.0),
    ("saffron", (0.95, 0.52, 0.10), 0.6, 0.0),
    ("cont_orange", (0.80, 0.36, 0.10), 0.6, 0.4),
    ("cont_green", (0.14, 0.42, 0.30), 0.6, 0.4),
    ("cont_white", (0.85, 0.86, 0.86), 0.6, 0.4),
    ("cont_maroon", (0.45, 0.10, 0.12), 0.6, 0.4),
    ("sack_white", (0.88, 0.86, 0.80), 0.95, 0.0),
    ("charpai_rope", (0.78, 0.68, 0.48), 0.95, 0.0),
    ("brand_red", (0.80, 0.08, 0.10), 0.4, 0.1),
    ("brand_orange", (0.97, 0.45, 0.05), 0.4, 0.1),
    ("brand_teal", (0.02, 0.48, 0.50), 0.4, 0.1),
    ("crane_yellow", (0.95, 0.70, 0.08), 0.5, 0.5),
]
CELL = {name: i for i, (name, _c, _r, _m) in enumerate(PALETTE)}
GRID, CELL_PX = 8, 8
TEX_PX = GRID * CELL_PX


def cell_uv(name: str) -> tuple[float, float]:
    i = CELL[name]
    return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)


def _material():
    """M_yard_palette: albedo + ORM palette textures (closest filtering)."""
    lin = palette_kit._srgb_to_linear
    albedo = bpy.data.images.new("T_yard_palette_albedo", TEX_PX, TEX_PX, alpha=False)
    orm = bpy.data.images.new("T_yard_palette_orm", TEX_PX, TEX_PX, alpha=False)
    orm.colorspace_settings.name = "Non-Color"
    a_px = [0.0] * (TEX_PX * TEX_PX * 4)
    o_px = [0.0] * (TEX_PX * TEX_PX * 4)
    for y in range(TEX_PX):
        for x in range(TEX_PX):
            i = (y // CELL_PX) * GRID + (x // CELL_PX)
            k = (y * TEX_PX + x) * 4
            rgb, rough, metal = (PALETTE[i][1], PALETTE[i][2], PALETTE[i][3]) if i < len(PALETTE) else ((1.0, 0.0, 1.0), 1.0, 0.0)
            a_px[k:k + 4] = [lin(rgb[0]), lin(rgb[1]), lin(rgb[2]), 1.0]
            o_px[k:k + 4] = [1.0, rough, metal, 1.0]
    albedo.pixels.foreach_set(a_px)
    orm.pixels.foreach_set(o_px)
    albedo.pack()
    orm.pack()
    m = bpy.data.materials.new("M_yard_palette")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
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
    return m


class YardKit(palette_kit.Kit):
    """palette_kit.Kit with the yard palette (one group: the body)."""

    def _finish(self, o, group, mat, cell, bevel, segs):
        o.data.materials.append(self.mats[mat])
        if cell is not None and o.data.uv_layers:
            u, v = cell_uv(cell)
            for d in o.data.uv_layers[0].data:
                d.uv = (u, v)
        self.groups.setdefault(group, []).append(o)
        self.group_mat[group] = mat

    # Shorthands: everything is the body, in the palette material.
    def s(self, x0, x1, y0, y1, z0, z1, cell):
        return self.span("body", x0, x1, y0, y1, z0, z1, cell)

    def b(self, size, centre, cell, rot=(0.0, 0.0, 0.0)):
        return self.box("body", size, centre, cell, rot=rot)

    def c(self, r, depth, centre, cell, axis="z", segs=14):
        return self.cyl("body", r, depth, centre, axis, cell, segs=segs)


def _hull(name: str, w: float, h: float) -> None:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, h / 2))
    o = bpy.context.active_object
    o.scale = (w, 2 * HALF_D, h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.name = name + "-convcolonly"
    o.data.name = name + "_mesh"


def _new(role: str):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return YardKit({"palette": _material()})


def _finish(k: YardKit, role: str, w: float, h: float) -> None:
    k.join("body", f"bld_yard_{role}_body")
    _hull(f"bld_yard_{role}_hull", w, h)


# ------------------------------------------------------------------ details
def _ribs(k: YardKit, x0: float, x1: float, z0: float, z1: float, step: float, cell: str, y: float = -HALF_D) -> None:
    """Vertical corrugation ribs on a front wall between x0 and x1."""
    n = int((x1 - x0) / step)
    for i in range(n + 1):
        x = x0 + i * (x1 - x0) / max(n, 1)
        k.s(x - 0.04, x + 0.04, y - 0.05, y, z0, z1, cell)


def _shutter(k: YardKit, x0: float, x1: float, z1: float) -> None:
    """Rolling shutter on the front wall: panel, slat lines, roller box, guides."""
    y = -HALF_D
    k.s(x0, x1, y - 0.06, y, 0.0, z1, "shutter")
    z = 0.35
    while z < z1 - 0.1:
        k.s(x0, x1, y - 0.09, y - 0.06, z - 0.02, z + 0.02, "steel_dark")
        z += 0.45
    k.s(x0 - 0.15, x1 + 0.15, y - 0.4, y, z1, z1 + 0.45, "shutter")       # roller box
    for x in (x0 - 0.08, x1 + 0.08):
        k.s(x - 0.07, x + 0.07, y - 0.12, y, 0.0, z1, "steel_dark")         # guide rails
    k.s((x0 + x1) / 2 - 0.25, (x0 + x1) / 2 + 0.25, y - 0.12, y - 0.06, 0.25, 0.32, "steel_dark")  # handle


def _bumpers(k: YardKit, z: float = 0.85) -> None:
    for x in (-1.45, 1.45):
        k.s(x - 0.13, x + 0.13, -HALF_D - 0.14, -HALF_D, z, z + 0.42, "rubber")


def _tyre(k: YardKit, centre, axis: str = "z", r: float = 0.5, w: float = 0.3) -> None:
    k.c(r, w, centre, "rubber", axis=axis, segs=16)
    k.c(r * 0.55, w + 0.01, centre, "steel_dark", axis=axis, segs=10)


def _toran(k: YardKit, x0: float, x1: float, z: float) -> None:
    """Marigold and mango-leaf toran strung across a doorway (y just in front
    of the fascia underside)."""
    y = -HALF_D - 0.2
    n = int((x1 - x0) / 0.32)
    for i in range(n + 1):
        x = x0 + i * (x1 - x0) / n
        sag = 0.18 * math.sin(math.pi * i / n)
        k.b((0.13, 0.13, 0.13), (x, y, z - sag), "marigold")
        if i % 2 == 0:
            k.b((0.07, 0.02, 0.26), (x + 0.16, y, z - sag - 0.2), "leaf_green", rot=(0.0, 0.25, 0.0))


def _plant(k: YardKit, x: float, y: float) -> None:
    k.c(0.28, 0.5, (x, y, 0.25), "terracotta", segs=10)
    k.b((0.55, 0.55, 0.6), (x, y, 0.85), "leaf_green", rot=(0.0, 0.0, 0.6))


def _fascia(k: YardKit, x0: float, x1: float, z0: float, z1: float, cell: str, stripe: str) -> None:
    k.s(x0, x1, FASCIA_Y, -HALF_D, z0, z1, cell)
    k.s(x0, x1, FASCIA_Y - 0.03, FASCIA_Y, z0 + 0.12, z0 + 0.3, stripe)


def _tube_light(k: YardKit, x: float, z: float, y: float = -HALF_D - 0.35) -> None:
    k.s(x - 0.6, x + 0.6, y - 0.05, y + 0.05, z - 0.04, z + 0.04, "lamp")


# ------------------------------------------------------------------ builders
def build_workshop() -> dict:
    """Highway motor garage, 22 m wide: open two-bay shed (x -10.7..5.8) and a
    closed office (x 6..11). The service bay (x = 0) has an inspection pit."""
    k = _new("workshop")
    W, H = 22.0, 5.2
    x0, x1 = -W / 2, W / 2
    k.s(x0, x1, -HALF_D, HALF_D, 0.0, 0.15, "concrete")                          # floor slab
    k.s(x0, x1, HALF_D - 0.3, HALF_D, 0.0, H, "wall_cream")                      # back wall
    k.s(x0, x1, HALF_D - 0.32, HALF_D - 0.3, 0.0, 1.0, "brick_red")              # dado
    for xa, xb in ((x0, x0 + 0.3), (x1 - 0.3, x1)):                              # side walls
        k.s(xa, xb, -HALF_D, HALF_D, 0.0, H, "wall_cream")
        k.s(xa - 0.02, xb + 0.02, -HALF_D - 0.02, HALF_D, 0.0, 1.0, "brick_red")
    # Office: front wall with window and door, partition at x = 5.8.
    k.s(5.8, 6.1, -HALF_D, HALF_D, 0.0, H, "wall_cream")
    k.s(6.1, x1, -HALF_D, -HALF_D + 0.3, 0.0, H, "wall_cream")
    k.s(6.1, x1, -HALF_D - 0.02, -HALF_D + 0.3, 0.0, 1.0, "brick_red")
    k.s(6.8, 9.2, -HALF_D - 0.04, -HALF_D, 1.1, 2.5, "glass")
    for x in (6.8, 8.0, 9.2):
        k.s(x - 0.04, x + 0.04, -HALF_D - 0.07, -HALF_D, 1.1, 2.5, "steel_dark")
    k.s(9.7, 10.6, -HALF_D - 0.04, -HALF_D, 0.15, 2.3, "steel_dark")            # office door
    k.s(6.1, x1, -HALF_D + 0.3, HALF_D - 0.3, H - 0.1, H, "wall_white")          # office ceiling
    # Portal frame: columns at the bay edges, a beam under the roof.
    for xc in (-10.4, -2.75, 5.6):
        k.s(xc - 0.2, xc + 0.2, -HALF_D, -HALF_D + 0.4, 0.15, H, "steel_dark")
        k.s(xc - 0.2, xc + 0.2, HALF_D - 0.7, HALF_D - 0.3, 0.15, H, "steel_dark")
        k.s(xc - 0.12, xc + 0.12, -HALF_D, HALF_D, H - 0.35, H, "steel_dark")
    # Fascia over the whole front (the name sign hangs on it) and the roof.
    _fascia(k, x0 - 0.1, x1 + 0.1, 4.6, 6.0, "sign_yellow", "sign_red")
    slope = math.atan2(0.7, 2 * HALF_D)
    k.b((W + 0.6, 2 * HALF_D + 0.8, 0.1), (0.0, 0.0, 6.05), "roof_tin", rot=(slope, 0.0, 0.0))
    for i in range(23):
        k.b((0.06, 2 * HALF_D + 0.8, 0.05), (x0 + i * W / 22, 0.0, 6.12), "roof_tin", rot=(slope, 0.0, 0.0))
    # Inspection pit on the service bay, yellow kerbs, a tube light per bay.
    k.s(-0.55, 0.55, -4.0, 3.6, 0.15, 0.155, "floor_dark")
    for x in (-0.65, 0.65):
        k.s(x - 0.1, x + 0.1, -4.0, 3.6, 0.15, 0.2, "hazard_yellow")
    for x in (-6.5, 0.0):
        _tube_light(k, x, 4.4, y=0.0)
    _tube_light(k, 8.5, 4.4)
    # Equipment along the back wall: bench and tool board, hanging tyres,
    # tyre stacks, oil drums, compressor, a trolley jack.
    k.s(-9.0, -5.6, HALF_D - 0.95, HALF_D - 0.3, 0.85, 0.95, "wood")
    for x in (-8.9, -5.7):
        k.s(x - 0.05, x + 0.05, HALF_D - 0.9, HALF_D - 0.35, 0.15, 0.85, "steel_dark")
    k.s(-9.0, -5.6, HALF_D - 0.34, HALF_D - 0.3, 1.3, 2.5, "wood")
    for i in range(7):
        k.s(-8.8 + i * 0.45, -8.6 + i * 0.45, HALF_D - 0.4, HALF_D - 0.34, 1.6 + (i % 3) * 0.25, 2.2, "chrome")
    for x in (-1.6, 0.0, 1.6):
        _tyre(k, (x, HALF_D - 0.5, 3.1), axis="y", r=0.48, w=0.26)
    for j in range(4):
        _tyre(k, (-9.7, 2.6, 0.3 + j * 0.3))
        _tyre(k, (-9.7, 1.4, 0.3 + j * 0.3))
    for j in range(2):
        _tyre(k, (-8.6, 2.6, 0.3 + j * 0.3))
    k.c(0.29, 0.88, (4.6, HALF_D - 0.7, 0.59), "drum_blue")
    k.c(0.29, 0.88, (3.9, HALF_D - 0.7, 0.59), "drum_red")
    k.c(0.29, 0.88, (4.6, HALF_D - 1.35, 0.59), "drum_blue")
    k.s(2.2, 3.2, HALF_D - 1.0, HALF_D - 0.4, 0.15, 0.95, "drum_red")             # compressor
    k.c(0.2, 0.7, (2.7, HALF_D - 0.7, 1.15), "drum_red", axis="x")
    k.s(-2.2, -1.2, -1.0, -0.3, 0.15, 0.3, "drum_red")                            # trolley jack
    k.s(-2.3, -1.9, -0.75, -0.55, 0.3, 1.1, "steel_dark")
    # Marigold toran over the service bay.
    _toran(k, -2.4, 2.4, 4.5)
    _finish(k, "workshop", W, 6.1)
    return {"role": "workshop", "width": W}


def build_dealer() -> dict:
    """Truck showroom, 24 m wide: glass front between clad end piers, a
    display cab inside, entrance canopy, fascia band."""
    k = _new("dealer")
    W, H = 24.0, 7.0
    x0, x1 = -W / 2, W / 2
    k.s(x0, x1, -HALF_D, HALF_D, 0.0, 0.18, "floor_tile")
    k.s(x0, x1, HALF_D - 0.3, HALF_D, 0.0, H, "wall_white")
    for xa, xb in ((x0, x0 + 3.0), (x1 - 3.0, x1)):                              # clad end piers
        k.s(xa, xb, -HALF_D, HALF_D, 0.0, H, "clad_grey")
    k.s(x0, x1, -HALF_D, HALF_D, H - 0.3, H, "wall_white")                       # roof slab
    k.s(x0, x1, -HALF_D, -HALF_D + 0.3, H, H + 0.6, "wall_white")                # parapet
    k.s(x0, x1, HALF_D - 0.3, HALF_D, H, H + 0.6, "wall_white")
    # Glass front with mullions and a transom; double doors on the bay axis.
    k.s(x0 + 3.0, x1 - 3.0, -HALF_D + 0.1, -HALF_D + 0.14, 0.18, 5.5, "glass")
    for i in range(7):
        x = x0 + 3.0 + i * 3.0
        k.s(x - 0.06, x + 0.06, -HALF_D, -HALF_D + 0.2, 0.18, 5.5, "steel_dark")
    k.s(x0 + 3.0, x1 - 3.0, -HALF_D, -HALF_D + 0.2, 2.75, 2.85, "steel_dark")
    k.s(-1.3, 1.3, -HALF_D - 0.02, -HALF_D + 0.1, 0.18, 2.6, "glass")
    for x in (-1.3, 0.0, 1.3):
        k.s(x - 0.05, x + 0.05, -HALF_D - 0.04, -HALF_D + 0.1, 0.18, 2.6, "chrome")
    _fascia(k, x0, x1, 5.5, 7.0, "sign_blue", "sign_red")
    # Canopy over the entrance (5 m clear, above any truck in the bay).
    k.s(-3.0, 3.0, -HALF_D - 1.4, -HALF_D, 5.0, 5.2, "clad_grey")
    _tube_light(k, -1.5, 4.95, y=-HALF_D - 0.8)
    _tube_light(k, 1.5, 4.95, y=-HALF_D - 0.8)
    # Display cab on the showroom floor (painted cab, wheels, chrome grille).
    cx, cy = -5.0, 0.6
    k.s(cx - 1.2, cx + 1.2, cy - 1.0, cy + 1.0, 0.95, 3.2, "paint_cab")
    k.s(cx - 1.1, cx + 1.1, cy - 1.03, cy - 0.99, 2.0, 2.9, "glass")
    k.s(cx - 0.8, cx + 0.8, cy - 1.05, cy - 1.0, 1.1, 1.7, "chrome")
    k.s(cx - 0.5, cx + 0.5, cy - 0.6, cy + 2.6, 0.55, 0.85, "steel_dark")
    for x in (cx - 1.0, cx + 1.0):
        _tyre(k, (x, cy - 0.3, 0.55), axis="x", r=0.5, w=0.32)
    # Sales desk, chairs, plants, a brochure stand.
    k.s(4.0, 6.5, 2.4, 3.2, 0.18, 1.05, "wood")
    k.s(4.0, 6.5, 2.35, 3.25, 1.05, 1.1, "wall_white")
    for x in (4.6, 5.9):
        k.s(x - 0.25, x + 0.25, 1.5, 2.0, 0.18, 0.65, "steel_dark")
    for x in (x0 + 3.6, x1 - 3.6):
        _plant(k, x, -3.8)
    k.s(2.0, 2.5, -3.8, -3.6, 0.18, 1.4, "chrome")
    _finish(k, "dealer", W, H + 0.6)
    return {"role": "dealer", "width": W}


def build_depot() -> dict:
    """Transport company godown, 24 m wide: corrugated cladding on a brick
    plinth, three rolling shutters (the middle one on the bay), office
    windows, a blue gable roof with a water tank."""
    k = _new("depot")
    W, H = 24.0, 7.0
    x0, x1 = -W / 2, W / 2
    k.s(x0, x1, -HALF_D, HALF_D, 0.0, 1.2, "brick_red")                          # plinth
    k.s(x0, x1, -HALF_D + 0.02, HALF_D - 0.02, 1.2, H, "clad_grey")
    _ribs(k, x0 + 0.3, x1 - 0.3, 1.2, 5.9, 0.6, "clad_grey")
    k.s(x0, x1, FASCIA_Y, -HALF_D, 6.0, 7.4, "clad_blue")                       # company band
    k.s(x0, x1, FASCIA_Y - 0.03, FASCIA_Y, 6.12, 6.24, "wall_white")
    _shutter(k, -2.0, 2.0, 4.5)
    _shutter(k, -9.5, -6.5, 3.6)
    _shutter(k, 6.5, 9.5, 3.6)
    _bumpers(k)
    # Office windows over the right shutter and a side door.
    for x in (5.5, 7.5, 9.5):
        k.s(x - 0.7, x + 0.7, -HALF_D - 0.05, -HALF_D, 4.6, 5.5, "glass")
        k.s(x - 0.8, x + 0.8, -HALF_D - 0.12, -HALF_D, 4.5, 4.6, "wall_white")
    k.s(10.6, 11.5, -HALF_D - 0.05, -HALF_D, 0.0, 2.2, "steel_dark")
    k.s(3.2, 3.5, -HALF_D - 0.12, -HALF_D, 1.0, 1.5, "drum_red")                # extinguisher
    for x in (-4.5, 4.5):
        _tube_light(k, x, 5.2, y=-HALF_D - 0.15)
    # Gable roof (ridge along x) with a black water tank.
    pitch = math.atan2(1.2, HALF_D)
    for sgn in (-1.0, 1.0):
        k.b((W + 0.6, HALF_D / math.cos(pitch) + 0.5, 0.12), (0.0, sgn * HALF_D / 2, H + 0.6),
            "roof_blue", rot=(-sgn * pitch, 0.0, 0.0))
    for xa, xb in ((x0, x0 + 0.02), (x1 - 0.02, x1)):                             # gable ends
        for z in (H, H + 0.4, H + 0.8):
            half = HALF_D * (1.0 - (z - H) / 1.2)
            k.s(xa, xb, -half, half, z, z + 0.4, "clad_grey")
    k.c(0.75, 1.3, (-7.0, 2.0, H + 1.9), "tank_black", segs=16)
    k.s(-7.9, -6.1, 1.1, 2.9, H + 0.9, H + 1.25, "steel_dark")
    _finish(k, "depot", W, H + 1.2)
    return {"role": "depot", "width": W}


def build_dock() -> dict:
    """Freight shed with a raised loading dock, 24 m wide: an open dock door
    on the bay (seal, leveller lip, bumpers, hazard stripes, dock light), a
    closed second dock door, a personnel door and office window, a canopy."""
    k = _new("dock")
    W, H = 24.0, 7.6
    x0, x1 = -W / 2, W / 2
    DOCK_Z = 1.2                       # platform height (a truck deck)
    k.s(x0, x1, -HALF_D + 0.3, HALF_D, 0.0, DOCK_Z, "concrete")                 # platform
    k.s(x0, x1, -HALF_D, -HALF_D + 0.3, 0.0, DOCK_Z, "concrete")                # dock face
    # Front wall around the open door (x -1.75..1.75, z 1.2..4.6).
    k.s(x0, -1.75, -HALF_D, -HALF_D + 0.3, DOCK_Z, H, "clad_grey")
    k.s(1.75, x1, -HALF_D, -HALF_D + 0.3, DOCK_Z, H, "clad_grey")
    k.s(-1.75, 1.75, -HALF_D, -HALF_D + 0.3, 4.6, H, "clad_grey")
    _ribs(k, x0 + 0.3, -2.3, DOCK_Z, 6.0, 0.6, "clad_grey")
    _ribs(k, 2.3, x1 - 0.3, DOCK_Z, 6.0, 0.6, "clad_grey")
    k.s(x0, x1, HALF_D - 0.3, HALF_D, DOCK_Z, H, "clad_grey")
    for xa, xb in ((x0, x0 + 0.3), (x1 - 0.3, x1)):
        k.s(xa, xb, -HALF_D, HALF_D, DOCK_Z, H, "clad_grey")
    k.s(x0, x1, -HALF_D, HALF_D, H - 0.2, H, "clad_grey")                       # roof
    _fascia(k, x0, x1, 6.0, 7.6, "clad_blue", "hazard_yellow")
    # Dark interior seen through the door: back wall shade and rafters.
    k.s(-1.75, 1.75, HALF_D - 0.32, HALF_D - 0.3, DOCK_Z, 4.6, "floor_dark")
    k.s(-1.75, 1.75, -HALF_D + 0.3, HALF_D - 0.3, H - 0.25, H - 0.2, "floor_dark")
    # Dock seal (black pads round the door), leveller lip, bumpers.
    k.s(-2.05, -1.75, -HALF_D - 0.3, -HALF_D, DOCK_Z, 4.6, "rubber")
    k.s(1.75, 2.05, -HALF_D - 0.3, -HALF_D, DOCK_Z, 4.6, "rubber")
    k.s(-2.05, 2.05, -HALF_D - 0.3, -HALF_D, 4.3, 4.75, "rubber")
    k.s(-1.0, 1.0, -HALF_D - 0.12, -HALF_D + 0.3, DOCK_Z - 0.02, DOCK_Z, "shutter")
    _bumpers(k, z=0.7)
    # Hazard stripes down the dock face, both sides of the bumpers.
    for i in range(10):
        x = -3.0 + i * 0.6
        if abs(x + 0.15) < 1.75:
            continue
        k.b((0.25, 0.04, 1.3), (x, -HALF_D - 0.02, DOCK_Z / 2), "hazard_yellow", rot=(0.0, 0.5, 0.0))
    k.s(-3.2, 3.2, -HALF_D - 0.03, -HALF_D, DOCK_Z - 0.12, DOCK_Z, "hazard_yellow")
    # Dock light on an arm, canopy over the dock (5 m clear).
    k.s(2.4, 2.5, -HALF_D - 0.6, -HALF_D, 3.8, 3.9, "steel_dark")
    k.s(2.35, 2.55, -HALF_D - 0.75, -HALF_D - 0.55, 3.6, 3.85, "lamp")
    k.s(-4.0, 4.0, -HALF_D - 2.0, -HALF_D, 5.1, 5.3, "clad_grey")
    for x in (-3.8, 3.8):
        k.b((0.06, 2.3, 0.06), (x, -HALF_D - 1.0, 5.7), "steel_dark", rot=(-0.6, 0.0, 0.0))
    # Second (closed) dock door, personnel door with steps, office window.
    k.s(-9.0, -6.0, -HALF_D - 0.06, -HALF_D, DOCK_Z, 4.4, "shutter")
    for z in range(1, 8):
        k.s(-9.0, -6.0, -HALF_D - 0.09, -HALF_D - 0.06, DOCK_Z + z * 0.42, DOCK_Z + z * 0.42 + 0.04, "steel_dark")
    k.s(-9.4, -5.6, -HALF_D - 0.4, -HALF_D, 4.4, 4.8, "shutter")
    k.s(6.6, 7.6, -HALF_D - 0.05, -HALF_D, DOCK_Z, DOCK_Z + 2.2, "steel_dark")
    for j in range(3):
        k.s(6.4, 7.8, -HALF_D - 0.9 + j * 0.3, -HALF_D, j * 0.4, (j + 1) * 0.4, "concrete")
    k.s(8.6, 10.6, -HALF_D - 0.05, -HALF_D, DOCK_Z + 1.0, DOCK_Z + 2.2, "glass")
    # Goods on the platform just inside the door: pallets with jute sacks.
    for x in (-1.2, 0.0, 1.2):
        k.s(x - 0.5, x + 0.5, -2.8, -1.8, DOCK_Z, DOCK_Z + 0.14, "wood")
        for j in range(2):
            k.b((0.9, 0.5, 0.3), (x, -2.3 + (j - 0.5) * 0.45, DOCK_Z + 0.3 + j * 0.02), "jute", rot=(0.0, 0.0, 0.05 * (j * 2 - 1)))
        k.b((0.9, 0.5, 0.3), (x, -2.3, DOCK_Z + 0.6), "jute")
    for x in (-6.5, 6.0):
        _tube_light(k, x, 5.0, y=-HALF_D - 0.15)
    _finish(k, "dock", W, H)
    return {"role": "dock", "width": W}


BUILDERS = {"bld_yard_workshop": build_workshop, "bld_yard_dealer": build_dealer,
            "bld_yard_depot": build_depot, "bld_yard_dock": build_dock}
