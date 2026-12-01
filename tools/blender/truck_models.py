"""LONG HAUL production truck models, built headless in bpy from
game/Data/Vehicles/trucks.json so the art can never drift from the physics.

Stage 6 D1 made the roster (cab-over shells with interiors); Stage 8 C brings
it to the hero-vehicle target of asset-repository-plan §5.2 (exterior 80-150k
triangles as rendered, interior 60-120k, 2K texture sets, a truck-art decal
system). One builder covers the whole roster (N1 mini truck to N3D
tractors). Proportions come from the catalog dims, the seat point and the
axle list; each fictional OEM has its own design language
(indian-authenticity-reference §2.2): Sahyadri heritage cabs with a rounded
nose and round lamps (modern Sahyadri: upright cab-over), boxy Kaveri
cab-overs with bar grilles, Narmada wide-screen cabs, the premium Vajra
high-roof sleeper with roof fairing, and the small Ganga cab.

Two GLBs per truck (game/Assets/Trucks/truck_<id>/):

  truck_<id>.glb (truck_exterior; materials M_paint_cab, M_truck_atlas,
                  M_glass_tint, M_truck_decals)
    truck_<id>_cab             paint shell                (painted at run time)
    truck_<id>_glass           glazing                    (made transparent)
    truck_<id>_trim            exterior trim + chassis
    truck_<id>_bumper          black bumper               (hidden with chrome_bumper)
    truck_<id>_deck            flat deck (rigids)         (replaced by the fitted body)
    truck_<id>_wheel_set       low-poly wheels on the axle lines (previews/tests; stripped)
    truck_<id>_tyre_single     one detailed single wheel at (0, 0, r)  } TruckVisual uses these
    truck_<id>_tyre_dual       one detailed dual pair at (0, 0, r)     } meshes for every wheel
    truck_<id>_decal_base      always-on markings: conspicuity tape, plates, badges
    truck_<id>_decal_<item>    cab art of a decal choice (upgrades.json "decals")
    truck_<id>_acc_<item>      accessory geometry (upgrades.json "accessories")
    truck_<id>_hull-convcolonly  convex hull              (stripped)

  truck_<id>_interior.glb (truck_interior; M_truck_cabin, M_paint_cab,
                  M_truck_atlas)
    truck_<id>_interior        cab interior
    truck_<id>_interior_paint  painted inner door frames and pillars (painted at run time)
    truck_<id>_steering        steering wheel at the origin, wheel plane = XY (animated)
    truck_<id>_acc_tassels     windscreen fringe and tassels (accessory)

The GLBs carry no images: the three 2K sheets are shared by every truck and
applied by material name in Godot (TruckMaterials), so the repository and
VRAM hold one copy (tools/art/truck_textures.py makes them).

Frame: Blender -Y is the truck's front (Godot +Z), +X is the truck's left
(Godot +X), Z up, origin at ground level at mid effective wheelbase (the
TruckSpec.wheelbase_m definition), so TruckVisual can drop it in unchanged.
Right-hand drive: the driver sits at -X.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bmesh  # type: ignore
import bpy  # type: ignore

import truck_parts as tp  # type: ignore
from truck_parts import Kit  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
TRUCKS_JSON = ROOT / "game" / "Data" / "Vehicles" / "trucks.json"

# Steering wheel placement: the same rule as TruckVisual._interior().
WHEEL_FROM_SEAT_M = 0.42
WHEEL_MIN_BEHIND_FRONT_M = 0.26
STEERING_TILT_DEG = 65.0

# Decal choices (upgrades.json cosmetics "decals") and accessories with cab
# geometry. "none" shows only decal_base.
DECALS = ["horn_ok_please", "lotus_border", "peacock", "use_dipper",
          "art_northern", "art_rajasthani", "art_maharashtrian", "art_southern"]
ACCESSORIES = ["air_horn", "mud_flaps", "chrome_bumper", "roof_lights", "tassels"]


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


def oem_of(t: dict) -> str:
    return t.get("oem_key", "VEH_OEM_SAHYADRI").replace("VEH_OEM_", "").lower()


# ---------------------------------------------------------------- layout
class Lay:
    """Key dimensions of one truck in the Blender frame."""

    def __init__(self, t: dict) -> None:
        d = t["dims"]
        self.t = t
        self.id = t["id"]
        self.oem = oem_of(t)
        cls = t["class"]
        self.mini = cls == "N1"
        self.heavy = cls.startswith("N3")
        self.tractor = t.get("fifth_wheel") is not None
        self.sleeper = "sleeper" in t.get("cab", "")
        self.high = t.get("cab", "") == "sleeper_high"
        self.old = int(t.get("year_intro", 2010)) < 2008
        self.digital = t.get("dash", "analogue") == "digital"
        self.bs6 = int(t.get("year_intro", 2010)) >= 2020
        self.nose = self.oem == "sahyadri" and self.old          # heritage rounded nose
        self.L, self.W, self.H = float(d["length"]), float(d["width"]), float(d["height"])
        self.foh, self.cab_len = float(d["front_overhang"]), float(d["cab_length"])
        self.deck_h = float(d["deck_height"])
        self.body_len = float(d.get("body_length", 0.0))
        self.r = float(t["tyre"]["radius"])
        self.tyre_w = float(t["tyre"]["width"])
        self.sx, self.sy, self.sz = (float(v) for v in t["seat"])
        self.wb = effective_wheelbase(t)
        self.y0 = -(self.wb / 2 + self.foh)
        self.rear_y = self.y0 + self.L
        self.axle_y = [self.y0 + self.foh + float(a["offset"]) for a in t["axles"]]
        self.th = 0.035
        self.hw = self.W / 2
        self.cr = 0.07 if self.mini else (0.20 if self.nose else (0.07 if self.oem == "kaveri" else 0.13))
        self.bump_d = 0.06 if self.mini else 0.18
        self.y0f = self.y0 + self.bump_d
        self.y1 = self.y0 + self.cab_len
        self.zf = self.sy - 0.85
        self.zb = max(min(2 * self.r + 0.06, self.zf - 0.05), self.r + 0.1)
        self.zw = self.sy - 0.30
        wide = self.oem == "narmada"
        self.zws = self.sy - (0.44 if wide else 0.38)
        self.zwt = min(self.H - (0.16 if not self.sleeper else 0.2), self.sy + 0.75)
        if self.high:
            self.zwt = min(self.zwt, self.sy + 0.78)
        self.rake = (0.22 if self.mini else (0.04 if self.nose else 0.10)) * (self.zwt - self.zws)
        self.bump_lo = max(0.28, self.r)
        self.bump_hi = self.bump_lo + (0.22 if self.mini else 0.32)
        self.eye = (-self.sx, self.y0 + self.sz - 0.05, self.sy + 0.12)
        wheel_behind = max(self.sz - WHEEL_FROM_SEAT_M, WHEEL_MIN_BEHIND_FRONT_M)
        self.wheel_c = (-self.sx, self.y0 + wheel_behind, self.sy - 0.12)
        self.y_door = min(self.y0f + self.cab_len * 0.62, self.y0f + 1.2)
        self.rail_top = self.deck_h - 0.14
        self.rail_h = 0.18 if self.mini else 0.26
        self.rail_x = 0.36 if self.mini else 0.43
        self.rear_axles = [i for i, a in enumerate(t["axles"]) if not a["steer"]]
        self.gap0 = self.y1 + 0.12
        self.gap1 = (self.axle_y[self.rear_axles[0]] - self.r - 0.10) if self.rear_axles else self.rear_y - 0.5


# ----------------------------------------------------------------- cab shell
def cab_shell(k: Kit, g: Lay) -> None:
    C = "cab"
    hw, th, cr = g.hw, g.th, g.cr
    y0f, y1, H = g.y0f, g.y1, g.H
    zt = g.H
    # Rear vertical corners are rounded too (radius rc): the side panels
    # stop at ys1 and quarter columns join them to the back wall.
    rc = 0.05 if g.oem == "kaveri" or g.mini else 0.09
    ys1 = y1 - rc
    # Front face below the windscreen, between the rounded corners; the
    # heritage nose bulges forward in two softened steps.
    fz0 = g.bump_hi - 0.02
    k.span(C, -hw + cr, hw - cr, y0f, y0f + th, fz0, g.zws + 0.01, mat="paint", bevel=0.012)
    if g.nose:
        k.box(C, (g.W - 2 * cr - 0.04, 0.10, g.zws - fz0 - 0.10), (0, y0f + 0.02, (g.zws + fz0) / 2 - 0.02),
              mat="paint", bevel=0.05, segs=4)
    for s in (-1, 1):
        # Rounded vertical front corner (quarter column) and its continuation.
        k.lathe(C, [(cr, fz0), (cr, g.zw)], (s * (hw - cr), y0f + cr, 0), "z", mat="paint", segs=32,
                a0=(-math.pi / 2 if s > 0 else math.pi), a1=(0.0 if s > 0 else 3 * math.pi / 2))
        x0, x1 = (s * hw - th, s * hw) if s > 0 else (s * hw, s * hw + th)
        y_fa = g.axle_y[0]
        arch_f, arch_b = y_fa - g.r - 0.08, y_fa + g.r + 0.08
        k.span(C, x0, x1, y0f + cr, min(arch_f, ys1), g.zb - 0.25 if not g.mini else g.zb, g.zw, mat="paint", bevel=0.01)
        if arch_f < ys1:
            k.span(C, x0, x1, arch_f, min(arch_b, ys1), max(2 * g.r + 0.1, g.zb), g.zw, mat="paint", bevel=0.01)
            # Wheel-arch lip (half ring) following the opening.
            k.lathe(C, [(g.r + 0.10, -th / 2), (g.r + 0.13, -th / 2), (g.r + 0.13, th / 2), (g.r + 0.10, th / 2)],
                    (s * (hw - th / 2), y_fa, g.r), "xr", mat="paint", segs=20, a0=0.25, a1=math.pi - 0.25)
        if arch_b < ys1:
            k.span(C, x0, x1, arch_b, ys1, g.zb, g.zw, mat="paint", bevel=0.01)
        # Above the beltline: B-pillar and rear quarter, roof rail.
        k.span(C, x0, x1, g.y_door - 0.06, ys1, g.zw, g.zwt - 0.05, mat="paint", bevel=0.01)
        k.span(C, x0, x1, y0f + g.rake, ys1, g.zwt - 0.05, H - 0.06, mat="paint", bevel=0.01)
        # A-pillar (raked) from the windscreen base to its top.
        k.beam(C, (s * (hw - 0.045), y0f + 0.045, g.zws), (s * (hw - 0.045), y0f + 0.045 + g.rake, g.zwt), 0.08, mat="paint",
               bevel=0.02)
        # Door skin inset: the door is a separate slightly proud panel.
        k.span(C, x0 + (0.004 if s > 0 else -0.004), x1 + (0.004 if s > 0 else -0.004), y0f + cr + 0.03, g.y_door - 0.08,
               g.zb - 0.18 if not g.mini else g.zb + 0.02, g.zw - 0.02, mat="paint", bevel=0.012, segs=3)
    # Header above the windscreen, roof with rolled edges, back wall.
    k.span(C, -hw, hw, y0f + g.rake, y0f + g.rake + th, g.zwt - 0.01, H - 0.05, mat="paint", bevel=0.01)
    roof_bev = 0.12 if g.oem in ("narmada", "vajra", "sahyadri") else 0.06
    k.box(C, (g.W, y1 - (y0f + g.rake), 0.14), (0, (y0f + g.rake + y1) / 2, H - 0.07), mat="paint", bevel=roof_bev, segs=5)
    k.span(C, -hw + rc, hw - rc, y1 - th, y1, g.zb, H - 0.05, mat="paint", bevel=0.015)
    for s in (-1, 1):
        k.lathe(C, [(rc, g.zb), (rc, H - 0.06)], (s * (hw - rc), ys1, 0), "z", mat="paint", segs=24,
                a0=(0.0 if s > 0 else math.pi / 2), a1=(math.pi / 2 if s > 0 else math.pi))
        # Pressed swage line along the side below the windows.
        k.box(C, (0.012, ys1 - (y0f + g.cr) - 0.06, 0.03), (s * (hw + 0.002), (ys1 + y0f + g.cr) / 2 + 0.03, g.zw - 0.40),
              mat="paint", bevel=0.005, segs=3)
        # Drip rail along the roof edge.
        k.tube(C, [(s * (hw + 0.004), y0f + g.cr + 0.05, g.H - 0.07), (s * (hw + 0.004), ys1, g.H - 0.07)], 0.009, mat="paint",
               segs=8)
    # Floor pan under the cab (closes the shell from below).
    k.span(C, -hw + th, hw - th, y0f + th, y1 - th, g.zf - 0.06, g.zf - 0.03, mat="paint")
    # Roof stiffening ribs (pressed into the roof skin).
    n_rib = 4 if not g.mini else 2
    for i in range(n_rib):
        y = y0f + g.rake + 0.25 + (y1 - y0f - g.rake - 0.5) * (i + 0.5) / n_rib
        k.box(C, (g.W - 0.4, 0.06, 0.012), (0, y, H - 0.004), mat="paint", bevel=0.005)
    if g.high:
        # High roof sleeper: the roof fairing is part of the cab shell.
        pass


def glazing(k: Kit, g: Lay) -> None:
    G = "glass"
    hw, th = g.hw, g.th
    ws_len = math.hypot(g.zwt - g.zws, g.rake)
    ws_ang = math.atan2(g.rake, g.zwt - g.zws)
    yc, zc = g.y0f + 0.03 + g.rake / 2, (g.zws + g.zwt) / 2
    if g.old and not g.mini:
        # Two-piece flat windscreen with a centre pillar (trim).
        for s in (-1, 1):
            k.box(G, (g.W / 2 - 0.11, 0.012, ws_len), (s * (g.W / 4 - 0.01), yc, zc), mat="glass", rot=(-ws_ang, 0, 0))
    else:
        k.box(G, (g.W - 0.16, 0.012, ws_len), (0, yc, zc), mat="glass", rot=(-ws_ang, 0, 0), bevel=0.004)
    for s in (-1, 1):
        k.span(G, s * (hw - th * 0.6) - 0.006, s * (hw - th * 0.6) + 0.006, g.y0f + 0.08, g.y_door - 0.06, g.zw, g.zwt - 0.05,
               mat="glass")
        # Rear quarter window on sleepers.
        if g.sleeper and g.y1 - g.y_door > 0.55:
            k.span(G, s * (hw + 0.001) - 0.004, s * (hw + 0.001) + 0.004, g.y_door + 0.12, g.y1 - 0.18, g.zw + 0.12,
                   g.zwt - 0.12, mat="glass")
    # Back window (day cabs).
    if not g.sleeper and not g.mini:
        k.span(G, -0.45, 0.45, g.y1 + 0.001, g.y1 + 0.008, g.zw + 0.12, g.zw + 0.42, mat="glass")


# --------------------------------------------------------------- front end
def front_end(k: Kit, g: Lay) -> None:
    T = "trim"
    hw = g.hw
    y0f = g.y0f
    ws_ang = math.atan2(g.rake, g.zwt - g.zws)
    # Windscreen rubber seal (frame of tubes) and wipers.
    sx_ = hw - 0.08
    seal = [(-sx_, y0f + 0.035, g.zws), (sx_, y0f + 0.035, g.zws), (sx_, y0f + 0.035 + g.rake, g.zwt),
            (-sx_, y0f + 0.035 + g.rake, g.zwt), (-sx_, y0f + 0.035, g.zws)]
    k.tube(T, seal, 0.012, "rubber", segs=6, caps=False)
    if g.old and not g.mini:
        k.beam(T, (0, y0f + 0.035, g.zws), (0, y0f + 0.035 + g.rake, g.zwt), 0.05, "trim_black", bevel=0.01)
    for s in ((-1, 1) if not g.mini else (0,)):
        # Parked: arm and blade lie along the screen's lower edge, raised a
        # few degrees, pointing to the left (passenger) side.
        blade = (0.45 if not g.mini else 0.4) * (0.9 if g.mini else 1.0)
        piv = (s * g.W * 0.22 - (0.0 if s else 0.1) - 0.18, y0f + 0.02, g.zws + 0.04)
        park = math.radians(7)
        rise = math.sin(park) * blade
        tip = (piv[0] + math.cos(park) * blade, piv[1] + rise * math.tan(ws_ang) - 0.012, piv[2] + rise)
        k.cyl(T, 0.022, 0.04, (piv[0], piv[1] - 0.01, piv[2]), "y", "trim_black", segs=16)
        k.lathe(T, [(0.014, 0.0), (0.011, 0.02), (0.006, 0.026)], (piv[0], piv[1] - 0.03, piv[2]), "y", "trim_black", segs=12,
                rot=(math.pi / 2, 0, 0))
        k.tube(T, [(piv[0], piv[1] - 0.03, piv[2]), ((piv[0] + tip[0]) / 2, (piv[1] + tip[1]) / 2 - 0.022, (piv[2] + tip[2]) / 2),
                   (tip[0], tip[1] - 0.016, tip[2])], 0.007, "trim_black", segs=8)
        # Blade: spine with claws over a rubber squeegee.
        k.box(T, (blade * 0.95, 0.012, 0.014), ((piv[0] + tip[0]) / 2 + 0.02, (piv[1] + tip[1]) / 2 - 0.008, (piv[2] + tip[2]) / 2 + 0.004),
              "trim_black", rot=(-ws_ang, park, 0), bevel=0.003)
        k.box(T, (blade * 0.95, 0.008, 0.006), ((piv[0] + tip[0]) / 2 + 0.02, (piv[1] + tip[1]) / 2 + 0.002, (piv[2] + tip[2]) / 2 - 0.004),
              "rubber", rot=(-ws_ang, park, 0), bevel=0.002)
        for f in (0.15, 0.5, 0.85):
            k.box(T, (0.03, 0.02, 0.02), (piv[0] + (tip[0] - piv[0]) * f + 0.02, piv[1] + (tip[1] - piv[1]) * f - 0.012,
                                          piv[2] + (tip[2] - piv[2]) * f + 0.008), "trim_black", rot=(-ws_ang, park, 0), bevel=0.005)
    # Grille: framed panel with honeycomb mesh or chrome bars per OEM.
    gz0, gz1 = g.bump_hi + 0.04, g.zws - 0.06
    gw = g.W * (0.42 if g.mini else (0.62 if g.oem == "kaveri" else 0.56))
    k.box(T, (gw + 0.06, 0.03, gz1 - gz0 + 0.06), (0, y0f - 0.005, (gz0 + gz1) / 2), "chrome" if g.oem in ("vajra", "sahyadri") else "trim_black",
          bevel=0.015, segs=3)
    k.span(T, -gw / 2, gw / 2, y0f - 0.025, y0f - 0.012, gz0, gz1, "grille_honeycomb" if g.oem in ("narmada", "vajra") else "grille", uv="y")
    if g.oem in ("kaveri", "sahyadri", "ganga"):
        n_bars = 3 if g.mini else (4 if g.oem == "kaveri" else 6)
        for i in range(n_bars):
            z = gz0 + (gz1 - gz0) * (i + 0.5) / n_bars
            k.box(T, (gw - 0.04, 0.025, 0.035 if g.oem == "kaveri" else 0.022), (0, y0f - 0.035, z),
                  "chrome" if g.oem != "kaveri" else "plastic_grey", bevel=0.008, segs=2)
    else:
        for i in range(3):
            z = gz0 + (gz1 - gz0) * (i + 1) / 4
            k.box(T, (gw - 0.06, 0.02, 0.012), (0, y0f - 0.03, z), "chrome", bevel=0.004)
    # Headlamps: round (heritage, mini) with chrome bezels or rectangular clusters.
    lamp_z = g.bump_hi + 0.10
    for s in (-1, 1):
        lx = s * (hw - (0.17 if g.mini else 0.28))
        if g.old or g.mini:
            rr = 0.085 if g.mini else 0.105
            k.lathe(T, [(rr * 1.18, 0.0), (rr * 1.20, -0.02), (rr * 1.1, -0.035), (rr, -0.03)], (lx, y0f + 0.005, lamp_z), "y",
                    "chrome", segs=32, rot=(-math.pi / 2, 0, 0))
            k.lathe(T, [(rr, -0.03), (rr * 0.9, -0.042), (rr * 0.5, -0.048), (0.001, -0.05)], (lx, y0f + 0.005, lamp_z), "y",
                    "headlamp_round", segs=32, uv="y", rot=(-math.pi / 2, 0, 0))
            k.cyl(T, 0.035, 0.03, (s * (hw - 0.045), y0f + g.cr * 0.4 + 0.06, lamp_z), "x", "indicator", segs=16)
        else:
            lw = 0.22 if g.mini else (0.40 if g.oem in ("narmada", "vajra") else 0.34)
            k.box(T, (lw + 0.04, 0.03, 0.20), (lx, y0f - 0.008, lamp_z), "trim_black", bevel=0.02, segs=3)
            k.box(T, (lw, 0.012, 0.165), (lx, y0f - 0.026, lamp_z), "headlamp_rect", uv="y", bevel=0.004)
            k.span(T, s * (hw - 0.02) - 0.03, s * (hw - 0.02) + 0.03, y0f + g.cr * 0.4, y0f + g.cr * 0.4 + 0.12, lamp_z - 0.04,
                   lamp_z + 0.04, "indicator", bevel=0.01)
    # Exterior sun visor (common on Indian trucks), kept behind the bumper line.
    vis = min(0.26, y0f + g.rake - g.y0 - 0.02)
    if not g.mini and vis > 0.05:
        k.box(T, (g.W - 0.12, vis, 0.025), (0, y0f + g.rake - vis / 2, g.zwt + 0.04), "trim_black", rot=(math.radians(-8), 0, 0),
              bevel=0.008)
        for s in (-1, 0, 1):
            k.beam(T, (s * (hw - 0.3), y0f + g.rake + 0.01, g.zwt + 0.06), (s * (hw - 0.3), y0f + g.rake - vis * 0.6, g.zwt + 0.03),
                   0.02, "chassis")
    # Roof marker lamps and the roof hatch, antenna.
    if g.heavy:
        for i in range(5):
            x = -hw * 0.6 + i * hw * 0.3
            k.box(T, (0.09, 0.03, 0.05), (x, y0f + g.rake - 0.012, g.H - 0.105), "lamp_amber", bevel=0.01)
    k.box(T, (0.55, 0.55, 0.05), (0, (g.y0f + g.y1) / 2 + 0.1, g.H - 0.022), "plastic_grey", bevel=0.02, segs=3)
    # Radio whip on the rear corner, its tip under the roof line (the spec's
    # cab height is the roof).
    k.cyl(T, 0.006, 0.42, (hw - 0.08, g.y1 + 0.02, g.H - 0.28), "z", "trim_black", segs=6)
    # OEM badge mount (the badge itself is a base decal).
    # Mirrors: main + wide-angle on tubular arms from the A-pillar, kerb
    # mirror over the passenger door.
    mh = 0.18 if g.mini else (0.42 if g.heavy else 0.32)
    reach = 0.14 if g.mini else 0.26
    for s in (-1, 1):
        base_lo = (s * hw, g.y0f + 0.10 + g.rake * 0.3, g.zw + 0.02)
        base_hi = (s * hw, g.y0f + 0.10 + g.rake * 0.6, g.zw + 0.12 + mh * 0.8)
        tip_x = s * (hw + reach)
        yb = base_lo[1]
        k.tube(T, [base_lo, (s * (hw + reach * 0.5), yb, base_lo[2]), (tip_x, yb, base_lo[2] + 0.06)], 0.014, "steel", segs=8)
        k.tube(T, [base_hi, (s * (hw + reach * 0.5), yb, base_hi[2]), (tip_x, yb, base_hi[2] - 0.06)], 0.014, "steel", segs=8)
        mx = tip_x + s * 0.03
        k.box(T, (0.06, 0.20, mh), (mx, yb, base_lo[2] + 0.06 + mh / 2), "trim_black", bevel=0.02, segs=3)
        k.box(T, (0.012, 0.17, mh - 0.04), (mx, yb + 0.105, base_lo[2] + 0.06 + mh / 2), "mirror", bevel=0.003)
        if not g.mini:
            k.box(T, (0.06, 0.16, 0.16), (mx, yb, base_lo[2] + 0.06 + mh + 0.12), "trim_black", bevel=0.02, segs=3)
            k.box(T, (0.012, 0.13, 0.13), (mx, yb + 0.085, base_lo[2] + 0.06 + mh + 0.12), "mirror", bevel=0.003)
    if g.heavy:
        # Kerb-view mirror over the left (passenger) door, at the header.
        k.tube(T, [(hw - 0.1, y0f + g.rake + 0.02, g.H - 0.12), (hw - 0.05, y0f + g.rake - 0.12, g.H - 0.08)], 0.012, "steel", segs=6)
        k.box(T, (0.18, 0.05, 0.14), (hw - 0.05, y0f + g.rake - 0.15, g.H - 0.16), "trim_black", rot=(math.radians(-30), 0, 0), bevel=0.015)


def cab_details(k: Kit, g: Lay) -> None:
    """Door handles, hinges, gutters, steps and grab handles, cab mounts,
    side repeaters, window seals."""
    T = "trim"
    hw = g.hw
    for s in (-1, 1):
        xo = s * (hw + 0.006)
        # Door seam (rubber gap) around the door skin.
        y_a, y_b = g.y0f + g.cr + 0.03, g.y_door - 0.08
        z_a, z_b = (g.zb - 0.18 if not g.mini else g.zb + 0.02), g.zw - 0.02
        k.tube(T, [(xo, y_a, z_a), (xo, y_b, z_a), (xo, y_b, g.zwt - 0.04), (xo, y_a + 0.1, g.zwt - 0.04), (xo, y_a, z_b), (xo, y_a, z_a)],
               0.005, "rubber", segs=4, caps=False)
        # Handle + lock barrel, two hinges at the front edge.
        k.box(T, (0.03, 0.18, 0.04), (s * (hw + 0.018), y_b - 0.18, g.zw - 0.12), "chrome" if g.old else "trim_black", bevel=0.012, segs=3)
        k.cyl(T, 0.012, 0.02, (s * (hw + 0.02), y_b - 0.06, g.zw - 0.12), "x", "chrome", segs=10)
        for z in (z_a + 0.15, z_b - 0.05):
            k.cyl(T, 0.016, 0.07, (s * (hw + 0.01), y_a - 0.005, z), "z", "chassis", segs=10)
        # Rain gutter over the door.
        k.tube(T, [(s * (hw + 0.012), y_a, g.zwt + 0.02), (s * (hw + 0.012), g.y1 - 0.11, g.zwt + 0.02)], 0.01, "chassis", segs=6)
        # Side indicator repeater.
        k.box(T, (0.02, 0.07, 0.035), (s * (hw + 0.01), g.y0f + g.cr + 0.12, g.zw - 0.25), "indicator", bevel=0.008)
        # Grab handle on the B-pillar.
        if not g.mini:
            k.tube(T, [(s * hw, g.y_door - 0.02, g.zw - 0.25), (s * (hw + 0.05), g.y_door - 0.02, g.zw - 0.22),
                       (s * (hw + 0.05), g.y_door - 0.02, g.zw + 0.38), (s * hw, g.y_door - 0.02, g.zw + 0.41)], 0.014, "chrome", segs=8)
    # Steps ahead of the front wheel (behind it if there is no room), with
    # tread-plate treads, stamped side plates.
    y_fa = g.axle_y[0]
    sy0, sy1 = g.y0f + 0.12, y_fa - g.r - 0.06
    if sy1 - sy0 < 0.25:
        sy0, sy1 = y_fa + g.r + 0.06, g.y1 - 0.04
    if not g.mini and sy1 - sy0 >= 0.2:
        for s in (-1, 1):
            xo, xi = s * (hw - 0.02), s * (hw - 0.26)
            levels = [z for z in (g.zb - 0.28, g.zb - 0.62) if z > 0.3]
            for z in levels:
                k.span(T, min(xo, xi), max(xo, xi), sy0, sy1, z - 0.022, z + 0.022, "tread_plate", bevel=0.006)
                k.span(T, min(xo, xi) - 0.005, max(xo, xi) + 0.005, sy0 - 0.005, sy1 + 0.005, z - 0.045, z - 0.022, "chassis")
            if levels:
                for yy in (sy0 - 0.012, sy1 + 0.012):
                    k.span(T, min(xo, xi), max(xo, xi), yy - 0.008, yy + 0.008, levels[-1] - 0.05, g.zb, "chassis", bevel=0.003)
    # Cab mounts (rubber blocks on brackets) under the four corners.
    for s in (-1, 1):
        for y in (g.y0f + 0.35, g.y1 - 0.25):
            k.cyl(T, 0.05, 0.08, (s * (g.rail_x + 0.03), y, g.zf - 0.10), "z", "rubber", segs=12)
            k.box(T, (0.12, 0.10, 0.02), (s * (g.rail_x + 0.03), y, g.zf - 0.15), "chassis", bevel=0.005)


def bumper(k: Kit, g: Lay, grp: str, chrome: bool) -> None:
    """Pressed-steel front bumper with returns, fog lamps, tow points and
    the plate recess. Two versions: black (stock) and chrome (accessory)."""
    hw = g.hw
    reg = "chrome" if chrome else "trim_black"
    lo, hi = g.bump_lo, g.bump_hi
    yf = g.y0 + 0.012
    # Main beam: C-section prism (front face + top and bottom lips).
    k.box(grp, (g.W - 0.10, g.y0f + 0.02 - yf, hi - lo), (0, (yf + g.y0f + 0.02) / 2, (lo + hi) / 2), reg, bevel=0.03, segs=4)
    for s in (-1, 1):
        k.box(grp, (0.07, 0.25, hi - lo - 0.02), (s * (hw - 0.035), g.y0f + 0.08, (lo + hi) / 2), reg, bevel=0.025, segs=3)
        if not g.mini:
            fx = s * (hw - 0.32)
            k.lathe(grp, [(0.065, 0.0), (0.066, -0.015), (0.055, -0.02)], (fx, yf - 0.002, lo + 0.13), "y", "chrome", segs=24,
                    rot=(-math.pi / 2, 0, 0))
            k.lathe(grp, [(0.055, -0.02), (0.03, -0.024), (0.001, -0.026)], (fx, yf - 0.002, lo + 0.13), "y", "headlamp_round",
                    segs=24, uv="y", rot=(-math.pi / 2, 0, 0))
            # Tow eye.
            k.lathe(grp, [(0.035, -0.02), (0.035, 0.02), (0.02, 0.02), (0.02, -0.02)], (s * 0.42, yf + 0.03, lo - 0.02), "x",
                    "chassis", segs=16, rot=(0, math.pi / 2, 0))
    if g.mini:
        # Mini: round fog lamps and an air-dam grille in the bumper.
        for s in (-1, 1):
            fx = s * (hw - 0.22)
            k.lathe(grp, [(0.045, 0.0), (0.046, -0.012), (0.038, -0.016)], (fx, yf - 0.002, (lo + hi) / 2), "y", "chrome", segs=24,
                    rot=(-math.pi / 2, 0, 0))
            k.lathe(grp, [(0.038, -0.016), (0.02, -0.02), (0.001, -0.021)], (fx, yf - 0.002, (lo + hi) / 2), "y", "headlamp_round",
                    segs=24, uv="y", rot=(-math.pi / 2, 0, 0))
        for j in range(4):
            k.box(grp, (0.46, 0.02, 0.012), (0, yf - 0.004, lo + 0.05 + j * 0.03), "trim_black", bevel=0.004, segs=2)
    # Step slots (black rubber pads) on the bumper top.
    if not g.mini:
        for s in (-1, 1):
            k.box(grp, (0.30, 0.10, 0.008), (s * 0.55, (yf + g.y0f) / 2 + 0.02, hi + 0.004), "rubber", bevel=0.003)


# ----------------------------------------------------------------- chassis
def c_channel(k: Kit, x_out: float, y0: float, y1: float, z_top: float, h: float, flange: float, web: float, s: int) -> None:
    """Ladder-frame rail: C section, web at x_out, flanges opening inboard."""
    i = -s
    poly = [(x_out, z_top), (x_out, z_top - h), (x_out + i * flange, z_top - h), (x_out + i * flange, z_top - h + web),
            (x_out + i * web, z_top - h + web), (x_out + i * web, z_top - web), (x_out + i * flange, z_top - web),
            (x_out + i * flange, z_top)]
    k.prism("trim", poly, y1 - y0, (0, (y0 + y1) / 2, 0), "y", "chassis", uv="box")


def leaf_spring(k: Kit, g: Lay, x: float, yc: float, half: float, z_axle: float, leaves: int) -> None:
    T = "trim"
    w = 0.075 if not g.mini else 0.05
    t = 0.012 if not g.mini else 0.008
    camber = 0.06
    z_top = min(z_axle + 0.08 + leaves * t, g.rail_top - g.rail_h - 0.02)
    for i in range(leaves):
        L = half * (1.0 - i * 0.62 / max(leaves, 1))
        top, bot = [], []
        n = 14
        for j in range(n + 1):
            u = -1 + 2 * j / n
            yy = yc + u * L
            sag = camber * (1 - u * u)
            z = z_top - i * t - sag + camber
            top.append((yy, z))
            bot.append((yy, z - t))
        poly = top + list(reversed(bot))
        k.prism(T, poly, w, (x, 0, 0), "x", "steel" if i == 0 else "chassis", uv="box")
    # Eyes, hangers and shackle, U-bolts and seat.
    for e, yy in enumerate((yc - half, yc + half)):
        k.lathe(T, [(0.03, -w / 2), (0.03, w / 2)], (x, yy, z_top + camber - 0.015), "x", "chassis", segs=14, rot=(0, math.pi / 2, 0))
        k.box(T, (0.02, 0.06, g.rail_top - g.rail_h - (z_top + camber) + 0.06), (x - 0.06 * (1 if x > 0 else -1), yy,
              (z_top + camber + g.rail_top - g.rail_h) / 2 + 0.01), "chassis", bevel=0.005)
        k.box(T, (0.02, 0.06, g.rail_top - g.rail_h - (z_top + camber) + 0.06), (x + 0.06 * (1 if x > 0 else -1), yy,
              (z_top + camber + g.rail_top - g.rail_h) / 2 + 0.01), "chassis", bevel=0.005)
    zb = z_top - leaves * t
    for dy in (-0.07, 0.07):
        for dx in (-w / 2 - 0.012, w / 2 + 0.012):
            k.tube(T, [(x + dx, yc + dy, z_top + camber + 0.04), (x + dx, yc + dy, zb - 0.09)], 0.011, "steel", segs=8)
    k.box(T, (w + 0.06, 0.20, 0.03), (x, yc, z_top + camber + 0.04), "chassis", bevel=0.006)


def axle(k: Kit, g: Lay, i: int) -> None:
    T = "trim"
    a = g.t["axles"][i]
    ay = g.axle_y[i]
    tr = float(a["track"])
    r = g.r
    if a["steer"]:
        # Forged I-beam front axle, king pins, tie rod.
        k.box(T, (tr - 0.35, 0.08, 0.10), (0, ay, r + 0.02), "chassis", bevel=0.02, segs=2)
        for s in (-1, 1):
            k.cyl(T, 0.05, 0.22, (s * (tr / 2 - 0.15), ay, r + 0.04), "z", "chassis", segs=14)
        k.tube(T, [(-(tr / 2 - 0.2), ay + 0.18, r - 0.02), (tr / 2 - 0.2, ay + 0.18, r - 0.02)], 0.02, "steel", segs=8)
    else:
        # Banjo housing with the differential bowl, hub reductions.
        prof = [(0.06, -(tr / 2 - 0.1)), (0.075, -0.45), (0.10, -0.25), (0.20, -0.12), (0.22, 0.0), (0.20, 0.12), (0.10, 0.25),
                (0.075, 0.45), (0.06, tr / 2 - 0.1)]
        k.lathe(T, prof if a["drive"] else [(0.06, -(tr / 2 - 0.1)), (0.07, 0), (0.06, tr / 2 - 0.1)], (0, ay, r), "x", "chassis",
                segs=24, rot=(0, math.pi / 2, 0))
        if a["drive"]:
            k.lathe(T, [(0.18, 0.0), (0.16, 0.08), (0.10, 0.16), (0.05, 0.19)], (0, ay, r), "y", "chassis", segs=24, cap1=True,
                    rot=(-math.pi / 2, 0, 0))
    # Brake drums and chambers.
    for s in (-1, 1):
        xd = s * (tr / 2 - (0.16 if a["dual"] else 0.10))
        k.lathe(T, [(r * 0.50, -0.09), (r * 0.52, -0.08), (r * 0.52, 0.08), (r * 0.50, 0.09)], (xd, ay, r), "x", "chassis", segs=28,
                rot=(0, math.pi / 2, 0))
        k.lathe(T, [(0.07, 0.0), (0.075, 0.03), (0.075, 0.10), (0.05, 0.12), (0.015, 0.16)], (s * (tr / 2 - 0.35), ay - 0.18, r + 0.05),
                "y", "chassis", segs=16, cap0=True, rot=(math.pi / 2, 0, 0))
        k.tube(T, [(s * (tr / 2 - 0.35), ay - 0.28, r + 0.05), (s * (g.rail_x - 0.05), ay - 0.4, g.rail_top - g.rail_h - 0.05)], 0.01,
               "hose_blue" if a["steer"] else "hose_red", segs=6)
        # Shock absorber.
        k.cyl(T, 0.03, max(g.rail_top - g.rail_h - r - 0.05, 0.15), (s * (g.rail_x + 0.09), ay + 0.22,
              (r + 0.05 + g.rail_top - g.rail_h) / 2), "z", "chassis", segs=12)
    # Springs over this axle.
    leaves = 5 if g.mini else (9 if g.heavy else 7)
    for s in (-1, 1):
        leaf_spring(k, g, s * g.rail_x, ay, 0.38 if g.mini else (0.60 if not a["steer"] else 0.75), r, leaves)


def chassis(k: Kit, g: Lay) -> None:
    T = "trim"
    for s in (-1, 1):
        c_channel(k, s * g.rail_x + s * 0.045, g.y0f + 0.3, g.rear_y - 0.13, g.rail_top, g.rail_h, 0.075, 0.008, s)
        # Rivet rows along the rail web.
        y = g.y0f + 0.5
        while y < g.rear_y - 0.3:
            for z in (g.rail_top - 0.04, g.rail_top - g.rail_h + 0.04):
                k.lathe(T, [(0.011, 0.0), (0.009, 0.006), (0.001, 0.008)], (s * (g.rail_x + 0.046), y, z), "x", "chassis", segs=8,
                        rot=(0, math.pi / 2 * s, 0))
            y += 0.16
    # Cross members (tubular with gusset plates).
    yy = g.y0f + 0.6
    while yy < g.rear_y - 0.4:
        k.cyl(T, 0.045, 2 * g.rail_x - 0.02, (0, yy, g.rail_top - g.rail_h / 2), "x", "chassis", segs=14)
        for s in (-1, 1):
            k.prism(T, [(-0.10, -0.10), (0.10, -0.10), (0.0, 0.10)], 0.008, (s * (g.rail_x - 0.01), yy, g.rail_top - g.rail_h / 2), "x",
                    "chassis")
        yy += 1.0
    for i in range(len(g.axle_y)):
        axle(k, g, i)
    # Engine + gearbox under the cab (visible from the side), propshaft.
    if not g.mini:
        ez = g.r + 0.12
        k.box(T, (0.55, 0.9, 0.55), (0, g.y0f + 0.75, ez + 0.3), "chassis", bevel=0.05, segs=3)
        k.box(T, (0.40, 0.55, 0.40), (0, g.y0f + 1.45, ez + 0.2), "chassis", bevel=0.05, segs=3)
        k.cyl(T, 0.24, 0.10, (0, g.y0f + 1.18, ez + 0.25), "y", "chassis", segs=28)
        drive = [i for i, a in enumerate(g.t["axles"]) if a["drive"]]
        if drive:
            p0 = (0, g.y0f + 1.75, ez + 0.15)
            p1 = (0, g.axle_y[drive[0]] - 0.2, g.r)
            k.tube(T, [p0, p1], 0.05, "steel", segs=14)
            for p in (p0, p1):
                k.cyl(T, 0.07, 0.08, p, "y", "chassis", segs=12)
    # Space between the cab and the first rear wheel for tanks and boxes.
    gap0, gap1 = g.gap0, g.gap1
    tank_len = min(max(float(g.t.get("fuel_tank_l", 150)) / 1000.0 / 0.30, 0.45), max(gap1 - gap0, 0.3))
    tz0 = max(0.42, g.rail_top - g.rail_h - 0.55)
    tank_h = min(0.55, g.rail_top - g.rail_h - tz0 + 0.05) if not g.mini else 0.3
    tdep = 0.55 if not g.mini else 0.35
    tx1 = g.hw - 0.12
    tx0 = tx1 - tdep
    # Fuel tank: rounded-rectangle section (left, +X), straps, cap, sender.
    rad = min(tank_h, tdep) * 0.3
    sec = []
    for (cx, cz, a0) in ((tx1 - rad, tz0 + rad, -math.pi / 2), (tx1 - rad, tz0 + tank_h - rad, 0.0),
                         (tx0 + rad, tz0 + tank_h - rad, math.pi / 2), (tx0 + rad, tz0 + rad, math.pi)):
        for j in range(7):
            a = a0 + (math.pi / 2) * j / 6
            sec.append((cx + math.cos(a) * rad, cz + math.sin(a) * rad))
    k.prism(T, sec, tank_len, (0, gap0 + tank_len / 2, 0), "y", "tank_alu", smooth=35.0)
    for f in (0.18, 0.82):
        yb = gap0 + tank_len * f
        strap = [(x * 1.02 + (tx0 + tx1) / 2 * -0.02, z) for x, z in sec]
        k.prism(T, [(x + (0.006 if x > (tx0 + tx1) / 2 else -0.006), z + (0.006 if z > tz0 + tank_h / 2 else -0.006)) for x, z in sec],
                0.04, (0, yb, 0), "y", "chassis", smooth=35.0)
        k.box(T, (0.06, 0.05, 0.12), (tx0 - 0.03, yb, tz0 + tank_h * 0.6), "chassis", bevel=0.01)
    k.lathe(T, [(0.065, 0.0), (0.065, 0.025), (0.05, 0.04), (0.001, 0.042)], ((tx0 + tx1) / 2, gap0 + tank_len * 0.5, tz0 + tank_h),
            "z", "chrome", segs=20)
    if g.bs6:
        # DEF (AdBlue) tank with its blue cap, next to the fuel tank.
        k.box(T, (0.32, 0.35, 0.35), (tx1 - 0.16, gap0 + tank_len + 0.22, tz0 + 0.18), "plastic_grey", bevel=0.05, segs=3)
        k.cyl(T, 0.04, 0.03, (tx1 - 0.16, gap0 + tank_len + 0.22, tz0 + 0.37), "z", "hose_blue", segs=16)
    if not g.mini:
        # Battery box (right): ribbed lid, latches.
        bx0 = -g.hw + 0.14
        bl = min(0.6, gap1 - gap0)
        k.box(T, (0.5, bl, 0.37), (bx0 + 0.25, gap0 + bl / 2, tz0 + 0.235), "trim_black", bevel=0.025, segs=3)
        for i in range(5):
            k.box(T, (0.012, bl - 0.08, 0.30), (bx0 - 0.004, gap0 + bl / 2, tz0 + 0.24), "trim_black", bevel=0.003) if i == 0 else None
            k.box(T, (0.44, 0.02, 0.012), (bx0 + 0.25, gap0 + 0.06 + i * (bl - 0.12) / 4, tz0 + 0.43), "trim_black", bevel=0.004)
        for f in (0.25, 0.75):
            k.box(T, (0.02, 0.04, 0.06), (bx0 - 0.012, gap0 + bl * f, tz0 + 0.33), "steel", bevel=0.005)
        # Air tanks between the rails: domed ends, drain valves, bands.
        alen = min(0.9, gap1 - gap0 + 0.4)
        for s in (-1, 1):
            ac = (s * 0.18, (gap0 + gap1) / 2 + 0.3, g.rail_top - g.rail_h - 0.13)
            prof = [(0.001, -alen / 2 - 0.04), (0.06, -alen / 2 - 0.03), (0.10, -alen / 2 - 0.01), (0.11, -alen / 2 + 0.03),
                    (0.11, alen / 2 - 0.03), (0.10, alen / 2 + 0.01), (0.06, alen / 2 + 0.03), (0.001, alen / 2 + 0.04)]
            k.lathe(T, prof, ac, "y", "chassis", segs=20, rot=(-math.pi / 2, 0, 0))
            for f in (-0.3, 0.3):
                k.lathe(T, [(0.116, -0.012), (0.116, 0.012)], (ac[0], ac[1] + f * alen, ac[2]), "y", "steel", segs=20,
                        rot=(-math.pi / 2, 0, 0))
            k.cyl(T, 0.01, 0.05, (ac[0], ac[1], ac[2] - 0.13), "z", "steel", segs=6)
    # Exhaust: vertical stack behind the cab on tractors, under-floor
    # silencer with a perforated heat shield otherwise.
    if g.tractor:
        ex = -(g.hw - 0.28)
        k.cyl(T, 0.075, g.H - 0.08 - 1.0, (ex, g.y1 + 0.16, (g.H - 0.08 + 1.0) / 2), "z", "exhaust", segs=20)
        k.lathe(T, [(0.10, 0.0), (0.10, 1.0)], (ex, g.y1 + 0.16, g.H - 1.15), "z", "chrome", segs=24)
        k.lathe(T, [(0.11, 0.0), (0.11, 0.6)], (ex, g.y1 + 0.16, g.H - 1.0), "z", "mesh_guard", segs=24, a0=math.pi, a1=2 * math.pi)
        for z in (g.H - 1.05, g.H - 0.45):
            k.tube(T, [(ex, g.y1 + 0.05, z), (ex, g.y1 + 0.16 - 0.11, z)], 0.012, "chassis", segs=6)
    elif not g.mini:
        ex = -(g.rail_x + 0.24)
        ez = g.rail_top - g.rail_h - 0.12
        k.lathe(T, [(0.05, -0.55), (0.15, -0.42), (0.17, -0.38), (0.17, 0.38), (0.15, 0.42), (0.05, 0.55)], (ex, gap0 + 0.55, ez), "y",
                "exhaust", segs=24, rot=(-math.pi / 2, 0, 0))
        k.lathe(T, [(0.185, -0.30), (0.185, 0.30)], (ex, gap0 + 0.55, ez), "y", "mesh_guard", segs=24, a0=0.0, a1=math.pi,
                rot=(-math.pi / 2, 0, 0))
        k.tube(T, [(ex, gap0 + 1.1, ez), (ex - 0.05, gap0 + 1.25, ez - 0.05), (ex - 0.12, gap0 + 1.35, ez - 0.18)], 0.045, "exhaust", segs=12)
    # Air cleaner drum behind the cab (heavy rigids), with its intake hose.
    if g.heavy and not g.tractor:
        ac = (-(g.hw - 0.30), g.y1 + 0.22, g.rail_top + 0.25)
        k.lathe(T, [(0.001, -0.30), (0.17, -0.29), (0.19, -0.26), (0.19, 0.26), (0.17, 0.29), (0.001, 0.30)], ac, "z", "trim_black",
                segs=28)
        for f in (-0.12, 0.12):
            k.lathe(T, [(0.195, f - 0.015), (0.195, f + 0.015)], ac, "z", "steel", segs=28)
        k.tube(T, [(ac[0], ac[1], ac[2] - 0.30), (ac[0] + 0.15, ac[1] - 0.10, g.rail_top - 0.1), (0.0, ac[1] - 0.4, g.rail_top - 0.25)],
               0.06, "rubber", segs=12)
    # Tractor: catwalk, fifth wheel hint, trailer air and electric coils.
    if g.tractor:
        fw = g.t["fifth_wheel"]
        fw_y = -(g.wb / 2 - float(fw["offset"]))
        cw_end = min(fw_y - 0.7, g.y1 + 1.1)
        k.span(T, -0.55, 0.55, g.y1 + 0.32, cw_end, g.rail_top, g.rail_top + 0.03, "tread_plate", uv="z")
        for i, reg in enumerate(("hose_red", "hose_blue", "trim_black")):
            x = -0.2 + i * 0.2
            pts = []
            for j in range(40):
                a = j / 39 * 7 * math.pi
                pts.append((x + math.cos(a) * 0.05, g.y1 + 0.12 + math.sin(a) * 0.05, g.zb - 0.05 - j * 0.012))
            k.tube(T, pts, 0.01, reg, segs=6)
    # Spare wheel in a carrier under the rear overhang (rigids with room).
    if not g.tractor and g.rear_axles:
        yl = g.axle_y[g.rear_axles[-1]] + g.r + 0.15
        if g.rear_y - 0.35 - yl > 2 * g.r * 0.9:
            sc = (0, (yl + g.rear_y - 0.35) / 2, g.rail_top - g.rail_h - g.tyre_w / 2 - 0.05)
            from mathutils import Matrix, Vector  # type: ignore
            tp.tyre(k, "spare_tmp", g.r * 0.95, g.tyre_w, (0, 0, 0), 1, 32, True)
            tp.rim(k, "spare_tmp", g.r * 0.95, g.tyre_w, (0, 0, 0), 1, segs=28)
            k.move("spare_tmp", "trim", Matrix.Translation(Vector(sc)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))
            for s in (-1, 1):
                k.beam(T, (s * (g.r * 0.95 + 0.04), sc[1], sc[2] - 0.05), (s * (g.r * 0.95 + 0.04), sc[1], g.rail_top - g.rail_h), 0.04,
                       "chassis")
            k.box(T, (2 * g.r * 0.95 + 0.12, 0.05, 0.04), (0, sc[1], sc[2] - g.tyre_w / 2 - 0.03), "chassis", bevel=0.008)


def running_gear(k: Kit, g: Lay) -> None:
    """Engine-bay ancillaries, radiator pack, steering gear, fuel and air
    lines, wiring looms and side marker lamps: what you see under a
    cab-over from the side and the kerb."""
    T = "trim"
    hw = g.hw
    ez = g.r + 0.12
    if not g.mini:
        # Radiator pack behind the front panel: core, tanks, shroud, fan.
        ry = g.y0f + 0.22
        rz0, rz1 = max(g.r * 0.8, 0.45), g.zf - 0.10
        if rz1 - rz0 > 0.2:
            rw = min(0.95, 2 * g.rail_x + 0.1)
            k.box(T, (rw, 0.06, rz1 - rz0), (0, ry, (rz0 + rz1) / 2), "radiator", uv="y", bevel=0.006)
            for z in (rz0 - 0.03, rz1 + 0.03):
                k.box(T, (rw + 0.04, 0.09, 0.06), (0, ry, z), "trim_black", bevel=0.015, segs=3)
            fr = min(rw, rz1 - rz0) * 0.42
            fc = (0, ry + 0.12, (rz0 + rz1) / 2)
            k.lathe(T, [(fr + 0.03, -0.06), (fr + 0.05, 0.0), (fr + 0.05, 0.08), (fr + 0.03, 0.10)], fc, "y", "trim_black", segs=40,
                    rot=(-math.pi / 2, 0, 0))
            for i in range(7):
                a = 2 * math.pi * i / 7
                k.box(T, (0.012, fr * 0.8, 0.09), (fc[0] + math.cos(a) * fr * 0.5, fc[1] + 0.04, fc[2] + math.sin(a) * fr * 0.5),
                      "plastic_grey", rot=(0.0, math.radians(25), a + math.pi / 2), bevel=0.004)
            k.cyl(T, 0.06, 0.06, (fc[0], fc[1] + 0.06, fc[2]), "y", "chassis", segs=20)
            # Hoses to the engine.
            k.tube(T, [(rw * 0.35, ry + 0.03, rz1), (rw * 0.3, ry + 0.25, rz1 - 0.05), (0.15, g.y0f + 0.5, ez + 0.5)], 0.03,
                   "rubber", segs=12)
            k.tube(T, [(-rw * 0.35, ry + 0.03, rz0), (-rw * 0.3, ry + 0.3, rz0 + 0.02), (-0.15, g.y0f + 0.55, ez + 0.15)], 0.03,
                   "rubber", segs=12)
        # Engine ancillaries on the block (block at y0f+0.75).
        by = g.y0f + 0.75
        for s in (-1, 1):
            # Rocker cover ribs and the manifold side.
            k.box(T, (0.06, 0.8, 0.10), (s * 0.30, by, ez + 0.62), "trim_black", bevel=0.02, segs=3)
        k.cyl(T, 0.085, 0.16, (0.33, by - 0.25, ez + 0.35), "x", "chassis", segs=24)          # alternator
        k.lathe(T, [(0.09, -0.012), (0.095, 0.0), (0.09, 0.012)], (0.33, by - 0.25, ez + 0.35), "x", "rubber", segs=24,
                rot=(0, math.pi / 2, 0))
        k.lathe(T, [(0.001, 0.0), (0.05, 0.01), (0.055, 0.04), (0.055, 0.17), (0.045, 0.19), (0.02, 0.20)],
                (0.32, by + 0.15, ez + 0.05), "z", "hose_blue", segs=20)                       # oil filter
        k.cyl(T, 0.065, 0.24, (-0.30, by + 0.42, ez + 0.08), "y", "chassis", segs=20)       # starter
        # Turbocharger snail with its pipes (exhaust side, right).
        tc = (-0.36, by + 0.05, ez + 0.52)
        k.lathe(T, [(0.001, -0.07), (0.10, -0.06), (0.12, -0.02), (0.12, 0.02), (0.10, 0.06), (0.001, 0.07)], tc, "x", "steel",
                segs=28, rot=(0, math.pi / 2, 0))
        k.lathe(T, [(0.001, -0.05), (0.08, -0.04), (0.09, 0.0), (0.08, 0.04), (0.001, 0.05)], (tc[0], tc[1] + 0.13, tc[2]), "x",
                "exhaust", segs=24, rot=(0, math.pi / 2, 0))
        k.tube(T, [(tc[0], tc[1] - 0.05, tc[2] + 0.08), (tc[0] + 0.05, tc[1] - 0.25, tc[2] + 0.12), (0.0, g.y0f + 0.30, ez + 0.7)],
               0.045, "rubber", segs=14)
        # Steering box (RHD: driver's side) and drag link to the front axle.
        sb = (-(g.rail_x + 0.10), g.axle_y[0] - 0.30, g.rail_top - 0.10)
        k.box(T, (0.14, 0.20, 0.18), sb, "chassis", bevel=0.03, segs=3)
        k.tube(T, [(sb[0], sb[1], sb[2] - 0.12), (sb[0] - 0.05, g.axle_y[0] + 0.05, g.r + 0.08),
                   (-(float(g.t["axles"][0]["track"]) / 2 - 0.2), g.axle_y[0] + 0.12, g.r + 0.06)], 0.022, "steel", segs=10)
    if g.mini:
        # Mini truck: engine under the seats, driving a rear transaxle
        # through a short shaft; small radiator behind the front grille;
        # silencer and battery under the deck.
        ey = g.y1 - 0.15
        ez_m = g.r + 0.18
        k.box(T, (0.42, 0.45, 0.36), (0.05, ey, ez_m), "chassis", bevel=0.04, segs=3)
        k.box(T, (0.30, 0.42, 0.06), (0.05, ey, ez_m + 0.21), "trim_black", bevel=0.02, segs=3)
        for j in range(4):
            k.cyl(T, 0.018, 0.10, (0.05 - 0.12 + j * 0.08, ey, ez_m + 0.26), "z", "rubber", segs=12)
        k.cyl(T, 0.06, 0.12, (0.30, ey - 0.12, ez_m + 0.05), "x", "chassis", segs=24)
        k.lathe(T, [(0.001, 0.0), (0.04, 0.008), (0.045, 0.03), (0.045, 0.13), (0.035, 0.15), (0.015, 0.16)],
                (-0.18, ey + 0.10, ez_m - 0.12), "z", "hose_blue", segs=20)
        k.box(T, (0.28, 0.30, 0.24), (0.05, ey + 0.36, ez_m - 0.04), "chassis", bevel=0.04, segs=3)
        ra_y = g.axle_y[-1]
        k.tube(T, [(0.05, ey + 0.52, ez_m - 0.06), (0.0, ra_y - 0.2, g.r + 0.02)], 0.03, "steel", segs=16)
        for p_ in ((0.05, ey + 0.52, ez_m - 0.06), (0.0, ra_y - 0.2, g.r + 0.02)):
            k.lathe(T, [(0.045, -0.03), (0.05, 0.0), (0.045, 0.03)], p_, "y", "chassis", segs=20, rot=(-math.pi / 2, 0, 0))
        # Radiator pack behind the grille.
        ry = g.y0f + 0.16
        k.box(T, (0.42, 0.05, 0.34), (0, ry, g.bump_hi + 0.2), "radiator", uv="y", bevel=0.006)
        k.lathe(T, [(0.16, -0.04), (0.17, 0.0), (0.17, 0.06), (0.16, 0.08)], (0, ry + 0.09, g.bump_hi + 0.2), "y", "trim_black",
                segs=40, rot=(-math.pi / 2, 0, 0))
        for i in range(6):
            a = 2 * math.pi * i / 6
            k.box(T, (0.01, 0.12, 0.06), (math.cos(a) * 0.07, ry + 0.11, g.bump_hi + 0.2 + math.sin(a) * 0.07), "plastic_grey",
                  rot=(0.0, math.radians(25), a + math.pi / 2), bevel=0.003)
        k.tube(T, [(0.15, ry + 0.03, g.bump_hi + 0.33), (0.12, ry + 0.6, g.bump_hi + 0.25), (0.1, ey - 0.2, ez_m + 0.1)], 0.022,
               "rubber", segs=12)
        k.tube(T, [(-0.15, ry + 0.03, g.bump_hi + 0.08), (-0.12, ry + 0.6, g.bump_hi + 0.05), (-0.05, ey - 0.2, ez_m - 0.1)], 0.022,
               "rubber", segs=12)
        # Silencer and tail pipe, battery box.
        sc = (-(g.rail_x + 0.16), ra_y - 0.55, g.rail_top - g.rail_h - 0.10)
        k.lathe(T, [(0.03, -0.30), (0.10, -0.24), (0.11, -0.2), (0.11, 0.2), (0.10, 0.24), (0.03, 0.30)], sc, "y", "exhaust", segs=32,
                rot=(-math.pi / 2, 0, 0))
        k.lathe(T, [(0.118, -0.16), (0.118, 0.16)], sc, "y", "mesh_guard", segs=32, a0=0.0, a1=math.pi, rot=(-math.pi / 2, 0, 0))
        k.tube(T, [(-0.1, ey + 0.1, ez_m - 0.15), (sc[0] + 0.05, sc[1] - 0.35, sc[2]), (sc[0], sc[1] - 0.30, sc[2])], 0.025,
               "exhaust", segs=12)
        k.tube(T, [(sc[0], sc[1] + 0.30, sc[2]), (sc[0] - 0.02, sc[1] + 0.55, sc[2] - 0.05)], 0.022, "exhaust", segs=12)
        k.box(T, (0.26, 0.20, 0.22), (g.rail_x + 0.18, ey + 0.1, g.rail_top - g.rail_h - 0.08), "trim_black", bevel=0.02, segs=3)
        for i in range(4):
            k.box(T, (0.22, 0.015, 0.01), (g.rail_x + 0.18, ey + 0.03 + i * 0.045, g.rail_top - g.rail_h + 0.035), "trim_black",
                  bevel=0.003)
    # Wiring loom and air lines along both rail webs, clipped every 0.45 m.
    ya, yb = g.y0f + 0.5, g.rear_y - 0.35
    for s in (-1, 1):
        x = s * (g.rail_x - 0.01)
        for j, (dz, reg, rr) in enumerate(((-0.06, "trim_black", 0.012), (-0.10, "hose_red", 0.007), (-0.13, "hose_blue", 0.007))):
            z = g.rail_top + dz
            k.tube(T, [(x, ya, z), (x, (ya + yb) / 2, z - 0.005), (x, yb, z)], rr, reg, segs=8)
        y = ya
        while y < yb:
            k.box(T, (0.02, 0.025, 0.10), (x - s * 0.012, y, g.rail_top - 0.10), "chassis", bevel=0.004)
            y += 0.45
    # Fuel feed and return from the tank to the engine.
    if not g.mini:
        tx = hw - 0.12 - 0.55
        k.tube(T, [(tx, g.gap0 + 0.2, max(0.42, g.rail_top - g.rail_h - 0.55) + 0.4), (g.rail_x - 0.05, g.gap0 - 0.2, g.rail_top - 0.2),
                   (0.25, g.y0f + 1.0, g.r + 0.35)], 0.008, "trim_black", segs=6)
    # Side marker lamps (amber) on brackets along the chassis (N2/N3).
    if not g.mini and not g.tractor:
        y = g.gap1 + 0.2
        marks = []
        while y < g.rear_y - 0.4:
            if all(abs(y - ay) > g.r + 0.15 for ay in g.axle_y):
                marks.append(y)
            y += 1.2
        for y in marks:
            for s in (-1, 1):
                x = s * (hw - 0.05)
                k.beam(T, (s * g.rail_x, y, g.rail_top - 0.05), (x, y, g.rail_top - 0.12), 0.02, "chassis")
                k.box(T, (0.03, 0.09, 0.05), (x + s * 0.012, y, g.rail_top - 0.14), "trim_black", bevel=0.008)
                k.box(T, (0.012, 0.075, 0.035), (x + s * 0.03, y, g.rail_top - 0.14), "lamp_amber", bevel=0.004)


# ----------------------------------------------------------------- rear end
def rear_end(k: Kit, g: Lay) -> None:
    T = "trim"
    hw = g.hw
    r = g.r
    # Front mudguards (upper half hidden by the cab) and rear mudguards with
    # stays; plain rubber flaps (the art flaps are an accessory).
    for a_i, a in enumerate(g.t["axles"]):
        dual = bool(a["dual"])
        tw = g.tyre_w * (2.0 if dual else 1.0) + (0.04 if dual else 0.0)
        for s in (-1, 1):
            x = s * float(a["track"]) / 2
            if a_i == 0 or a["steer"] and g.axle_y[a_i] < g.y1 + r:
                k.lathe(T, [(r + 0.05, -tw / 2 - 0.03), (r + 0.08, -tw / 2 - 0.03), (r + 0.08, tw / 2 + 0.03), (r + 0.05, tw / 2 + 0.03)],
                        (x, g.axle_y[a_i], r), "xr", "trim_black", segs=24, a0=math.radians(-15), a1=math.radians(195),
                        smooth=40.0)
    if g.rear_axles:
        ra = g.rear_axles
        ya, yb = g.axle_y[ra[0]] - r - 0.06, g.axle_y[ra[-1]] + r + 0.06
        a_last = g.t["axles"][ra[-1]]
        dual = bool(a_last["dual"])
        tw = g.tyre_w * (2.0 if dual else 1.0) + (0.04 if dual else 0.0)
        gz = min(2 * r + 0.08, g.deck_h - 0.18)
        for s in (-1, 1):
            x = s * float(a_last["track"]) / 2
            k.box(T, (tw + 0.08, yb - ya, 0.025), (x, (ya + yb) / 2, gz + 0.012), "trim_black", bevel=0.008)
            for yy in (ya + 0.1, yb - 0.1):
                k.beam(T, (x, yy, gz), (s * g.rail_x, yy, g.rail_top - g.rail_h + 0.05), 0.03, "chassis")
            k.box(T, (tw + 0.04, 0.012, gz - max(0.22, r * 0.45)), (x, yb, (gz + max(0.22, r * 0.45)) / 2), "rubber", bevel=0.004)
    # Side underrun guards between the axle groups (N3 rigids).
    if g.heavy and not g.tractor and g.rear_axles:
        ga, gb = g.y1 + 0.3, g.axle_y[g.rear_axles[0]] - r - 0.12
        if gb - ga > 0.5:
            for s in (-1, 1):
                x = s * (hw - 0.06)
                for z in (0.55, 0.85):
                    k.box(T, (0.04, gb - ga, 0.10), (x, (ga + gb) / 2, z), "steel", bevel=0.01)
                for yy in (ga + 0.1, (ga + gb) / 2, gb - 0.1):
                    k.beam(T, (x, yy, 0.5), (s * g.rail_x, yy, g.rail_top - g.rail_h + 0.02), 0.035, "chassis")
    # Rear underrun protection (RUPD), lamp bar with tail clusters and
    # reflectors.
    rz = 0.5
    k.box(T, (g.W - 0.2, 0.12, 0.13), (0, g.rear_y - 0.07, rz), "chassis", bevel=0.015, segs=2)
    for s in (-1, 1):
        k.beam(T, (s * 0.43, g.rear_y - 0.07, rz), (s * 0.43, g.rear_y - 0.07, g.deck_h - 0.27), 0.06, "chassis", bevel=0.01)
    lamp_bar_z = g.deck_h - 0.32 if not g.tractor else 0.95
    k.box(T, (g.W - 0.16, 0.08, 0.10), (0, g.rear_y - 0.06, lamp_bar_z), "chassis", bevel=0.012)
    for s in (-1, 1):
        x = s * (hw - 0.30)
        k.box(T, (0.40, 0.03, 0.12), (x, g.rear_y - 0.015, lamp_bar_z), "trim_black", bevel=0.01)
        k.box(T, (0.37, 0.012, 0.10), (x, g.rear_y - 0.002, lamp_bar_z), "tail_cluster", uv="y", bevel=0.003)
        k.cyl(T, 0.035, 0.01, (s * (hw - 0.08), g.rear_y - 0.002, lamp_bar_z), "y", "lamp_red", segs=16)


# ------------------------------------------------------------------ decals
def decals_base(k: Kit, g: Lay) -> None:
    D = "decal_base"
    hw = g.hw
    e = 0.004
    # Plates: front on the bumper, rear on the lamp bar.
    pw = 0.50 if not g.mini else 0.34
    ph = pw * 0.26
    k.decal_end(D, f"plate_{g.id}", g.y0 + 0.012 - e, -pw / 2, pw / 2, g.bump_lo + 0.06, g.bump_lo + 0.06 + ph, facing=-1)
    lamp_bar_z = g.deck_h - 0.32 if not g.tractor else 0.95
    k.decal_end(D, f"plate_{g.id}", g.rear_y - 0.02 + e + 0.001, -pw / 2, pw / 2, lamp_bar_z - 0.20 - ph / 2, lamp_bar_z - 0.20 + ph / 2,
                facing=1)
    # OEM badge on the grille top, model badge on the doors.
    gz1 = g.zws - 0.06
    bw = 0.42 if not g.mini else 0.30
    k.decal_end(D, f"oem_{g.oem}", g.y0f - 0.045, -bw / 2, bw / 2, gz1 + 0.01, gz1 + 0.01 + bw * 0.2, facing=-1)
    for s in (-1, 1):
        mw = 0.34 if not g.mini else 0.24
        y_b = g.y_door - 0.08
        k.decal_side(D, f"model_{g.id}", s * (hw + 0.006 + e), y_b - 0.05 - mw, y_b - 0.05, g.zw - 0.06, g.zw - 0.06 + mw * 0.15)
    # Conspicuity tape (AIS-090 style): red/white on the RUPD, yellow on the
    # side guards / chassis sides, white on the front bumper ends.
    k.decal_strip_end(D, "tape_rear", g.rear_y - 0.01 + e, -hw + 0.1, hw - 0.1, 0.47, 0.53, facing=1)
    if g.heavy and not g.tractor and g.rear_axles:
        ga, gb = g.y1 + 0.3, g.axle_y[g.rear_axles[0]] - g.r - 0.12
        if gb - ga > 0.5:
            for s in (-1, 1):
                k.decal_strip_side(D, "tape_side", s * (hw - 0.04 + e), ga, gb, 0.83, 0.87)
    for s in (-1, 1):
        k.decal_end(D, "tape_front", g.y0 + 0.012 - e, s * (hw - 0.05) - 0.12 * (1 if s > 0 else 0), s * (hw - 0.05) + 0.12 * (0 if s > 0 else 1),
                    g.bump_hi - 0.08, g.bump_hi - 0.03, facing=-1)
    # Pinstripe along the cab sides under the windows (tasteful default).
    for s in (-1, 1):
        k.decal_strip_side(D, "stripe_pin", s * (hw + e), g.y0f + g.cr + 0.04, g.y1 - 0.11, g.zw - 0.30, g.zw - 0.26)


def decals_cab_art(k: Kit, g: Lay) -> None:
    """Cab art per decal choice: door panels, the header over the windscreen
    and (tractors) the cab back wall for the rear slogans."""
    hw, e = g.hw, 0.004
    y_a, y_b = g.y0f + g.cr + 0.05, g.y_door - 0.10
    z_lo = (g.zb - 0.12) if not g.mini else g.zb + 0.04
    door_h = g.zw - 0.30 - z_lo
    header_z0 = g.zwt + 0.07
    header_z1 = g.H - 0.15

    def doors(item, region, h_frac=0.75, top=False):
        for s in (-1, 1):
            hgt = door_h * h_frac
            w = min(y_b - y_a, hgt * _aspect(region))
            yc = (y_a + y_b) / 2
            z0 = (g.zw - 0.34 - hgt) if top else z_lo + 0.03
            k.decal_side(f"decal_{item}", region, s * (hw + 0.006 + e), yc - w / 2, yc + w / 2, z0, z0 + hgt)

    def header(item, region):
        if header_z1 - header_z0 < 0.08:
            return
        h = header_z1 - header_z0
        w = min(g.W - 0.5, h * _aspect(region))
        k.decal_end(f"decal_{item}", region, g.y0f + g.rake - 0.003, -w / 2, w / 2, header_z0, header_z1, facing=-1)

    def door_border(item, region):
        for s in (-1, 1):
            k.decal_strip_side(f"decal_{item}", region, s * (hw + 0.006 + e), y_a, y_b, z_lo, z_lo + 0.10)

    def back_wall(item, region, z0, h):
        if not g.tractor:
            return
        w = min(g.W - 0.3, h * _aspect(region))
        k.decal_end(f"decal_{item}", region, g.y1 + e, -w / 2, w / 2, z0, z0 + h, facing=1)

    doors("peacock", "peacock_panel", 0.85)
    door_border("lotus_border", "border_lotus")
    back_wall("horn_ok_please", "rear_horn_ok_please", g.zw - 0.1, 0.5)
    back_wall("use_dipper", "use_dipper", g.zw + 0.45, 0.12)
    # Regional families.
    doors("art_northern", "medallion_northern", 0.8)
    header("art_northern", "nazar_eyes")
    door_border("art_rajasthani", "border_mirror")
    doors("art_rajasthani", "medallion_rajasthani", 0.62, top=True)
    header("art_maharashtrian", "banner_aai")
    door_border("art_maharashtrian", "border_paithani")
    doors("art_maharashtrian", "medallion_maharashtrian", 0.62, top=True)
    door_border("art_southern", "border_kolam")
    doors("art_southern", "medallion_southern", 0.62, top=True)
    header("art_southern", "sound_horn")


def _aspect(region: str) -> float:
    x0, y0, x1, y1 = tp.LAYOUT["sheets"]["truck_decals"][region]
    return (x1 - x0 - 2 * tp.INSET) / max(y1 - y0 - 2 * tp.INSET, 1)


# ------------------------------------------------------------- accessories
def accessories(k: Kit, g: Lay) -> None:
    hw = g.hw
    # Air horns: twin chrome trumpets under the cab, ahead of the steps.
    A = "acc_air_horn"
    for i, L in enumerate((0.42, 0.32)):
        x = -(g.rail_x + 0.12) - i * 0.0
        z = g.zb - 0.20 - i * 0.09
        k.lathe(A, [(0.012, 0.0), (0.014, L * 0.6), (0.025, L * 0.85), (0.055, L), (0.058, L + 0.005)],
                (x, g.y0f + 0.25, z), "y", "chrome", segs=20, rot=(math.pi / 2, 0, 0))
        k.cyl(A, 0.03, 0.06, (x, g.y0f + 0.25 + 0.03, z), "y", "chrome", segs=14)
    # Chrome bumper (replaces the black one).
    bumper(k, g, "acc_chrome_bumper", chrome=True)
    # Roof light bar on the header face (kept under the roof line).
    R = "acc_roof_lights"
    if not g.mini:
        z = g.H - 0.20
        k.box(R, (g.W * 0.75, 0.05, 0.08), (0, g.y0f + g.rake - 0.03, z), "chrome", bevel=0.012)
        for i in range(6):
            x = -g.W * 0.32 + i * g.W * 0.128
            k.lathe(R, [(0.035, 0.0), (0.036, -0.02), (0.03, -0.03)], (x, g.y0f + g.rake - 0.055, z), "y", "chrome", segs=16,
                    rot=(-math.pi / 2, 0, 0))
            k.lathe(R, [(0.03, -0.03), (0.001, -0.036)], (x, g.y0f + g.rake - 0.055, z), "y", "headlamp_round", segs=16, uv="y",
                    rot=(-math.pi / 2, 0, 0))
    # Mud flaps with art (rear) and reflectors.
    M = "acc_mud_flaps"
    if g.rear_axles:
        a_last = g.t["axles"][g.rear_axles[-1]]
        dual = bool(a_last["dual"])
        tw = g.tyre_w * (2.0 if dual else 1.0) + (0.04 if dual else 0.0)
        yb = g.axle_y[g.rear_axles[-1]] + g.r + 0.06
        gz = min(2 * g.r + 0.08, g.deck_h - 0.18)
        z0 = max(0.18, g.r * 0.40)
        # Geometry flaps carry the art via the decal material, so this group
        # is a decal group (one material per object).
        for s in (-1, 1):
            x = s * float(a_last["track"]) / 2
            k.decal_end(M, "mudflap_art", yb + 0.008, x - tw / 2 - 0.02, x + tw / 2 + 0.02, z0, gz, facing=1)
            k.decal_end(M, "mudflap_art", yb + 0.004, x - tw / 2 - 0.02, x + tw / 2 + 0.02, z0, gz, facing=-1)
    # Tassels on the mirror arms.
    TS = "acc_tassels"
    reach = 0.14 if g.mini else 0.26
    for s in (-1, 1):
        x = s * (hw + reach * 0.5)
        yb = g.y0f + 0.10 + g.rake * 0.3
        for j in range(3):
            k.tube(TS, [(x + j * 0.02 - 0.02, yb, g.zw + 0.02), (x + j * 0.02 - 0.02, yb, g.zw - 0.16)], 0.008,
                   "fringe_red" if j % 2 == 0 else "fringe_gold", segs=6)
            k.lathe(TS, [(0.001, 0.0), (0.02, -0.02), (0.012, -0.06), (0.001, -0.07)], (x + j * 0.02 - 0.02, yb, g.zw - 0.16), "z",
                    "fringe_gold" if j % 2 == 0 else "fringe_red", segs=10)


# ---------------------------------------------------------------- interior
def interior(k: Kit, g: Lay) -> None:
    I = "interior"
    P = "interior_paint"
    hw, th = g.hw, g.th
    ix0, ix1 = -hw + th, hw - th
    y0f, y1, zf = g.y0f, g.y1, g.zf
    sx, sy = g.sx, g.sy
    # Floor: ribbed rubber mat.
    k.span(I, ix0, ix1, y0f + th, y1 - th, zf - 0.03, zf, "rubber_mat", "cabin")
    for i in range(int((y1 - y0f) / 0.05)):
        y = y0f + 0.1 + i * 0.05
        if y > y1 - 0.1:
            break
        k.box(I, (ix1 - ix0 - 0.2, 0.012, 0.006), (0, y, zf + 0.003), "rubber_mat", "cabin")
    # Engine tunnel (cab-over) with its cover and the gear lever boot.
    tun_h = 0.22 if g.mini else (0.20 if g.high else 0.36)
    tun_y1 = min(y1 - 0.1, y0f + 0.40 + g.cab_len * 0.5)
    k.box(I, (0.72, tun_y1 - (y0f + 0.40), tun_h), (0, (y0f + 0.40 + tun_y1) / 2, zf + tun_h / 2), "dash_grain", "cabin", bevel=0.06, segs=4)
    # Dashboard: shaped panels with a soft top roll.
    wheel_front = g.wheel_c[1] - 0.13
    dd = min(max(wheel_front - 0.02 - (y0f + th), 0.06), 0.45)
    dz0, dz1 = g.zws - 0.30, g.zws + 0.02
    dash_reg = "dash_beige" if g.old else "dash_grain"
    k.box(I, (hw - th, dd, dz1 - dz0), ((ix0 + 0.0) / 2, y0f + th + dd / 2, (dz0 + dz1) / 2), dash_reg, "cabin", bevel=0.03, segs=4)
    pd = min(0.42, dd + 0.18)
    k.box(I, (hw - th, pd, dz1 - dz0), ((ix1 + 0.0) / 2, y0f + th + pd / 2, (dz0 + dz1) / 2), dash_reg, "cabin", bevel=0.04, segs=4)
    k.lathe(I, [(0.035, -(g.W - 0.2) / 2), (0.035, (g.W - 0.2) / 2)], (0, y0f + th + 0.06, dz1 - 0.01), "x", dash_reg, "cabin",
            segs=12, rot=(0, math.pi / 2, 0))
    # Glovebox lid and air vents (louvres) on the passenger side.
    k.box(I, (0.40, 0.01, 0.16), (sx * 0.9, y0f + th + pd + 0.002, dz0 + 0.10), "plastic_grey", "cabin", bevel=0.008)
    for vx in (-sx - 0.30, sx * 0.4, sx * 1.35):
        if abs(vx) > hw - 0.12:
            continue
        vy = y0f + th + (dd if vx < 0 else pd) + 0.004
        k.box(I, (0.16, 0.012, 0.09), (vx, vy, dz1 - 0.07), "plastic_grey", "cabin", bevel=0.006)
        for j in range(5):
            k.box(I, (0.14, 0.02, 0.006), (vx, vy + 0.008, dz1 - 0.105 + j * 0.016), "dash_grain", "cabin", bevel=0.002)
    # Instrument binnacle facing the driver with the gauge faces (cabin
    # sheet) under bezels and needles.
    bx = -sx
    by1 = y0f + th + dd
    bz = dz1 - 0.02
    k.box(I, (0.56, 0.14, 0.12), (bx, by1 - 0.06, dz1 + 0.05), dash_reg, "cabin", bevel=0.04, segs=4)
    if g.digital:
        k.box(I, (0.44, 0.02, 0.15), (bx, by1 + 0.002, bz - 0.02), "plastic_grey", "cabin", bevel=0.01)
        k.quad(I, [(bx + 0.20, by1 + 0.0135, bz - 0.085), (bx - 0.20, by1 + 0.0135, bz - 0.085), (bx - 0.20, by1 + 0.0135, bz + 0.045),
                   (bx + 0.20, by1 + 0.0135, bz + 0.045)], "digital_cluster", mat="cabin")
    else:
        gauges = [("gauge_tacho", -0.125, 0.06), ("gauge_speedo", 0.125, 0.06)]
        for reg, gx, gr in gauges:
            c = (bx + gx, by1 + 0.006, bz - 0.01)
            k.lathe(I, [(gr * 1.18, 0.0), (gr * 1.22, 0.012), (gr * 1.12, 0.018), (gr * 1.02, 0.014)], c, "y", "chrome", "cabin", segs=32,
                    rot=(-math.pi / 2, 0, 0))
            _disc(k, I, c, gr, reg, "cabin", -1)
            k.box(I, (0.004, 0.003, gr * 0.85), (c[0] + gr * 0.2, c[1] + 0.006, c[2] + gr * 0.2), "needle_red", "cabin",
                  rot=(0, math.radians(-40), 0))
    # Air-brake pressure gauge (prominent on Indian trucks) and fuel/temp.
    for reg, gx, gr in (("gauge_air", -0.33 if not g.mini else -0.0, 0.045), ("gauge_fuel_temp", 0.33, 0.04)):
        if g.mini and reg == "gauge_air":
            continue
        c = (bx + gx, by1 + 0.004, bz - 0.04)
        if abs(c[0]) > hw - 0.08:
            continue
        k.lathe(I, [(gr * 1.2, 0.0), (gr * 1.22, 0.01), (gr * 1.05, 0.012)], c, "y", "chrome", "cabin", segs=28, rot=(-math.pi / 2, 0, 0))
        _disc(k, I, c, gr, reg, "cabin", -1)
    # Centre stack: music system and switch strip.
    k.box(I, (0.34, 0.12, 0.38), (0, y0f + th + dd + 0.06, dz0 + 0.01), dash_reg, "cabin", bevel=0.02, segs=3)
    sy_f = y0f + th + dd + 0.122
    k.quad(I, [(0.15, sy_f, dz0 + 0.05), (-0.15, sy_f, dz0 + 0.05), (-0.15, sy_f, dz0 + 0.125), (0.15, sy_f, dz0 + 0.125)],
           "music_system", mat="cabin")
    k.quad(I, [(0.15, sy_f, dz0 - 0.08), (-0.15, sy_f, dz0 - 0.08), (-0.15, sy_f, dz0 - 0.005), (0.15, sy_f, dz0 - 0.005)],
           "switch_panel", mat="cabin")
    for i in range(8):
        x = 0.15 - (i + 0.5) * 0.3 / 8
        k.box(I, (0.024, 0.016, 0.036), (x, sy_f + 0.008, dz0 - 0.042), "plastic_grey", "cabin", bevel=0.004)
    for kx in (-0.12, 0.12):
        k.cyl(I, 0.016, 0.02, (kx, sy_f + 0.01, dz0 + 0.087), "y", "chrome", "cabin", segs=16)
    # Steering column with shroud and stalks.
    col_dir = (0.0, -math.cos(math.radians(30)), -math.sin(math.radians(30)))
    wc = g.wheel_c
    col_len = max(min(0.45, (wc[1] - (y0f + th + 0.03)) / -col_dir[1]), 0.08)
    end = (wc[0], wc[1] + col_dir[1] * col_len, wc[2] + col_dir[2] * col_len)
    k.beam(I, wc, end, 0.06, "dash_grain", "cabin", bevel=0.015)
    k.box(I, (0.11, 0.12, 0.10), (wc[0], wc[1] - 0.10, wc[2] - 0.06), "dash_grain", "cabin", bevel=0.03, segs=3)
    for s in (-1, 1):
        k.tube(I, [(wc[0] + s * 0.05, wc[1] - 0.08, wc[2] - 0.04), (wc[0] + s * 0.17, wc[1] - 0.06, wc[2] - 0.02)], 0.007, "plastic_grey",
               "cabin", segs=6)
    # Pedals on stalks.
    for i, px in enumerate((-0.14, 0.0, 0.14)):
        x = -sx + px
        k.box(I, (0.07 if i else 0.06, 0.02, 0.10), (x, y0f + 0.24, zf + 0.14), "rubber_mat", "cabin", rot=(math.radians(-25), 0, 0), bevel=0.006)
        k.beam(I, (x, y0f + 0.25, zf + 0.18), (x, y0f + 0.20, zf + 0.42), 0.018, "steel", "cabin")
    # Seats: driver suspension seat, a two-seat bench for co-driver and helper.
    seat_y = g.y0 + g.sz
    seat_reg = "vinyl_maroon" if g.old else "fabric_seat"
    for x, wdt in ((-sx, 0.5), (sx * 0.85, 0.72 if not g.mini else 0.5)):
        _cushion(k, I, (x, seat_y + 0.08, sy - 0.455), wdt, 0.52, 0.11, seat_reg, ribs=5)
        _cushion(k, I, (x, seat_y + 0.40, sy - 0.10), wdt, 0.62, 0.10, seat_reg, ribs=6, upright=True)
        k.span(I, x - wdt / 2 + 0.06, x + wdt / 2 - 0.06, seat_y - 0.10, seat_y + 0.26, zf, sy - 0.51, "plastic_grey", "cabin", bevel=0.01)
        if x < 0:
            k.box(I, (0.28, 0.08, 0.18), (x, seat_y + 0.48, sy + 0.33), seat_reg, "cabin", bevel=0.03, segs=3)
            # Seat-belt webbing and buckle.
            k.tube(I, [(x - 0.24, seat_y + 0.45, sy + 0.30), (x + 0.05, seat_y + 0.30, sy - 0.05), (x + 0.22, seat_y + 0.25, sy - 0.40)],
                   0.008, "steering_grip", "cabin", segs=4)
            for s in (-1, 1):
                k.box(I, (0.06, 0.30, 0.04), (x + s * 0.30, seat_y + 0.10, sy - 0.32), "plastic_grey", "cabin", bevel=0.015)
    # Gear lever with boot, handbrake valve.
    gl = (-sx + 0.36, seat_y - 0.16)
    tun = zf + tun_h
    k.lathe(I, [(0.07, 0.0), (0.065, 0.03), (0.05, 0.06), (0.035, 0.09), (0.02, 0.12), (0.014, 0.13)], (gl[0], gl[1], tun), "z", "rubber_mat",
            "cabin", segs=16)
    k.cyl(I, 0.011, 0.34, (gl[0], gl[1], tun + 0.29), "z", "steel", "cabin", segs=10)
    k.lathe(I, [(0.001, -0.03), (0.028, -0.02), (0.032, 0.0), (0.026, 0.025), (0.001, 0.035)], (gl[0], gl[1], tun + 0.47), "z",
            "steering_grip", "cabin", segs=16)
    k.box(I, (0.06, 0.08, 0.05), (-sx + 0.30, seat_y + 0.10, tun + 0.03), "dash_grain", "cabin", bevel=0.01)
    k.cyl(I, 0.008, 0.09, (-sx + 0.30, seat_y + 0.10, tun + 0.09), "z", "steel", "cabin", segs=8)
    k.lathe(I, [(0.001, 0.0), (0.02, 0.01), (0.02, 0.03), (0.001, 0.04)], (-sx + 0.30, seat_y + 0.10, tun + 0.13), "z", "lamp_red", "cabin", segs=12)
    # Sleeper: mattress with tufting, curtain on a rail, storage lockers.
    if g.sleeper:
        bunk_d = min(0.62, y1 - th - (seat_y + 0.50))
        if bunk_d > 0.25:
            k.span(I, ix0, ix1, y1 - th - bunk_d, y1 - th, zf + 0.50, zf + 0.62, "plastic_grey", "cabin", bevel=0.01)
            _cushion(k, I, (0, y1 - th - bunk_d / 2, zf + 0.67), ix1 - ix0 - 0.06, bunk_d - 0.04, 0.10, "fabric_seat", ribs=12)
            rail_y = y1 - th - bunk_d - 0.02
            k.tube(I, [(ix0, rail_y, g.H - 0.12), (ix1, rail_y, g.H - 0.12)], 0.008, "chrome", "cabin", segs=8)
            _curtain(k, I, rail_y, ix0 + 0.05, ix0 + 0.55, zf + 0.75, g.H - 0.13)
            _curtain(k, I, rail_y, ix1 - 0.55, ix1 - 0.05, zf + 0.75, g.H - 0.13)
            k.span(I, ix0, ix1, y1 - th - 0.36, y1 - th, g.H - 0.40, g.H - 0.10, "plastic_grey", "cabin", bevel=0.015)
            for i in range(3):
                x = ix0 + (ix1 - ix0) * (i + 0.5) / 3
                k.box(I, (0.5, 0.01, 0.24), (x, y1 - th - 0.362, g.H - 0.25), "dash_grain", "cabin", bevel=0.006)
                k.box(I, (0.10, 0.02, 0.02), (x, y1 - th - 0.372, g.H - 0.18), "chrome", "cabin", bevel=0.005)
    # Linings: perforated headliner with a roof console, back wall, door
    # cards with pockets, handles, winders and arm rests.
    k.span(I, ix0, ix1, y0f + g.rake + th, y1 - th, g.H - 0.09, g.H - 0.07, "liner_perf", "cabin")
    k.box(I, (0.8, 0.30, 0.08), (0, y0f + g.rake + 0.30, g.H - 0.13), "plastic_grey", "cabin", bevel=0.02, segs=3)
    for s in (-1, 1):
        k.cyl(I, 0.05, 0.012, (s * 0.25, y0f + g.rake + 0.30, g.H - 0.175), "z", "plastic_grey", "cabin", segs=20)
        k.lathe(I, [(0.06, 0.0), (0.062, -0.01), (0.001, -0.012)], (s * 0.25, y0f + g.rake + 0.30, g.H - 0.175), "z", "lamp_clear",
                "cabin", segs=16)
    k.span(I, ix0, ix1, y1 - th - 0.012, y1 - th, zf, g.H - 0.09, "liner_perf", "cabin")
    for s in (-1, 1):
        xi = s * (hw - th)
        d_ = -s
        k.span(I, min(xi, xi + d_ * 0.02), max(xi, xi + d_ * 0.02), y0f + 0.15, y1 - th, zf + 0.05, g.zw - 0.02, "liner_perf", "cabin")
        yA, yB = y0f + 0.25, y0f + 0.25 + min(0.5, g.cab_len * 0.3)
        k.box(I, (0.06, yB - yA, 0.05), (xi + d_ * 0.04, (yA + yB) / 2, g.zw - 0.08), "dash_grain", "cabin", bevel=0.02, segs=3)
        k.box(I, (0.04, yB - yA - 0.05, 0.16), (xi + d_ * 0.035, (yA + yB) / 2, zf + 0.20), "dash_grain", "cabin", bevel=0.01)
        k.tube(I, [(xi + d_ * 0.02, yA + 0.05, g.zw - 0.20), (xi + d_ * 0.05, yA + 0.08, g.zw - 0.20), (xi + d_ * 0.05, yA + 0.18, g.zw - 0.20),
                   (xi + d_ * 0.02, yA + 0.21, g.zw - 0.20)], 0.01, "chrome", "cabin", segs=6)
        if g.old:
            c = (xi + d_ * 0.04, yA + 0.35, g.zw - 0.17)
            k.cyl(I, 0.03, 0.02, c, "x", "chrome", "cabin", segs=14)
            k.beam(I, c, (c[0] + d_ * 0.02, c[1] + 0.08, c[2] - 0.04), 0.012, "chrome", "cabin")
            k.cyl(I, 0.012, 0.05, (c[0] + d_ * 0.04, c[1] + 0.08, c[2] - 0.04), "x", "steering_grip", "cabin", segs=8)
        # Speaker grille in the door card.
        k.cyl(I, 0.07, 0.01, (xi + d_ * 0.025, yA + 0.10, zf + 0.32), "x", "glass_black", "cabin", segs=24)
        # Painted metal: door frame and A/B pillars inside (cab colour).
        k.span(P, min(xi, xi + d_ * 0.03), max(xi, xi + d_ * 0.03), y0f + 0.08, g.y_door - 0.04, g.zwt - 0.06, g.zwt - 0.02, mat="paint")
        k.span(P, min(xi, xi + d_ * 0.03), max(xi, xi + d_ * 0.03), g.y_door - 0.06, g.y_door, g.zw - 0.02, g.zwt - 0.02, mat="paint")
        k.beam(P, (s * (hw - 0.09), y0f + 0.08, g.zws), (s * (hw - 0.09), y0f + 0.08 + g.rake, g.zwt), 0.05, mat="paint")
    interior_furnishing(k, g, dict(ix0=ix0, ix1=ix1, dd=dd, pd=pd, dz0=dz0, dz1=dz1, dash_reg=dash_reg, seat_y=seat_y,
                                   seat_reg=seat_reg, tun=tun, tun_h=tun_h, tun_y1=tun_y1, bx=bx, by1=by1, bz=bz, gl=gl))
    # Interior sun visors, fire extinguisher, water bottle holder.
    for x in (-sx, sx):
        k.box(I, (0.50, 0.22, 0.02), (x, y0f + g.rake + 0.15, g.zwt - 0.05), "dash_grain", "cabin", bevel=0.008)
    if not g.mini:
        fe = (sx * 0.9, g.y_door - 0.15, zf + 0.20)
        k.lathe(I, [(0.001, 0.0), (0.05, 0.005), (0.055, 0.03), (0.055, 0.30), (0.045, 0.33), (0.02, 0.35)], fe, "z", "lamp_red", "cabin",
                segs=18)
        k.box(I, (0.04, 0.06, 0.04), (fe[0], fe[1], fe[2] + 0.37), "steel", "cabin", bevel=0.005)


def interior_furnishing(k: Kit, g: Lay, d: dict) -> None:
    """The lived-in cab (indian-authenticity-reference §2.2): seat
    suspension and frames, a sculpted dash top and switch bank, warning
    lamps, ignition key, door hardware, grab handles, roof shelf with a
    bedroll, back-wall speakers, a quilted engine-cover, the driver's
    tiffin carrier and water bottle; the classic dashboard fan is its own
    object (dash_fan, hidden on trucks built with AC)."""
    I = "interior"
    hw, th = g.hw, g.th
    ix0, ix1 = d["ix0"], d["ix1"]
    y0f, y1, zf = g.y0f, g.y1, g.zf
    sx, sy = g.sx, g.sy
    dz0, dz1, dd, pd = d["dz0"], d["dz1"], d["dd"], d["pd"]
    seat_y, tun = d["seat_y"], d["tun"]
    dash_reg = d["dash_reg"]
    # --- Dash top: one sculpted soft-touch surface spanning the cab, rolled
    # at the front edge and swelling over the binnacle.
    yA, yB = y0f + th + 0.01, y0f + th + max(dd, pd) + 0.02
    bxc = -sx

    def dash_top(u, v):
        x = ix0 + 0.02 + (ix1 - ix0 - 0.04) * u
        y = yA + (yB - yA) * v
        hump = 0.05 * math.exp(-((x - bxc) / 0.30) ** 2) * math.sin(math.pi * min(v * 1.2, 1.0))
        roll = 0.025 * math.sin(math.pi * v)
        return (x, y, dz1 + 0.005 + roll + hump)

    # In chunks about as wide as the dash is deep, so the grain tile keeps
    # its proportions (an atlas region cannot repeat).
    n_chunk = max(1, round((ix1 - ix0) / max(yB - yA, 0.2)))
    for c_ in range(n_chunk):
        def chunk(u, v, c_=c_):
            return dash_top((c_ + u) / n_chunk, v)
        k.grid(I, (ix1 - ix0) / n_chunk, yB - yA, max(64 // n_chunk, 8), 14, chunk, dash_reg, "cabin", smooth=50.0)
    # Defroster slots along the dash top front.
    for i in range(12):
        x = ix0 + 0.15 + (ix1 - ix0 - 0.3) * (i + 0.5) / 12
        k.box(I, (0.10, 0.025, 0.006), (x, yA + 0.05, dz1 + 0.012), "glass_black", "cabin", bevel=0.002)
    # --- Switch bank under the binnacle: rocker switches with bezels.
    sw_y = d["by1"] + 0.004
    for row in range(2):
        for i in range(8):
            x = bxc - 0.22 + i * 0.063
            z = dz0 + 0.07 + row * 0.055
            k.box(I, (0.05, 0.012, 0.042), (x, sw_y, z), "plastic_grey", "cabin", bevel=0.004, segs=2)
            k.box(I, (0.036, 0.014, 0.028), (x, sw_y + 0.008, z + (0.004 if (i + row) % 2 else -0.004)), "glass_black", "cabin",
                  rot=(math.radians(10 if (i + row) % 2 else -10), 0, 0), bevel=0.004, segs=2)
    # Hazard switch (red triangle button) on the centre stack top.
    k.lathe(I, [(0.001, 0.0), (0.024, 0.0), (0.026, 0.008), (0.02, 0.016), (0.001, 0.018)], (0.0, y0f + th + dd + 0.12, d["dz0"] + 0.205),
            "y", "lamp_red", "cabin", segs=3, rot=(-math.pi / 2, 0, 0))
    # Warning-lamp strip above the gauges.
    for i in range(10):
        x = bxc - 0.18 + i * 0.04
        reg = ("lamp_red", "lamp_amber", "lamp_clear")[i % 3]
        k.cyl(I, 0.008, 0.008, (x, d["by1"] + 0.006, d["bz"] + 0.07), "y", reg, "cabin", segs=12)
    # Ignition key with fob and key ring on the column shroud.
    wc = g.wheel_c
    kp = (wc[0] + 0.09, wc[1] - 0.12, wc[2] - 0.07)
    k.lathe(I, [(0.018, 0.0), (0.02, 0.006), (0.016, 0.012)], kp, "x", "chrome", "cabin", segs=16, rot=(0, math.pi / 2, 0))
    k.box(I, (0.006, 0.03, 0.05), (kp[0] + 0.015, kp[1], kp[2]), "steel", "cabin", bevel=0.002)
    k.lathe(I, [(0.016 + 0.003 * math.cos(a), 0.003 * math.sin(a)) for a in [2 * math.pi * j / 8 for j in range(9)]],
            (kp[0] + 0.02, kp[1], kp[2] - 0.05), "x", "chrome", "cabin", segs=16, rot=(0, math.pi / 2, 0))
    k.box(I, (0.012, 0.035, 0.05), (kp[0] + 0.022, kp[1] + 0.005, kp[2] - 0.085), "lamp_red", "cabin", bevel=0.006, segs=2)
    # Gauge bezels get a second chrome ring; a glare hood over the binnacle.
    k.lathe(I, [(0.30, -0.001), (0.30, 0.10)], (bxc, d["by1"] - 0.02, d["bz"] + 0.02), "y", dash_reg, "cabin", segs=40,
            a0=math.radians(15), a1=math.radians(165), rot=(-math.pi / 2, 0, 0))
    # Cup holders and an ashtray in the passenger dash.
    for i, x in enumerate((sx * 0.35, sx * 0.55)):
        k.lathe(I, [(0.042, 0.0), (0.042, -0.06), (0.035, -0.065), (0.001, -0.066)], (x, y0f + th + pd - 0.06, dz1 + 0.04),
                "z", "glass_black", "cabin", segs=24)
    k.box(I, (0.12, 0.012, 0.05), (sx * 0.9, y0f + th + pd + 0.006, dz0 + 0.22), "chrome", "cabin", bevel=0.004)
    # --- Interior mirror on the header.
    hz = g.zwt - 0.03
    my = y0f + g.rake + 0.12
    k.tube(I, [(0, my - 0.03, g.zwt + 0.02), (0, my, hz - 0.03)], 0.007, "plastic_grey", "cabin", segs=8)
    k.box(I, (0.26, 0.03, 0.075), (0, my + 0.01, hz - 0.07), "plastic_grey", "cabin", bevel=0.012, segs=3)
    # --- Seats: suspension bellows, frames, rails, adjust levers, piping.
    for x, wdt in ((-sx, 0.5), (sx * 0.85, 0.72 if not g.mini else 0.5)):
        base_z = zf + 0.02
        if x < 0 and not g.mini:
            prof = []
            for j in range(13):
                z = 0.03 + j * 0.022
                prof.append((0.12 + (0.015 if j % 2 else 0.0), z))
            k.lathe(I, prof, (x, seat_y + 0.08, base_z), "z", "rubber_mat", "cabin", segs=32, smooth=40.0)
            for s in (-1, 1):
                k.box(I, (0.03, 0.48, 0.03), (x + s * 0.18, seat_y + 0.08, base_z + 0.015), "steel", "cabin", bevel=0.006)
                k.box(I, (0.02, 0.36, 0.02), (x + s * 0.18, seat_y + 0.08, base_z + 0.045), "chassis", "cabin", bevel=0.004)
            for lv, (lx, ly) in enumerate(((x + 0.27, seat_y - 0.05), (x - 0.27, seat_y + 0.18))):
                k.tube(I, [(lx, ly, sy - 0.55), (lx + (0.02 if lx > x else -0.02), ly - 0.04, sy - 0.53), (lx, ly - 0.12, sy - 0.56)], 0.007,
                       "steel", "cabin", segs=8)
                k.lathe(I, [(0.001, -0.02), (0.014, -0.015), (0.016, 0.0), (0.014, 0.015), (0.001, 0.02)], (lx, ly - 0.13, sy - 0.56),
                        "y", "plastic_grey", "cabin", segs=12, rot=(math.pi / 2, 0, 0))
        # Seat-back hinge covers.
        for s in (-1, 1):
            k.lathe(I, [(0.001, -0.02), (0.04, -0.018), (0.045, 0.0), (0.04, 0.018), (0.001, 0.02)],
                    (x + s * (wdt / 2 + 0.01), seat_y + 0.36, sy - 0.40), "x", "plastic_grey", "cabin", segs=24, rot=(0, math.pi / 2, 0))
    # --- Gear-shift gate plate and lever pattern on the knob; handbrake
    # valve guard.
    glx, gly = d["gl"]
    k.lathe(I, [(0.11, 0.0), (0.11, 0.008), (0.095, 0.012), (0.001, 0.013)], (glx, gly, tun), "z", "chrome", "cabin", segs=40)
    for i in range(8):
        a = 2 * math.pi * i / 8
        k.cyl(I, 0.007, 0.006, (glx + math.cos(a) * 0.1, gly + math.sin(a) * 0.1, tun + 0.013), "z", "steel", "cabin", segs=8)
    # --- Pedal pads with ribs and a floor heel plate.
    for i, px in enumerate((-0.14, 0.0, 0.14)):
        x = -sx + px
        for r in range(4):
            k.box(I, (0.055 if i else 0.05, 0.006, 0.008), (x, y0f + 0.235 - 0.004 + r * 0.0, zf + 0.105 + r * 0.022), "rubber_mat",
                  "cabin", rot=(math.radians(-25), 0, 0), bevel=0.002)
    k.box(I, (0.40, 0.18, 0.006), (-sx, y0f + 0.40, zf + 0.004), "tread_plate" if tp.has_region("truck_cabin", "tread_plate") else "steel",
          "cabin", bevel=0.003)
    # --- Quilted engine-tunnel cover (vinyl with stitched diamonds).
    t0, t1 = y0f + 0.42, d["tun_y1"] - 0.02
    th_ = d["tun_h"]

    def quilt(u, v):
        x = -0.34 + 0.68 * u
        y = t0 + (t1 - t0) * v
        puff = 0.012 * (abs(math.sin(math.pi * u * 6 + math.pi * v * 6)) ** 0.5 + abs(math.sin(math.pi * u * 6 - math.pi * v * 6)) ** 0.5) / 2
        side = math.cos(math.pi * (u - 0.5)) ** 0.25
        return (x, y, zf + th_ * side + 0.006 + puff)

    k.grid(I, 0.68, t1 - t0, 36, 28, quilt, d["seat_reg"], "cabin", smooth=60.0)
    # --- Door hardware: inner pull handle, lock knob, window winder or
    # power-window switch pod, door pocket with papers.
    for s in (-1, 1):
        xi = s * (hw - th) - s * 0.05
        yA2 = y0f + 0.28
        k.lathe(I, [(0.001, 0.0), (0.010, 0.004), (0.012, 0.04), (0.008, 0.05)], (xi, yA2 + 0.42, g.zw + 0.02), "z", "chrome", "cabin",
                segs=12)
        if not g.old:
            k.box(I, (0.08, 0.16, 0.05), (xi - s * 0.01, yA2 + 0.30, g.zw - 0.10), "plastic_grey", "cabin", bevel=0.015, segs=3)
            for j in range(2):
                k.box(I, (0.03, 0.025, 0.015), (xi - s * 0.01, yA2 + 0.26 + j * 0.06, g.zw - 0.07), "glass_black", "cabin", bevel=0.004)
        # Papers in the pocket (a sheaf of challan/permit folders).
        for j in range(4):
            k.box(I, (0.012, 0.22, 0.14), (xi - s * (0.03 + j * 0.008), yA2 + 0.10, zf + 0.30 + j * 0.004), "liner_beige"
                  if tp.has_region("truck_cabin", "liner_beige") else "dash_beige", "cabin", rot=(0, s * math.radians(4), 0), bevel=0.002)
    # --- Grab handles over both doors and on the A-pillars.
    for s in (-1, 1):
        x = s * (hw - th - 0.04)
        k.tube(I, [(x + s * 0.03, y0f + 0.55, g.H - 0.11), (x, y0f + 0.58, g.H - 0.16), (x, y0f + 0.85, g.H - 0.16),
                   (x + s * 0.03, y0f + 0.88, g.H - 0.11)], 0.013, "plastic_grey", "cabin", segs=10)
        k.tube(I, [(s * (hw - 0.13), y0f + 0.12, g.zws + 0.10), (s * (hw - 0.16), y0f + 0.10 + g.rake * 0.5, (g.zws + g.zwt) / 2),
                   (s * (hw - 0.13), y0f + 0.12 + g.rake * 0.8, g.zwt - 0.08)], 0.014, "plastic_grey", "cabin", segs=10)
    # --- Roof shelf over the windscreen with a rolled bedding and a bag.
    shelf_y0 = y0f + g.rake + 0.05
    shelf_y1 = shelf_y0 + 0.30
    k.box(I, (ix1 - ix0 - 0.2, shelf_y1 - shelf_y0, 0.02), (0, (shelf_y0 + shelf_y1) / 2, g.H - 0.20), "plastic_grey", "cabin",
          bevel=0.008)
    k.box(I, (ix1 - ix0 - 0.2, 0.02, 0.06), (0, shelf_y1, g.H - 0.18), "plastic_grey", "cabin", bevel=0.006)

    def bedroll(u, v):
        a = 2 * math.pi * v
        x = ix0 + 0.25 + (0.75) * u
        r = 0.075 * (1 + 0.05 * math.sin(a * 3)) * (0.9 + 0.1 * math.sin(math.pi * u))
        return (x, (shelf_y0 + shelf_y1) / 2 + math.cos(a) * r, g.H - 0.19 + 0.075 + math.sin(a) * r)

    k.grid(I, 0.75, 0.47, 30, 24, bedroll, "seatcover_check", "cabin", smooth=70.0)
    k.box(I, (0.32, 0.18, 0.14), (ix1 - 0.45, (shelf_y0 + shelf_y1) / 2, g.H - 0.12), "fabric_seat", "cabin", bevel=0.04, segs=4)
    # --- Back-wall speakers (the truck's music system), a fringe LED rope.
    for s in (-1, 1):
        c = (s * (hw - 0.32), y1 - th - 0.02, (g.zw + g.H) / 2 - 0.05 if not g.sleeper else g.H - 0.48)
        k.lathe(I, [(0.11, 0.0), (0.105, -0.01), (0.075, -0.03), (0.03, -0.045), (0.015, -0.04), (0.001, -0.042)], c, "y",
                "glass_black", "cabin", segs=40, rot=(math.pi / 2, 0, 0))
        k.lathe(I, [(0.125, 0.0), (0.125, -0.015), (0.112, -0.018)], c, "y", "chrome", "cabin", segs=40, rot=(math.pi / 2, 0, 0))
        k.lathe(I, [(0.06, 0.005), (0.06, -0.012)], (c[0] + s * 0.17, c[1], c[2] + 0.03), "y", "glass_black", "cabin", segs=24,
                rot=(math.pi / 2, 0, 0))
    led = []
    for j in range(60):
        u = j / 59
        led.append((ix0 + 0.05 + (ix1 - ix0 - 0.1) * u, y0f + g.rake + 0.02 + 0.008 * math.sin(u * 40), g.zwt + 0.01 + 0.008 * math.cos(u * 40)))
    k.tube(I, led, 0.005, "lamp_amber", "cabin", segs=6)
    # --- The driver's things: a stacked steel tiffin carrier and a water
    # bottle by the engine cover; a cotton duster on the dash.
    tc = (sx * 0.2, seat_y - 0.05, tun)
    for j in range(3):
        k.lathe(I, [(0.001, 0.0), (0.06, 0.0), (0.065, 0.006), (0.065, 0.055), (0.06, 0.06), (0.001, 0.06)],
                (tc[0], tc[1], tc[2] + j * 0.062), "z", "chrome", "cabin", segs=28)
    for s in (-1, 1):
        k.tube(I, [(tc[0] + s * 0.068, tc[1], tc[2] + 0.02), (tc[0] + s * 0.072, tc[1], tc[2] + 0.22), (tc[0], tc[1], tc[2] + 0.27)],
               0.004, "steel", "cabin", segs=6)
    wb = (sx * 0.2 + 0.16, seat_y - 0.02, tun)
    k.lathe(I, [(0.001, 0.0), (0.036, 0.0), (0.04, 0.01), (0.04, 0.20), (0.03, 0.24), (0.016, 0.26), (0.016, 0.29), (0.001, 0.29)],
            wb, "z", "glass_black", "cabin", segs=24)
    k.lathe(I, [(0.019, 0.27), (0.019, 0.30), (0.001, 0.305)], wb, "z", "lamp_red", "cabin", segs=16)

    def duster(u, v):
        x = sx * 0.55 - 0.15 + 0.3 * u
        y = y0f + th + 0.10 + 0.18 * v
        return (x, y, dz1 + 0.035 + 0.01 * math.sin(u * 9) * math.sin(v * 7) + 0.008 * math.sin(v * 3))

    k.grid(I, 0.3, 0.18, 18, 12, duster, "seatcover_check", "cabin", smooth=70.0)
    # --- Sleeper: bunk ladder rail, storage net, pillow.
    if g.sleeper:
        bunk_z = zf + 0.72
        k.tube(I, [(ix0 + 0.1, y1 - th - 0.66, bunk_z), (ix1 - 0.1, y1 - th - 0.66, bunk_z)], 0.012, "chrome", "cabin", segs=10)

        def pillow(u, v):
            x = ix1 - 0.55 + 0.45 * u
            y = y1 - th - 0.50 + 0.30 * v
            return (x, y, bunk_z + 0.03 + 0.06 * (math.sin(math.pi * u) * math.sin(math.pi * v)) ** 0.6)

        k.grid(I, 0.45, 0.30, 20, 14, pillow, "fabric_seat", "cabin", smooth=70.0)
        for i in range(10):
            x = ix0 + 0.15 + (ix1 - ix0 - 0.3) * i / 9
            k.tube(I, [(x, y1 - th - 0.005, g.H - 0.45), (x, y1 - th - 0.03, g.H - 0.62)], 0.003, "trim_black"
                   if tp.has_region("truck_cabin", "trim_black") else "plastic_grey", "cabin", segs=4)

    # --- AC unit (trucks built with AC; the fan is hidden on those): roof
    # console evaporator with louvres and the control panel's knobs.
    A = "ac_unit"
    acy = y0f + g.rake + 0.55
    k.box(A, (0.62, 0.34, 0.11), (0, acy, g.H - 0.155), "plastic_grey", "cabin", bevel=0.03, segs=4)
    for s in (-1, 1):
        for j in range(7):
            k.box(A, (0.20, 0.008, 0.05), (s * 0.17, acy - 0.17 - 0.004, g.H - 0.20 + 0.0 * j), "glass_black", "cabin",
                  rot=(math.radians(-20 + j * 6), 0, 0), bevel=0.002) if j == 0 else \
                k.box(A, (0.20, 0.006, 0.012), (s * 0.17, acy - 0.175, g.H - 0.225 + j * 0.0075), "dash_grain", "cabin", bevel=0.002)
        k.lathe(A, [(0.04, 0.0), (0.042, -0.015), (0.035, -0.02)], (s * 0.27, acy, g.H - 0.211), "z", "chrome", "cabin", segs=24)
        k.lathe(A, [(0.034, -0.02), (0.001, -0.024)], (s * 0.27, acy, g.H - 0.211), "z", "glass_black", "cabin", segs=24)
    for i, x in enumerate((-0.09, 0.0, 0.09)):
        c = (x, y0f + th + dd + 0.123, dz0 + 0.165)
        k.lathe(A, [(0.022, 0.0), (0.024, 0.01), (0.02, 0.022), (0.001, 0.024)], c, "y", "plastic_grey", "cabin", segs=24,
                rot=(-math.pi / 2, 0, 0))
        k.box(A, (0.004, 0.006, 0.014), (c[0], c[1] + 0.024, c[2] + 0.008), "lamp_red", "cabin")
    # --- Knee bolsters under the dash, both sides (soft vinyl rolls).
    for side in (-1, 1):
        x0b, x1b = (ix0 + 0.06, -0.19) if side < 0 else (0.19, ix1 - 0.06)
        yf_ = y0f + th + (dd if side < 0 else pd)

        def knee(u, v, x0b=x0b, x1b=x1b, yf_=yf_):
            a = math.pi / 2 * v
            return (x0b + (x1b - x0b) * u, yf_ - 0.10 + math.sin(a) * 0.10 + 0.012 * math.sin(math.pi * u),
                    dz0 + 0.005 - (1 - math.cos(a)) * 0.0 - v * 0.16)

        k.grid(I, x1b - x0b, 0.16, 40, 14, knee, dash_reg, "cabin", smooth=60.0)
    # --- Loose floor mats with a fringed edge (driver and passenger).
    for mx, mw in ((-sx, 0.46), (sx * 0.85, 0.55)):
        my0, my1 = y0f + 0.18, seat_y - 0.12

        def mat_(u, v, mx=mx, mw=mw, my0=my0, my1=my1):
            return (mx - mw / 2 + mw * u, my0 + (my1 - my0) * v, zf + 0.008 + 0.003 * math.sin(u * 13) * math.sin(v * 5))

        if my1 - my0 > 0.15:
            k.grid(I, mw, my1 - my0, 22, 16, mat_, "seatcover_check", "cabin", smooth=60.0)
            for j in range(14):
                x = mx - mw / 2 + mw * (j + 0.5) / 14
                k.box(I, (0.012, 0.03, 0.003), (x, my1 + 0.015, zf + 0.008), "fringe_red", "cabin")
    # --- Padded sun visors with a vanity mirror and clip.
    for x in (-sx, sx):
        vy0 = y0f + g.rake + 0.04

        def visor(u, v, x=x, vy0=vy0):
            return (x - 0.25 + 0.5 * u, vy0 + 0.22 * v, g.zwt - 0.035 - 0.012 * math.sin(math.pi * u) * math.sin(math.pi * v))

        k.grid(I, 0.5, 0.22, 24, 10, visor, "dash_grain", "cabin", smooth=60.0)
        k.box(I, (0.16, 0.08, 0.004), (x + 0.08, vy0 + 0.11, g.zwt - 0.05), "mirror" if tp.has_region("truck_cabin", "mirror")
              else "chrome", "cabin", bevel=0.002)
        k.cyl(I, 0.008, 0.52, (x, vy0 + 0.005, g.zwt - 0.03), "x", "plastic_grey", "cabin", segs=10)
    if not g.sleeper:
        # --- Day cab: curtain on the back window, tool tray behind the seats
        # with a bottle jack, wheel spanner and a tool roll.
        _curtain(k, I, y1 - th - 0.03, -0.48, 0.48, g.zw + 0.08, g.zw + 0.48)
        ty0 = y1 - th - 0.16
        k.box(I, (ix1 - ix0 - 0.15, 0.14, 0.02), (0, ty0 + 0.07, sy - 0.30), "plastic_grey", "cabin", bevel=0.006)
        k.box(I, (ix1 - ix0 - 0.15, 0.02, 0.07), (0, ty0, sy - 0.26), "plastic_grey", "cabin", bevel=0.005)
        jc = (sx * 0.5, ty0 + 0.07, sy - 0.29)
        k.lathe(I, [(0.001, 0.0), (0.05, 0.0), (0.05, 0.02), (0.035, 0.03), (0.035, 0.16), (0.02, 0.17), (0.02, 0.21),
                    (0.001, 0.21)], jc, "x", "hose_red" if tp.has_region("truck_cabin", "hose_red") else "lamp_red", "cabin", segs=20,
                rot=(0, math.pi / 2, 0))
        k.tube(I, [(-sx * 0.2, ty0 + 0.05, sy - 0.28), (-sx * 0.2 + 0.4, ty0 + 0.09, sy - 0.28)], 0.012, "steel", "cabin", segs=10)
        k.lathe(I, [(0.03, 0.0), (0.032, 0.03), (0.03, 0.05)], (-sx * 0.2 + 0.4, ty0 + 0.09, sy - 0.28), "x", "steel", "cabin", segs=6,
                rot=(0, math.pi / 2, 0))

        def roll(u, v):
            a = 2 * math.pi * v
            return (-sx * 0.75 + 0.35 * u, ty0 + 0.07 + math.cos(a) * 0.05, sy - 0.24 + math.sin(a) * 0.05)

        k.grid(I, 0.35, 0.3, 20, 18, roll, "fabric_seat", "cabin", smooth=70.0)
    # --- Dashboard fan: guard, blades, motor, swivel base (own object).
    F = "dash_fan"
    fc = (sx * 0.95 - 0.05, y0f + th + pd - 0.12, dz1 + 0.17)
    fr = 0.085
    for i in range(16):
        a = math.pi * i / 16
        pts = [(fc[0] + math.cos(a) * fr * math.cos(b), fc[1] + 0.02 * math.sin(b) * 0 + fr * 0.35 * math.sin(b) ** 2 - 0.0,
                fc[2] + math.sin(a) * fr * math.cos(b)) for b in [math.pi * j / 12 - math.pi / 2 for j in range(13)]]
        pts = [(fc[0] + math.cos(a) * fr * math.cos(b), fc[1] - math.sin(b) * fr * 0.45, fc[2] + math.sin(a) * fr * math.cos(b))
               for b in [math.pi * j / 12 - math.pi / 2 for j in range(13)]]
        k.tube(F, pts, 0.0018, "chrome", "cabin", segs=4, caps=False)
    for rr in (fr, fr * 0.66, fr * 0.33):
        k.lathe(F, [(rr + 0.002 * math.cos(a), 0.002 * math.sin(a)) for a in [2 * math.pi * j / 6 for j in range(7)]], fc, "y",
                "chrome", "cabin", segs=40, rot=(-math.pi / 2, 0, 0))
    for i in range(3):
        a = 2 * math.pi * i / 3
        k.box(F, (0.07, 0.004, 0.035), (fc[0] + math.cos(a) * 0.04, fc[1], fc[2] + math.sin(a) * 0.04), "plastic_grey", "cabin",
              rot=(math.radians(25), a, 0), bevel=0.003)
    k.lathe(F, [(0.001, -0.02), (0.02, -0.018), (0.024, 0.0)], fc, "y", "plastic_grey", "cabin", segs=20, rot=(-math.pi / 2, 0, 0))
    k.lathe(F, [(0.001, 0.0), (0.035, 0.0), (0.04, 0.03), (0.04, 0.09), (0.03, 0.11), (0.001, 0.115)],
            (fc[0], fc[1] + 0.05, fc[2]), "y", "plastic_grey", "cabin", segs=24, rot=(math.pi / 2, 0, 0))
    k.tube(F, [(fc[0], fc[1] + 0.10, fc[2] - 0.04), (fc[0], fc[1] + 0.10, dz1 + 0.04)], 0.008, "chrome", "cabin", segs=8)
    k.lathe(F, [(0.001, 0.0), (0.06, 0.0), (0.065, 0.012), (0.05, 0.03), (0.001, 0.032)], (fc[0], fc[1] + 0.10, dz1 + 0.01), "z",
            "plastic_grey", "cabin", segs=28)


def _disc(k: Kit, grp: str, c, r: float, region: str, mat: str, facing: int) -> None:
    """Round face (gauge dial) facing -Y (towards the driver when facing=-1
    ... the binnacle faces +Y toward the seat)."""
    bm = bmesh.new()
    n = 32
    cx, cy, cz = c
    ring = [bm.verts.new((cx + math.cos(2 * math.pi * i / n) * r, cy + 0.008, cz + math.sin(2 * math.pi * i / n) * r)) for i in range(n)]
    ctr = bm.verts.new((cx, cy + 0.008, cz))
    uvl = bm.loops.layers.uv.verify()
    u0, v0, u1, v1 = tp.region_uv(tp.SHEET_OF_MAT[mat], region)
    for i in range(n):
        j = (i + 1) % n
        f = bm.faces.new((ring[j], ring[i], ctr))
        for lp in f.loops:
            x, z = lp.vert.co.x - cx, lp.vert.co.z - cz
            # Seen from the seat (+Y looking -Y): screen right = -X.
            lp[uvl].uv = (u0 + (0.5 - x / (2 * r)) * (u1 - u0), v0 + (0.5 + z / (2 * r)) * (v1 - v0))
    k.add(grp, bm, mat, uv_done=True)


def _cushion(k: Kit, grp: str, c, w: float, d: float, h: float, region: str, ribs: int = 5, upright: bool = False) -> None:
    """Seat cushion / mattress: a puffy displaced slab with stitched ribs."""
    cx, cy, cz = c
    nu, nv = 40, 30

    def top(u, v):
        x = (u - 0.5) * w
        y = (v - 0.5) * d
        puff = h * (0.5 + 0.5 * math.sin(math.pi * u) ** 0.5 * math.sin(math.pi * v) ** 0.5)
        rib = 0.25 * h * abs(math.sin(math.pi * v * ribs)) ** 0.5
        z = puff - (h * 0.25 - rib) * (math.sin(math.pi * u) ** 0.3)
        if upright:
            return (cx + x, cy + 0.0 - z * 0.9 + (v - 0.5) * 0.10, cz + y)
        return (cx + x, cy + y, cz + z - h / 2)

    k.grid(grp, w, d, nu, nv, top, region, "cabin", smooth=70.0)
    # Piping welt around the cushion edge.
    edge = [top(u, 0.0) for u in [i / 20 for i in range(21)]] + [top(1.0, v) for v in [i / 16 for i in range(1, 17)]] + \
        [top(u, 1.0) for u in [1 - i / 20 for i in range(1, 21)]] + [top(0.0, v) for v in [1 - i / 16 for i in range(1, 17)]]
    k.tube(grp, edge, 0.007, "plastic_grey", "cabin", segs=8, caps=False)
    # Underside / back panel.
    if upright:
        k.box(grp, (w, 0.03, d), (cx, cy + 0.04, cz), "plastic_grey", "cabin", bevel=0.01)
    else:
        k.box(grp, (w, d, 0.04), (cx, cy, cz - h / 2 - 0.0), region, "cabin", bevel=0.015)


def _curtain(k: Kit, grp: str, y: float, x0: float, x1: float, z0: float, z1: float) -> None:
    folds = 7

    def f(u, v):
        x = x0 + (x1 - x0) * u
        return (x, y + 0.025 * math.sin(u * math.pi * 2 * folds) * (0.6 + 0.4 * v), z0 + (z1 - z0) * v)

    k.grid(grp, x1 - x0, z1 - z0, folds * 8, 10, f, "curtain", "cabin", smooth=80.0)
    for i in range(folds + 1):
        x = x0 + (x1 - x0) * i / folds
        k.lathe(grp, [(0.012, -0.005), (0.012, 0.005)], (x, y, z1 + 0.01), "x", "chrome", "cabin", segs=10, rot=(0, math.pi / 2, 0))


def steering(k: Kit, g: Lay) -> None:
    """Steering wheel at the origin, wheel plane XY (TruckVisual tilts and
    turns it): rim with a sculpted grip, three spokes, hub with the horn pad."""
    S = "steering"
    R = 0.22 if not g.mini else 0.19
    rt = 0.018
    n = 96
    prof = []
    for i in range(17):
        a = 2 * math.pi * i / 16
        prof.append((R + math.cos(a) * rt, math.sin(a) * rt))
    k.lathe(S, prof, (0, 0, 0), "z", "steering_grip", "cabin", segs=n, smooth=80.0)
    for a in (math.radians(-90), math.radians(30), math.radians(150)) if not g.old else (math.radians(-90), math.radians(0), math.radians(180)):
        p0 = (math.cos(a) * 0.05, math.sin(a) * 0.05, -0.03)
        p1 = (math.cos(a) * (R - 0.01), math.sin(a) * (R - 0.01), 0.0)
        k.beam(S, p0, p1, 0.016, "plastic_grey" if not g.old else "chrome", "cabin", bevel=0.005, depth=0.035)
    k.lathe(S, [(0.001, 0.02), (0.05, 0.018), (0.075, 0.0), (0.08, -0.03), (0.06, -0.06), (0.03, -0.07)], (0, 0, 0), "z", "plastic_grey",
            "cabin", segs=32)
    k.cyl(S, 0.04, 0.006, (0, 0, 0.021), "z", "chrome", "cabin", segs=48)
    # Finger grips moulded on the back of the rim.
    for i in range(36):
        a = 2 * math.pi * i / 36
        k.lathe(S, [(0.001, -0.006), (0.006, -0.004), (0.007, 0.0), (0.006, 0.004), (0.001, 0.006)],
                (math.cos(a) * R, math.sin(a) * R, -rt * 0.9), "z", "steering_grip", "cabin", segs=10)


def tassels_inside(k: Kit, g: Lay) -> None:
    """Decorative fringe along the windscreen header (an accessory)."""
    G = "acc_tassels_in"
    n = 18 if not g.mini else 10
    hw = g.hw
    y = g.y0f + g.rake + 0.04
    for i in range(n):
        x0 = -hw + 0.2 + (g.W - 0.4) * i / n
        x1 = x0 + (g.W - 0.4) / n - 0.01
        reg = "fringe_red" if i % 2 == 0 else "fringe_gold"
        k.box(G, (x1 - x0, 0.01, 0.09), ((x0 + x1) / 2, y, g.zwt - 0.07), reg, "cabin", bevel=0.003)
        k.lathe(G, [(0.001, 0.0), (0.015, -0.01), (0.008, -0.045), (0.001, -0.05)], ((x0 + x1) / 2, y, g.zwt - 0.115), "z",
                "fringe_gold" if i % 2 == 0 else "fringe_red", "cabin", segs=10)


# -------------------------------------------------------------------- build
# Share of the exterior budget for all the truck's wheels as rendered (every
# wheel position instances a template): the template density adapts to the
# axle count, so a 2-axle LCV gets fine tyres and a 5-axle rigid still fits.
# The wheels get what the rest of the exterior (in its heaviest legal
# configuration: one decal choice, every accessory) leaves under
# EXTERIOR_CEILING, capped at WHEEL_BUDGET_MAX.
EXTERIOR_CEILING = 140000
WHEEL_BUDGET_MAX = 60000
WHEEL_SEGMENTS = (80, 72, 64, 56, 48, 40, 32, 24)


def rendered_rest(k: Kit) -> int:
    """Exterior triangles as rendered at most, excluding the wheels: the
    stock bumper (the chrome one has the same count), the base markings
    plus the largest decal choice, and every accessory."""
    decals = [k.tris(g_) for g_ in k.bms if g_.startswith("decal_") and g_ != "decal_base"]
    skip = {"wheel_set", "acc_chrome_bumper"}
    rest = sum(k.tris(g_) for g_ in k.bms if g_ not in skip and not (g_.startswith("decal_") and g_ != "decal_base"))
    return rest + max(decals or [0])


def wheel_segments(k: Kit, g: Lay) -> int:
    n_single = sum(2 for a in g.t["axles"] if not a["dual"])
    n_dual = sum(2 for a in g.t["axles"] if a["dual"])
    budget = min(WHEEL_BUDGET_MAX, EXTERIOR_CEILING - rendered_rest(k))
    for segs in WHEEL_SEGMENTS:
        tp.wheel_assembly(k, "_probe_s", g.r, g.tyre_w, False, (0.0, 0.0, g.r), 1, segs)
        ts = k.tris("_probe_s")
        td = 0
        if n_dual:
            tp.wheel_assembly(k, "_probe_d", g.r, g.tyre_w, True, (0.0, 0.0, g.r), 1, segs)
            td = k.tris("_probe_d")
        for grp in ("_probe_s", "_probe_d"):
            if grp in k.bms:
                k.bms.pop(grp).free()
                k.group_mat.pop(grp)
        if n_single * ts + n_dual * td <= budget:
            return segs
    return WHEEL_SEGMENTS[-1]


def _reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def build_truck(truck_id: str) -> dict:
    """Builds the EXTERIOR of `truck_id` into an empty scene; returns the
    key layout numbers (for the export report and the tests)."""
    _reset()
    t = load_trucks()[truck_id]
    g = Lay(t)
    k = Kit(tp.materials())
    P = f"truck_{truck_id}"
    cab_shell(k, g)
    glazing(k, g)
    front_end(k, g)
    cab_details(k, g)
    bumper(k, g, "bumper", chrome=False)
    chassis(k, g)
    running_gear(k, g)
    rear_end(k, g)
    decals_base(k, g)
    decals_cab_art(k, g)
    accessories(k, g)
    if not g.tractor and g.body_len > 0.0:
        D = "deck"
        z0, z1 = g.deck_h - 0.12, g.deck_h
        y_a, y_b = g.rear_y - g.body_len, g.rear_y - 0.13
        n = max(int((y_b - y_a) / 0.6), 1)
        for i in range(n):
            k.span(D, -g.hw, g.hw, y_a + (y_b - y_a) * i / n + 0.005, y_a + (y_b - y_a) * (i + 1) / n - 0.005, z0, z1, "planks", uv="z")
    # Wheels: low-poly proxies on the axle lines (previews and the tests),
    # one detailed single and one dual template TruckVisual instances.
    Wh = "wheel_set"
    for i, a in enumerate(t["axles"]):
        dual = bool(a["dual"])
        tr = float(a["track"]) / 2
        for s in (-1, 1):
            offs = [0.0] if not dual else [g.tyre_w / 2 + 0.02, -(g.tyre_w / 2 + 0.02)]
            for o in offs:
                x = s * tr + s * o
                k.cyl(Wh, g.r, g.tyre_w, (x, g.axle_y[i], g.r), "x", "rubber", segs=20, smooth=40.0)
            k.cyl(Wh, g.r * 0.22, 0.04, (s * (tr + (g.tyre_w + 0.04 if dual else g.tyre_w / 2)), g.axle_y[i], g.r), "x", "chrome", segs=10)
    segs = wheel_segments(k, g)
    tp.wheel_assembly(k, "tyre_single", g.r, g.tyre_w, False, (0.0, 0.0, g.r), 1, segs)
    if any(a["dual"] for a in t["axles"]):
        tp.wheel_assembly(k, "tyre_dual", g.r, g.tyre_w, True, (0.0, 0.0, g.r), 1, segs)
    counts = {grp: k.tris(grp) for grp in k.bms}
    for grp in list(k.bms):
        k.join(grp, f"{P}_{grp}")
    hull = bpy.data.meshes.new(f"{P}_hull_mesh")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= g.W
        v.co.y = v.co.y * g.L + (g.y0 + g.rear_y) / 2
        v.co.z = v.co.z * (g.H - 0.3) + (g.H + 0.3) / 2
    bm.to_mesh(hull)
    bm.free()
    ho = bpy.data.objects.new(f"{P}_hull-convcolonly", hull)
    bpy.context.scene.collection.objects.link(ho)
    return {"id": truck_id, "front_y": g.y0, "rear_y": g.rear_y, "eye": g.eye, "wheel": g.wheel_c, "wheelbase": g.wb,
            "zws": g.zws, "zwt": g.zwt, "dash_top": g.zws + 0.12, "tris": counts, "axles": [(float(a["track"]), g.axle_y[i], bool(a["dual"]))
            for i, a in enumerate(t["axles"])], "r": g.r}


def build_interior(truck_id: str, reset: bool = True) -> dict:
    """Builds the INTERIOR of `truck_id` (own GLB, truck_interior budget).
    reset=False adds it to the current scene (cab-view previews)."""
    if reset:
        _reset()
    t = load_trucks()[truck_id]
    g = Lay(t)
    k = Kit(tp.materials())
    P = f"truck_{truck_id}"
    interior(k, g)
    steering(k, g)
    tassels_inside(k, g)
    counts = {grp: k.tris(grp) for grp in k.bms}
    names = {"interior": f"{P}_interior", "interior_paint": f"{P}_interior_paint", "steering": f"{P}_steering",
             "acc_tassels_in": f"{P}_acc_tassels", "dash_fan": f"{P}_dash_fan",
             "ac_unit": f"{P}_ac_unit"}
    for grp in list(k.bms):
        k.join(grp, names[grp])
    return {"id": truck_id, "tris": counts, "eye": g.eye, "front_y": g.y0, "rear_y": g.rear_y}
