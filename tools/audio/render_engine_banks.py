#!/usr/bin/env python3
"""Rendered engine banks for the recorded-engine slot (Stage 6 E1).

LONG-HAUL has no field recordings yet (docs/production/recorded-engine-sound-
guide.md describes how to make them). Until it does, this tool *renders* a
bank per roster truck offline with a physically based engine model, and
writes it through exactly the same slot, format and rules a recorded bank
uses, so the slot is exercised end to end and a real recording can replace
any bank file for file:

  game/Assets/Audio/Trucks/<id>/engine.json, on_XXXX.ogg, off_XXXX.ogg, SOURCE.md

The model (all synthesis is circular, so every loop is seamless by
construction, with no crossfade):
  * excitation: one pressure pulse per cylinder firing at the real firing
    angles (even firing; the 2-cylinder mini truck fires 180/540 degrees),
    a fixed per-cylinder imbalance and cycle-to-cycle jitter. Under load
    ("on") the pulses are sharp combustion pulses; on overrun ("off", fuel
    cut) they are weak, soft pumping pulses;
  * exhaust: the pulses through quarter-wave pipe resonances, a muffler
    low-pass that falls with displacement, and the catalog's `growl`
    (low-frequency weight);
  * engine bay: band-passed combustion clatter gated by each firing (the
    diesel knock, strongest at low rpm under load), valvetrain ticks, and
    intake/flow noise rising with rpm and load;
  * mix 70 % exhaust / 30 % engine bay, as the guide recommends for EXH/ENG.

Guide rules kept: loops hold a whole number of engine cycles (2-3 s), loop
rpm steps are at most 1.3x apart from idle to redline, the idle loop serves
both layers, one gain per bank with the loudest "on" loop peaking at
-3 dBFS, mono Ogg Vorbis, names <layer>_<rpm 4 digits>.ogg, `rpm` is the
exact rendered rpm.

  python tools/audio/render_engine_banks.py [--truck ID] [--check]
  godot --headless --path game --import        # creates the .ogg.import files
  python tools/audio/render_engine_banks.py --fix-imports && godot ... --import   # loop on
Needs numpy and soundfile (tools/audio/requirements.txt).
"""
from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
TRUCKS = ROOT / "game" / "Data" / "Vehicles" / "trucks.json"
OUT = ROOT / "game" / "Assets" / "Audio" / "Trucks"

SR = 44100
LOOP_S = 2.4
MAX_STEP = 1.28            # guide §3.3: <= 1.3x between loops
PEAK_DBFS = -3.0           # guide §3.4
VORBIS_QUALITY = 0.45      # libsndfile 0..1 (about Vorbis q4.5)
RPM_EXP = 0.7              # pulse amplitude ~ rpm^0.7 (full-load rise with rpm)
OFF_LEVEL = 0.40           # overrun pulse level relative to full load
IDLE_LEVEL = 0.62          # idle combustion pulses: level-matched to the overrun loops above it
SEED = 6061
SEAM_MAX = 2.0             # seam step vs the loop's 99th-percentile sample step (a click is >> 2)


def steps(idle: float, red: float) -> list[float]:
    n = max(2, math.ceil(math.log(red / idle) / math.log(MAX_STEP)))
    return [idle * (red / idle) ** (i / n) for i in range(n + 1)]


