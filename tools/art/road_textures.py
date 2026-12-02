#!/usr/bin/env python3
"""Tiling road-surface textures for the open world (Stage 8 E3, item-e-audit V3).

Writes game/Assets/World/Surfaces/:
  T_asphalt_{albedo,normal}.png        worn Indian highway asphalt: dark binder,
                                        light and dark aggregate, faint patches
  T_concrete_{albedo,normal}.png       brushed concrete for fuel-station aprons
                                        and yard pads, with expansion joints

Each texture covers 4 m x 4 m (one road UV unit, TileBuilder._ribbon) and tiles
seamlessly: all noise is filtered in the frequency domain, which is periodic.
AO is baked into the albedo so the material keeps its own roughness authority
(the owner's E1 playtest: "too bright and glossy, like wet ice"; asphalt
albedo is now ~5 % linear, near real asphalt).

Everything is procedural; the same seed always gives the same pixels.

    .venv/bin/python tools/art/road_textures.py        # needs numpy, pillow
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "Assets" / "World" / "Surfaces"
S = 512               # pixels per 4 m tile (~8 mm per pixel)


def _band(rng: np.random.Generator, lo: float, hi: float) -> np.ndarray:
    """Periodic noise with wavelengths between S/hi and S/lo pixels, scaled to
    unit standard deviation."""
    f = np.fft.fftfreq(S) * S
    fx, fy = np.meshgrid(f, f)
    r = np.hypot(fx, fy)
    mask = ((r >= lo) & (r <= hi)).astype(np.float64)
    spec = np.fft.fft2(rng.standard_normal((S, S))) * mask
    out = np.real(np.fft.ifft2(spec))
    sd = out.std()
    return out / sd if sd > 0 else out


def _specks(rng: np.random.Generator, density: float) -> np.ndarray:
    """Sparse aggregate stones: 0..1, each stone a few pixels wide (periodic)."""
    seeds = (rng.random((S, S)) < density).astype(np.float64)
    f = np.fft.fftfreq(S)
    fx, fy = np.meshgrid(f, f)
    blur = np.exp(-(fx ** 2 + fy ** 2) * (2 * np.pi ** 2) * 1.2 ** 2)
    out = np.real(np.fft.ifft2(np.fft.fft2(seeds) * blur))
    return np.clip(out / max(out.max(), 1e-9) * 1.6, 0.0, 1.0)


def _normal(height: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    n = np.stack([-dx, dy, np.ones_like(height)], axis=-1)      # OpenGL (+Y up), Godot's convention
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def _srgb8(v: np.ndarray) -> np.ndarray:
    return (np.clip(v, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)


def _save(stem: str, albedo: np.ndarray, height: np.ndarray, strength: float) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray(_srgb8(albedo), "RGB").save(OUT / f"{stem}_albedo.png", optimize=True)
    Image.fromarray(_srgb8(_normal(height, strength)), "RGB").save(OUT / f"{stem}_normal.png", optimize=True)


def asphalt() -> None:
    rng = np.random.default_rng(20261202)
    patches = _band(rng, 1, 3)        # metre-scale repair / wear patches
    mottling = _band(rng, 6, 24)      # binder tone
    grain = _band(rng, 60, 200)       # fine texture
    light = _specks(rng, 0.010)       # grey stone chips showing through
    dark = _specks(rng, 0.006)
    # sRGB tone: ~0.24 (linear ~0.05), a hint of warm grey.
    tone = 0.235 + 0.018 * patches + 0.012 * mottling + 0.010 * grain + 0.20 * light - 0.08 * dark
    albedo = np.stack([tone * 1.0, tone * 0.985, tone * 0.965], axis=-1)
    # Asphalt stays near-glossless in roughness; the material's own base
    # roughness (~0.92) governs, with set_wetness modulating it in wet weather.
    height = 0.6 * light - 0.5 * dark + 0.15 * grain
    ao = np.clip(1.0 - 0.18 * dark - 0.04 * np.maximum(-grain, 0.0), 0.0, 1.0)
    albedo = albedo * (ao ** 0.35)[..., None]   # bake AO into albedo so the
    # material keeps its own roughness/metallic authority for wet weather
    _save("T_asphalt", albedo, height, 1.6)


def concrete() -> None:
    rng = np.random.default_rng(20261203)
    stain = _band(rng, 1, 4)
    mottling = _band(rng, 8, 30)
    grain = _band(rng, 80, 220)
    pores = _specks(rng, 0.004)
    tone = 0.56 + 0.025 * stain + 0.015 * mottling + 0.012 * grain - 0.12 * pores
    # Brushed finish across the slab: faint streaks along one axis.
    streak = _band(rng, 30, 90).mean(axis=0, keepdims=True) * 0.5
    tone = tone + 0.012 * streak
    # Expansion joints every 2 m (twice per tile), sawn grooves ~1 cm wide.
    # Tileable: grooves run down both tile seams and tile-centre, symmetric so
    # the tile wraps without a bright/dark step at the edge.
    yy, xx = np.mgrid[0:S, 0:S]
    half = S // 2
    jx = np.minimum(xx % half, half - (xx % half)) < 2
    jy = np.minimum(yy % half, half - (yy % half)) < 2
    joint = jx | jy
    tone = np.where(joint, tone * 0.55, tone)
    albedo = np.stack([tone * 1.0, tone * 0.99, tone * 0.965], axis=-1)
    height = -0.6 * pores + 0.1 * grain + 0.1 * streak - np.where(joint, 1.5, 0.0)
    ao = np.clip(1.0 - 0.25 * pores - np.where(joint, 0.35, 0.0), 0.0, 1.0)
    albedo = albedo * (ao ** 0.35)[..., None]   # bake AO into albedo
    _save("T_concrete", albedo, height, 1.2)


def main() -> None:
    asphalt()
    concrete()
    (OUT / "SOURCE.md").write_text(
        "# Road surface textures (Stage 8 E3)\n\n"
        "Original work of the LONG-HAUL project, generated by `tools/art/road_textures.py`\n"
        "(procedural, deterministic: running it again produces the same pixels).\n\n"
        "- `T_asphalt_{albedo,normal}.png`: worn highway asphalt, 4 m tile\n"
        "- `T_concrete_{albedo,normal}.png`: brushed concrete with 2 m expansion joints\n"
        "  (fuel-station aprons, yard pads)\n\n"
        "AO is baked into the albedo; roughness and metallic come from the Godot\n"
        "materials so wet-weather `set_wetness` keeps its authority.\n",
        encoding="utf-8")
    print("wrote", sorted(p.name for p in OUT.iterdir()))


if __name__ == "__main__":
    main()
