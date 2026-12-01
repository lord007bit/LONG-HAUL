"""LONG HAUL truck and trailer bodies, built headless in bpy (Stage 8 C).

Indian trucks are bought as a chassis-cab and bodied afterwards
(indian-authenticity-reference §2.3), and the body is where most truck art
lives: the headboard over the cab, the side panels and the tailgate. Each
body type of game/Data/Vehicles/bodies.json is built as three MODULES that
TruckVisual assembles to any length:

  body_<id>_front_*   headboard / front wall, FRONT_L[id] metres long
  body_<id>_mid_*     a 1 m section, repeated (and stretched by at most
                      ±25 %) to fill the body length
  body_<id>_rear_*    tailgate / rear doors / tank end, REAR_L[id] long

Per module the objects are
  body_<id>_<m>               atlas parts (M_truck_atlas)
  body_<id>_<m>_paint         painted panels (M_paint_body, coloured at run time)
  body_<id>_<m>_decal_base    always-on markings (conspicuity tape, permit)
  body_<id>_<m>_decal_<item>  art of a decal choice (truck_models.DECALS)

Frame: Blender -Y is the truck's front, +X its left, Z up. Each module
starts at y = 0 (its front edge) and runs towards +Y; z = 0 is the deck
top; built at REF_W wide and BODY_H[id] high (TruckVisual scales X to the
truck's width and Y/Z to the trailer's body height). Decals facing the
front or rear sit on their own pivot (object origin at the decal centre)
so TruckVisual can keep their proportions when it narrows a body.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import bmesh  # type: ignore
import bpy  # type: ignore
from mathutils import Vector  # type: ignore

import truck_parts as tp  # type: ignore
from truck_parts import Kit  # type: ignore

ROOT = Path(__file__).resolve().parents[2]
BODIES_JSON = ROOT / "game" / "Data" / "Vehicles" / "bodies.json"
REF_W = 2.5
MID_L = 1.0
# Extra body ids that only trailers use (a flat deck, the trailer frame).
EXTRA = ["flatbed", "trailer_frame"]
FRONT_L = {"open_highside": 0.9, "half_body": 0.6, "container": 0.9, "reefer": 1.1, "tipper_box": 0.8, "tipper_rock": 0.8,
           "tanker_single": 0.8, "tanker_multi": 0.8, "bulker": 0.9, "flatbed": 0.6, "trailer_frame": 1.2}
REAR_L = {"open_highside": 0.5, "half_body": 0.4, "container": 0.5, "reefer": 0.5, "tipper_box": 0.5, "tipper_rock": 0.5,
          "tanker_single": 0.7, "tanker_multi": 0.7, "bulker": 0.7, "flatbed": 0.5, "trailer_frame": 0.6}
DECALS = ["horn_ok_please", "lotus_border", "peacock", "use_dipper",
          "art_northern", "art_rajasthani", "art_maharashtrian", "art_southern"]


def load_bodies() -> dict[str, dict]:
    data = json.loads(BODIES_JSON.read_text())
    out = {b["id"]: b for b in data["bodies"]}
    out["flatbed"] = {"id": "flatbed", "h": 0.0}
    out["trailer_frame"] = {"id": "trailer_frame", "h": 0.0}
    return out


def body_ids() -> list[str]:
    return list(load_bodies().keys())


def _aspect(region: str) -> float:
    x0, y0, x1, y1 = tp.LAYOUT["sheets"]["truck_decals"][region]
    return (x1 - x0 - 2 * tp.INSET) / max(y1 - y0 - 2 * tp.INSET, 1)


class B:
    """Shared dimensions of one body type."""

    def __init__(self, bd: dict) -> None:
        self.id = bd["id"]
        self.bd = bd
        self.h = float(bd.get("h", 0.0))
        self.W = REF_W
        self.hw = REF_W / 2
        self.fl = FRONT_L[self.id]
        self.rl = REAR_L[self.id]
        self.closed = bool(bd.get("closed", False))
        self.tanker = self.id.startswith("tanker")
        self.tipper = bool(bd.get("tipper", False))
        self.reefer = bool(bd.get("reefer_unit", False))


# ----------------------------------------------------------- shared parts
def floor(k: Kit, grp: str, b: B, y0: float, y1: float) -> None:
    """Hardwood deck planks on steel cross-bearers (the body's own floor)."""
    n = 9
    for i in range(n):
        x0 = -b.hw + 0.02 + (b.W - 0.04) * i / n
        x1 = -b.hw + 0.02 + (b.W - 0.04) * (i + 1) / n - 0.006
        k.span(grp, x0, x1, y0, y1, -0.06, 0.0, "wood_deck", uv="z", bevel=0.003)
    for y in (y0 + 0.08, (y0 + y1) / 2, y1 - 0.08) if y1 - y0 > 0.5 else ((y0 + y1) / 2,):
        k.span(grp, -b.hw + 0.05, b.hw - 0.05, y - 0.04, y + 0.04, -0.16, -0.06, "chassis", bevel=0.006)
    # Long sills (body runners sitting on the chassis rails).
    for s in (-1, 1):
        k.span(grp, s * 0.43 - 0.06, s * 0.43 + 0.06, y0, y1, -0.28, -0.16, "chassis", bevel=0.01)


def boards_side(k: Kit, grp: str, b: B, x_out: float, y0: float, y1: float, z0: float, z1: float, n: int) -> None:
    """Horizontal boarded panel (painted), its outer face at x_out."""
    s = 1 if x_out > 0 else -1
    for i in range(n):
        za = z0 + (z1 - z0) * i / n + 0.004
        zb = z0 + (z1 - z0) * (i + 1) / n - 0.004
        k.span(grp, min(x_out, x_out - s * 0.04), max(x_out, x_out - s * 0.04), y0, y1, za, zb, mat="body_paint", bevel=0.008, segs=2)


def boards_end(k: Kit, grp: str, b: B, y_out: float, facing: int, z0: float, z1: float, n: int, x0=None, x1=None) -> None:
    x0 = -b.hw + 0.05 if x0 is None else x0
    x1 = b.hw - 0.05 if x1 is None else x1
    for i in range(n):
        za = z0 + (z1 - z0) * i / n + 0.004
        zb = z0 + (z1 - z0) * (i + 1) / n - 0.004
        k.span(grp, x0, x1, min(y_out, y_out - facing * 0.04), max(y_out, y_out - facing * 0.04), za, zb, mat="body_paint",
               bevel=0.008, segs=2)


def post(k: Kit, grp: str, x: float, y: float, z0: float, z1: float, w: float = 0.07) -> None:
    """Steel stanchion (top-hat section) with a cap."""
    s = 1 if x > 0 else -1
    k.box(grp, (0.045, w, z1 - z0), (x, y, (z0 + z1) / 2), "steel", bevel=0.008, segs=2)
    k.box(grp, (0.055, w + 0.01, 0.02), (x, y, z1 + 0.01), "chassis", bevel=0.005)


def rope_hooks(k: Kit, grp: str, b: B, y0: float, y1: float, z: float) -> None:
    n = max(1, int((y1 - y0) / 0.5))
    for i in range(n):
        y = y0 + (y1 - y0) * (i + 0.5) / n
        for s in (-1, 1):
            x = s * (b.hw + 0.025)
            pts = [(x, y - 0.03, z), (x + s * 0.03, y - 0.03, z - 0.01), (x + s * 0.035, y, z - 0.04), (x + s * 0.03, y + 0.03, z - 0.01),
                   (x, y + 0.03, z)]
            k.tube(grp, pts, 0.007, "chassis", segs=6)


def top_rail(k: Kit, grp: str, b: B, y0: float, y1: float, z: float) -> None:
    for s in (-1, 1):
        k.cyl(grp, 0.025, y1 - y0, (s * (b.hw - 0.02), (y0 + y1) / 2, z), "y", "steel", segs=14)


def side_strip(k: Kit, grp: str, b: B, region: str, y0: float, y1: float, z0: float, z1: float) -> None:
    for s in (-1, 1):
        k.decal_strip_side(grp, region, s * (b.hw + 0.004), y0, y1, z0, z1)


def side_panel(k: Kit, grp: str, b: B, region: str, yc: float, zc: float, h: float, max_w: float) -> None:
    w = min(max_w, h * _aspect(region))
    h = w / _aspect(region)
    for s in (-1, 1):
        k.decal_side(grp, region, s * (b.hw + 0.006), yc - w / 2, yc + w / 2, zc - h / 2, zc + h / 2)


def end_panel(k: Kit, grp: str, region: str, y: float, xc: float, zc: float, w: float, h: float, facing: int) -> None:
    a = _aspect(region)
    if w / h > a:
        w = h * a
    else:
        h = w / a
    k.decal_end(grp, region, y, xc - w / 2, xc + w / 2, zc - h / 2, zc + h / 2, facing=facing)


# ------------------------------------------------------- open / half body
def build_open(k: Kit, b: B, m: str) -> None:
    """High-side (h 1.8: tall boarded sides, ornamented headboard crown) or
    half body (h 0.9: drop sides with hinges and latches)."""
    A, P = m, f"{m}_paint"
    high = b.h > 1.2
    n_b = 6 if high else 3
    L = {"front": b.fl, "mid": MID_L, "rear": b.rl}[m]
    floor(k, A, b, 0.0, L)
    side_z1 = b.h
    for s in (-1, 1):
        boards_side(k, P, b, s * b.hw, 0.02, L - 0.02, 0.0, side_z1, n_b)
        # Bottom rub rail and the post at the module joint.
        k.box(A, (0.05, L, 0.08), (s * (b.hw + 0.005), L / 2, -0.04), "chassis", bevel=0.01)
        post(k, A, s * (b.hw + 0.005), 0.035 if m != "front" else 0.06, 0.0, side_z1)
        if not high:
            # Drop-side hinges at the bottom, latches at the top.
            for y in (L * 0.25, L * 0.75):
                k.cyl(A, 0.018, 0.08, (s * (b.hw + 0.02), y, 0.02), "y", "chassis", segs=10)
                k.box(A, (0.03, 0.05, 0.12), (s * (b.hw + 0.02), y, side_z1 - 0.08), "steel", bevel=0.006)
        else:
            # Mid-height horizontal strake.
            k.box(A, (0.035, L, 0.05), (s * (b.hw + 0.01), L / 2, side_z1 * 0.55), "steel", bevel=0.008)
    top_rail(k, A, b, 0.0, L, side_z1 + 0.02)
    rope_hooks(k, A, b, 0.05, L - 0.05, -0.02)
    if m == "front":
        # Headboard: taller than the sides; the high side gets the arched
        # crown (rising over the cab roof) and a cabin guard rail.
        crown = 0.45 if high else 0.15
        boards_end(k, P, b, 0.0, -1, 0.0, side_z1, n_b)
        if high:
            pts = []
            for i in range(25):
                u = i / 24
                x = -b.hw + 0.05 + (b.W - 0.1) * u
                z = side_z1 + crown * (0.35 + 0.65 * math.sin(math.pi * u) ** 0.7)
                pts.append((x, z))
            poly = [(-b.hw + 0.05, side_z1)] + pts + [(b.hw - 0.05, side_z1)]
            k.prism(P, [(x, z) for x, z in reversed(poly)], 0.05, (0, 0.025, 0), "y", mat="body_paint", bevel=0.006)
            # Crown edging (steel tube following the arch).
            k.tube(A, [(x, -0.005, z + 0.01) for x, z in pts], 0.015, "chrome", segs=8)
            for x in (-b.hw * 0.6, 0.0, b.hw * 0.6):
                k.lathe(A, [(0.001, 0.0), (0.03, 0.01), (0.035, 0.04), (0.001, 0.08)],
                        (x, 0.0, side_z1 + crown * (0.35 + 0.65 * math.sin(math.pi * (x + b.hw) / b.W) ** 0.7) + 0.02), "z", "brass",
                        segs=16)
        # Cabin guard (tubular ladder over the headboard front).
        for x in (-b.hw + 0.2, b.hw - 0.2):
            k.tube(A, [(x, -0.06, 0.05), (x, -0.06, side_z1 + (crown if high else 0.0) - 0.05)], 0.02, "steel", segs=10)
        for j in range(4 if high else 2):
            z = 0.3 + j * 0.4
            k.tube(A, [(-b.hw + 0.2, -0.06, z), (b.hw - 0.2, -0.06, z)], 0.014, "steel", segs=8)
        # Art: headboard front (seen over the cab) and back, side panels.
        # Kept inside the headboard: under the arch on the high side, on
        # the boards of the low headboard.
        hz, hh = (side_z1, 0.42) if high else (side_z1 * 0.55, side_z1 * 0.7)
        end_panel(k, f"{m}_decal_art_northern", "headboard_northern", -0.008, 0, hz, b.W - 0.3, hh, -1)
        end_panel(k, f"{m}_decal_art_southern", "headboard_southern", -0.008, 0, hz, b.W - 0.3, hh, -1)
        end_panel(k, f"{m}_decal_art_maharashtrian", "banner_aai", -0.008, 0, hz, b.W - 0.5, hh, -1)
        end_panel(k, f"{m}_decal_art_rajasthani", "nazar_eyes", -0.008, 0, hz, b.W * 0.5, hh, -1)
        pz = side_z1 * 0.5
        ph = side_z1 * 0.8
        side_panel(k, f"{m}_decal_peacock", b, "peacock_panel", L * 0.5, pz, ph, L - 0.12)
        for item, reg in (("art_northern", "medallion_northern"), ("art_rajasthani", "medallion_rajasthani"),
                          ("art_maharashtrian", "medallion_maharashtrian"), ("art_southern", "medallion_southern")):
            side_panel(k, f"{m}_decal_{item}", b, reg, L * 0.5, pz, ph * 0.85, L - 0.12)
    if m == "rear":
        # Tailgate: boarded, hinged at the bottom, chains and twist latches.
        boards_end(k, P, b, L, 1, 0.0, side_z1, n_b)
        for x in (-b.hw * 0.6, 0.0, b.hw * 0.6):
            k.cyl(A, 0.02, 0.10, (x, L + 0.01, 0.02), "x", "chassis", segs=10)
        for s in (-1, 1):
            k.box(A, (0.06, 0.04, 0.14), (s * (b.hw - 0.06), L + 0.02, side_z1 - 0.1), "steel", bevel=0.008)
            ch = [(s * (b.hw - 0.04), L + 0.02, side_z1 - 0.05)]
            for j in range(1, 8):
                ch.append((s * (b.hw - 0.04 - j * 0.004), L + 0.04 + 0.02 * math.sin(j / 7 * math.pi), side_z1 - 0.05 - j * 0.05))
            k.tube(A, ch, 0.006, "steel", segs=6)
        zc, hh = side_z1 * 0.52, side_z1 * 0.82
        end_panel(k, f"{m}_decal_horn_ok_please", "rear_horn_ok_please", L + 0.006, 0, zc, b.W - 0.2, hh, 1)
        end_panel(k, f"{m}_decal_use_dipper", "use_dipper", L + 0.006, 0, side_z1 * 0.2 if high else side_z1 * 0.5, b.W - 0.3, 0.2, 1)
        end_panel(k, f"{m}_decal_art_southern", "sound_horn", L + 0.006, 0, zc, b.W - 0.3, 0.3, 1)
        end_panel(k, f"{m}_decal_art_maharashtrian", "banner_phir_milenge", L + 0.006, 0, zc, b.W - 0.4, 0.45, 1)
        end_panel(k, f"{m}_decal_art_northern", "rear_horn_ok_please", L + 0.006, 0, zc, b.W - 0.2, hh, 1)
        end_panel(k, f"{m}_decal_art_rajasthani", "rear_horn_ok_please", L + 0.006, 0, zc, b.W - 0.2, hh, 1)
        k.decal_strip_end(f"{m}_decal_base", "tape_rear", L + 0.005, -b.hw + 0.08, b.hw - 0.08, 0.03, 0.09, facing=1)
        if high:
            end_panel(k, f"{m}_decal_base", "national_permit", L + 0.005, 0, side_z1 - 0.12, b.W * 0.6, 0.13, 1)
    # Border strips along the top of the sides on every module.
    zt0 = side_z1 - (0.16 if high else 0.12)
    for item, reg in (("lotus_border", "border_lotus"), ("art_northern", "border_lotus"), ("art_rajasthani", "border_mirror"),
                      ("art_maharashtrian", "border_paithani"), ("art_southern", "border_kolam")):
        side_strip(k, f"{m}_decal_{item}", b, reg, 0.0, L, zt0, zt0 + (0.14 if high else 0.10))


# ---------------------------------------------------- container / reefer
def build_box(k: Kit, b: B, m: str) -> None:
    A, P = m, f"{m}_paint"
    L = {"front": b.fl, "mid": MID_L, "rear": b.rl}[m]
    h = b.h
    floor(k, A, b, 0.0, L)
    for s in (-1, 1):
        x = s * b.hw
        if b.reefer:
            # Smooth insulated sandwich panel with vertical joint strips.
            k.span(P, min(x, x - s * 0.06), max(x, x - s * 0.06), 0.0, L, 0.0, h, mat="body_paint", bevel=0.01)
            k.box(A, (0.012, 0.03, h - 0.1), (x + s * 0.006, 0.02, h / 2), "steel", bevel=0.003)
        else:
            # Corrugated steel: trapezoid ribs.
            k.span(P, min(x, x - s * 0.03), max(x, x - s * 0.03), 0.0, L, 0.02, h - 0.02, mat="body_paint")
            n = max(2, round(L / 0.14))
            for i in range(n):
                y = L * (i + 0.5) / n
                k.box(P, (0.03, 0.06, h - 0.10), (x + s * 0.012, y, h / 2), mat="body_paint", bevel=0.01, segs=2)
        # Top and bottom side rails.
        k.box(A, (0.07, L, 0.10), (x + s * 0.01, L / 2, h - 0.04), "steel", bevel=0.012)
        k.box(A, (0.07, L, 0.12), (x + s * 0.01, L / 2, 0.02), "steel", bevel=0.012)
    # Roof with bows.
    k.span(P if b.reefer else A, -b.hw, b.hw, 0.0, L, h - 0.02, h + 0.01, mat="body_paint" if b.reefer else "atlas",
           region=None if b.reefer else "steel")
    for y in (0.15, L - 0.15) if L > 0.6 else (L / 2,):
        k.box(A, (b.W - 0.1, 0.05, 0.03), (0, y, h + 0.02), "steel", bevel=0.006)
    if m == "front":
        boards_end(k, P, b, 0.0, -1, 0.02, h - 0.02, 1)
        for s in (-1, 1):
            k.box(A, (0.12, 0.12, h + 0.04), (s * (b.hw - 0.05), 0.05, h / 2), "steel", bevel=0.015, segs=2)
        if b.reefer:
            # Refrigeration unit on the front wall: casing, condenser grille,
            # twin fans, service doors.
            # Mounted high: its underside clears the tallest reefer cab
            # (1.65 m over the deck) since it reaches forward over the roof.
            uw, uh = b.W * 0.72, min(0.58, h - 1.72)
            uz = h - uh / 2 - 0.02
            k.box(A, (uw, 0.40, uh), (0, -0.22, uz), "plastic_grey", bevel=0.05, segs=4)
            k.box(A, (uw - 0.12, 0.02, uh * 0.45), (0, -0.425, uz + uh * 0.15), "grille", uv="y", bevel=0.006)
            for x in (-uw * 0.22, uw * 0.22):
                k.lathe(A, [(0.16, 0.0), (0.17, -0.02), (0.16, -0.03), (0.04, -0.035), (0.001, -0.04)], (x, -0.425, uz + uh * 0.15),
                        "y", "mesh_guard", segs=32, rot=(-math.pi / 2, 0, 0))
            k.box(A, (uw - 0.1, 0.02, uh * 0.3), (0, -0.425, uz - uh * 0.28), "plastic_grey", bevel=0.01)
            for x in (-uw * 0.3, uw * 0.3):
                k.box(A, (0.10, 0.03, 0.03), (x, -0.44, uz - uh * 0.28), "chrome", bevel=0.008)
        hz = h - 0.35
        end_panel(k, f"{m}_decal_art_northern", "headboard_northern", -0.008 if not b.reefer else -0.008, 0,
                  hz if not b.reefer else 0.4, b.W - 0.3, 0.45, -1)
        end_panel(k, f"{m}_decal_art_southern", "headboard_southern", -0.008, 0, hz if not b.reefer else 0.4, b.W - 0.3, 0.45, -1)
        side_panel(k, f"{m}_decal_peacock", b, "peacock_panel", L * 0.5, h * 0.5, h * 0.55, L - 0.15)
        for item, reg in (("art_northern", "medallion_northern"), ("art_rajasthani", "medallion_rajasthani"),
                          ("art_maharashtrian", "medallion_maharashtrian"), ("art_southern", "medallion_southern")):
            side_panel(k, f"{m}_decal_{item}", b, reg, L * 0.5, h * 0.55, h * 0.45, L - 0.15)
    if m == "rear":
        # Rear frame and twin doors with four locking bars, cams, hinges and
        # door seals.
        for s in (-1, 1):
            k.box(A, (0.14, 0.12, h + 0.04), (s * (b.hw - 0.06), L - 0.06, h / 2), "steel", bevel=0.015, segs=2)
        k.box(A, (b.W, 0.12, 0.16), (0, L - 0.06, h - 0.02), "steel", bevel=0.015)
        k.box(A, (b.W, 0.14, 0.16), (0, L - 0.07, 0.02), "steel", bevel=0.015)
        for s in (-1, 1):
            k.span(P, min(0, s * (b.hw - 0.13)), max(0, s * (b.hw - 0.13)), L - 0.03, L, 0.10, h - 0.10, mat="body_paint", bevel=0.006)
            for f in (0.25, 0.75):
                xb = s * (b.hw - 0.13) * f
                k.tube(A, [(xb, L + 0.03, 0.06), (xb, L + 0.03, h - 0.06)], 0.014, "chrome", segs=10)
                for z in (0.08, h - 0.08):
                    k.box(A, (0.05, 0.05, 0.06), (xb, L + 0.02, z), "chassis", bevel=0.008)
                k.box(A, (0.03, 0.06, 0.25), (xb + 0.04, L + 0.04, h * 0.45), "steel", bevel=0.008)
            for z in (0.4, h * 0.5, h - 0.4):
                k.box(A, (0.10, 0.04, 0.06), (s * (b.hw - 0.11), L + 0.02, z), "chassis", bevel=0.008)
        k.box(A, (0.03, 0.04, h - 0.2), (0, L + 0.01, h / 2), "rubber", bevel=0.005)
        zc = h * 0.5
        for item, reg, hh in (("horn_ok_please", "rear_horn_ok_please", h * 0.5), ("art_northern", "rear_horn_ok_please", h * 0.5),
                              ("art_rajasthani", "rear_horn_ok_please", h * 0.5), ("art_maharashtrian", "banner_phir_milenge", 0.45),
                              ("art_southern", "sound_horn", 0.3)):
            end_panel(k, f"{m}_decal_{item}", reg, L + 0.035, 0, zc, b.W - 0.5, hh, 1)
        end_panel(k, f"{m}_decal_use_dipper", "use_dipper", L + 0.035, 0, 0.35, b.W - 0.6, 0.18, 1)
        k.decal_strip_end(f"{m}_decal_base", "tape_rear", L + 0.001, -b.hw + 0.05, b.hw - 0.05, 0.0, 0.06, facing=1)
        end_panel(k, f"{m}_decal_base", "national_permit", L + 0.036, 0, h - 0.25, b.W * 0.6, 0.13, 1)
    zt0 = h - 0.30
    for item, reg in (("lotus_border", "border_lotus"), ("art_northern", "border_lotus"), ("art_rajasthani", "border_mirror"),
                      ("art_maharashtrian", "border_paithani"), ("art_southern", "border_kolam")):
        side_strip(k, f"{m}_decal_{item}", b, reg, 0.0, L, zt0, zt0 + 0.16)


# ----------------------------------------------------------------- tipper
def build_tipper(k: Kit, b: B, m: str) -> None:
    A, P = m, f"{m}_paint"
    L = {"front": b.fl, "mid": MID_L, "rear": b.rl}[m]
    h = b.h
    rock = b.id == "tipper_rock"
    # Steel tub: floor plate, flared sides, vertical stiffeners, top rail.
    k.span(A, -b.hw + 0.05, b.hw - 0.05, 0.0, L, -0.02, 0.01, "tread_plate", uv="z")
    for s in (-1, 1):
        x = s * b.hw
        k.prism(P, [(0.0, 0.0), (0.0, h), (s * -0.04, h), (s * -0.04, 0.04)][::1], L, (x, L / 2, 0), "y", mat="body_paint")
        n = 2 if m == "mid" else 1
        for i in range(n):
            y = L * (i + 0.5) / n
            k.box(A, (0.06, 0.09, h - 0.08), (x + s * 0.03, y, h / 2), "steel", bevel=0.012, segs=2)
        k.box(A, (0.09, L, 0.08), (x + s * 0.02, L / 2, h - 0.02), "steel", bevel=0.015, segs=2)
        k.box(A, (0.08, L, 0.10), (x + s * 0.02, L / 2, 0.0), "chassis", bevel=0.012)
        if rock:
            k.box(A, (0.04, L, 0.06), (x + s * 0.035, L / 2, h * 0.5), "steel", bevel=0.01)
    # Sub-frame under the tub.
    for s in (-1, 1):
        k.box(A, (0.12, L, 0.16), (s * 0.43, L / 2, -0.10), "chassis", bevel=0.012)
    if m == "front":
        # Front wall with the cab-protector canopy and the hydraulic ram.
        k.span(P, -b.hw, b.hw, 0.0, 0.05, 0.0, h, mat="body_paint")
        # Cab protector: clears the tallest tipper cab (1.5 m over the deck)
        # and rises towards its front edge over the roof.
        cz = max(h + 0.12, 1.68)
        k.span(P, -b.hw, b.hw, 0.0, 0.05, h, cz, mat="body_paint")
        k.box(P, (b.W, 0.75, 0.04), (0, -0.33, cz), mat="body_paint", rot=(math.radians(-14), 0, 0), bevel=0.01)
        for x in (-b.hw * 0.66, 0.0, b.hw * 0.66):
            k.box(A, (0.06, 0.7, 0.10), (x, -0.33, cz - 0.06), "steel", rot=(math.radians(-14), 0, 0), bevel=0.012)
        k.lathe(A, [(0.09, -0.6), (0.09, 0.0)], (0, 0.15, -0.35), "z", "chassis", segs=24, rot=(math.radians(15), 0, 0))
        k.lathe(A, [(0.06, 0.0), (0.06, 0.45), (0.05, 0.47)], (0, 0.15, -0.35), "z", "chrome", segs=20, rot=(math.radians(15), 0, 0))
        side_panel(k, f"{m}_decal_peacock", b, "peacock_panel", L * 0.5, h * 0.5, h * 0.75, L - 0.1)
        for item, reg in (("art_northern", "medallion_northern"), ("art_rajasthani", "medallion_rajasthani"),
                          ("art_maharashtrian", "medallion_maharashtrian"), ("art_southern", "medallion_southern")):
            side_panel(k, f"{m}_decal_{item}", b, reg, L * 0.5, h * 0.5, h * 0.7, L - 0.1)
    if m == "rear":
        # Top-hinged tailgate with its locking arms and the tipping pivot.
        k.span(P, -b.hw, b.hw, L - 0.05, L, 0.0, h, mat="body_paint", bevel=0.008)
        for x in (-b.hw * 0.5, 0.0, b.hw * 0.5):
            k.box(A, (0.06, 0.05, h - 0.1), (x, L + 0.02, h / 2), "steel", bevel=0.01, segs=2)
        for s in (-1, 1):
            k.cyl(A, 0.04, 0.12, (s * (b.hw - 0.05), L, h + 0.02), "x", "chassis", segs=14)
            k.beam(A, (s * (b.hw + 0.04), L - 0.4, 0.15), (s * (b.hw + 0.04), L + 0.02, 0.15), 0.04, "steel", bevel=0.008)
            k.cyl(A, 0.06, 0.16, (s * 0.43, L - 0.1, -0.20), "x", "chassis", segs=16)
        zc = h * 0.5
        for item, reg, hh in (("horn_ok_please", "rear_horn_ok_please", h * 0.8), ("art_northern", "rear_horn_ok_please", h * 0.8),
                              ("art_rajasthani", "rear_horn_ok_please", h * 0.8), ("art_maharashtrian", "banner_phir_milenge", 0.4),
                              ("art_southern", "sound_horn", 0.28)):
            end_panel(k, f"{m}_decal_{item}", reg, L + 0.055, 0, zc, b.W - 0.4, hh, 1)
        end_panel(k, f"{m}_decal_use_dipper", "use_dipper", L + 0.055, 0, 0.14, b.W - 0.6, 0.15, 1)
        k.decal_strip_end(f"{m}_decal_base", "tape_rear", L + 0.005, -b.hw + 0.05, b.hw - 0.05, -0.04, 0.02, facing=1)
    zt0 = h - 0.22
    for item, reg in (("lotus_border", "border_lotus"), ("art_northern", "border_lotus"), ("art_rajasthani", "border_mirror"),
                      ("art_maharashtrian", "border_paithani"), ("art_southern", "border_kolam")):
        side_strip(k, f"{m}_decal_{item}", b, reg, 0.0, L, zt0, zt0 + 0.12)


# ------------------------------------------------------- tanker / bulker
def build_tank(k: Kit, b: B, m: str) -> None:
    A, P = m, f"{m}_paint"
    L = {"front": b.fl, "mid": MID_L, "rear": b.rl}[m]
    bulk = b.id == "bulker"
    R = min(b.h, b.W) * 0.5 - 0.02
    zc = R + (0.35 if bulk else 0.12)
    # Shell: elliptical-ish section (slightly wider than tall) via lathe +
    # cradle saddles on a sub-frame.
    # The dished ends stay inside their modules: the front cap's crown is
    # the body's front edge; the rear cap leaves room for the ladder,
    # valves and slogan board inside the rear module.
    CAP = 0.32
    ya, yb = {"front": (CAP, L), "mid": (0.0, L), "rear": (0.0, L - 0.42)}[m]
    sec = [(R, ya), (R, yb)]
    k.lathe(P, sec, (0, 0, zc), "y", mat="body_paint", segs=48, rot=(-math.pi / 2, 0, 0))
    for s in (-1, 1):
        k.box(A, (0.12, L, 0.16), (s * 0.43, L / 2, 0.04), "chassis", bevel=0.012)
    if m == "mid":
        # Saddle, stiffening ring, manhole with its dome lid, walkway grating.
        k.lathe(A, [(R + 0.01, 0.42), (R + 0.025, 0.44), (R + 0.025, 0.56), (R + 0.01, 0.58)], (0, 0, zc), "y", "steel", segs=48,
                rot=(-math.pi / 2, 0, 0))
        k.prism(A, [(-0.6, 0.12), (0.6, 0.12), (0.45, zc - R * 0.7), (-0.45, zc - R * 0.7)], 0.10, (0, 0.5, 0), "y", "chassis")
        mh = (0, 0.5, zc + R)
        k.lathe(A, [(0.25, -0.02), (0.25, 0.08), (0.27, 0.10), (0.27, 0.13), (0.22, 0.16), (0.12, 0.19), (0.001, 0.2)], mh, "z", "steel",
                segs=32)
        for i in range(8):
            a = 2 * math.pi * i / 8
            k.cyl(A, 0.018, 0.05, (mh[0] + math.cos(a) * 0.255, mh[1] + math.sin(a) * 0.255, mh[2] + 0.115), "z", "chassis", segs=6)
        k.span(A, -0.25, 0.25, 0.0, L, zc + R + 0.01, zc + R + 0.035, "tread_plate", uv="z")
        for s in (-1, 1):
            k.tube(A, [(s * 0.32, 0.0, zc + R + 0.35), (s * 0.32, L, zc + R + 0.35)], 0.015, "steel", segs=8)
            k.tube(A, [(s * 0.32, 0.5, zc + R), (s * 0.32, 0.5, zc + R + 0.35)], 0.012, "steel", segs=8)
        if bulk:
            # Discharge hopper cone under the shell, with its aeration pad
            # and butterfly valve.
            k.lathe(A, [(R * 0.85, 0.0), (R * 0.45, -0.35), (0.12, -0.55), (0.12, -0.62)], (0, 0.5, zc - R * 0.55), "z", "steel", segs=32)
            k.cyl(A, 0.13, 0.05, (0, 0.5, zc - R * 0.55 - 0.64), "z", "chassis", segs=20)
            k.tube(A, [(0, 0.5, zc - R * 0.55 - 0.66), (0, 0.5, 0.10), (b.hw - 0.2, 0.5, 0.10)], 0.05, "steel", segs=12)
        side_strip(k, f"{m}_decal_lotus_border", b, "border_lotus", 0.0, L, zc - 0.08, zc + 0.08)
        for item, reg in (("art_northern", "border_lotus"), ("art_rajasthani", "border_mirror"), ("art_maharashtrian", "border_paithani"),
                          ("art_southern", "border_kolam")):
            side_strip(k, f"{m}_decal_{item}", b, reg, 0.0, L, zc - 0.08, zc + 0.08)
        # The side strips are flat; push them out to the shell surface.
        for grp in [g for g in k.bms if g.startswith(f"{m}_decal_")]:
            for v in k.bms[grp].verts:
                v.co.x = math.copysign(R + 0.006, v.co.x)
    else:
        front = m == "front"
        y_end = ya if front else yb
        dir_ = -1 if front else 1
        # Dished end cap (torispherical) and the end ring.
        prof = [(R, 0.0), (R * 0.97, 0.06), (R * 0.88, 0.14), (R * 0.70, 0.22), (R * 0.45, 0.28), (R * 0.2, 0.31), (0.001, 0.32)]
        k.lathe(P, [(r, y_end + dir_ * z) for r, z in prof], (0, 0, zc), "y", mat="body_paint", segs=48, rot=(-math.pi / 2, 0, 0))
        k.lathe(A, [(R + 0.01, y_end - 0.03), (R + 0.03, y_end - 0.01), (R + 0.03, y_end + 0.01), (R + 0.01, y_end + 0.03)],
                (0, 0, zc), "y", "steel", segs=48, rot=(-math.pi / 2, 0, 0))
        k.prism(A, [(-0.6, 0.12), (0.6, 0.12), (0.45, zc - R * 0.7), (-0.45, zc - R * 0.7)], 0.10, (0, L * 0.5, 0), "y", "chassis")
        if front:
            # Front: a few side panels of art, the vent/overfill pipe.
            k.tube(A, [(b.hw * 0.4, 0.3, zc + R * 0.9), (b.hw * 0.4, 0.3, zc + R + 0.4), (b.hw * 0.4 + 0.1, 0.3, zc + R + 0.45)], 0.03,
                   "steel", segs=10)
            side_panel(k, f"{m}_decal_peacock", b, "peacock_panel", L * 0.5, zc, R * 1.0, L - 0.1)
            for item, reg in (("art_northern", "medallion_northern"), ("art_rajasthani", "medallion_rajasthani"),
                              ("art_maharashtrian", "medallion_maharashtrian"), ("art_southern", "medallion_southern")):
                side_panel(k, f"{m}_decal_{item}", b, reg, L * 0.5, zc, R * 0.9, L - 0.1)
            for grp in [g for g in k.bms if g.startswith(f"{m}_decal_")]:
                for v in k.bms[grp].verts:
                    v.co.x = math.copysign(R + 0.006, v.co.x)
        else:
            # Rear: ladder to the walkway, discharge valves and hose tray,
            # and a flat rear board carrying the slogans and the tape.
            for x in (-0.2, 0.2):
                k.tube(A, [(x, L - 0.04, 0.3), (x, L - 0.04, zc + R + 0.3), (x, yb - 0.3, zc + R + 0.35)], 0.016, "steel", segs=8)
            for j in range(int((zc + R) / 0.3)):
                k.tube(A, [(-0.2, L - 0.04, 0.45 + j * 0.3), (0.2, L - 0.04, 0.45 + j * 0.3)], 0.012, "steel", segs=8)
            n_valves = int(b.bd.get("compartments", 1)) if not bulk else 1
            for i in range(n_valves):
                x = -0.5 + (i + 0.5) / n_valves * 1.0 if n_valves > 1 else 0.6
                k.tube(A, [(x, yb - 0.2, zc - R + 0.05), (x, L - 0.16, 0.25)], 0.04, "steel", segs=12)
                k.lathe(A, [(0.07, 0.0), (0.07, 0.08), (0.05, 0.10)], (x, L - 0.15, 0.25), "y", "lamp_red", segs=20, rot=(-math.pi / 2, 0, 0))
            k.box(A, (b.W - 0.2, 0.30, 0.10), (0, L - 0.2, 0.12), "chassis", bevel=0.012)
            board_y = L - 0.06
            k.box(P, (b.W - 0.3, 0.03, 0.42), (-0.0, board_y - 0.015, 0.45), mat="body_paint", bevel=0.008)
            for item, reg, hh in (("horn_ok_please", "rear_horn_ok_please", 0.40), ("art_northern", "rear_horn_ok_please", 0.40),
                                  ("art_rajasthani", "rear_horn_ok_please", 0.40), ("art_maharashtrian", "banner_phir_milenge", 0.30),
                                  ("art_southern", "sound_horn", 0.20)):
                end_panel(k, f"{m}_decal_{item}", reg, board_y + 0.004, b.hw * 0.42, 0.45, b.W * 0.4, hh, 1)
            end_panel(k, f"{m}_decal_use_dipper", "use_dipper", board_y + 0.004, -b.hw * 0.42, 0.45, b.W * 0.4, 0.12, 1)
            k.decal_strip_end(f"{m}_decal_base", "tape_rear", L - 0.045, -b.hw + 0.12, b.hw - 0.12, 0.10, 0.16, facing=1)


# --------------------------------------------------- flatbed / trailer frame
def build_flatbed(k: Kit, b: B, m: str) -> None:
    A = m
    L = {"front": b.fl, "mid": MID_L, "rear": b.rl}[m]
    floor(k, A, b, 0.0, L)
    for s in (-1, 1):
        k.box(A, (0.08, L, 0.16), (s * (b.hw - 0.04), L / 2, -0.08), "chassis", bevel=0.012)
        # Stake pockets and twist-lock castings.
        for y in (0.25, 0.75) if m == "mid" else (L / 2,):
            k.box(A, (0.06, 0.08, 0.10), (s * (b.hw + 0.01), y, -0.06), "steel", bevel=0.008)
            k.cyl(A, 0.02, 0.06, (s * (b.hw - 0.1), y, 0.0), "z", "chassis", segs=8)
    if m == "front":
        k.box(A, (b.W, 0.08, 0.9), (0, 0.04, 0.45), "steel", bevel=0.012)
        for x in (-b.hw * 0.6, 0.0, b.hw * 0.6):
            k.box(A, (0.06, 0.10, 0.9), (x, -0.01, 0.45), "chassis", bevel=0.01)
    if m == "rear":
        k.decal_strip_end(f"{m}_decal_base", "tape_rear", L + 0.005, -b.hw + 0.05, b.hw - 0.05, -0.14, -0.08, facing=1)
        k.box(A, (b.W, 0.10, 0.18), (0, L - 0.05, -0.09), "chassis", bevel=0.012)


def build_trailer_frame(k: Kit, b: B, m: str) -> None:
    """Semi-trailer ladder frame (z = 0 at the frame top): twin I-beams,
    cross-members, air lines; the front carries the kingpin plate area,
    the rear the bumper. Landing legs: their own module (legs)."""
    A = m
    L = {"front": b.fl, "mid": MID_L, "rear": b.rl, "legs": 0.0}[m]
    if m == "legs":
        for s in (-1, 1):
            x = s * 0.55
            k.box(A, (0.14, 0.14, 0.8), (x, 0.0, -0.45), "steel", bevel=0.012, segs=2)
            k.box(A, (0.11, 0.11, 0.55), (x, 0.0, -0.95), "chassis", bevel=0.01)
            k.box(A, (0.28, 0.28, 0.04), (x, 0.0, -1.24), "chassis", bevel=0.01)
        k.tube(A, [(-0.55, 0.0, -0.2), (0.55, 0.0, -0.2)], 0.025, "steel", segs=10)
        k.box(A, (0.12, 0.10, 0.16), (0.68, 0.0, -0.25), "chassis", bevel=0.015)
        k.tube(A, [(0.74, 0.0, -0.25), (0.86, 0.0, -0.25), (0.86, 0.0, -0.45)], 0.012, "steel", segs=8)
        return
    for s in (-1, 1):
        x = s * 0.45
        k.box(A, (0.012, L, 0.40), (x, L / 2, -0.20), "chassis")
        for z in (-0.01, -0.39):
            k.box(A, (0.16, L, 0.02), (x, L / 2, z), "chassis", bevel=0.004)
        k.tube(A, [(x - s * 0.08, 0.0, -0.12), (x - s * 0.08, L, -0.12)], 0.008, "hose_red", segs=6)
        k.tube(A, [(x - s * 0.08, 0.0, -0.16), (x - s * 0.08, L, -0.16)], 0.008, "hose_blue", segs=6)
    k.box(A, (0.9, 0.08, 0.20), (0, L / 2, -0.15), "chassis", bevel=0.008)
    if m == "front":
        k.box(A, (1.2, L, 0.02), (0, L / 2, -0.40), "steel", bevel=0.004)
        k.cyl(A, 0.045, 0.08, (0, L * 0.6, -0.45), "z", "chrome", segs=16)
        for x, reg in ((-0.2, "hose_red"), (0.2, "hose_blue")):
            k.lathe(A, [(0.03, 0.0), (0.035, 0.02), (0.03, 0.05)], (x, 0.0, -0.2), "y", reg, segs=12, rot=(math.pi / 2, 0, 0))
    if m == "rear":
        k.box(A, (2.3, 0.12, 0.13), (0, L - 0.08, -0.75), "chassis", bevel=0.015)
        for s in (-1, 1):
            k.beam(A, (s * 0.45, L - 0.08, -0.38), (s * 0.45, L - 0.08, -0.72), 0.06, "chassis", bevel=0.01)
            k.box(A, (0.40, 0.03, 0.12), (s * 0.9, L, -0.30), "trim_black", bevel=0.01)
            k.box(A, (0.37, 0.012, 0.10), (s * 0.9, L + 0.016, -0.30), "tail_cluster", uv="y", bevel=0.003)
            k.box(A, (0.06, 0.25, 0.04), (s * 0.9, L - 0.12, -0.25), "chassis", bevel=0.005)
        k.decal_strip_end(f"{m}_decal_base", "tape_rear", L - 0.015, -1.1, 1.1, -0.78, -0.72, facing=1)


BUILDERS = {"open_highside": build_open, "half_body": build_open, "container": build_box, "reefer": build_box,
            "tipper_box": build_tipper, "tipper_rock": build_tipper, "tanker_single": build_tank, "tanker_multi": build_tank,
            "bulker": build_tank, "flatbed": build_flatbed, "trailer_frame": build_trailer_frame}


def _pivot_end_decals(obj) -> None:
    """Moves a decal object's origin to its bounding-box centre."""
    me = obj.data
    if not me.vertices:
        return
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    c = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, (min(zs) + max(zs)) / 2))
    for v in me.vertices:
        v.co -= c
    obj.location = c


def build_body(body_id: str) -> dict:
    """Builds every module of `body_id` into an empty scene; returns the
    module lengths and triangle counts for the export report and tests."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bd = load_bodies()[body_id]
    b = B(bd)
    k = Kit(tp.materials())
    mods = ["front", "mid", "rear"] + (["legs"] if body_id == "trailer_frame" else [])
    for m in mods:
        BUILDERS[body_id](k, b, m)
    counts = {grp: k.tris(grp) for grp in k.bms}
    P = f"body_{body_id}"
    for grp in list(k.bms):
        o = k.join(grp, f"{P}_{grp}")
        if o is not None and "_decal_" in grp:
            _pivot_end_decals(o)
    mid = sum(v for g_, v in counts.items() if g_.startswith("mid") and "_decal_" not in g_)
    return {"id": body_id, "h": b.h, "front_l": b.fl, "rear_l": b.rl, "mid_l": MID_L, "tris": counts, "mid_tris": mid}
