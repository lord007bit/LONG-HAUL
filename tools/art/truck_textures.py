#!/usr/bin/env python3
"""Shared 2K texture sets for the production trucks, bodies and their art
(asset-repository-plan §5.2: "2-4 x 2K texture sets + decal atlas").

Writes game/Assets/Trucks/_shared/:
  T_truck_atlas_{albedo,orm,normal}.png     exterior trim sheet: materials
                                            (paint-free parts) and graphic
                                            tiles (lamps, grille, sidewall...)
  T_truck_cabin_{albedo,orm,normal}.png     interior sheet: gauges, switch
                                            and music panels, seat fabrics
  T_truck_decals_{albedo,orm}.png           truck-art decal atlas (RGBA):
                                            reflective tape, plates, badges,
                                            slogans and the regional families
  truck_art_layout.json                     pixel rect of every region (read
                                            by tools/blender/truck_models.py)

Everything is procedural (no photos, no traced art; indian-authenticity-
reference §2.3: original designs, slogans written fresh). Deterministic: the
same script always produces the same pixels.

    .venv/bin/python tools/art/truck_textures.py          # needs numpy, pillow,
                                                          # uharfbuzz, fonttools, freetype-py
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hbtext import FONT_DEVANAGARI, FONT_LATIN, HBFont  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "Assets" / "Trucks" / "_shared"
TRUCKS_JSON = ROOT / "game" / "Data" / "Vehicles" / "trucks.json"
S = 2048
PAD = 8            # texels kept around each region's content (mip bleed)

RNG = np.random.default_rng(20261201)


# ----------------------------------------------------------------- helpers
def srgb(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def noise(w: int, h: int, cell: float, seed: int, octaves: int = 3) -> np.ndarray:
    """Smooth value noise in 0..1 (bicubic-upsampled random grids)."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        c = max(cell / (2 ** o), 1.0)
        gw, gh = max(int(w / c) + 2, 2), max(int(h / c) + 2, 2)
        g = (rng.random((gh, gw)) * 255).astype(np.uint8)
        up = np.asarray(Image.fromarray(g).resize((w, h), Image.BICUBIC), np.float32) / 255.0
        out += up * amp
        tot += amp
        amp *= 0.5
    return out / tot