def _band(f: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    """Magnitude of a Butterworth-like band-pass, evaluated per bin."""
    with np.errstate(divide="ignore"):
        hp = 1.0 / np.sqrt(1.0 + (lo / np.maximum(f, 1e-6)) ** (2 * order))
    lp = 1.0 / np.sqrt(1.0 + (f / hi) ** (2 * order))
    return hp * lp


def _circ_filter(x: np.ndarray, h: np.ndarray) -> np.ndarray:
    return np.fft.irfft(np.fft.rfft(x) * h, n=len(x))


def _place(buf: np.ndarray, shape_fn, t0: float, n: int, amp: float) -> None:
    """Adds amp * shape(t - t0) for n samples from floor(t0), wrapping (circular)."""
    i0 = int(math.floor(t0))
    frac = t0 - i0
    idx = (np.arange(n) + i0) % len(buf)
    buf[idx] += amp * shape_fn(np.arange(n) - frac)


def render_loop(eng: dict, sound: dict, rpm_target: float, layer: str, rng: np.random.Generator) -> tuple[np.ndarray, float]:
    cyl = int(sound.get("cyl", eng["cyl"]))
    disp = float(sound.get("disp_l", eng["disp_l"]))
    growl = float(sound.get("growl", 0.5))
    idle, red = float(eng["idle"]), float(eng["redline"])
    on = layer == "on"
    cycle_s = 120.0 / rpm_target
    n_cycles = max(6, round(LOOP_S / cycle_s))
    length = int(round(n_cycles * cycle_s * SR))
    cyc = length / n_cycles                       # samples per engine cycle (exact)
    rpm = 120.0 * SR / cyc                        # the rpm actually rendered
    r = (rpm - idle) / max(red - idle, 1.0)       # 0 at idle .. 1 at redline
    angles = [0.0, 180.0] if cyl == 2 else [i * 720.0 / cyl for i in range(cyl)]
    fire_gap = cyc / cyl
    imb = 1.0 + rng.normal(0.0, 0.12 if cyl == 2 else 0.05, cyl)
    # Load: full-throttle "on"; the idle loop is a light, steady idle.
    at_idle = abs(rpm_target - idle) < 1.0
    load = 0.45 if at_idle else (1.0 if on else 0.0)

    # --- excitation pulses. Level model: full-load loudness rises about
    # 7-8 dB from idle to redline; overrun (and idle, which is light load at
    # the bottom of the overrun layer) sits about 8 dB under full load.
    k_disp = 0.55 + 0.45 * disp / 8.0
    rpm_gain = (rpm / idle) ** RPM_EXP
    exc = np.zeros(length)
    gate = np.zeros(length)                       # firing envelope for the clatter
    if load > 0.0:
        # Two-stage diesel combustion pulse: a broad expansion stroke (deep
        # 50-180 Hz chest thump) plus a compact direct-injection premixed rise
        # so the engine pulls with heavy torque rather than a thin 0.6 ms buzz.
        tau = max(0.0022 * SR, min(0.18 * fire_gap, 0.0048 * SR))
        tau_di = max(0.0011 * SR, 0.42 * tau)
        di_w = 0.26 * (0.45 + 0.55 * growl) * (1.10 - 0.35 * r)
        n_p = int(tau * 9)
        pulse = lambda t: np.where(  # noqa: E731
            t > 0,
            (t / tau) * np.exp(1.0 - t / tau) - 0.24 * (t / (2.4 * tau)) * np.exp(1.0 - t / (2.4 * tau))
            + di_w * (t / tau_di) * np.exp(1.0 - t / tau_di),
            0.0,
        )
        amp_base = (IDLE_LEVEL if at_idle else 1.0) * k_disp * rpm_gain
    else:
        tau = min(0.26 * fire_gap, 0.0062 * SR)    # soft, symmetric pumping (capped: a 2-cylinder's
        #                                            wide pulses would fall under the high-pass)
        n_p = int(tau * 6)
        pulse = lambda t: np.exp(-0.5 * ((t - 3 * tau) / tau) ** 2)  # noqa: E731
        amp_base = OFF_LEVEL * k_disp * rpm_gain
    gtau = 0.0036 * SR
    n_g = int(gtau * 8)
    gshape = lambda t: np.where(t > 0, np.exp(-t / gtau), 0.0)  # noqa: E731
    for k in range(n_cycles):
        for c, a in enumerate(angles):
            t0 = (k + a / 720.0) * cyc + rng.normal(0.0, 0.004 * fire_gap)
            amp = amp_base * imb[c] * (1.0 + rng.normal(0.0, 0.05))
            _place(exc, pulse, t0, n_p, amp)
            _place(gate, gshape, t0 + rng.normal(0.0, 0.002 * SR), n_g, imb[c] * (1.0 + rng.normal(0.0, 0.15)))

    f = np.fft.rfftfreq(length, 1.0 / SR)
    # --- exhaust: low Helmholtz/tailpipe warmth, baffled muffler rolloff, and
    # cab-firewall midrange absorption (eliminates stationary 500-650 Hz comb buzz).
    c_gas, pipe = 480.0, 3.1 + 0.26 * disp
    f0 = c_gas / (4.0 * pipe)
    res = np.full_like(f, 0.55)
    for n in (1, 2):
        fn = (2 * n - 1) * f0
        bw = 0.48 * fn
        res += (0.85 / math.sqrt(n)) / (1.0 + ((f - fn) / bw) ** 2)
    fc = 355.0 * (4.0 / disp) ** 0.22 * (1.0 + 0.75 * r)
    muffler = 1.0 / np.sqrt(1.0 + (f / fc) ** 4)
    firewall = 1.0 - 0.48 * np.exp(-((f - 585.0) / 165.0) ** 2)
    low = 1.0 + (0.9 + 1.45 * growl) / (1.0 + (f / 155.0) ** 2)
    hp = _band(f, 24.0, 20000.0, 2)
    exhaust = _circ_filter(exc, res * muffler * firewall * low * hp)

    # --- engine bay: DI clatter, valve train ticks, low intake/manifold breath
    noise = rng.normal(0.0, 1.0, length)
    knock = (1.05 - 0.45 * r) * load + 0.08          # diesel knock: low rpm, high load
    clatter = _circ_filter(noise, _band(f, 1050.0, 2900.0, 2)) * gate * knock
    ticks = np.zeros(length)
    tick = lambda t: np.where(t > 0, np.exp(-t / (0.0005 * SR)), 0.0)  # noqa: E731
    for k in range(n_cycles):
        for c, a in enumerate(angles):
            for off in (0.15, 0.55):
                _place(ticks, tick, (k + (a + off * 720.0 / cyl) / 720.0) * cyc, int(0.004 * SR), 0.22 * imb[c])
    ticks = _circ_filter(ticks * _circ_filter(rng.normal(0, 1, length), _band(f, 2200, 5600, 1)), _band(f, 2200.0, 6000.0, 1))
    flow_lvl = (0.18 + 0.82 * r) * (0.35 + 0.65 * load)
    flow = _circ_filter(noise[::-1].copy(), _band(f, 85.0, 360.0, 2)) * flow_lvl * (0.72 + 0.28 * gate / (gate.max() + 1e-9))

    def rms(x: np.ndarray) -> float:
        return float(np.sqrt(np.mean(x * x))) + 1e-12

    # Fixed physical-ish weights (never normalised per loop: loudness must
    # rise with rpm and load on its own).
    bay = 0.042 * clatter + 0.018 * ticks + 0.048 * flow
    y = 0.76 * exhaust + 0.24 * bay * (rms(exhaust) / max(rms(exhaust), 1e-9))
    return y.astype(np.float64), rpm


def render_bank(truck: dict, check: bool) -> dict:
    tid = truck["id"]
    eng, sound = truck["engine"], truck["sound"]
    rng = np.random.default_rng(SEED + sum(ord(ch) for ch in tid))
    rpms = steps(float(eng["idle"]), float(eng["redline"]))
    loops: list[tuple[str, str, float, np.ndarray]] = []
    for i, target in enumerate(rpms):
        y, rpm = render_loop(eng, sound, target, "on", rng)
        loops.append((f"on_{round(target):04d}.ogg", "on", rpm, y))
        if i > 0:
            y2, rpm2 = render_loop(eng, sound, target, "off", rng)
            loops.append((f"off_{round(target):04d}.ogg", "off", rpm2, y2))
    # Calibration: the idle loop is the bottom of the overrun layer too, so it
    # continues the overrun level curve (rpm^RPM_EXP) instead of jumping.
    def rms(x: np.ndarray) -> float:
        return float(np.sqrt(np.mean(x * x)))
    off1 = next(l for l in loops if l[1] == "off")
    idle_target = rms(off1[3]) * (loops[0][2] / off1[2]) ** RPM_EXP
    loops[0] = (loops[0][0], loops[0][1], loops[0][2], loops[0][3] * idle_target / rms(loops[0][3]))
    peak = max(float(np.max(np.abs(y))) for _f, layer, _r, y in loops if layer == "on")
    gain = 10 ** (PEAK_DBFS / 20.0) / peak                         # one gain per bank
    d = OUT / tid
    d.mkdir(parents=True, exist_ok=True)
    manifest_loops = []
    report = {"truck": tid, "loops": []}
    for name, layer, rpm, y in loops:
        y = y * gain
        sf.write(d / name, y.astype(np.float32), SR, format="OGG", subtype="VORBIS")
        manifest_loops.append({"file": name, "rpm": round(rpm, 1), "layer": layer})
        if check:
            report["loops"].append(analyse(name, layer, rpm, y, int(sound.get("cyl", 4))))
    # The idle loop is also the lowest overrun loop (guide §2.2).
    idle_name = loops[0][0]
    manifest_loops.append({"file": idle_name, "rpm": round(loops[0][2], 1), "layer": "off"})
    manifest = {"version": 1, "truck": tid, "gain_db": 0.0, "source": "rendered (tools/audio/render_engine_banks.py)",
                "notes": "Rendered, not recorded: replace with field recordings per docs/production/recorded-engine-sound-guide.md",
                "loops": manifest_loops}
    (d / "engine.json").write_text(json.dumps(manifest, indent=1) + "\n")
    (d / "SOURCE.md").write_text(
        f"# {tid} engine bank\n\n"
        "**Rendered, not recorded.** Made by `tools/audio/render_engine_banks.py` (Stage 6 E1) from the\n"
        f"catalog engine data ({sound.get('cyl')} cylinders, {sound.get('disp_l')} L, idle {eng['idle']} rpm,\n"
        f"redline {eng['redline']} rpm, growl {sound.get('growl')}). Original work of the LONG-HAUL project;\n"
        "no third-party audio is involved. Licence: same as the project.\n\n"
        "Replace it with a field-recorded bank (same names and manifest) by following\n"
        "`docs/production/recorded-engine-sound-guide.md`; then update this file with the session details.\n")
    size = sum(p.stat().st_size for p in d.glob("*.ogg"))
    report["bytes"] = size
    return report


def analyse(name: str, layer: str, rpm: float, y: np.ndarray, cyl: int) -> dict:
    """Objective checks: seam continuity, firing frequency present, level."""
    step = np.abs(np.diff(y))
    seam = abs(float(y[0] - y[-1])) / (float(np.percentile(step, 99)) + 1e-12)
    spec = np.abs(np.fft.rfft(y * np.hanning(len(y))))
    f = np.fft.rfftfreq(len(y), 1.0 / SR)
    fire = rpm / 60.0 * cyl / 2.0
    band = (f > 15) & (f < 400)
    peak_f = float(f[band][np.argmax(spec[band])])
    ratio = peak_f / fire
    harmonic = abs(ratio - round(ratio)) < 0.08 and round(ratio) >= 1 or abs(peak_f / (rpm / 120.0) - round(peak_f / (rpm / 120.0))) < 0.08
    return {"file": name, "layer": layer, "rpm": round(rpm, 1), "rms_db": round(20 * math.log10(float(np.sqrt(np.mean(y * y))) + 1e-12), 1),
            "peak_db": round(20 * math.log10(float(np.max(np.abs(y))) + 1e-12), 1), "seam": round(seam, 3),
            "fire_hz": round(fire, 1), "peak_hz": round(peak_f, 1), "on_harmonic": bool(harmonic)}


def fix_imports() -> int:
    """Guide §4.3: engine loops must import with loop on. Sets loop=true in
    every bank's .ogg.import (run after `godot --headless --path game --import`
    has created them, then import again)."""
    n = 0
    for imp in OUT.glob("*/*.ogg.import"):
        txt = imp.read_text()
        if "loop=false" in txt:
            imp.write_text(txt.replace("loop=false", "loop=true"))
            n += 1
    return n


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--truck", default="all")
    ap.add_argument("--fix-imports", action="store_true", help="only set loop=true in the banks' .import files")
    ap.add_argument("--check", action="store_true", help="print objective checks per loop")
    a = ap.parse_args()
    if a.fix_imports:
        print(f"loop=true set in {fix_imports()} import files")
        return 0
    trucks = json.loads(TRUCKS.read_text())["trucks"]
    bad = 0
    for t in trucks:
        if a.truck not in ("all", t["id"]):
            continue
        rep = render_bank(t, a.check)
        print(f"{t['id']}: {len(list((OUT / t['id']).glob('*.ogg')))} loops, {rep['bytes'] / 1024:.0f} KiB")
        if a.check:
            on = [l for l in rep["loops"] if l["layer"] == "on"]
            off = [l for l in rep["loops"] if l["layer"] == "off"]
            for l in rep["loops"]:
                flag = "" if l["seam"] < SEAM_MAX and l["on_harmonic"] else "  <-- check"
                bad += 1 if flag else 0
                print(f"   {l['file']:14s} rpm {l['rpm']:7.1f} rms {l['rms_db']:6.1f} dB peak {l['peak_db']:5.1f} seam {l['seam']:.3f} "
                      f"fire {l['fire_hz']:6.1f} Hz peak {l['peak_hz']:6.1f} Hz{flag}")
            rise = on[-1]["rms_db"] - on[1]["rms_db"]
            gap = np.mean([o["rms_db"] for o in on[1:]]) - np.mean([o["rms_db"] for o in off])
            print(f"   on level rise idle+1 -> redline {rise:+.1f} dB, on/off gap {gap:.1f} dB")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
