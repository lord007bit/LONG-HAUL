"""LONG HAUL Stage 8 D: hero (story) landmarks and unique roadside buildings,
built headless in bpy with the yard palette (yard_buildings.py).

Landmarks (game/Assets/Landmarks, budget `landmark`: ≤ 30k tris, ≤ 2
materials), each the place a story chapter turns on (story-characters.md,
world-geography.md §6):
  lmk_sahyadri_dhaba   Sunanda's Sahyadri Dhaba at Mohol on NH65: Mangalore-
                       tiled family hall, open dining shed with charpais,
                       kitchen with tandoor and chulha, water matkas, a
                       hand pump, tulsi vrindavan, a big painted board
  lmk_datta_stall      Datta's puncture-repair and tea stall at Dharashiv on
                       NH52: tin lean-to, compressor, tube-testing tub, tyre
                       stacks, the painted-tyre "PUNCTURE" pole, tea counter
                       with stove and kettle, benches under a neem
  lmk_anwar_works      Anwar's Shaikh Motor Works in Solapur's transport
                       nagar: three-bay workshop, chain-hoist gantry, engine
                       on a stand, lathe shed, spares store, a cab on blocks
  lmk_jnpa_gate        JNPA port gate: multi-lane gate canopy with booths
                       and boom barriers, container stacks, an RTG crane,
                       boundary wall, the port authority block
  lmk_tuljapur_mandi   Tuljapur APMC market yard: arched entrance gate,
                       long trussed auction shed with grain heaps and sacks,
                       the market committee office, weighing scale
Unique roadside buildings (game/Assets/Buildings, `building_kit` ≤ 8k):
  bld_dhaba_punjabi    highway "Punjabi dhaba": big open hall, bright
                       fascia, charpais in front, tandoor
  bld_dhaba_hotel      Maharashtrian roadside "hotel": tiled veranda, lime-
                       washed walls, benches, a tea counter
  bld_fuel_<brand>     forecourt in the fictional brand's colours (bharatjyot
                       red, surya orange, narmada teal): canopy, four
                       dispensers on islands, sales kiosk, air/water post,
                       price totem, toilet block
  bld_toll_office      expressway/NH toll-plaza admin block: two storeys,
                       FASTag board, ambulance bay, crane-recovery shed
  bld_toll_office_small  state-highway toll office: tiled, single storey,
                       FASTag recharge counter, ambulance bay

Contract with the game (WorldTile.LANDMARKS / POI_VARIANTS): Blender -Y faces
the road (Godot +Z); origin on the ground at the plot centre; one palette
material; one box `-convcolonly` hull per closed block (never over aprons or
open forecourts a truck drives onto). Landmarks that replace a yard
building keep its front line at y = -HALF_D, so the drive-in bay in front
of it stays clear. SIGNS gives each building's name-board height and front.
"""
from __future__ import annotations

import math

import bpy  # type: ignore

import yard_buildings as yb  # type: ignore
from yard_buildings import HALF_D, YardKit  # type: ignore

# Name board on each building (WorldTile.BUILDING_SIGN hangs the localized
# name there): (x of the board centre, its height, y of its face).
SIGNS: dict[str, tuple[float, float, float]] = {
    "lmk_sahyadri_dhaba": (1.0, 5.6, -7.42), "lmk_datta_stall": (0.3, 3.55, -3.72),
    "lmk_anwar_works": (1.5, 6.3, -5.42), "lmk_jnpa_gate": (0.0, 8.0, -5.85), "lmk_tuljapur_mandi": (0.0, 7.7, -5.6),
    "bld_dhaba_punjabi": (0.0, 4.7, -6.33), "bld_dhaba_hotel": (0.0, 3.12, -4.87),
    "bld_fuel_bharatjyot": (0.0, 6.85, -5.05), "bld_fuel_surya": (0.0, 6.85, -5.05), "bld_fuel_narmada": (0.0, 6.85, -5.05),
    "bld_toll_office": (-2.0, 4.3, -4.07), "bld_toll_office_small": (-1.5, 3.02, -5.02),
}
FUEL_BRANDS = {"bharatjyot": "brand_red", "surya": "brand_orange", "narmada": "brand_teal"}


def _new() -> YardKit:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return YardKit({"palette": yb._material()})