def normal_from_height(hgt: np.ndarray, strength: float) -> np.ndarray:
    """OpenGL-convention (Y up, Godot) tangent-space normal map in 0..1."""
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5 * strength
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5 * strength
    n = np.stack([-dx, dy, np.ones_like(hgt)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


class Sheet:
    """One atlas: albedo (RGBA), ORM and height (-> normal), plus the named
    regions. Each region keeps PAD texels of edge-extended content."""

    def __init__(self, name: str, alpha: bool = False) -> None:
        self.name = name
        self.alb = np.zeros((S, S, 4), np.float32)
        self.alb[..., 3] = 0.0 if alpha else 1.0
        self.orm = np.zeros((S, S, 3), np.float32)
        self.orm[..., 0] = 1.0
        self.orm[..., 1] = 0.8
        self.hgt = np.zeros((S, S), np.float32)
        self.nstr = np.zeros((S, S), np.float32)
        self.regions: dict[str, list[int]] = {}
        self.alpha = alpha
        self._x = self._y = self._row = 0

    def plan(self, sizes: list[tuple[str, int, int]]) -> None:
        """Pre-packs regions (tallest first, first-fit shelves) so that the
        later alloc() calls for these names reuse the planned rects."""
        g = 32                                  # skyline column width (all sizes are multiples)

        def attempt(order):
            sky = [0] * (S // g)
            out = {}
            for name, w, h in order:
                cw = w // g
                best = None
                for c in range(0, len(sky) - cw + 1):
                    y = max(sky[c:c + cw])
                    waste = sum(y - v for v in sky[c:c + cw])
                    if best is None or (y + h, waste) < (best[0] + h, best[2]):
                        best = (y, c, waste)
                y, c, _w = best
                if y + h > S:
                    return None
                for k in range(c, c + cw):
                    sky[k] = y + h
                out[name] = [c * g, y, c * g + w, y + h]
            return out

        for key in (lambda r: (-r[2], -r[1]), lambda r: (-r[1] * r[2],), lambda r: (-r[1], -r[2])):
            res = attempt(sorted(sizes, key=key))
            if res is not None:
                self.regions.update(res)
                break
        else:
            raise RuntimeError(f"{self.name}: atlas full")
        self._planned = True

    def alloc(self, name: str, w: int, h: int) -> tuple[int, int, int, int]:
        """Shelf packer: returns the region's pixel rect (x0, y0, x1, y1)."""
        if name in self.regions:
            r = self.regions[name]
            assert (r[2] - r[0], r[3] - r[1]) == (w, h), name
            return tuple(r)
        if self._x + w > S:
            self._x, self._y, self._row = 0, self._y + self._row, 0
        x0, y0 = self._x, self._y
        if y0 + h > S:
            raise RuntimeError(f"{self.name}: atlas full at {name}")
        self._x += w
        self._row = max(self._row, h)
        self.regions[name] = [x0, y0, x0 + w, y0 + h]
        return x0, y0, x0 + w, y0 + h

    def put(self, name: str, w: int, h: int, rgb, rough, metal=0.0, hgt=None, nstrength=0.0, alpha=None, ao=None):
        """Allocates a region and fills its inner area; rgb/rough/... are
        arrays of (h - 2 PAD, w - 2 PAD) or scalars. Edges are extended."""
        x0, y0, x1, y1 = self.alloc(name, w, h)
        iw, ih = w - 2 * PAD, h - 2 * PAD

        def full(v, ch=None):
            a = np.asarray(v, np.float32)
            if ch is None:
                return np.broadcast_to(a, (ih, iw)).copy()
            return np.broadcast_to(a, (ih, iw, ch)).copy()

        def ext(a):
            pad = [(PAD, PAD), (PAD, PAD)] + ([(0, 0)] if a.ndim == 3 else [])
            return np.pad(a, pad, mode="edge")

        self.alb[y0:y1, x0:x1, :3] = ext(full(rgb, 3))
        if alpha is not None:
            self.alb[y0:y1, x0:x1, 3] = ext(full(alpha))
        elif not self.alpha:
            self.alb[y0:y1, x0:x1, 3] = 1.0
        self.orm[y0:y1, x0:x1, 0] = ext(full(1.0 if ao is None else ao))
        self.orm[y0:y1, x0:x1, 1] = ext(full(rough))
        self.orm[y0:y1, x0:x1, 2] = ext(full(metal))
        if hgt is not None:
            self.hgt[y0:y1, x0:x1] = ext(full(hgt))
            self.nstr[y0:y1, x0:x1] = nstrength

    def save(self, maps=("albedo", "orm", "normal")) -> None:
        OUT.mkdir(parents=True, exist_ok=True)
        if "albedo" in maps:
            mode = "RGBA" if self.alpha else "RGB"
            a = self.alb if self.alpha else self.alb[..., :3]
            Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), mode).save(
                OUT / f"T_{self.name}_albedo.png", optimize=True)
        if "orm" in maps:
            Image.fromarray((np.clip(self.orm, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(
                OUT / f"T_{self.name}_orm.png", optimize=True)
        if "normal" in maps:
            n = normal_from_height(self.hgt, 1.0)
            # Per-texel strength: blend towards flat where the strength is low.
            flat = np.array([0.5, 0.5, 1.0], np.float32)
            k = np.clip(self.nstr, 0, 1)[..., None]
            nn = normal_from_height(self.hgt * np.maximum(self.nstr, 1e-3) * 40.0, 1.0)
            n = flat * (1 - k) + nn * k
            Image.fromarray((np.clip(n, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(
                OUT / f"T_{self.name}_normal.png", optimize=True)


def canvas(w: int, h: int, ss: int = 3, bg=(0, 0, 0, 0)) -> tuple[Image.Image, ImageDraw.ImageDraw, int]:
    im = Image.new("RGBA", (w * ss, h * ss), bg)
    return im, ImageDraw.Draw(im), ss


def down(im: Image.Image, w: int, h: int) -> np.ndarray:
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255.0


def lin(c: np.ndarray) -> np.ndarray:
    return c


def text_rgba(font: HBFont, text: str, h: int, fill: str, outline: str | None = None, ow: int = 0,
              shadow: str | None = None, so: int = 0, tracking: float = 0.0) -> np.ndarray:
    """Sign-painter lettering: fill, optional outline and drop shadow. RGBA float."""
    a = font.render(text, h, tracking=tracking)
    pad = ow + so + 2
    a = np.pad(a, pad)
    H, W = a.shape
    out = np.zeros((H, W, 4), np.float32)

    def over(rgb, alpha):
        al = alpha[..., None]
        out[..., :3] = out[..., :3] * (1 - al) + np.asarray(rgb)[None, None, :] * al
        out[..., 3] = out[..., 3] * (1 - alpha) + alpha

    mask = Image.fromarray((a * 255).astype(np.uint8))
    if shadow and so:
        sh = np.roll(np.roll(a, so, 0), so, 1)
        if ow:
            sh = np.asarray(Image.fromarray((sh * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * ow + 1)), np.float32) / 255
        over(srgb(shadow), sh)
    if outline and ow:
        o = np.asarray(mask.filter(ImageFilter.MaxFilter(2 * ow + 1)), np.float32) / 255
        over(srgb(outline), o)
    over(srgb(fill), a)
    return out


def paste(dst: np.ndarray, src: np.ndarray, cx: float, cy: float, fit_w: float | None = None, fit_h: float | None = None) -> None:
    """Alpha-composites RGBA `src` centred at (cx, cy) into RGBA `dst`,
    scaled down (aspect kept) to fit fit_w x fit_h."""
    h, w = src.shape[:2]
    s = 1.0
    if fit_w:
        s = min(s, fit_w / w)
    if fit_h:
        s = min(s, fit_h / h)
    if s < 1.0:
        im = Image.fromarray((np.clip(src, 0, 1) * 255).astype(np.uint8), "RGBA").resize(
            (max(int(w * s), 1), max(int(h * s), 1)), Image.LANCZOS)
        src = np.asarray(im, np.float32) / 255
        h, w = src.shape[:2]
    x0, y0 = int(cx - w / 2), int(cy - h / 2)
    X0, Y0 = max(x0, 0), max(y0, 0)
    X1, Y1 = min(x0 + w, dst.shape[1]), min(y0 + h, dst.shape[0])
    if X1 <= X0 or Y1 <= Y0:
        return
    s_ = src[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]
    d = dst[Y0:Y1, X0:X1]
    a = s_[..., 3:4]
    d[..., :3] = d[..., :3] * (1 - a) + s_[..., :3] * a
    d[..., 3:4] = d[..., 3:4] * (1 - a) + a


# ------------------------------------------------- exterior trim sheet
# Same names as the old 64 x 64 palette (truck_models.PALETTE) so part code
# keeps reading "chrome", "rubber", ... (colour, roughness, metal, grain).
MATERIALS = [
    ("trim_black", "0d0d0e", 0.6, 0.0, 0.04), ("plastic_grey", "3d3d40", 0.7, 0.0, 0.05),
    ("chrome", "dcdee0", 0.12, 1.0, 0.02), ("steel", "8c8f94", 0.45, 0.8, 0.05),
    ("chassis", "141416", 0.55, 0.3, 0.06), ("rubber", "0a0a0a", 0.92, 0.0, 0.05),
    ("rim", "9ea1a6", 0.35, 0.7, 0.04), ("lamp_clear", "eaeff7", 0.08, 0.0, 0.0),
    ("lamp_amber", "ff8c0d", 0.2, 0.0, 0.0), ("lamp_red", "c70d0a", 0.2, 0.0, 0.0),
    ("plate_yellow", "f5cc1a", 0.45, 0.0, 0.02), ("fabric", "2b2926", 0.95, 0.0, 0.08),
    ("dash", "1c1c1d", 0.7, 0.0, 0.04), ("liner_beige", "94846e", 0.85, 0.0, 0.05),
    ("gauge_face", "050506", 0.3, 0.0, 0.0), ("screen", "1a4d73", 0.1, 0.0, 0.0),
    ("wood_deck", "5c4026", 0.9, 0.0, 0.1), ("tape_white", "ebebe6", 0.3, 0.0, 0.0),
    ("tape_red", "cc0f0d", 0.3, 0.0, 0.0), ("seat_vinyl", "541f1a", 0.6, 0.0, 0.04),
    ("tank_alu", "c2c4c7", 0.35, 0.9, 0.04), ("exhaust", "1f1c1a", 0.6, 0.5, 0.1),
    ("grille", "141415", 0.5, 0.2, 0.03), ("mirror", "9ea8b3", 0.04, 1.0, 0.0),
    ("fringe_red", "bf1a1f", 0.9, 0.0, 0.05), ("fringe_gold", "e6a61f", 0.7, 0.3, 0.05),
    ("tread_plate", "808285", 0.5, 0.85, 0.03), ("hose_red", "bf1f14", 0.6, 0.0, 0.03),
    ("hose_blue", "1a40a6", 0.6, 0.0, 0.03), ("paint_white", "f0f0ec", 0.4, 0.0, 0.02),
    ("paint_blue", "1f4a8c", 0.4, 0.0, 0.03), ("paint_yellow", "e6b31a", 0.45, 0.0, 0.03),
    ("brass", "b58a3a", 0.3, 1.0, 0.03), ("glass_black", "040506", 0.05, 0.0, 0.0),
    ("canvas_tarp", "2f5e3a", 0.9, 0.0, 0.1), ("rust", "6b3a1e", 0.85, 0.2, 0.15),
]


def build_exterior() -> Sheet:
    sh = Sheet("truck_atlas")
    T, I = 256, 256 - 2 * PAD
    # 512 graphic tiles first (the packer fills rows left to right).
    sidewall(sh)
    rim_disc(sh)
    headlamp_round(sh)
    headlamp_rect(sh)
    for i, (name, hexc, rough, metal, grain) in enumerate(MATERIALS):
        n = noise(I, I, 48, 100 + i)
        fine = noise(I, I, 6, 300 + i, 2)
        c = srgb(hexc)[None, None, :] * (1.0 + (n[..., None] - 0.5) * grain * 2 + (fine[..., None] - 0.5) * grain)
        r = np.clip(rough + (n - 0.5) * 0.12 + (fine - 0.5) * 0.06, 0.02, 1.0)
        hgt = fine * 0.3 + n * 0.2
        if name == "wood_deck":
            hgt, c, r = wood(I, I, 7)
        elif name == "tread_plate":
            hgt, c, r = checker_plate(I)
        elif name == "rubber":
            hgt = fine * 0.6
        sh.put(name, T, T, c, r, metal, hgt, 0.15 if grain > 0 else 0.0)
    tail_cluster(sh)
    grille_honeycomb(sh)
    radiator(sh)
    corrugated(sh)
    planks(sh)
    mesh_guard(sh)
    indicator(sh)
    tarp(sh)
    return sh


def wood(w: int, h: int, seed: int):
    n = noise(w, h, 40, seed)
    y = np.linspace(0, 1, h)[:, None]
    rings = 0.5 + 0.5 * np.sin((y * 38 + n * 6) * math.pi)
    c = srgb("6b4a2c")[None, None, :] * (0.75 + 0.35 * rings[..., None])
    return rings * 0.4 + n * 0.2, c, 0.85 - rings * 0.1


def checker_plate(I: int):
    yy, xx = np.mgrid[0:I, 0:I] / I
    hgt = np.zeros((I, I), np.float32)
    for k in range(2):
        a = math.radians(45 if k == 0 else -45)
        u = (xx * math.cos(a) + yy * math.sin(a)) * 10 + k * 0.5
        v = (-xx * math.sin(a) + yy * math.cos(a)) * 10
        gx, gy = (u % 1.0) - 0.5, (v % 1.0) - 0.5
        on = ((np.floor(u) + np.floor(v)) % 2 == k)
        lozenge = (np.abs(gx) < 0.36) & (np.abs(gy) < 0.08) & on
        hgt = np.maximum(hgt, lozenge.astype(np.float32))
    c = srgb("8a8c8f")[None, None, :] * (0.85 + 0.25 * hgt[..., None])
    return hgt, c, 0.55 - 0.2 * hgt


def sidewall(sh: Sheet) -> None:
    """Tyre sidewall seen side-on (planar map): tread shoulder, sidewall
    ribs, fictional brand and size moulded in, rim seat."""
    W = 512
    I = W - 2 * PAD
    im, d, ss = canvas(I, I, 2, (10, 10, 10, 255))
    c = I * ss / 2
    for r_frac, col in ((0.5, (16, 16, 16)), (0.47, (12, 12, 12)), (0.40, (20, 20, 20)), (0.37, (14, 14, 14))):
        r = r_frac * I * ss
        d.ellipse([c - r, c - r, c + r, c + r], fill=col + (255,))
    alb = down(im, I, I)[..., :3]
    yy, xx = np.mgrid[0:I, 0:I]
    rr = np.hypot(xx - I / 2, yy - I / 2) / (I / 2)
    ang = np.arctan2(yy - I / 2, xx - I / 2)
    hgt = np.zeros((I, I), np.float32)
    hgt += np.where(rr > 0.94, 0.6 + 0.4 * (np.sin(ang * 48) > 0), 0)            # shoulder lugs
    hgt += np.where((rr > 0.80) & (rr < 0.82), 0.5, 0) + np.where((rr > 0.66) & (rr < 0.675), 0.4, 0)
    hgt += np.where(rr > 1.0, 0, 0)
    # Moulded lettering on an arc (raised, a shade lighter).
    f = HBFont(FONT_LATIN, 800)
    lab = f.render("DECCAN GRIP  •  10.00 R20  •  16 PR  •  RADIAL  •  DECCAN GRIP  •  MADE IN INDIA", 30, tracking=0.04)
    lab_h, lab_w = lab.shape
    r_mid = 0.735 * I / 2
    circ = 2 * math.pi * r_mid
    sc = min(1.0, circ * 0.96 / lab_w)
    u = ((ang + math.pi) / (2 * math.pi)) * circ / sc
    v = (r_mid - rr * I / 2) / sc + lab_h / 2
    ui, vi = u.astype(int), v.astype(int)
    ok = (ui >= 0) & (ui < lab_w) & (vi >= 0) & (vi < lab_h)
    txt = np.zeros((I, I), np.float32)
    txt[ok] = lab[vi[ok], ui[ok]]
    hgt += txt * 0.7
    alb = alb + txt[..., None] * 0.05
    rough = np.where(rr > 0.94, 0.95, 0.85) - txt * 0.1
    sh.put("tyre_sidewall", W, W, alb, rough, 0.0, hgt, 0.6)


def rim_disc(sh: Sheet) -> None:
    """Steel disc wheel face (planar map): disc, 8 ventilation holes, stud
    circle with hub, rim flange. Light grey paint (the common OEM finish)."""
    W = 512
    I = W - 2 * PAD
    yy, xx = np.mgrid[0:I, 0:I]
    rr = np.hypot(xx - I / 2, yy - I / 2) / (I / 2)
    ang = np.arctan2(yy - I / 2, xx - I / 2)
    base = srgb("b9bcc0")
    alb = np.broadcast_to(base, (I, I, 3)).copy()
    hgt = np.zeros((I, I), np.float32)
    hgt += np.clip((rr - 0.86) * 8, 0, 1) * (rr < 1.0)                          # flange
    hgt += np.where((rr > 0.60) & (rr < 0.64), 0.4, 0)                           # pressing ring
    holes = np.zeros((I, I), bool)
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        hx, hy = I / 2 + math.cos(a) * 0.73 * I / 2, I / 2 + math.sin(a) * 0.73 * I / 2
        holes |= np.hypot((xx - hx) / 1.0, (yy - hy) / 1.4) < 0.10 * I / 2
    studs = np.zeros((I, I), bool)
    for k in range(10):
        a = k * math.pi / 5
        sx, sy = I / 2 + math.cos(a) * 0.36 * I / 2, I / 2 + math.sin(a) * 0.36 * I / 2
        studs |= np.hypot(xx - sx, yy - sy) < 0.05 * I / 2
    hub = rr < 0.24
    alb[holes] = srgb("101010")
    alb[studs] = srgb("8a8a8a")
    alb[hub] = srgb("5f6266")
    hgt += studs * 0.8 + hub * 0.5 - holes * 0.8
    grime = noise(I, I, 40, 77)
    alb *= (0.85 + 0.15 * grime)[..., None] * np.where(rr > 0.9, 0.8, 1.0)[..., None]
    rough = np.where(holes, 0.9, 0.45) + (grime - 0.5) * 0.1
    sh.put("rim_disc", W, W, alb, rough, np.where(studs, 0.9, 0.3), hgt, 0.5)


def _reflector(I: int, rr: np.ndarray, ang: np.ndarray):
    alb = np.zeros(rr.shape + (3,), np.float32)
    bowl = 0.55 + 0.45 * np.cos(rr * 9.0) ** 2
    alb[:] = (srgb("dfe4ea") * 1.0)[None, None, :] * bowl[..., None]
    flute = (np.sin(ang * 36) * 0.5 + 0.5) * (rr > 0.25)
    return alb, flute


def headlamp_round(sh: Sheet) -> None:
    W = 256
    I = W - 2 * PAD
    yy, xx = np.mgrid[0:I, 0:I]
    rr = np.hypot(xx - I / 2, yy - I / 2) / (I / 2)
    ang = np.arctan2(yy - I / 2, xx - I / 2)
    alb, flute = _reflector(I, rr, ang)
    lens = ((xx // 14 + yy // 14) % 2) * 0.15 * (rr < 0.92)
    bulb = rr < 0.16
    alb[bulb] = srgb("fffbe8")
    alb[rr > 0.94] = srgb("c9ccd0")                 # chrome bezel
    hgt = lens + flute * 0.2 + (rr > 0.94) * 0.6
    sh.put("headlamp_round", W, W, alb, 0.08 + 0.1 * (rr > 0.94), np.where(rr > 0.94, 1.0, 0.6), hgt, 0.4)


def headlamp_rect(sh: Sheet) -> None:
    """Rectangular cluster: two projector bowls, a DRL strip, indicator."""
    W, H = 512, 256
    iw, ih = W - 2 * PAD, H - 2 * PAD
    alb = np.broadcast_to(srgb("1a1b1d"), (ih, iw, 3)).copy()
    hgt = np.zeros((ih, iw), np.float32)
    yy, xx = np.mgrid[0:ih, 0:iw]
    met = np.zeros((ih, iw), np.float32)
    for cx in (iw * 0.22, iw * 0.50):
        rr = np.hypot(xx - cx, yy - ih * 0.55) / (ih * 0.36)
        ang = np.arctan2(yy - ih * 0.55, xx - cx)
        a2, fl = _reflector(ih, rr, ang)
        m = rr < 1.0
        alb[m] = a2[m]
        met[m] = 0.8
        hgt += (rr < 1.0) * (0.3 + 0.2 * fl)
        alb[rr < 0.35] = srgb("e8ecf0")
    drl = (yy > ih * 0.08) & (yy < ih * 0.16) & (xx > iw * 0.06) & (xx < iw * 0.7)
    alb[drl] = srgb("fffef5")
    ind = (xx > iw * 0.74) & (xx < iw * 0.96) & (yy > ih * 0.2) & (yy < ih * 0.85)
    alb[ind] = srgb("ff9a1a")[None, :] * (0.85 + 0.15 * (((xx[ind] // 8 + yy[ind] // 8) % 2)))[:, None]
    hgt += ind * 0.3
    sh.put("headlamp_rect", W, H, alb, 0.1, met, hgt, 0.4)


def tail_cluster(sh: Sheet) -> None:
    W, H = 512, 256
    iw, ih = W - 2 * PAD, H - 2 * PAD
    yy, xx = np.mgrid[0:ih, 0:iw]
    alb = np.zeros((ih, iw, 3), np.float32)
    seg = [(0.0, 0.45, "c80d0a"), (0.47, 0.68, "ff8c0d"), (0.70, 0.86, "f2f2f0"), (0.88, 1.0, "c80d0a")]
    alb[:] = srgb("1a1a1a")
    hgt = np.zeros((ih, iw), np.float32)
    prism = (((xx // 6) + (yy // 6)) % 2).astype(np.float32)
    for a, b, col in seg:
        m = (xx >= a * iw) & (xx < b * iw) & (yy > ih * 0.08) & (yy < ih * 0.92)
        alb[m] = srgb(col) * (0.8 + 0.2 * prism[m])[:, None]
        hgt += m * (0.3 + 0.2 * prism)
    sh.put("tail_cluster", W, H, alb, 0.15, 0.0, hgt, 0.5)


def grille_honeycomb(sh: Sheet) -> None:
    W = 256
    I = W - 2 * PAD
    yy, xx = np.mgrid[0:I, 0:I].astype(np.float32)
    s = 14.0
    q = (xx * math.sqrt(3) / 3 - yy / 3) / s
    r = yy * 2 / 3 / s
    # Hex distance to the nearest centre (cube coords).
    x, z = q, r
    y = -x - z
    rx, ry, rz = np.round(x), np.round(y), np.round(z)
    dx, dy, dz = np.abs(rx - x), np.abs(ry - y), np.abs(rz - z)
    edge = np.maximum(np.maximum(dx, dy), dz)
    web = edge > 0.36
    alb = np.where(web[..., None], srgb("2a2b2d"), srgb("050505"))
    hgt = web.astype(np.float32)
    sh.put("grille_honeycomb", W, W, alb, np.where(web, 0.45, 0.9), np.where(web, 0.4, 0.0), hgt, 0.7)


def radiator(sh: Sheet) -> None:
    W = 256
    I = W - 2 * PAD
    yy, xx = np.mgrid[0:I, 0:I]
    fin = (xx % 8 < 2).astype(np.float32)
    tube = (yy % 24 < 4).astype(np.float32)
    alb = srgb("1c1c1c")[None, None, :] * (0.6 + 0.6 * np.maximum(fin, tube)[..., None])
    sh.put("radiator", W, W, alb, 0.6, 0.5, np.maximum(fin, tube), 0.6)


def corrugated(sh: Sheet) -> None:
    """Container / box-body side: vertical trapezoidal corrugation (height
    only; the colour is multiplied by the body paint in the shader-free
    pipeline, so it stays neutral light grey)."""
    W = 256
    I = W - 2 * PAD
    xx = np.mgrid[0:I, 0:I][1].astype(np.float32)
    p = (xx % 32) / 32
    prof = np.clip(np.minimum(p * 5, (1 - p) * 5), 0, 1)
    alb = srgb("d8d8d4")[None, None, :] * (0.9 + 0.1 * prof[..., None])
    sh.put("corrugated", W, W, alb, 0.5, 0.2, prof, 0.8)


def planks(sh: Sheet) -> None:
    """Horizontal timber planks (open body sides, Namakkal style)."""
    W = 256
    I = W - 2 * PAD
    hgt, c, r = wood(I, I, 11)
    yy = np.mgrid[0:I, 0:I][0]
    gap = (yy % 40 < 3)
    c[gap] *= 0.35
    hgt = hgt - gap * 0.6
    sh.put("planks", W, W, c, r, 0.0, hgt, 0.5)


def mesh_guard(sh: Sheet) -> None:
    W = 256
    I = W - 2 * PAD
    yy, xx = np.mgrid[0:I, 0:I]
    wire = ((xx + yy) % 20 < 3) | ((xx - yy) % 20 < 3)
    alb = np.where(wire[..., None], srgb("8c8f94"), srgb("0a0a0a"))
    sh.put("mesh_guard", W, W, alb, 0.5, np.where(wire, 0.8, 0.0), wire.astype(np.float32), 0.6)


def indicator(sh: Sheet) -> None:
    W = 256
    I = W - 2 * PAD
    yy, xx = np.mgrid[0:I, 0:I]
    prism = ((xx // 10 + yy // 10) % 2).astype(np.float32)
    alb = srgb("ff8c0d")[None, None, :] * (0.8 + 0.2 * prism[..., None])
    sh.put("indicator", W, W, alb, 0.15, 0.0, prism * 0.5, 0.4)


def tarp(sh: Sheet) -> None:
    W = 256
    I = W - 2 * PAD
    n = noise(I, I, 30, 55)
    weave = noise(I, I, 2, 56, 1)
    alb = srgb("2f5e3a")[None, None, :] * (0.8 + 0.3 * n[..., None])
    sh.put("tarp", W, W, alb, 0.95, 0.0, weave * 0.4 + n * 0.6, 0.4)


# ---------------------------------------------------------- cabin sheet
def gauge(size: int, kind: str) -> tuple[np.ndarray, np.ndarray]:
    """Analogue gauge face (RGBA) and its height. kind: speedo, tacho, air,
    fuel_temp."""
    I = size - 2 * PAD
    im, d, ss = canvas(I, I, 3, (6, 6, 7, 255))
    c = I * ss / 2
    R = I * ss * 0.47
    d.ellipse([c - R, c - R, c + R, c + R], fill=(14, 14, 16, 255), outline=(170, 172, 176, 255), width=int(4 * ss))
    lat = HBFont(FONT_LATIN, 700)
    a0, a1 = math.radians(225), math.radians(-45)

    def ticks(n_major, n_minor, labels, r_out, col=(235, 235, 230, 255), red_from=None):
        tot = (n_major - 1) * n_minor
        for i in range(tot + 1):
            t = i / tot
            a = a0 + (a1 - a0) * t
            major = i % n_minor == 0
            r_in = r_out - (0.12 if major else 0.06) * R
            cc = (230, 40, 30, 255) if red_from is not None and t >= red_from else col
            d.line([(c + math.cos(a) * r_in, c - math.sin(a) * r_in), (c + math.cos(a) * r_out, c - math.sin(a) * r_out)],
                   fill=cc, width=int((3 if major else 1.5) * ss))
        for i, lab in enumerate(labels):
            t = i / (len(labels) - 1)
            a = a0 + (a1 - a0) * t
            m = lat.render(lab, int(R * 0.16))
            lim = Image.fromarray((m * 255).astype(np.uint8))
            x = c + math.cos(a) * r_out * 0.70 - lim.width / 2
            y = c - math.sin(a) * r_out * 0.70 - lim.height / 2
            im.paste(Image.new("RGBA", lim.size, (235, 235, 230, 255)), (int(x), int(y)), lim)

    def caption(txt, y, size=0.11):
        m = lat.render(txt, int(R * size))
        lim = Image.fromarray((m * 255).astype(np.uint8))
        im.paste(Image.new("RGBA", lim.size, (200, 200, 195, 255)), (int(c - lim.width / 2), int(y)), lim)

    if kind == "speedo":
        ticks(7, 4, ["0", "20", "40", "60", "80", "100", "120"], R * 0.92, red_from=0.67)
        caption("km/h", c + R * 0.30)
        caption("000000", c + R * 0.52, 0.10)
    elif kind == "tacho":
        ticks(7, 5, ["0", "5", "10", "15", "20", "25", "30"], R * 0.92, red_from=0.84)
        d.arc([c - R * 0.80, c - R * 0.80, c + R * 0.80, c + R * 0.80], start=-math.degrees(a0) + 0.40 * 270,
              end=-math.degrees(a0) + 0.62 * 270, fill=(40, 170, 70, 255), width=int(6 * ss))
        caption("x100 r/min", c + R * 0.30)
    elif kind == "air":
        ticks(6, 2, ["0", "2", "4", "6", "8", "10"], R * 0.92, red_from=None)
        d.arc([c - R * 0.82, c - R * 0.82, c + R * 0.82, c + R * 0.82], start=-225, end=-225 + 0.5 * 270,
              fill=(220, 40, 30, 255), width=int(6 * ss))
        caption("AIR  bar", c + R * 0.26)
        caption("1        2", c + R * 0.50, 0.10)
    else:   # fuel_temp: two half dials
        for side, (lo, hi, lab) in enumerate((("E", "F", "FUEL"), ("C", "H", "TEMP"))):
            cy = c - R * 0.38 + side * R * 0.76
            for i in range(9):
                t = i / 8
                a = math.radians(150 - 120 * t)
                d.line([(c + math.cos(a) * R * 0.55, cy - math.sin(a) * R * 0.55 + R * 0.18),
                        (c + math.cos(a) * R * 0.70, cy - math.sin(a) * R * 0.70 + R * 0.18)],
                       fill=(230, 40, 30, 255) if (side == 0 and t < 0.15) or (side == 1 and t > 0.85) else (235, 235, 230, 255),
                       width=int(2.5 * ss))
            for txt, x in ((lo, c - R * 0.62), (hi, c + R * 0.55), (lab, c - R * 0.12)):
                m = lat.render(txt, int(R * 0.12))
                lim = Image.fromarray((m * 255).astype(np.uint8))
                im.paste(Image.new("RGBA", lim.size, (235, 235, 230, 255)), (int(x), int(cy + R * 0.02)), lim)
    # Needle hub (needles are separate geometry so they can move later).
    d.ellipse([c - R * 0.07, c - R * 0.07, c + R * 0.07, c + R * 0.07], fill=(30, 30, 32, 255))
    rgba = down(im, I, I)
    yy, xx = np.mgrid[0:I, 0:I]
    rr = np.hypot(xx - I / 2, yy - I / 2) / (I / 2)
    return rgba, ((rr > 0.93) & (rr < 1.0)).astype(np.float32)


def panel(w: int, h: int, kind: str) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3, (24, 24, 26, 255))
    lat = HBFont(FONT_LATIN, 700)
    W_, H_ = iw * ss, ih * ss
    if kind == "switches":
        n = 8
        for i in range(n):
            x0 = W_ * (i + 0.12) / n
            x1 = W_ * (i + 0.88) / n
            d.rounded_rectangle([x0, H_ * 0.18, x1, H_ * 0.82], radius=int(6 * ss), fill=(12, 12, 13, 255),
                                outline=(70, 70, 74, 255), width=int(2 * ss))
            icon_col = [(255, 160, 30), (60, 200, 90), (80, 150, 255), (255, 160, 30), (230, 60, 50), (240, 240, 235),
                        (255, 160, 30), (240, 240, 235)][i] + (255,)
            cx, cy = (x0 + x1) / 2, H_ * 0.40
            d.ellipse([cx - 7 * ss, cy - 7 * ss, cx + 7 * ss, cy + 7 * ss], outline=icon_col, width=int(2 * ss))
            d.line([(cx - 10 * ss, H_ * 0.66), (cx + 10 * ss, H_ * 0.66)], fill=icon_col, width=int(2 * ss))
    elif kind == "music":
        d.rounded_rectangle([W_ * 0.02, H_ * 0.08, W_ * 0.98, H_ * 0.92], radius=int(8 * ss), fill=(10, 10, 12, 255))
        d.rectangle([W_ * 0.30, H_ * 0.22, W_ * 0.70, H_ * 0.62], fill=(20, 60, 90, 255))
        m = lat.render("FM 93.5  DHOL BEATS", int(H_ * 0.18 / ss) * ss)
        lim = Image.fromarray((m * 255).astype(np.uint8))
        im.paste(Image.new("RGBA", lim.size, (120, 220, 255, 255)), (int(W_ * 0.5 - lim.width / 2), int(H_ * 0.30)), lim)
        for cx in (W_ * 0.14, W_ * 0.86):
            d.ellipse([cx - H_ * 0.28, H_ * 0.22, cx + H_ * 0.28, H_ * 0.78], fill=(40, 40, 44, 255), outline=(150, 150, 155, 255),
                      width=int(2 * ss))
        for i in range(6):
            x = W_ * (0.32 + i * 0.065)
            d.rectangle([x, H_ * 0.70, x + W_ * 0.05, H_ * 0.84], fill=(50, 50, 55, 255))
        m = lat.render("TARANG", int(H_ * 0.10 / ss) * ss)
        lim = Image.fromarray((m * 255).astype(np.uint8))
        im.paste(Image.new("RGBA", lim.size, (200, 200, 200, 255)), (int(W_ * 0.5 - lim.width / 2), int(H_ * 0.10)), lim)
    elif kind == "digital":
        d.rounded_rectangle([0, 0, W_, H_], radius=int(10 * ss), fill=(6, 10, 14, 255))
        for k, cx in enumerate((W_ * 0.22, W_ * 0.78)):
            r = H_ * 0.40
            d.arc([cx - r, H_ * 0.5 - r, cx + r, H_ * 0.5 + r], start=135, end=405, fill=(40, 110, 160, 255), width=int(5 * ss))
            d.arc([cx - r, H_ * 0.5 - r, cx + r, H_ * 0.5 + r], start=135, end=135 + (150 if k == 0 else 100),
                  fill=(90, 210, 255, 255), width=int(5 * ss))
        for txt, x, y, s_ in (("0", W_ * 0.22, H_ * 0.40, 0.22), ("km/h", W_ * 0.22, H_ * 0.66, 0.09),
                              ("N", W_ * 0.5, H_ * 0.30, 0.26), ("8.2 bar", W_ * 0.5, H_ * 0.66, 0.09),
                              ("0.6", W_ * 0.78, H_ * 0.40, 0.18), ("x1000 rpm", W_ * 0.78, H_ * 0.66, 0.08)):
            m = lat.render(txt, int(H_ * s_ / ss) * ss)
            lim = Image.fromarray((m * 255).astype(np.uint8))
            im.paste(Image.new("RGBA", lim.size, (200, 240, 255, 255)), (int(x - lim.width / 2), int(y - lim.height / 2)), lim)
    return down(im, iw, ih)


def build_cabin() -> Sheet:
    sh = Sheet("truck_cabin")
    for kind in ("speedo", "tacho"):
        rgba, ring = gauge(512, kind)
        sh.put(f"gauge_{kind}", 512, 512, rgba[..., :3], 0.25, 0.0, ring, 0.5)
    for kind in ("air", "fuel_temp"):
        rgba, ring = gauge(384, kind)
        sh.put(f"gauge_{kind}", 384, 384, rgba[..., :3], 0.25, 0.0, ring, 0.5)
    sh.put("digital_cluster", 768, 256, panel(768, 256, "digital")[..., :3], 0.08, 0.0)
    sh.put("switch_panel", 512, 128, panel(512, 128, "switches")[..., :3], 0.5, 0.0)
    sh.put("music_system", 512, 128, panel(512, 128, "music")[..., :3], 0.4, 0.0)
    I = 256 - 2 * PAD
    mats = [
        ("dash_grain", "1c1c1e", 0.75, 0.0, 3, 0.25), ("dash_beige", "8a7c66", 0.75, 0.0, 3, 0.25),
        ("vinyl_maroon", "5a1d1a", 0.55, 0.0, 2, 0.3), ("liner_perf", "a39580", 0.85, 0.0, 0, 0.0),
        ("rubber_mat", "121212", 0.9, 0.0, 0, 0.0), ("steering_grip", "141414", 0.65, 0.0, 2, 0.4),
        ("chrome", "dcdee0", 0.12, 1.0, 0, 0.0), ("steel", "8c8f94", 0.45, 0.8, 1, 0.05),
        ("plastic_grey", "3d3d40", 0.7, 0.0, 2, 0.2), ("wood_trim", "6b4022", 0.35, 0.0, 0, 0.0),
        ("glass_black", "040506", 0.05, 0.0, 0, 0.0), ("lamp_amber", "ff8c0d", 0.2, 0.0, 0, 0.0),
        ("lamp_red", "c70d0a", 0.2, 0.0, 0, 0.0), ("lamp_clear", "eaeff7", 0.08, 0.0, 0, 0.0),
        ("fringe_red", "bf1a1f", 0.9, 0.0, 1, 0.3), ("fringe_gold", "e6a61f", 0.6, 0.4, 1, 0.3),
        ("brass", "b58a3a", 0.3, 1.0, 0, 0.0), ("needle_red", "e0301e", 0.4, 0.0, 0, 0.0),
    ]
    yy, xx = np.mgrid[0:I, 0:I]
    for i, (name, hexc, rough, metal, grain_cell, nstr) in enumerate(mats):
        n = noise(I, I, 40, 500 + i)
        c = srgb(hexc)[None, None, :] * (0.94 + 0.12 * n[..., None])
        hgt = noise(I, I, grain_cell, 600 + i, 1) if grain_cell else n * 0.1
        if name == "liner_perf":
            hgt = ((xx % 10 < 3) & (yy % 10 < 3)).astype(np.float32)
            c = c * (1 - 0.35 * hgt[..., None])
            nstr = 0.3
        if name == "wood_trim":
            hgt, c, _r = wood(I, I, 44)
            c = c * 0.8
            nstr = 0.1
        sh.put(name, 256, 256, c, rough + (n - 0.5) * 0.08, metal, hgt, nstr)
    # Fabrics: plain seat cloth, a check seat cover and a floral one (the
    # player's seat covers / curtains), curtain fabric.
    for name, fn in (("fabric_seat", _fabric_plain), ("seatcover_check", _fabric_check),
                     ("seatcover_floral", _fabric_floral), ("curtain", _fabric_curtain)):
        c, hgt = fn(I)
        sh.put(name, 256, 256, c, 0.95, 0.0, hgt, 0.35)
    return sh


def _weave(I: int) -> np.ndarray:
    yy, xx = np.mgrid[0:I, 0:I]
    return (0.5 + 0.25 * np.sin(xx * 1.6) * np.sign(np.sin(yy * 0.8)) + 0.25 * np.sin(yy * 1.6)).astype(np.float32)


def _fabric_plain(I):
    w = _weave(I)
    return srgb("2c2a28")[None, None, :] * (0.85 + 0.25 * w[..., None]), w


def _fabric_check(I):
    yy, xx = np.mgrid[0:I, 0:I]
    a = ((xx // 30) % 2).astype(np.float32)
    b = ((yy // 30) % 2).astype(np.float32)
    base = srgb("7a1d22")
    c = base[None, None, :] * (0.6 + 0.4 * ((a + b) / 2)[..., None])
    c[(xx % 30 < 3) | (yy % 30 < 3)] = srgb("d9b23a")
    w = _weave(I)
    return c * (0.9 + 0.2 * w[..., None]), w


def _fabric_floral(I):
    im, d, ss = canvas(I, I, 3, (24, 60, 110, 255))
    for cx in range(0, I * ss + 1, 64 * ss):
        for cy in range(0, I * ss + 1, 64 * ss):
            for off in ((0, 0), (32 * ss, 32 * ss)):
                x, y = cx + off[0], cy + off[1]
                for k in range(6):
                    a = k * math.pi / 3
                    px, py = x + math.cos(a) * 10 * ss, y + math.sin(a) * 10 * ss
                    d.ellipse([px - 7 * ss, py - 7 * ss, px + 7 * ss, py + 7 * ss], fill=(230, 120, 40, 255))
                d.ellipse([x - 6 * ss, y - 6 * ss, x + 6 * ss, y + 6 * ss], fill=(250, 220, 80, 255))
    c = down(im, I, I)[..., :3]
    w = _weave(I)
    return c * (0.9 + 0.2 * w[..., None]), w


def _fabric_curtain(I):
    xx = np.mgrid[0:I, 0:I][1]
    fold = 0.5 + 0.5 * np.sin(xx / I * math.pi * 8)
    c = srgb("8c1f3a")[None, None, :] * (0.65 + 0.45 * fold[..., None])
    return c, fold.astype(np.float32)


# ---------------------------------------------------------- decal sheet
def load_trucks() -> list[dict]:
    return json.loads(TRUCKS_JSON.read_text())["trucks"]


OEM_NAMES = {"VEH_OEM_SAHYADRI": "SAHYADRI", "VEH_OEM_KAVERI": "KAVERI", "VEH_OEM_NARMADA": "NARMADA",
             "VEH_OEM_VAJRA": "VAJRA", "VEH_OEM_GANGA": "GANGA"}


def model_badge(t: dict) -> str:
    """'LP 1613', 'SIGNA 3523' ... from the catalog id (fictional models)."""
    parts = t["id"].split("_")
    return " ".join(p.upper() for p in parts)


def plate_number(i: int, t: dict) -> str:
    # MH-25 is the Dharashiv RTO, where the campaign starts. Series letters
    # and numbers are arbitrary.
    series = ["AB", "AC", "AD", "AE", "AF", "AG", "AH", "AJ", "AK", "AL", "AM", "AN"][i % 12]
    num = "".join(ch for ch in t["id"] if ch.isdigit())[-4:].rjust(4, "0")
    if num == "0000":
        num = f"{1001 + i * 37}"
    return f"MH 25 {series} {num}"


def decal_region(sh: Sheet, name: str, rgba: np.ndarray, w: int, h: int, rough: float = 0.4, metal: float = 0.0):
    iw, ih = w - 2 * PAD, h - 2 * PAD
    if rgba.shape[:2] != (ih, iw):
        rgba = np.asarray(Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8), "RGBA").resize((iw, ih), Image.LANCZOS),
                          np.float32) / 255
    sh.put(name, w, h, rgba[..., :3], rough, metal, alpha=rgba[..., 3])


def blank(w: int, h: int) -> np.ndarray:
    return np.zeros((h - 2 * PAD, w - 2 * PAD, 4), np.float32)


def strip(w: int, h: int, pattern) -> np.ndarray:
    out = blank(w, h)
    pattern(out)
    return out


def build_decals(trucks: list[dict]) -> Sheet:
    sh = Sheet("truck_decals", alpha=True)
    lat = HBFont(FONT_LATIN, 850)
    lat_c = HBFont(FONT_LATIN, 800, wdth=75)
    dev = HBFont(FONT_DEVANAGARI, 800)
    jobs: list = [
        ("rear_horn_ok_please", 1024, 512, lambda w, h: rear_horn_ok(lat, w, h), 0.4, 0.0),
        ("peacock_panel", 512, 512, lambda w, h: peacock(w), 0.4, 0.0),
        ("headboard_northern", 1024, 192, lambda w, h: headboard(w, h, "northern"), 0.4, 0.0),
        ("headboard_southern", 1024, 192, lambda w, h: headboard(w, h, "southern"), 0.4, 0.0),
        ("banner_aai", 768, 192, lambda w, h: banner(dev, "आईचा आशीर्वाद", w, h, "f2c230", "8c1414"), 0.4, 0.0),
        ("banner_phir_milenge", 768, 192, lambda w, h: banner(dev, "फिर मिलेंगे", w, h, "ffffff", "1f4a8c"), 0.4, 0.0),
        ("use_dipper", 1024, 128, lambda w, h: slogan(lat, "USE DIPPER AT NIGHT", w, h, "f2f2f0", "c80d0a"), 0.4, 0.0),
        ("sound_horn", 768, 128, lambda w, h: slogan(lat, "SOUND HORN", w, h, "1f1f1f", "f2c230"), 0.4, 0.0),
        ("nazar_eyes", 512, 256, lambda w, h: nazar_eyes(w, h), 0.4, 0.0),
        ("national_permit", 512, 96, lambda w, h: slogan(lat, "NATIONAL PERMIT", w, h, "f2f2f0", None), 0.4, 0.0),
        ("stripe_pin", 256, 64, lambda w, h: border(w, h, "pin"), 0.4, 0.0),
        ("tape_rear", 256, 64, lambda w, h: tape(w, h, "c80d0a", "f2f2f0"), 0.2, 0.0),
        ("tape_side", 256, 64, lambda w, h: tape(w, h, "f2c230", "f2c230"), 0.2, 0.0),
        ("tape_front", 256, 64, lambda w, h: tape(w, h, "f2f2f0", "f2f2f0"), 0.2, 0.0),
        ("mudflap_art", 192, 288, lambda w, h: mudflap(w, h, lat), 0.7, 0.0),
        ("mudflap_plain", 192, 288, lambda w, h: mudflap(w, h, None), 0.7, 0.0),
    ]
    for fam in ("northern", "rajasthani", "maharashtrian", "southern"):
        jobs.append((f"medallion_{fam}", 384, 384, lambda w, h, f=fam: medallion(w, f), 0.4, 0.0))
    for kind in ("lotus", "mirror", "paithani", "kolam"):
        jobs.append((f"border_{kind}", 256, 128, lambda w, h, k=kind: border(w, h, k), 0.4, 0.0))
    for name in OEM_NAMES.values():
        jobs.append((f"oem_{name.lower()}", 384, 96, lambda w, h, n=name: badge(lat, n, w, h), 0.15, 1.0))
    for i, t in enumerate(trucks):
        jobs.append((f"model_{t['id']}", 320, 64, lambda w, h, t=t: badge(lat_c, model_badge(t), w, h, chrome=False), 0.3, 0.0))
        jobs.append((f"plate_{t['id']}", 320, 96, lambda w, h, i=i, t=t: plate(lat_c, plate_number(i, t), w, h), 0.35, 0.0))
    sh.plan([(n, w, h) for n, w, h, *_ in jobs])
    for name, w, h, fn, rough, metal in jobs:
        decal_region(sh, name, fn(w, h), w, h, rough, metal)
    return sh


def slogan(font: HBFont, text: str, w: int, h: int, fill: str, outline: str | None) -> np.ndarray:
    out = blank(w, h)
    t = text_rgba(font, text, int((h - 2 * PAD) * 0.78), fill, outline, 4 if outline else 0, "101010", 3)
    paste(out, t, out.shape[1] / 2, out.shape[0] / 2, out.shape[1] * 0.98, out.shape[0] * 0.98)
    return out


def banner(font: HBFont, text: str, w: int, h: int, fill: str, ground: str) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    g = tuple(int(v * 255) for v in srgb(ground)) + (255,)
    d.rounded_rectangle([4 * ss, 8 * ss, iw * ss - 4 * ss, ih * ss - 8 * ss], radius=int(ih * ss * 0.3), fill=g,
                        outline=(242, 194, 48, 255), width=int(6 * ss))
    out = down(im, iw, ih)
    t = text_rgba(font, text, int(ih * 0.72), fill, "101010", 3, None, 0)
    paste(out, t, iw / 2, ih / 2 - 2, iw * 0.86, ih * 0.92)
    return out


def rear_horn_ok(font: HBFont, w: int, h: int) -> np.ndarray:
    """Tailgate centre panel: HORN [lotus OK] PLEASE, framed. Written fresh in
    the classic sign-painter layout (no copied artwork)."""
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    W_, H_ = iw * ss, ih * ss
    d.rounded_rectangle([0, 0, W_, H_], radius=int(30 * ss), fill=(250, 214, 60, 255), outline=(170, 20, 20, 255), width=int(10 * ss))
    d.rounded_rectangle([20 * ss, 20 * ss, W_ - 20 * ss, H_ - 20 * ss], radius=int(22 * ss), outline=(30, 80, 160, 255), width=int(5 * ss))
    lotus(d, W_ / 2, H_ * 0.52, H_ * 0.26)
    out = down(im, iw, ih)
    for word, cx, col in (("HORN", iw * 0.23, "c80d0a"), ("PLEASE", iw * 0.78, "c80d0a")):
        t = text_rgba(font, word, int(ih * 0.30), col, "ffffff", 4, "101010", 4)
        paste(out, t, cx, ih * 0.50, iw * 0.38, ih * 0.5)
    ok = text_rgba(font, "OK", int(ih * 0.20), "1f4a8c", "ffffff", 3)
    paste(out, ok, iw * 0.5, ih * 0.80, iw * 0.2, ih * 0.22)
    return out


def lotus(d: ImageDraw.ImageDraw, cx: float, cy: float, r: float, petals: int = 9) -> None:
    for layer, (rr, col) in enumerate(((1.0, (220, 70, 120, 255)), (0.72, (245, 130, 170, 255)))):
        for k in range(petals):
            a = math.pi + (k + 0.5) * math.pi / petals
            tipx, tipy = cx + math.cos(a) * r * rr, cy + math.sin(a) * r * rr
            sx, sy = math.cos(a + math.pi / 2) * r * 0.16, math.sin(a + math.pi / 2) * r * 0.16
            mx, my = cx + math.cos(a) * r * rr * 0.5, cy + math.sin(a) * r * rr * 0.5
            d.polygon([(cx, cy), (mx + sx, my + sy), (tipx, tipy), (mx - sx, my - sy)], fill=col, outline=(120, 20, 50, 255))
    d.ellipse([cx - r * 0.18, cy - r * 0.14, cx + r * 0.18, cy + r * 0.06], fill=(250, 200, 40, 255))
    d.rectangle([cx - r * 0.9, cy, cx + r * 0.9, cy + r * 0.08], fill=(40, 140, 70, 255))


def peacock(w: int) -> np.ndarray:
    I = w - 2 * PAD
    im, d, ss = canvas(I, I, 3)
    W_ = I * ss
    cx, cy = W_ * 0.42, W_ * 0.62
    # Tail fan: feathers with eyes.
    for k in range(15):
        a = math.radians(200 + k * 10)
        L = W_ * 0.46
        ex, ey = cx + math.cos(a) * L, cy + math.sin(a) * L
        d.line([(cx, cy), (ex, ey)], fill=(30, 110, 60, 255), width=int(5 * ss))
        r = W_ * 0.045
        d.ellipse([ex - r * 1.4, ey - r * 1.4, ex + r * 1.4, ey + r * 1.4], fill=(30, 140, 80, 255))
        d.ellipse([ex - r, ey - r, ex + r, ey + r], fill=(240, 190, 40, 255))
        d.ellipse([ex - r * 0.6, ey - r * 0.6, ex + r * 0.6, ey + r * 0.6], fill=(20, 60, 160, 255))
        d.ellipse([ex - r * 0.3, ey - r * 0.3, ex + r * 0.3, ey + r * 0.3], fill=(10, 20, 60, 255))
    # Body and neck.
    d.ellipse([cx - W_ * 0.10, cy - W_ * 0.08, cx + W_ * 0.14, cy + W_ * 0.10], fill=(20, 70, 170, 255))
    d.line([(cx + W_ * 0.08, cy - W_ * 0.02), (cx + W_ * 0.20, cy - W_ * 0.22), (cx + W_ * 0.24, cy - W_ * 0.30)],
           fill=(20, 80, 190, 255), width=int(W_ * 0.05))
    hx, hy = cx + W_ * 0.25, cy - W_ * 0.32
    d.ellipse([hx - W_ * 0.04, hy - W_ * 0.035, hx + W_ * 0.04, hy + W_ * 0.035], fill=(20, 80, 190, 255))
    d.polygon([(hx + W_ * 0.035, hy), (hx + W_ * 0.08, hy + W_ * 0.01), (hx + W_ * 0.035, hy + W_ * 0.02)], fill=(230, 180, 60, 255))
    d.ellipse([hx, hy - W_ * 0.012, hx + W_ * 0.016, hy + W_ * 0.004], fill=(255, 255, 255, 255))
    for k in range(3):
        bx = hx - W_ * 0.01 + k * W_ * 0.015
        d.line([(bx, hy - W_ * 0.03), (bx - W_ * 0.01, hy - W_ * 0.08)], fill=(20, 80, 190, 255), width=int(2 * ss))
        d.ellipse([bx - W_ * 0.018, hy - W_ * 0.095, bx, hy - W_ * 0.077], fill=(240, 190, 40, 255))
    # Legs and a branch.
    d.line([(cx + W_ * 0.01, cy + W_ * 0.09), (cx - W_ * 0.01, cy + W_ * 0.2)], fill=(200, 150, 60, 255), width=int(4 * ss))
    d.line([(cx + W_ * 0.06, cy + W_ * 0.09), (cx + W_ * 0.07, cy + W_ * 0.2)], fill=(200, 150, 60, 255), width=int(4 * ss))
    d.line([(W_ * 0.05, cy + W_ * 0.21), (W_ * 0.95, cy + W_ * 0.19)], fill=(110, 70, 30, 255), width=int(8 * ss))
    return down(im, I, I)


def medallion(w: int, family: str) -> np.ndarray:
    """Round panel for side/headboard art, one per regional family (original
    designs after documented traditions; §2.3)."""
    I = w - 2 * PAD
    im, d, ss = canvas(I, I, 3)
    W_ = I * ss
    c = W_ / 2
    pal = {"northern": [(200, 30, 40), (250, 200, 40), (30, 120, 60), (30, 70, 170)],
           "rajasthani": [(230, 110, 20), (180, 20, 90), (250, 220, 60), (20, 120, 140)],
           "maharashtrian": [(120, 20, 80), (250, 180, 30), (30, 120, 80), (230, 90, 30)],
           "southern": [(250, 200, 30), (20, 60, 160), (200, 30, 40), (255, 255, 255)]}[family]
    col = [p + (255,) for p in pal]
    d.ellipse([W_ * 0.02, W_ * 0.02, W_ * 0.98, W_ * 0.98], fill=col[0], outline=col[1], width=int(10 * ss))
    if family == "northern":
        for k in range(12):
            a = k * math.pi / 6
            px, py = c + math.cos(a) * W_ * 0.3, c + math.sin(a) * W_ * 0.3
            d.ellipse([px - W_ * 0.08, py - W_ * 0.08, px + W_ * 0.08, py + W_ * 0.08], fill=col[1], outline=col[3], width=int(3 * ss))
            d.ellipse([px - W_ * 0.03, py - W_ * 0.03, px + W_ * 0.03, py + W_ * 0.03], fill=col[2])
        star = [(c + math.cos(k * math.pi / 5 - math.pi / 2) * W_ * (0.18 if k % 2 == 0 else 0.08),
                 c + math.sin(k * math.pi / 5 - math.pi / 2) * W_ * (0.18 if k % 2 == 0 else 0.08)) for k in range(10)]
        d.polygon(star, fill=col[1], outline=col[3])
    elif family == "rajasthani":
        for ring, n in ((0.40, 24), (0.30, 16), (0.20, 10)):
            for k in range(n):
                a = k * 2 * math.pi / n
                px, py = c + math.cos(a) * W_ * ring, c + math.sin(a) * W_ * ring
                r = W_ * 0.025
                d.ellipse([px - r, py - r, px + r, py + r], fill=(225, 230, 235, 255), outline=col[2], width=int(3 * ss))   # mirror work
        for k in range(8):
            a = k * math.pi / 4
            d.polygon([(c, c), (c + math.cos(a - 0.2) * W_ * 0.15, c + math.sin(a - 0.2) * W_ * 0.15),
                       (c + math.cos(a) * W_ * 0.24, c + math.sin(a) * W_ * 0.24),
                       (c + math.cos(a + 0.2) * W_ * 0.15, c + math.sin(a + 0.2) * W_ * 0.15)], fill=col[1])
    elif family == "maharashtrian":
        lotus(d, c, c + W_ * 0.06, W_ * 0.30, petals=11)
        for k in range(16):
            a = k * math.pi / 8
            px, py = c + math.cos(a) * W_ * 0.42, c + math.sin(a) * W_ * 0.42
            d.polygon([(px, py - W_ * 0.03), (px + W_ * 0.03, py), (px, py + W_ * 0.03), (px - W_ * 0.03, py)], fill=col[1])
    else:   # southern: kolam dot grid joined by loops
        n = 5
        sp = W_ * 0.12
        for i in range(n):
            for j in range(n):
                x, y = c + (i - 2) * sp, c + (j - 2) * sp
                if abs(i - 2) + abs(j - 2) > 3:
                    continue
                d.ellipse([x - sp * 0.42, y - sp * 0.42, x + sp * 0.42, y + sp * 0.42], outline=col[3], width=int(4 * ss))
                d.ellipse([x - 5 * ss, y - 5 * ss, x + 5 * ss, y + 5 * ss], fill=col[3])
    return down(im, I, I)


def headboard(w: int, h: int, family: str) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    W_, H_ = iw * ss, ih * ss
    if family == "northern":
        d.rectangle([0, 0, W_, H_], fill=(30, 70, 170, 255))
        for k in range(9):
            x = W_ * (k + 0.5) / 9
            d.polygon([(x, H_ * 0.08), (x + W_ * 0.04, H_ * 0.5), (x, H_ * 0.92), (x - W_ * 0.04, H_ * 0.5)], fill=(250, 200, 40, 255))
            d.ellipse([x - H_ * 0.12, H_ * 0.38, x + H_ * 0.12, H_ * 0.62], fill=(200, 30, 40, 255))
        d.rectangle([0, 0, W_, H_ * 0.06], fill=(200, 30, 40, 255))
        d.rectangle([0, H_ * 0.94, W_, H_], fill=(200, 30, 40, 255))
    else:
        bands = [(250, 200, 30), (20, 60, 160), (255, 255, 255), (200, 30, 40), (20, 60, 160), (250, 200, 30)]
        for i, b in enumerate(bands):
            d.rectangle([0, H_ * i / len(bands), W_, H_ * (i + 1) / len(bands)], fill=b + (255,))
        for k in range(12):
            x = W_ * (k + 0.5) / 12
            d.polygon([(x - W_ * 0.03, H_ * 0.5), (x, H_ * 0.2), (x + W_ * 0.03, H_ * 0.5), (x, H_ * 0.8)], fill=(200, 30, 40, 255),
                      outline=(255, 255, 255, 255))
    return down(im, iw, ih)


def nazar_eyes(w: int, h: int) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    W_, H_ = iw * ss, ih * ss
    for cx in (W_ * 0.27, W_ * 0.73):
        d.ellipse([cx - W_ * 0.2, H_ * 0.25, cx + W_ * 0.2, H_ * 0.75], fill=(255, 255, 255, 255), outline=(20, 20, 20, 255), width=int(6 * ss))
        d.ellipse([cx - H_ * 0.2, H_ * 0.3, cx + H_ * 0.2, H_ * 0.7], fill=(30, 90, 190, 255))
        d.ellipse([cx - H_ * 0.09, H_ * 0.41, cx + H_ * 0.09, H_ * 0.59], fill=(10, 10, 10, 255))
        d.arc([cx - W_ * 0.22, H_ * 0.05, cx + W_ * 0.22, H_ * 0.45], 200, 340, fill=(20, 20, 20, 255), width=int(10 * ss))
    return down(im, iw, ih)


def border(w: int, h: int, kind: str) -> np.ndarray:
    """One horizontal period of a tileable border (left edge == right edge)."""
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    W_, H_ = iw * ss, ih * ss
    if kind == "lotus":
        d.rectangle([0, H_ * 0.08, W_, H_ * 0.92], fill=(30, 110, 60, 255))
        lotus(d, W_ / 2, H_ * 0.62, H_ * 0.46, petals=7)
        for x in (0, W_):
            d.ellipse([x - H_ * 0.10, H_ * 0.4, x + H_ * 0.10, H_ * 0.6], fill=(250, 200, 40, 255))
        d.rectangle([0, 0, W_, H_ * 0.08], fill=(250, 200, 40, 255))
        d.rectangle([0, H_ * 0.92, W_, H_], fill=(250, 200, 40, 255))
    elif kind == "mirror":
        d.rectangle([0, 0, W_, H_], fill=(180, 20, 90, 255))
        for k in range(4):
            x = W_ * (k + 0.5) / 4
            r = H_ * 0.18
            d.ellipse([x - r, H_ / 2 - r, x + r, H_ / 2 + r], fill=(225, 230, 235, 255), outline=(250, 220, 60, 255), width=int(4 * ss))
        d.line([(0, H_ * 0.12), (W_, H_ * 0.12)], fill=(250, 220, 60, 255), width=int(5 * ss))
        d.line([(0, H_ * 0.88), (W_, H_ * 0.88)], fill=(250, 220, 60, 255), width=int(5 * ss))
    elif kind == "paithani":
        d.rectangle([0, 0, W_, H_], fill=(120, 20, 80, 255))
        d.rectangle([0, H_ * 0.15, W_, H_ * 0.85], fill=(250, 180, 30, 255))
        for k in range(2):
            x = W_ * (k + 0.5) / 2
            d.polygon([(x, H_ * 0.2), (x + W_ * 0.18, H_ * 0.5), (x, H_ * 0.8), (x - W_ * 0.18, H_ * 0.5)], fill=(30, 120, 80, 255))
            d.ellipse([x - H_ * 0.1, H_ * 0.4, x + H_ * 0.1, H_ * 0.6], fill=(120, 20, 80, 255))
    elif kind == "kolam":
        d.rectangle([0, 0, W_, H_], fill=(20, 60, 160, 255))
        for k in range(3):
            x = W_ * (k + 0.5) / 3
            r = H_ * 0.3
            d.ellipse([x - r, H_ / 2 - r, x + r, H_ / 2 + r], outline=(255, 255, 255, 255), width=int(4 * ss))
            d.ellipse([x - 6 * ss, H_ / 2 - 6 * ss, x + 6 * ss, H_ / 2 + 6 * ss], fill=(250, 200, 30, 255))
        d.line([(0, H_ / 2), (W_, H_ / 2)], fill=(255, 255, 255, 255), width=int(3 * ss))
    elif kind == "pin":
        d.rectangle([0, H_ * 0.15, W_, H_ * 0.35], fill=(240, 240, 235, 255))
        d.rectangle([0, H_ * 0.62, W_, H_ * 0.72], fill=(240, 240, 235, 255))
    return down(im, iw, ih)


def tape(w: int, h: int, c1: str, c2: str) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    out = np.zeros((ih, iw, 4), np.float32)
    xx = np.mgrid[0:ih, 0:iw][1]
    a = (xx // (iw // 4)) % 2 == 0
    out[..., :3] = np.where(a[..., None], srgb(c1), srgb(c2))
    out[..., 3] = 1.0
    # Retro-reflective micro-prisms (brightness ripple).
    out[..., :3] *= (0.92 + 0.08 * ((xx // 3) % 2))[..., None]
    return out


def mudflap(w: int, h: int, font: HBFont | None) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    W_, H_ = iw * ss, ih * ss
    d.rectangle([0, 0, W_, H_], fill=(14, 14, 14, 255))
    if font is not None:
        for k in range(5):
            y = H_ * (0.62 + k * 0.07)
            d.rectangle([W_ * 0.08, y, W_ * 0.92, y + H_ * 0.03], fill=(200, 30, 40, 255) if k % 2 == 0 else (250, 200, 40, 255))
        d.ellipse([W_ * 0.3, H_ * 0.08, W_ * 0.7, H_ * 0.08 + W_ * 0.4], fill=(200, 20, 20, 255), outline=(250, 200, 40, 255),
                  width=int(5 * ss))
    else:
        d.ellipse([W_ * 0.35, H_ * 0.1, W_ * 0.65, H_ * 0.1 + W_ * 0.3], fill=(200, 20, 20, 255))
    out = down(im, iw, ih)
    if font is not None:
        t = text_rgba(font, "HORN OK", int(ih * 0.09), "f2f2f0")
        paste(out, t, iw / 2, ih * 0.50, iw * 0.9)
    return out


def badge(font: HBFont, text: str, w: int, h: int, chrome: bool = True) -> np.ndarray:
    iw, ih = w - 2 * PAD, h - 2 * PAD
    t = text_rgba(font, text, int(ih * 0.82), "e6e8ea" if chrome else "f2f2f0", "202224" if chrome else None, 3 if chrome else 0,
                  tracking=0.06)
    if chrome:
        # Vertical chrome gradient in the fill.
        g = np.linspace(1.15, 0.7, t.shape[0])[:, None, None]
        t[..., :3] = np.clip(t[..., :3] * g, 0, 1)
    out = np.zeros((ih, iw, 4), np.float32)
    paste(out, t, iw / 2, ih / 2, iw * 0.98, ih * 0.98)
    return out


def plate(font: HBFont, text: str, w: int, h: int) -> np.ndarray:
    """Transport-vehicle HSRP plate: yellow ground, black letters, the blue
    IND strip with a chakra-free hologram disc (no national emblem)."""
    iw, ih = w - 2 * PAD, h - 2 * PAD
    im, d, ss = canvas(iw, ih, 3)
    W_, H_ = iw * ss, ih * ss
    d.rounded_rectangle([0, 0, W_, H_], radius=int(10 * ss), fill=(245, 204, 26, 255), outline=(20, 20, 20, 255), width=int(5 * ss))
    d.rectangle([8 * ss, 8 * ss, W_ * 0.1, H_ - 8 * ss], fill=(30, 70, 170, 255))
    d.ellipse([W_ * 0.025, H_ * 0.12, W_ * 0.075, H_ * 0.12 + W_ * 0.05], fill=(170, 175, 185, 255))
    out = down(im, iw, ih)
    ind = text_rgba(font, "IND", int(ih * 0.22), "ffffff")
    paste(out, ind, iw * 0.055, ih * 0.72, iw * 0.08)
    t = text_rgba(font, text, int(ih * 0.74), "141414", tracking=0.02)
    paste(out, t, iw * 0.55, ih * 0.5, iw * 0.86, ih * 0.86)
    return out


# ------------------------------------------------------------------ main
def main() -> int:
    trucks = load_trucks()
    layout: dict = {"size": S, "pad": PAD, "sheets": {}}
    for sheet, maps in ((build_exterior(), ("albedo", "orm", "normal")),
                        (build_cabin(), ("albedo", "orm", "normal")),
                        (build_decals(trucks), ("albedo", "orm"))):
        sheet.save(maps)
        layout["sheets"][sheet.name] = sheet.regions
        print(f"{sheet.name}: {len(sheet.regions)} regions")
    layout["plates"] = {t["id"]: plate_number(i, t) for i, t in enumerate(trucks)}
    layout["oem"] = {t["id"]: OEM_NAMES.get(t.get("oem_key", ""), "SAHYADRI").lower() for t in trucks}
    (OUT / "truck_art_layout.json").write_text(json.dumps(layout, indent=1, sort_keys=True) + "\n")
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