def _hull(name: str, x0: float, x1: float, y0: float, y1: float, h: float) -> None:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=((x0 + x1) / 2, (y0 + y1) / 2, h / 2))
    o = bpy.context.active_object
    o.scale = (x1 - x0, y1 - y0, h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.name = name + "-convcolonly"
    o.data.name = name + "_mesh"


def _finish(k: YardKit, name: str, hulls: list[tuple[float, float, float, float, float]]) -> None:
    k.join("body", f"{name}_body")
    for i, h in enumerate(hulls):
        _hull(f"{name}_hull{i if i else ''}", *h)


# ------------------------------------------------------------------ parts
def gable(k: YardKit, x0, x1, y0, y1, z_eave, rise, cell, ribs: str | None = None, over=0.35) -> None:
    """Gable roof, ridge along X at the plot's mid-depth; `ribs` adds tile
    courses / corrugation strips down each slope."""
    hd = (y1 - y0) / 2 + over
    a = math.atan2(rise, hd)
    L = math.hypot(hd, rise)
    yc = (y0 + y1) / 2
    for s in (-1, 1):
        c = (yc + s * hd / 2, z_eave + rise / 2)
        k.b((x1 - x0 + 2 * over, L, 0.07), ((x0 + x1) / 2, c[0], c[1]), cell, rot=(-s * a, 0.0, 0.0))
        if ribs:
            n = max(2, int(L / 0.45))
            for i in range(1, n):
                t = i / n
                yy = yc + s * hd * t
                zz = z_eave + rise * (1 - t) + 0.05
                k.b((x1 - x0 + 2 * over, 0.05, 0.035), ((x0 + x1) / 2, yy, zz), ribs, rot=(-s * a, 0.0, 0.0))
    k.b((x1 - x0 + 2 * over, 0.18, 0.12), ((x0 + x1) / 2, yc, z_eave + rise + 0.03), ribs or cell)


def mono(k: YardKit, x0, x1, y0, y1, z_hi, z_lo, cell, ribs: str | None = None) -> None:
    """Lean-to roof from y0 (height z_hi) to y1 (height z_lo); either end
    may be the higher one."""
    d = y1 - y0
    a = math.atan2(z_hi - z_lo, d)
    L = math.hypot(d, z_hi - z_lo)
    k.b((x1 - x0, L, 0.06), ((x0 + x1) / 2, (y0 + y1) / 2, (z_hi + z_lo) / 2), cell, rot=(-a, 0.0, 0.0))
    if ribs:
        n = max(2, int((x1 - x0) / 0.5))
        for i in range(n + 1):
            x = x0 + (x1 - x0) * i / n
            k.b((0.05, L, 0.03), (x, (y0 + y1) / 2, (z_hi + z_lo) / 2 + 0.04), ribs, rot=(-a, 0.0, 0.0))


def walls(k: YardKit, x0, x1, y0, y1, h, cell, t=0.23, plinth="concrete") -> None:
    k.s(x0, x1, y0, y0 + t, 0.0, h, cell)
    k.s(x0, x1, y1 - t, y1, 0.0, h, cell)
    k.s(x0, x0 + t, y0, y1, 0.0, h, cell)
    k.s(x1 - t, x1, y0, y1, 0.0, h, cell)
    k.s(x0 - 0.05, x1 + 0.05, y0 - 0.05, y1 + 0.05, 0.0, 0.45, plinth)


def window(k: YardKit, x, y, z, w=1.2, h=1.2, grill=True) -> None:
    """Window on a wall facing -Y: frame, glass, iron grill bars, sunshade."""
    k.s(x - w / 2 - 0.08, x + w / 2 + 0.08, y - 0.06, y, z - 0.08, z + h + 0.08, "wall_white")
    k.s(x - w / 2, x + w / 2, y - 0.08, y - 0.04, z, z + h, "glass")
    if grill:
        for i in range(1, 6):
            xx = x - w / 2 + w * i / 6
            k.s(xx - 0.012, xx + 0.012, y - 0.12, y - 0.08, z, z + h, "steel_dark")
    k.s(x - w / 2 - 0.2, x + w / 2 + 0.2, y - 0.5, y, z + h + 0.12, z + h + 0.2, "concrete")


def door(k: YardKit, x, y, w=1.0, h=2.1, cell="wood") -> None:
    k.s(x - w / 2 - 0.08, x + w / 2 + 0.08, y - 0.06, y, 0.0, h + 0.08, "wall_white")
    k.s(x - w / 2, x + w / 2, y - 0.09, y - 0.05, 0.05, h, cell)
    k.s(x + w / 2 - 0.18, x + w / 2 - 0.1, y - 0.13, y - 0.09, 1.0, 1.1, "chrome")


def post(k: YardKit, x, y, h, cell="steel_dark", w=0.15) -> None:
    k.b((w, w, h), (x, y, h / 2), cell)


def charpai(k: YardKit, x, y, rot=0.0) -> None:
    c, s = math.cos(rot), math.sin(rot)

    def p(dx, dy):
        return (x + dx * c - dy * s, y + dx * s + dy * c)
    for dx in (-0.9, 0.9):
        for dy in (-0.42, 0.42):
            px, py = p(dx, dy)
            k.c(0.04, 0.42, (px, py, 0.21), "wood", segs=6)
    k.b((1.9, 0.94, 0.06), (x, y, 0.43), "wood", rot=(0.0, 0.0, rot))
    k.b((1.78, 0.82, 0.04), (x, y, 0.46), "charpai_rope", rot=(0.0, 0.0, rot))


def matka_stand(k: YardKit, x, y) -> None:
    k.s(x - 0.9, x + 0.9, y - 0.3, y + 0.3, 0.0, 0.7, "concrete")
    for i in range(3):
        xx = x - 0.55 + i * 0.55
        k.c(0.2, 0.36, (xx, y, 0.88), "terracotta", segs=12)
        k.c(0.1, 0.08, (xx, y, 1.1), "terracotta", segs=10)


def tandoor(k: YardKit, x, y) -> None:
    k.c(0.45, 0.85, (x, y, 0.42), "terracotta", segs=16)
    k.c(0.22, 0.05, (x, y, 0.86), "tank_black", segs=12)


def chulha(k: YardKit, x, y) -> None:
    k.s(x - 0.5, x + 0.5, y - 0.3, y + 0.3, 0.0, 0.45, "brick_red")
    k.c(0.3, 0.32, (x, y, 0.62), "steel_dark", segs=12)


def tyre(k: YardKit, centre, axis="z", r=0.5, w=0.3) -> None:
    yb._tyre(k, centre, axis=axis, r=r, w=w)


def tyre_stack(k: YardKit, x, y, n=4, r=0.5) -> None:
    for i in range(n):
        tyre(k, (x, y, 0.16 + i * 0.31), "z", r=r)


def drum(k: YardKit, x, y, cell="drum_blue") -> None:
    k.c(0.29, 0.88, (x, y, 0.44), cell, segs=14)
    k.c(0.3, 0.04, (x, y, 0.3), "steel_dark", segs=14)
    k.c(0.3, 0.04, (x, y, 0.62), "steel_dark", segs=14)


def sack_pile(k: YardKit, x, y, nx=4, ny=3, nz=3) -> None:
    for iz in range(nz):
        for ix in range(nx - iz):
            for iy in range(ny):
                k.b((0.82, 0.52, 0.3), (x + (ix - (nx - iz - 1) / 2) * 0.86, y + (iy - (ny - 1) / 2) * 0.56, 0.16 + iz * 0.31),
                    "sack_white" if (ix + iy + iz) % 3 else "jute")


def neem(k: YardKit, x, y, h=6.5) -> None:
    k.c(0.22, h * 0.5, (x, y, h * 0.25), "wood", segs=8)
    for dx, dy, dz, s in ((0, 0, 0.62, 3.2), (1.0, 0.4, 0.55, 2.2), (-0.9, -0.5, 0.57, 2.4), (0.2, -1.0, 0.7, 2.0)):
        k.b((s, s, s * 0.7), (x + dx, y + dy, h * dz + s * 0.2), "leaf_green", rot=(0.3, 0.2, dx))


def toran(k: YardKit, x0, x1, y, z) -> None:
    n = int((x1 - x0) / 0.32)
    for i in range(n + 1):
        x = x0 + i * (x1 - x0) / n
        sag = 0.18 * math.sin(math.pi * i / n)
        k.b((0.13, 0.13, 0.13), (x, y, z - sag), "marigold")
        if i % 2 == 0:
            k.b((0.07, 0.02, 0.26), (x + 0.16, y, z - sag - 0.2), "leaf_green", rot=(0.0, 0.25, 0.0))


def board(k: YardKit, x0, x1, y, z0, z1, cell, border="sign_yellow", legs=True) -> None:
    """Painted name board (WorldTile writes the name on it): panel with a
    border, on two steel legs when free-standing."""
    k.s(x0, x1, y, y + 0.08, z0, z1, border)
    k.s(x0 + 0.12, x1 - 0.12, y - 0.02, y, z0 + 0.12, z1 - 0.12, cell)
    if legs:
        for x in (x0 + 0.4, x1 - 0.4):
            k.s(x - 0.07, x + 0.07, y + 0.08, y + 0.22, 0.0, z0, "steel_dark")


def flag(k: YardKit, x, y, h=5.0, cell="saffron") -> None:
    k.c(0.03, h, (x, y, h / 2), "wood", segs=6)
    k.b((0.02, 0.9, 0.6), (x, y + 0.45, h - 0.35), cell, rot=(0.0, 0.0, 0.0))


def tulsi(k: YardKit, x, y) -> None:
    k.s(x - 0.35, x + 0.35, y - 0.35, y + 0.35, 0.0, 0.9, "lime_wash")
    k.s(x - 0.4, x + 0.4, y - 0.4, y + 0.4, 0.9, 1.0, "terracotta")
    k.b((0.5, 0.5, 0.45), (x, y, 1.25), "leaf_green", rot=(0.0, 0.0, 0.7))


def hand_pump(k: YardKit, x, y) -> None:
    k.s(x - 0.6, x + 0.6, y - 0.6, y + 0.6, 0.0, 0.1, "concrete")
    k.c(0.07, 0.95, (x, y, 0.55), "sign_blue", segs=8)
    k.beam("body", (x, y, 1.0), (x + 0.65, y, 1.15), 0.05, "steel_dark")
    k.beam("body", (x, y, 0.75), (x, y - 0.32, 0.62), 0.05, "sign_blue")


def bench(k: YardKit, x, y, L=1.8, rot=0.0) -> None:
    k.b((L, 0.36, 0.05), (x, y, 0.45), "wood", rot=(0.0, 0.0, rot))
    for d in (-L / 2 + 0.15, L / 2 - 0.15):
        k.b((0.05, 0.32, 0.43), (x + d * math.cos(rot), y + d * math.sin(rot), 0.215), "steel_dark", rot=(0.0, 0.0, rot))


def truss_shed(k: YardKit, x0, x1, y0, y1, h, bay=5.0, roof="roof_tin", rise=1.6) -> None:
    """Open steel shed: column rows along the long sides, trusses across,
    gable roof with corrugation ribs."""
    n = max(1, round((x1 - x0) / bay))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        for y in (y0, y1):
            post(k, x, y, h, w=0.25)
        yc = (y0 + y1) / 2
        k.beam("body", (x, y0, h), (x, y1, h), 0.12, "steel_dark")
        k.beam("body", (x, y0, h), (x, yc, h + rise), 0.1, "steel_dark")
        k.beam("body", (x, y1, h), (x, yc, h + rise), 0.1, "steel_dark")
        for t in (0.25, 0.5, 0.75):
            k.beam("body", (x, y0 + (yc - y0) * t * 2 if t <= 0.5 else yc + (y1 - yc) * (t - 0.5) * 2, h),
                   (x, y0 + (yc - y0) * t * 2 if t <= 0.5 else yc + (y1 - yc) * (t - 0.5) * 2,
                    h + rise * (1 - abs(2 * t - 1))), 0.06, "steel_dark")
    gable(k, x0, x1, y0, y1, h, rise, roof, ribs="steel_dark" if roof != "tile_roof" else "brick_red", over=0.6)


def container(k: YardKit, x, y, z, cell, L=6.06, rot=0.0) -> None:
    """ISO box with corrugation ribs, corner castings and door bars."""
    W, H = 2.44, 2.59
    k.b((L, W, H), (x, y, z + H / 2), cell, rot=(0.0, 0.0, rot))
    c, s = math.cos(rot), math.sin(rot)
    n = int(L / 0.6)
    for i in range(n + 1):
        d = -L / 2 + L * i / n
        for side in (-1, 1):
            k.b((0.08, 0.04, H - 0.2), (x + d * c - side * (W / 2 + 0.02) * s, y + d * s + side * (W / 2 + 0.02) * c, z + H / 2),
                cell, rot=(0.0, 0.0, rot))
    for dl in (-L / 2, L / 2):
        for dw in (-W / 2, W / 2):
            for dz in (0.08, H - 0.08):
                k.b((0.18, 0.18, 0.16), (x + dl * c - dw * s, y + dl * s + dw * c, z + dz), "steel_dark", rot=(0.0, 0.0, rot))


# --------------------------------------------------------------- landmarks
def build_sahyadri_dhaba() -> dict:
    """Sunanda's Sahyadri Dhaba (Mohol, NH65): 30 m frontage. Family hall
    (closed, tiled) on the left, open dining shed in the middle, kitchen block
    on the right, truck parking apron in front of it all."""
    k = _new()
    N = "lmk_sahyadri_dhaba"
    # Family hall: lime-washed, Mangalore-tiled, windows with sunshades.
    hx0, hx1, hy0, hy1 = -15.0, -5.0, -5.5, 5.5
    walls(k, hx0, hx1, hy0, hy1, 3.6, "lime_wash")
    gable(k, hx0, hx1, hy0, hy1, 3.6, 1.9, "tile_roof", ribs="brick_red")
    for x in (-13.2, -10.0, -7.0):
        window(k, x, hy0, 1.0)
    door(k, -8.6, hy0, w=1.4, cell="wall_green")
    k.s(hx0, hx1, hy0 - 0.02, hy0, 0.45, 0.75, "wall_green")   # painted dado band
    # Veranda along the hall front: wooden posts, tiled lean-to.
    for x in (-14.6, -12.0, -9.4, -6.8, -5.4):
        k.c(0.11, 3.0, (x, hy0 - 2.2, 1.5), "wood", segs=8)
    mono(k, hx0, hx1, hy0 - 2.5, hy0 + 0.2, 2.9, 3.5, "tile_roof", ribs="brick_red")
    k.s(hx0, hx1, hy0 - 2.5, hy0, 0.0, 0.3, "floor_tile")
    # Open dining shed: steel trusses, tin roof, charpais and tables.
    truss_shed(k, -4.6, 6.4, -6.0, 5.0, 3.4, bay=3.7, roof="roof_tin", rise=1.4)
    k.s(-4.6, 6.4, -6.0, 5.0, 0.0, 0.15, "concrete")
    for i, x in enumerate((-3.2, -0.6, 2.0, 4.6)):
        for j, y in enumerate((-3.8, -0.6, 2.6)):
            charpai(k, x, y, rot=math.pi / 2)
            if j < 2:
                k.b((0.5, 1.1, 0.06), (x + 0.9, y, 0.62), "wood")   # the plank laid across for thalis
                k.b((0.08, 0.08, 0.6), (x + 0.9, y, 0.3), "steel_dark")
    # Kitchen block: brick, smoke-stained, tandoor and chulha in front.
    kx0, kx1 = 6.8, 14.8
    walls(k, kx0, kx1, -3.5, 5.0, 3.2, "brick_red")
    gable(k, kx0, kx1, -3.5, 5.0, 3.2, 1.2, "roof_tin", ribs="steel_dark")
    k.s(kx0 + 0.6, kx1 - 0.6, -3.62, -3.5, 1.0, 2.0, "steel_dark")      # serving hatch
    k.s(kx0 + 0.6, kx1 - 0.6, -4.3, -3.5, 0.9, 1.0, "concrete")        # counter
    for i in range(6):
        k.c(0.2, 0.3, (kx0 + 1.2 + i * 1.1, -3.9, 1.15), "chrome", segs=12)  # degchis on the counter
    tandoor(k, 9.2, -5.3)
    chulha(k, 11.4, -5.2)
    chulha(k, 13.0, -5.2)
    k.c(0.18, 3.0, (14.2, 4.0, 4.4), "tank_black", segs=10)                # chimney
    k.c(0.55, 1.1, (12.8, 3.6, 4.0 + 0.55), "tank_black", segs=14)         # Sintex tank on the roof
    # Water point, hand pump, tulsi, neem, flags, toran.
    matka_stand(k, -3.0, -7.4)
    hand_pump(k, 16.2, -6.5)
    tulsi(k, -16.6, -7.5)
    neem(k, 17.5, 3.5, h=7.5)
    neem(k, -17.2, 4.0, h=6.8)
    toran(k, -4.4, 6.2, -6.2, 3.2)
    flag(k, -15.4, -8.2)
    # The big board on a frame over the shed front (WorldTile writes the name).
    board(k, -6.0, 8.0, -7.4, 4.7, 6.5, "sign_red", border="sign_yellow", legs=False)
    for x in (-5.6, 7.6):
        k.s(x - 0.08, x + 0.08, -7.32, -7.12, 0.0, 4.7, "steel_dark")
    # Wash basin row and a parked cycle of drums by the kitchen.
    k.s(15.2, 16.4, -2.0, 2.0, 0.0, 0.85, "concrete")
    for y in (-1.4, 0.0, 1.4):
        k.c(0.2, 0.08, (15.8, y, 0.9), "floor_tile", segs=12)
    drum(k, 15.8, 4.0)
    drum(k, 15.8, 4.7, "drum_red")
    _finish(k, N, [(hx0, hx1, hy0, hy1, 5.5), (kx0, kx1, -3.5, 5.0, 4.4)])
    return {"w": 36.0, "d": 16.0}


def build_datta_stall() -> dict:
    """Datta's puncture repair and tea stall (Dharashiv, NH52): 12 m tin
    lean-to on a brick back wall, open to the road."""
    k = _new()
    N = "lmk_datta_stall"
    x0, x1, y0, y1 = -6.0, 6.0, -3.2, 2.6
    k.s(x0, x1, y1 - 0.23, y1, 0.0, 3.2, "brick_red")
    k.s(x0, x0 + 0.23, -1.0, y1, 0.0, 3.0, "brick_red")
    k.s(x0, x1, y0, y1, 0.0, 0.12, "floor_dark")
    for x in (x0 + 0.2, -2.0, 2.0, x1 - 0.2):
        post(k, x, y0 + 0.2, 2.8, w=0.1)
    mono(k, x0 - 0.3, x1 + 0.3, y0 - 0.4, y1 + 0.2, 2.7, 3.3, "roof_tin", ribs="steel_dark")
    # Repair side (left): compressor, tube-testing tub, tyres, tools.
    k.c(0.32, 1.2, (-4.6, 1.6, 0.55), "drum_red", axis="x", segs=14)    # compressor receiver
    k.s(-5.3, -3.9, 1.3, 1.9, 0.0, 0.25, "steel_dark")
    k.b((0.4, 0.35, 0.35), (-4.3, 1.6, 1.25), "steel_dark")            # motor
    k.c(0.12, 0.12, (-4.75, 1.6, 1.25), "chrome", axis="x", segs=10)
    k.beam("body", (-4.0, 1.4, 0.6), (-2.6, -1.4, 0.05), 0.03, "rubber")  # air hose on the floor
    k.s(-3.2, -1.8, 0.4, 1.4, 0.0, 0.55, "steel_dark")                 # tub
    k.s(-3.1, -1.9, 0.5, 1.3, 0.5, 0.52, "glass")                      # water
    tyre_stack(k, -5.2, -1.8, n=5)
    tyre_stack(k, -4.1, -2.3, n=3, r=0.55)
    tyre(k, (-1.4, 2.25, 0.55), "y", r=0.55)                            # leaning on the wall
    k.s(-2.6, -1.2, 2.25, 2.37, 1.2, 2.2, "wood")                       # tool board
    for i in range(5):
        k.s(-2.5 + i * 0.28, -2.45 + i * 0.28, 2.2, 2.25, 1.35, 2.0, "steel_dark")
    k.s(-1.0, 0.0, 1.4, 2.3, 0.0, 0.85, "wood")                         # work bench
    k.b((0.18, 0.18, 0.18), (-0.5, 1.8, 0.94), "steel_dark")           # vice
    # The painted-tyre "PUNCTURE" pole at the road edge.
    k.c(0.05, 3.4, (-5.6, -4.6, 1.7), "steel_dark", segs=8)
    tyre(k, (-5.6, -4.6, 3.1), "y", r=0.45, w=0.22)
    k.c(0.3, 0.24, (-5.6, -4.6, 3.1), "sign_red", axis="y", segs=12)
    k.s(-6.2, -5.0, -4.7, -4.62, 2.25, 2.65, "sign_yellow")             # small plate under it
    # Tea side (right): counter, stove, kettle, glasses, biscuit jars, benches.
    k.s(1.0, 4.2, -2.4, -1.6, 0.0, 1.0, "wall_green")
    k.s(0.95, 4.25, -2.45, -1.55, 1.0, 1.05, "steel_dark")
    k.c(0.22, 0.1, (1.7, -2.0, 1.1), "steel_dark", segs=12)             # stove
    k.c(0.16, 0.26, (1.7, -2.0, 1.28), "chrome", segs=12)               # kettle
    k.beam("body", (1.84, -2.0, 1.34), (2.02, -2.0, 1.42), 0.025, "chrome")
    for i in range(6):
        k.c(0.035, 0.1, (2.4 + i * 0.12, -2.1, 1.1), "glass", segs=8)
    for i in range(4):
        k.c(0.1, 0.28, (3.1 + i * 0.25, -1.75, 1.19), "glass", segs=10)
        k.c(0.105, 0.05, (3.1 + i * 0.25, -1.75, 1.35), "sign_red", segs=10)
    bench(k, 2.6, -4.2, L=2.2)
    bench(k, 5.0, -2.6, L=2.0, rot=math.pi / 2)
    k.c(0.5, 0.05, (4.8, 1.5, 0.75), "steel_dark", segs=14)             # table
    k.c(0.05, 0.75, (4.8, 1.5, 0.37), "steel_dark", segs=6)
    k.c(0.22, 0.6, (5.5, 2.0, 0.3), "terracotta", segs=12)               # matka
    # The board over the stall front (WorldTile writes the name).
    board(k, -3.0, 3.6, -3.7, 3.0, 4.1, "sign_blue", border="sign_yellow", legs=False)
    for x in (-2.6, 3.2):
        k.s(x - 0.06, x + 0.06, -3.62, -3.45, 2.8, 3.0, "steel_dark")
    neem(k, 8.0, -1.0, h=7.0)
    flag(k, 6.2, 2.2, h=4.0)
    _finish(k, N, [(x0, x1, y1 - 0.3, y1, 3.3)])
    return {"w": 16.0, "d": 8.0}


def build_anwar_works() -> dict:
    """Shaikh Motor Works (Solapur transport nagar): three open bays with a
    chain-hoist gantry, lathe shed and office/stores. Front line at -HALF_D
    (replaces the yard building)."""
    k = _new()
    N = "lmk_anwar_works"
    x0, x1, y0, y1, H = -16.0, 12.0, -HALF_D, HALF_D, 6.0
    k.s(x0, x1, y1 - 0.25, y1, 0.0, H, "clad_blue")
    k.s(x0, x0 + 0.25, y0, y1, 0.0, H, "clad_blue")
    for x in (-16.0, -10.0, -4.0, 2.0, 8.0):
        post(k, x + 0.12, y0 + 0.15, H, w=0.3)
    gable(k, x0, x1, y0, y1, H, 1.5, "roof_blue", ribs="steel_dark", over=0.5)
    k.s(x0, x1, y0, y1, 0.0, 0.1, "floor_dark")
    # Gantry with a chain hoist over the middle bay.
    for x in (-3.4, 1.4):
        k.s(x - 0.15, x + 0.15, -3.0, -2.7, 0.0, 5.0, "crane_yellow")
        k.s(x - 0.15, x + 0.15, 3.0, 3.3, 0.0, 5.0, "crane_yellow")
    k.s(-3.6, 1.6, -0.2, 0.2, 5.0, 5.35, "crane_yellow")
    k.s(-1.2, -0.6, -0.25, 0.25, 4.6, 5.0, "steel_dark")
    k.beam("body", (-0.9, 0.0, 4.6), (-0.9, 0.0, 2.4), 0.04, "steel_dark")
    k.b((0.9, 0.7, 0.75), (-0.9, 0.0, 1.9), "drum_blue")                 # engine on the hook
    # Engine on a stand, cab on blocks in bay 1, axle on trestles.
    k.s(-14.6, -13.2, -1.5, 0.0, 0.0, 0.7, "steel_dark")
    k.b((1.1, 0.8, 0.8), (-13.9, -0.75, 1.1), "drum_red")
    k.s(-13.0, -7.4, 0.5, 3.6, 0.0, 0.4, "wood")                          # blocks
    k.s(-12.8, -7.6, 0.6, 3.5, 0.4, 2.9, "paint_cab")                     # stripped cab shell
    k.s(-12.85, -7.55, 0.4, 0.6, 1.5, 2.6, "glass")
    k.s(-6.6, -5.0, -3.0, 3.0, 0.0, 0.8, "steel_dark")
    k.c(0.12, 5.4, (-5.8, 0.0, 0.95), "steel_dark", axis="y", segs=10)
    tyre(k, (-5.8, -2.8, 0.95), "y", r=0.52)
    tyre(k, (-5.8, 2.8, 0.95), "y", r=0.52)
    # Lathe and benches along the back wall.
    k.s(3.0, 5.6, 3.8, 4.6, 0.0, 1.0, "drum_blue")
    k.c(0.18, 0.4, (3.4, 4.2, 1.25), "chrome", axis="x", segs=12)
    for x in (6.5, 9.0):
        k.s(x, x + 2.0, 4.0, 4.8, 0.0, 0.9, "wood")
    k.s(5.6, 11.6, 4.75, 4.85, 1.2, 2.6, "wood")                          # tool board
    for x in (-15.2, -14.4, 10.8):
        drum(k, x, 4.2, "drum_blue" if x < 0 else "drum_red")
    tyre_stack(k, 10.8, -3.6, n=6)
    tyre_stack(k, 9.6, -3.9, n=4)
    # Office and stores (right, closed) with a fascia and the name board.
    ox0 = 12.0
    walls(k, ox0, ox0 + 7.0, y0, y1, 4.4, "wall_cream")
    gable(k, ox0, ox0 + 7.0, y0, y1, 4.4, 1.0, "roof_tin", ribs="steel_dark")
    window(k, ox0 + 2.0, y0, 1.1, w=1.6)
    door(k, ox0 + 5.0, y0, w=1.1, cell="shutter")
    k.s(x0, ox0 + 7.0, -5.42, -HALF_D, 5.4, 7.2, "sign_green")           # fascia
    k.s(x0, ox0 + 7.0, -5.45, -5.42, 5.5, 5.62, "sign_yellow")
    toran(k, -3.8, 1.8, -5.6, 5.3)
    yb._tube_light(k, -9.0, 5.6)
    yb._tube_light(k, -1.0, 5.6)
    yb._tube_light(k, 5.0, 5.6)
    _finish(k, N, [(ox0, ox0 + 7.0, y0, y1, 5.4), (x0, x1, y1 - 0.4, y1, H)])
    return {"w": 35.0, "d": 10.2}


def build_jnpa_gate() -> dict:
    """JNPA port gate: a 30 m gate canopy with four booths and boom barriers
    over the entry lanes (the drive-in bay is the middle lane, x = 0), the
    port authority block, boundary wall, container stacks and an RTG."""
    k = _new()
    N = "lmk_jnpa_gate"
    # Gate canopy: deep fascia on columns, booths on islands between lanes.
    cx0, cx1, cy0, cy1, ch = -15.0, 15.0, -5.5, 2.0, 6.6
    for x in (-15.0, -7.4, 7.4, 15.0):
        for y in (cy0 + 0.4, cy1 - 0.4):
            k.c(0.3, ch, (x, y, ch / 2), "wall_white", segs=12)
    k.s(cx0 - 0.4, cx1 + 0.4, cy0, cy1, ch, ch + 0.5, "wall_white")
    k.s(cx0 - 0.4, cx1 + 0.4, cy0 - 0.35, cy0, ch - 0.4, ch + 2.6, "sign_blue")  # fascia
    k.s(cx0 - 0.4, cx1 + 0.4, cy0 - 0.38, cy0 - 0.35, ch - 0.25, ch - 0.1, "sign_yellow")
    for x in (-7.4, -2.6, 2.6, 7.4):
        k.s(x - 0.9, x + 0.9, -4.6, 1.2, 0.0, 0.25, "hazard_yellow")    # island kerb
        k.s(x - 0.7, x + 0.7, -2.8, -0.6, 0.25, 2.8, "wall_white")      # booth
        k.s(x - 0.72, x + 0.72, -2.84, -2.8, 1.2, 2.3, "glass")
        k.s(x - 0.75, x + 0.75, -2.9, -0.5, 2.8, 2.95, "sign_blue")
        k.s(x + 0.5, x + 0.8, -3.6, -3.3, 0.25, 1.2, "steel_dark")     # barrier post
        k.s(x - 1.6, x + 0.8, -3.55, -3.35, 1.05, 1.15, "sign_red")     # boom
        for i in range(4):
            k.s(x - 1.4 + i * 0.6, x - 1.1 + i * 0.6, -3.56, -3.34, 1.04, 1.16, "wall_white")
        k.s(x - 0.25, x + 0.25, -4.4, -4.1, 0.25, 1.5, "steel_dark")    # RFID reader
        k.s(x - 0.3, x + 0.3, -4.45, -4.4, 1.2, 1.5, "lamp")
    # Port authority block (left), boundary wall, watch tower.
    walls(k, -26.0, -16.5, -5.0, 6.0, 7.2, "wall_white")
    for z in (1.0, 4.2):
        for x in (-24.4, -21.6, -18.8):
            window(k, x, -5.0, z, w=1.6, h=1.6, grill=False)
    k.s(-26.2, -16.3, -5.2, 6.2, 7.2, 7.5, "concrete")
    k.s(-26.0, -16.5, -5.25, -5.0, 7.5, 8.5, "sign_blue")
    k.s(16.0, 40.0, 1.6, 1.9, 0.0, 2.6, "wall_white")
    k.s(-40.0, -26.0, 5.6, 5.9, 0.0, 2.6, "wall_white")
    for x in range(17, 40, 3):
        k.s(x - 0.04, x + 0.04, 1.55, 1.95, 2.6, 3.3, "steel_dark")     # fence spikes
    k.s(17.0, 19.0, -1.0, 1.0, 0.0, 6.0, "concrete")                     # watch tower
    k.s(16.6, 19.4, -1.4, 1.4, 6.0, 6.2, "concrete")
    k.s(16.8, 19.2, -1.2, 1.2, 6.2, 7.4, "glass")
    k.s(16.6, 19.4, -1.4, 1.4, 7.4, 7.6, "concrete")
    # Container stacks behind the gate, an RTG crane over one row.
    cells = ["cont_orange", "cont_green", "cont_white", "cont_maroon", "sign_blue", "cont_white", "cont_orange"]
    i = 0
    for row, y in enumerate((9.0, 12.0, 15.0, 22.0, 25.0)):
        for x in (-30.0, -22.0, -14.0, 14.0, 22.0, 30.0):
            for z in range(1 + (row + int(x)) % 3):
                container(k, x, y, z * 2.6, cells[i % len(cells)], L=6.06 if (i % 3) else 12.19)
                i += 1
    for x in (-36.0, 36.0):
        for y in (7.0, 18.0):
            k.s(x - 0.5, x + 0.5, y - 0.5, y + 0.5, 0.0, 18.0, "crane_yellow")
        k.s(x - 0.7, x + 0.7, 6.5, 18.5, 18.0, 19.4, "crane_yellow")
        tyre(k, (x, 7.0, 0.6), "x", r=0.6, w=0.5)
        tyre(k, (x, 18.0, 0.6), "x", r=0.6, w=0.5)
    k.s(-36.7, 36.7, 6.5, 7.5, 18.4, 19.4, "crane_yellow")
    k.s(-36.7, 36.7, 17.5, 18.5, 18.4, 19.4, "crane_yellow")
    k.s(-6.0, -2.0, 6.0, 19.0, 19.4, 20.6, "crane_yellow")                # trolley
    k.s(-5.0, -3.0, 11.0, 13.0, 16.0, 19.4, "steel_dark")                 # spreader cables
    k.s(-6.2, -1.8, 9.8, 14.2, 15.6, 16.0, "crane_yellow")                # spreader
    for x in (-12.0, 12.0):
        k.c(0.12, 9.0, (x, -6.2, 4.5), "steel_dark", segs=8)               # high-mast lights
        k.s(x - 0.8, x + 0.8, -6.5, -5.9, 9.0, 9.6, "lamp")
    flag(k, -27.5, -6.0, h=9.0, cell="saffron")
    _finish(k, N, [(-26.0, -16.5, -5.0, 6.0, 8.5)])
    return {"w": 80.0, "d": 32.0}


def build_tuljapur_mandi() -> dict:
    """Tuljapur APMC market yard: entrance arch, a 36 m auction shed with
    grain heaps and sacks, the market committee office and a platform
    scale. Front line at -HALF_D; the drive-in bay passes under the arch."""
    k = _new()
    N = "lmk_tuljapur_mandi"
    # Entrance arch over the bay: two pylons with a curved top beam.
    for x in (-3.6, 3.6):
        k.s(x - 0.6, x + 0.6, -5.7, -4.5, 0.0, 6.4, "wall_cream")
        k.s(x - 0.7, x + 0.7, -5.8, -4.4, 0.0, 0.8, "terracotta")
        k.b((1.3, 1.3, 0.5), (x, -5.1, 6.65), "saffron")
        k.c(0.35, 0.6, (x, -5.1, 7.2), "saffron", segs=12)
    for i in range(14):
        t0, t1 = i / 14, (i + 1) / 14
        xa, xb = -3.0 + 6.0 * t0, -3.0 + 6.0 * t1
        za, zb = 6.2 + 1.0 * math.sin(math.pi * t0), 6.2 + 1.0 * math.sin(math.pi * t1)
        k.beam("body", (xa, -5.1, za), (xb, -5.1, zb), 0.5, "wall_cream")
    k.s(-3.0, 3.0, -5.6, -5.35, 6.9, 8.5, "sign_green")                    # name panel
    k.s(-3.05, 3.05, -5.65, -5.6, 6.95, 7.05, "sign_yellow")
    # Boundary wall from the arch, painted with the APMC band.
    for s in (-1, 1):
        k.s(s * 4.2 if s > 0 else -24.0, 24.0 if s > 0 else -4.2, -5.2, -4.95, 0.0, 2.0, "wall_cream")
        k.s(s * 4.2 if s > 0 else -24.0, 24.0 if s > 0 else -4.2, -5.25, -5.2, 1.2, 1.5, "sign_green")
    # Auction shed (open, trussed) with grain heaps and sack rows.
    truss_shed(k, -18.0, 18.0, 1.0, 13.0, 5.0, bay=6.0, roof="roof_tin", rise=1.8)
    k.s(-18.5, 18.5, 0.5, 13.5, 0.0, 0.6, "concrete")                     # raised platform
    for x in (-13.0, -5.0, 3.0, 11.0):
        k.c(1.8, 0.9, (x, 4.5, 1.05), "jute", segs=14)                    # loose grain heaps
        k.c(1.0, 0.5, (x, 4.5, 1.7), "jute", segs=12)
        sack_pile(k, x, 10.0, nx=5, ny=2, nz=3)
    for x in (-9.0, 7.0):
        k.s(x - 1.0, x + 1.0, 7.0, 7.8, 0.6, 1.4, "wood")                 # auction desk
    # Market committee office (right), with the weighing platform beside it.
    walls(k, 8.0, 18.0, -3.6, 0.2, 3.6, "wall_cream")
    k.s(7.8, 18.2, -3.8, 0.4, 3.6, 3.8, "concrete")
    for x in (10.0, 13.0, 16.0):
        window(k, x, -3.6, 1.0, w=1.3)
    door(k, 8.9, -3.6, w=1.0, cell="sign_green")
    k.s(-15.0, -6.0, -3.2, -0.2, 0.0, 0.18, "steel_dark")                 # weighbridge platform
    k.s(-16.6, -15.2, -2.6, -0.8, 0.0, 2.6, "wall_white")                 # scale cabin
    k.s(-16.62, -15.18, -2.62, -2.58, 1.2, 2.0, "glass")
    flag(k, 17.0, -4.8, h=7.0)
    neem(k, -21.0, -1.0, h=7.5)
    neem(k, 21.0, -1.5, h=6.8)
    for x in (-10.0, 0.0, 10.0):
        drum(k, x, 13.8, "drum_blue")
    _finish(k, N, [(8.0, 18.0, -3.6, 0.2, 3.8)])
    return {"w": 48.0, "d": 20.0}


# ----------------------------------------------------- roadside variants
def build_dhaba_punjabi() -> dict:
    """Highway Punjabi dhaba: 18 m open hall under a tin roof on painted
    columns, a bright fascia, kitchen at the back, charpais in front."""
    k = _new()
    N = "bld_dhaba_punjabi"
    x0, x1, y0, y1 = -9.0, 9.0, -5.0, 4.5
    k.s(x0, x1, y0, y1, 0.0, 0.2, "floor_tile")
    for x in (-9.0, -4.5, 0.0, 4.5, 9.0):
        k.c(0.18, 3.6, (x, y0 + 0.3, 1.8), "saffron", segs=10)
    k.s(x0, x1, y1 - 3.0, y1, 0.0, 3.6, "brick_red")                       # kitchen block
    k.s(x0 + 1.0, x1 - 1.0, y1 - 3.02, y1 - 3.0, 1.0, 1.9, "steel_dark")
    gable(k, x0, x1, y0, y1, 3.6, 1.4, "roof_tin", ribs="steel_dark", over=0.6)
    k.s(x0 - 0.6, x1 + 0.6, y0 - 1.3, y0 - 1.1, 3.6, 5.5, "brand_orange")  # fascia
    k.s(x0 - 0.6, x1 + 0.6, y0 - 1.33, y0 - 1.3, 3.75, 3.9, "sign_green")
    for i, x in enumerate((-6.5, -2.2, 2.2, 6.5)):
        k.s(x - 0.9, x + 0.9, -2.0, -0.8, 0.0, 0.75, "wood")              # tables
        bench(k, x, -2.6, L=1.8)
        bench(k, x, -0.2, L=1.8)
    for x in (-7.0, -3.5, 0.0, 3.5, 7.0):
        charpai(k, x, -7.2, rot=math.pi / 2 if x % 2 else 0.0)
    tandoor(k, 8.0, -4.0)
    matka_stand(k, -8.0, -6.6)
    toran(k, -8.8, 8.8, y0 - 1.15, 3.5)
    k.c(0.5, 1.0, (6.0, 3.0, 4.6 + 0.5), "tank_black", segs=12)
    _finish(k, N, [(x0, x1, y1 - 3.0, y1, 5.0)])
    return {"w": 20.0, "d": 12.0}


def build_dhaba_hotel() -> dict:
    """Maharashtrian roadside "hotel": lime-washed block, Mangalore-tiled
    roof with a veranda, a tea counter and benches under it."""
    k = _new()
    N = "bld_dhaba_hotel"
    x0, x1, y0, y1 = -7.0, 7.0, -2.5, 4.0
    walls(k, x0, x1, y0, y1, 3.3, "lime_wash")
    gable(k, x0, x1, y0, y1, 3.3, 1.6, "tile_roof", ribs="brick_red")
    for x in (-5.0, 5.0):
        window(k, x, y0, 1.0)
    door(k, -1.6, y0, w=1.2, cell="wall_green")
    door(k, 1.6, y0, w=1.2, cell="wall_green")
    k.s(x0, x1, y0 - 0.02, y0, 0.45, 0.8, "wall_pink")
    for x in (-6.6, -3.3, 0.0, 3.3, 6.6):
        k.c(0.1, 2.8, (x, y0 - 2.1, 1.4), "wood", segs=8)
    mono(k, x0 - 0.3, x1 + 0.3, y0 - 2.4, y0 + 0.1, 2.6, 3.2, "tile_roof", ribs="brick_red")
    k.s(x0, x1, y0 - 2.4, y0, 0.0, 0.3, "concrete")
    k.s(-0.9, 0.9, -4.2, -3.4, 0.3, 1.25, "wall_green")                   # tea counter
    k.c(0.15, 0.25, (-0.4, -3.8, 1.38), "chrome", segs=10)
    bench(k, -4.5, -3.9, L=2.4)
    bench(k, 4.5, -3.9, L=2.4)
    board(k, -3.0, 3.0, -4.85, 2.65, 3.6, "sign_red", border="sign_yellow", legs=False)
    tulsi(k, 8.2, -3.0)
    _finish(k, N, [(x0, x1, y0, y1, 4.9)])
    return {"w": 16.0, "d": 9.0}


def build_fuel(brand: str) -> dict:
    """Forecourt in the brand colours: 18 x 10 m canopy over two dispenser
    islands (trucks drive under: 5.8 m clear), sales kiosk, air/water post,
    price totem and a toilet block behind."""
    k = _new()
    N = f"bld_fuel_{brand}"
    c = FUEL_BRANDS[brand]
    k.s(-11.0, 11.0, -6.0, 6.0, 0.0, 0.05, "concrete")
    for x in (-6.0, 6.0):
        for y in (-2.0, 2.0):
            k.c(0.28, 5.8, (x, y, 2.9), "wall_white", segs=12)
    k.s(-9.0, 9.0, -5.0, 5.0, 5.8, 6.3, "wall_white")                     # canopy deck
    k.s(-9.05, 9.05, -5.05, 5.05, 6.3, 7.3, c)                            # brand band (the name goes on it)
    k.s(-9.08, 9.08, -5.08, 5.08, 6.32, 6.4, "wall_white")
    for x in (-6.0, 0.0, 6.0):
        k.s(x - 1.2, x + 1.2, -0.4, 0.4, 5.74, 5.8, "lamp")
    for x in (-6.0, 6.0):
        k.s(x - 0.7, x + 0.7, -3.6, 3.6, 0.05, 0.3, "hazard_yellow")     # island
        for y in (-1.6, 1.6):
            k.s(x - 0.35, x + 0.35, y - 0.5, y + 0.5, 0.3, 2.2, "wall_white")  # dispenser
            k.s(x - 0.37, x + 0.37, y - 0.52, y + 0.52, 1.5, 1.95, c)
            k.s(x - 0.38, x + 0.38, y - 0.2, y + 0.2, 1.0, 1.4, "glass")
            for s in (-1, 1):
                k.beam("body", (x + s * 0.36, y, 1.3), (x + s * 0.6, y + 0.3, 0.6), 0.03, "rubber")
        k.s(x - 0.3, x + 0.3, -3.5, -3.2, 0.3, 1.2, "drum_red")          # sand bucket stand
    # Sales kiosk with glass front, behind the islands.
    walls(k, -4.0, 4.0, 7.0, 11.0, 3.4, "wall_white")
    k.s(-3.6, 3.6, 6.96, 7.0, 0.6, 2.6, "glass")
    k.s(-4.1, 4.1, 6.9, 11.1, 3.4, 4.1, c)
    # Toilet block and the air/water post.
    walls(k, 6.0, 10.0, 8.0, 11.0, 2.8, "wall_cream")
    door(k, 7.0, 8.0, w=0.9, cell="sign_blue")
    door(k, 9.0, 8.0, w=0.9, cell="sign_red")
    k.s(9.0, 9.4, -5.6, -5.2, 0.0, 1.2, "sign_blue")
    # Price totem at the road edge (WorldTile puts the brand name on it).
    k.s(-10.6, -9.2, -6.5, -6.1, 0.0, 7.4, c)
    k.s(-10.62, -9.18, -6.52, -6.48, 1.0, 4.6, "floor_dark")
    for z in (1.4, 2.6, 3.8):
        k.s(-10.4, -9.4, -6.54, -6.5, z, z + 0.7, "sign_yellow")
    _finish(k, N, [(-4.0, 4.0, 7.0, 11.0, 4.1), (6.0, 10.0, 8.0, 11.0, 2.8)])
    return {"w": 22.0, "d": 17.0}


def build_toll_office_small() -> dict:
    """State-highway toll office: single-storey, Mangalore-tiled, with a
    veranda, a FASTag recharge counter and an ambulance bay."""
    k = _new()
    N = "bld_toll_office_small"
    x0, x1, y0, y1 = -6.0, 3.0, -2.8, 2.8
    walls(k, x0, x1, y0, y1, 3.2, "wall_cream")
    gable(k, x0, x1, y0, y1, 3.2, 1.3, "tile_roof", ribs="brick_red")
    for x in (-4.4, -1.6):
        window(k, x, y0, 1.0, w=1.4)
    door(k, 1.4, y0, w=1.1, cell="wall_green")
    k.s(x0, x1, y0 - 0.02, y0, 0.45, 0.75, "sign_blue")
    for x in (-5.7, -2.9, 0.0, 2.7):
        k.c(0.1, 2.7, (x, y0 - 1.8, 1.35), "wall_white", segs=8)
    mono(k, x0 - 0.2, x1 + 0.2, y0 - 2.1, y0 + 0.1, 2.6, 3.0, "tile_roof", ribs="brick_red")
    k.s(x0, x1, y0 - 2.1, y0, 0.0, 0.25, "concrete")
    k.s(-1.0, 0.4, -4.1, -3.5, 0.25, 1.2, "sign_blue")                    # FASTag counter
    bench(k, -4.2, -3.9, L=2.0)
    board(k, -4.8, 1.8, -5.0, 2.62, 3.42, "sign_blue", border="wall_white", legs=False)
    post(k, 4.6, y0 + 0.3, 3.8, w=0.18)
    post(k, 9.0, y0 + 0.3, 3.8, w=0.18)
    post(k, 4.6, y1 - 0.3, 3.8, w=0.18)
    post(k, 9.0, y1 - 0.3, 3.8, w=0.18)
    mono(k, 4.4, 9.2, y0, y1, 4.1, 3.7, "roof_tin", ribs="steel_dark")
    k.s(5.2, 8.4, -2.0, -1.96, 0.4, 1.8, "sign_red")
    k.c(0.07, 7.0, (-7.4, -3.6, 3.5), "steel_dark", segs=8)
    k.b((0.02, 1.1, 0.7), (-7.4, -3.05, 6.5), "saffron")
    _finish(k, N, [(x0, x1, y0, y1, 4.5)])
    return {"w": 17.0, "d": 7.0}


def build_toll_office() -> dict:
    """Toll plaza admin block (stands beside the plaza): two-storey office
    with a FASTag board, an ambulance bay and a recovery-crane shed."""
    k = _new()
    N = "bld_toll_office"
    x0, x1, y0, y1 = -8.0, 4.0, -3.8, 3.8
    walls(k, x0, x1, y0, y1, 6.6, "wall_white")
    k.s(x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.2, 3.3, 3.45, "concrete")
    k.s(x0 - 0.2, x1 + 0.2, y0 - 0.2, y1 + 0.2, 6.6, 6.9, "concrete")
    for z in (1.0, 4.2):
        for x in (-6.4, -3.6, -0.8, 2.0):
            window(k, x, y0, z, w=1.5, h=1.4, grill=False)
    door(k, 2.9, y0, w=1.2, cell="glass")
    k.s(x0, x1, y0 - 0.25, y0, 3.6, 5.0 - 0.9, "sign_blue")
    board(k, x0 + 1.0, x1 - 1.0, y0 - 0.25, 3.7, 4.9, "sign_blue", border="wall_white", legs=False)
    # Ambulance and crane bays (open sheds) on the right.
    for x in (4.6, 9.0, 13.4):
        post(k, x, y0 + 0.3, 4.2, w=0.2)
        post(k, x, y1 - 0.3, 4.2, w=0.2)
    mono(k, 4.4, 13.6, y0, y1, 4.6, 4.1, "roof_tin", ribs="steel_dark")
    k.s(4.6, 9.0, y0, y1, 0.0, 0.08, "concrete")
    k.s(5.4, 8.2, -2.4, -2.36, 0.4, 2.0, "sign_red")                     # bay marking boards
    k.s(9.8, 12.6, -2.4, -2.36, 0.4, 2.0, "hazard_yellow")
    k.c(0.08, 8.0, (-9.5, -4.8, 4.0), "steel_dark", segs=8)                # flag mast
    k.b((0.02, 1.2, 0.8), (-9.5, -4.2, 7.4), "saffron")
    _finish(k, N, [(x0, x1, y0, y1, 6.9)])
    return {"w": 24.0, "d": 9.0}


BUILDERS = {
    "lmk_sahyadri_dhaba": build_sahyadri_dhaba, "lmk_datta_stall": build_datta_stall,
    "lmk_anwar_works": build_anwar_works, "lmk_jnpa_gate": build_jnpa_gate, "lmk_tuljapur_mandi": build_tuljapur_mandi,
    "bld_dhaba_punjabi": build_dhaba_punjabi, "bld_dhaba_hotel": build_dhaba_hotel, "bld_toll_office": build_toll_office,
    "bld_toll_office_small": build_toll_office_small,
}
for _b in FUEL_BRANDS:
    BUILDERS[f"bld_fuel_{_b}"] = (lambda b=_b: build_fuel(b))


def out_dir(name: str) -> str:
    return ("Landmarks" if name.startswith("lmk_") else "Buildings") + f"/{name}"
