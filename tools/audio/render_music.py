#!/usr/bin/env python3
"""Original music for LONG-HAUL (Stage 6 E2): the title score and the in-cab
radio stations, rendered offline. No samples, no third-party audio: every
sound is synthesised here, and every melody is composed here by a seeded
algorithm, so the music is original work of the project (game-design-
document.md: "an original score and an in-cab radio with fictional stations
... No film or commercial songs").

Instruments (indian-authenticity-reference.md: regional instrumentation)
are additive / modal models:
  sitar      plucked partials with the jawari "bloom" (upper partials swell
             after the pluck) and sympathetic-string shimmer
  tanpura    the drone: Pa-Sa-Sa-Sa plucked cycle with a long, buzzing decay
  harmonium  two slightly detuned reeds, bellows tremolo, reedy formant
  tabla      bayan (low, pitch-bending "ge") and dayan (ringing "na/tin")
  dholki     folk barrel drum: deep "dhum" and sharp slap
  tasha      high, snappy frame-drum rolls (Maharashtrian processions)
  dhol       big double-headed drum for the Deccan fusion station
  bass       soft sine bass (fusion only)

Composition: a pentatonic raga scale (Bhupali, Durga, Megh/Madhyamad
Sarang flavours), phrases as random walks that rest on Sa or Pa, call and
response, an A-B-A' form with intro and outro, and a tala-style groove per
style. Each track is deterministic from its seed.

  python tools/audio/render_music.py [--track ID] [--preview-png]
writes game/Assets/Audio/Music/<id>.ogg and prints levels; the playlist and
station data live in game/Data/Audio/radio.json (hand-written, linted by
tests). Needs numpy + soundfile (tools/audio/requirements.txt).
"""
from __future__ import annotations

import argparse
import math
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "Assets" / "Audio" / "Music"
SR = 32000                       # music bus: 32 kHz keeps the files small, top ~14 kHz
VORBIS_QUALITY = 0.35
TARGET_RMS_DB = -17.0
CEILING = 0.89                   # about -1 dBFS after the soft limiter

# Raga scales as semitones above Sa (pentatonic: every random phrase is consonant).
RAGAS = {
    "bhupali": [0, 2, 4, 7, 9],          # S R G P D
    "durga": [0, 2, 5, 7, 9],            # S R M P D
    "megh": [0, 2, 5, 7, 10],            # S R M P n (Madhyamad Sarang / Megh flavour)
    "shivranjani": [0, 2, 3, 7, 9],      # S R g P D
}


def hz(sa: float, semis: float) -> float:
    return sa * 2.0 ** (semis / 12.0)


class Track:
    def __init__(self, seconds: float, seed: int) -> None:
        self.n = int(seconds * SR)
        self.L = np.zeros(self.n)
        self.R = np.zeros(self.n)
        self.rng = np.random.default_rng(seed)

    def add(self, sig: np.ndarray, t: float, pan: float = 0.0, gain: float = 1.0) -> None:
        i = int(t * SR)
        if i >= self.n or i + len(sig) <= 0:
            return
        s = sig[: max(0, self.n - i)] * gain
        l, r = math.cos((pan + 1) * math.pi / 4), math.sin((pan + 1) * math.pi / 4)
        self.L[i: i + len(s)] += s * l
        self.R[i: i + len(s)] += s * r


# ------------------------------------------------------------- instruments
def _t(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def pluck(f0: float, dur: float, rng, bright: float = 1.0, jawari: float = 0.6, decay: float = 1.6) -> np.ndarray:
    """Sitar / tanpura string: decaying partials; the jawari bridge makes the
    upper partials bloom gently without a sharp 550-650 Hz step resonance."""
    t = _t(dur)
    out = np.zeros_like(t)
    n_part = int(min(24, 5200 / f0))
    for k in range(1, n_part + 1):
        fk = f0 * k * (1 + 0.00035 * k * k)         # slight stiffness
        # Gentle dip across 520-680 Hz keeps continuous tanpura drones from
        # sitting as a stationary nasal buzz behind the diesel engine.
        anti_buzz = 1.0 - 0.38 * math.exp(-((fk - 595.0) / 110.0) ** 2)
        a = (bright / k ** 1.12) * anti_buzz
        d = (1.0 + 0.26 * k) / decay
        env = np.exp(-d * t)
        if k >= 3:
            shimmer = min(1.0, (k - 2) / 4.0) * jawari
            bloom = 1.0 - np.exp(-t / (0.040 + 0.004 * k))
            env = env * (1.0 - 0.55 * shimmer + 1.20 * shimmer * bloom)
        out += a * env * np.sin(2 * np.pi * fk * t + rng.uniform(0, 2 * np.pi))
    att = np.minimum(t / 0.004, 1.0)
    return out * att * 0.22


def harmonium(f0: float, dur: float, rng) -> np.ndarray:
    t = _t(dur + 0.12)
    out = np.zeros_like(t)
    trem = 1.0 + 0.05 * np.sin(2 * np.pi * 5.0 * t + rng.uniform(0, 6.28))
    for detune in (0.0, 3.2):                      # two reeds, cents apart
        f = f0 * 2 ** (detune / 1200)
        for k in range(1, int(min(14, 6200 / f0)) + 1):
            fk = f * k
            form = (1.0 + 1.15 * math.exp(-((fk - 1250) / 680) ** 2)) * (
                1.0 - 0.32 * math.exp(-((fk - 590) / 115) ** 2)
            )
            out += (form / (k ** 1.08)) * np.sin(2 * np.pi * fk * t + rng.uniform(0, 6.28))
    env = np.minimum(t / 0.055, 1.0) * np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.06))
    return out * env * trem * 0.05


def membrane(f0: float, dur: float, rng, bend: float = 0.0, ring: float = 0.25, noise: float = 0.2,
             modes=(1.0, 1.59, 2.14, 2.30, 2.65)) -> np.ndarray:
    """Drum head: inharmonic modes with a pitch bend (bayan 'ge' glide)."""
    t = _t(dur)
    f = f0 * (1.0 + bend * np.exp(-t / 0.08))
    phase = 2 * np.pi * np.cumsum(f) / SR
    out = np.zeros_like(t)
    for i, m in enumerate(modes):
        out += (1.0 / (1 + i)) * np.sin(phase * m) * np.exp(-t / (ring / (1 + 0.6 * i)))
    click = rng.normal(0, 1, len(t)) * np.exp(-t / 0.006) * noise
    return (out + click) * 0.5


def tasha_hit(dur: float, rng) -> np.ndarray:
    t = _t(dur)
    n = rng.normal(0, 1, len(t))
    spec = np.fft.rfft(n)
    f = np.fft.rfftfreq(len(t), 1 / SR)
    spec *= np.exp(-((f - 3200) / 1600) ** 2)
    f_shell = float(rng.uniform(430.0, 495.0))
    return np.fft.irfft(spec, n=len(t)) * np.exp(-t / 0.03) * 1.6 + np.sin(2 * np.pi * f_shell * t) * np.exp(-t / 0.035) * 0.12


def bass(f0: float, dur: float) -> np.ndarray:
    t = _t(dur)
    return (np.sin(2 * np.pi * f0 * t) + 0.25 * np.sin(4 * np.pi * f0 * t)) * np.exp(-t / 0.6) * np.minimum(t / 0.01, 1) * 0.5


# ------------------------------------------------------------- composition
def phrase(rng, scale: list[int], beats: float, low: int, high: int, rest_on=(0, 7)) -> list[tuple[float, float, int]]:
    """A melodic phrase: (start beat, length beats, semitone) notes, a random
    walk on the scale (mostly steps, some leaps) ending on Sa or Pa."""
    degrees = [s + 12 * o for o in range(-1, 3) for s in scale]
    degrees = [d for d in degrees if low <= d <= high]
    pos = int(np.argmin([abs(d - rng.choice(list(rest_on))) for d in degrees]))
    out = []
    b = 0.0
    while b < beats - 0.01:
        dur = float(rng.choice([0.5, 0.5, 1.0, 1.0, 1.0, 1.5, 2.0]))
        dur = min(dur, beats - b)
        step = int(rng.choice([-2, -1, -1, 0, 1, 1, 2, 3]))
        pos = int(np.clip(pos + step, 0, len(degrees) - 1))
        out.append((b, dur, degrees[pos]))
        b += dur
    # Land on a resting note.
    last_b, last_d, _ = out[-1]
    rest = min(degrees, key=lambda d: min(abs(d - r) for r in rest_on) + 0.01 * abs(d - out[-1][2]))
    out[-1] = (last_b, last_d, rest)
    return out


GROOVES = {
    # (beats per cycle, [(beat, stroke)]); strokes: ge/na/tin (tabla), dhum/slap (dholki), dhol, tasha
    "keherwa": (8, [(0, "dha"), (1, "ge"), (2, "na"), (3, "tin"), (4, "na"), (5, "ka"), (6, "dhi"), (7, "na")]),
    "teental": (16, [(i, s) for i, s in enumerate(["dha", "dhin", "dhin", "dha", "dha", "dhin", "dhin", "dha",
                                                   "dha", "tin", "tin", "na", "na", "dhin", "dhin", "dha"])]),
    "dholki": (8, [(0, "dhum"), (1.5, "slap"), (2, "slap"), (3, "dhum"), (4, "dhum"), (5, "slap"), (5.5, "slap"), (6.5, "dhum"), (7, "slap")]),
    "dhol": (8, [(0, "dhol_lo"), (1, "dhol_hi"), (1.5, "dhol_hi"), (2, "dhol_lo"), (3, "dhol_hi"), (4, "dhol_lo"),
                 (4.5, "dhol_lo"), (5, "dhol_hi"), (6, "dhol_lo"), (7, "dhol_hi"), (7.5, "dhol_hi")]),
}


def stroke(name: str, rng, sa: float) -> tuple[np.ndarray, float, float]:
    """(signal, pan, gain) for a percussion stroke."""
    if name in ("dha", "dhi", "dhin", "ge"):
        low = membrane(sa * 0.5, 0.7, rng, bend=0.45 if name == "ge" else 0.25, ring=0.30, noise=0.1, modes=(1.0, 1.5, 2.0))
        if name != "ge":
            low = low.copy()
            high = membrane(sa * 2.0, 0.6, rng, ring=0.35, noise=0.15)
            low[: len(high)] += high
        sig = low
        return sig, -0.15, 0.9
    if name in ("na", "tin", "ta"):
        return membrane(sa * 2.0, 0.5, rng, ring=0.30 if name == "tin" else 0.18, noise=0.25), 0.2, 0.75
    if name == "ka":
        return membrane(sa * 0.8, 0.12, rng, ring=0.03, noise=0.5), -0.1, 0.5
    if name == "dhum":
        return membrane(70.0, 0.6, rng, bend=0.3, ring=0.25, noise=0.15, modes=(1.0, 1.6)), -0.1, 1.0
    if name == "slap":
        return membrane(330.0, 0.25, rng, ring=0.07, noise=0.6), 0.25, 0.7
    if name == "dhol_lo":
        return membrane(58.0, 0.8, rng, bend=0.25, ring=0.32, noise=0.2, modes=(1.0, 1.55, 2.1)), -0.05, 1.1
    if name == "dhol_hi":
        return membrane(240.0, 0.3, rng, ring=0.06, noise=0.7), 0.3, 0.6
    raise KeyError(name)


def reverb(x: np.ndarray, mix: float = 0.18) -> np.ndarray:
    """Small Schroeder room (4 combs + 2 allpasses), computed blockwise."""
    out = np.zeros_like(x)
    for d, g in ((1116, 0.80), (1188, 0.79), (1277, 0.78), (1356, 0.77)):
        d = int(d * SR / 44100)
        y = x.copy()
        for i in range(d, len(y), d):
            j = min(i + d, len(y))
            y[i:j] += g * y[i - d: j - d]
        out += y
    out /= 4
    for d, g in ((556, 0.5), (441, 0.5)):
        d = int(d * SR / 44100)
        y = np.zeros_like(out)
        y[:d] = -g * out[:d]
        for i in range(d, len(out), d):
            j = min(i + d, len(out))
            y[i:j] = -g * out[i:j] + out[i - d: j - d] + g * y[i - d: j - d]
        out = y
    return x * (1 - mix) + out * mix


# ------------------------------------------------------------------- tracks
# id: (style, raga, sa Hz, bpm, groove, seed, lead instrument, seconds)
TRACKS = {
    "title_ghat_dawn": ("score", "bhupali", 138.6, 76, "teental", 11, "sitar", 96.0),
    "sur_bhupali_raat": ("hindustani", "bhupali", 146.8, 84, "teental", 21, "sitar", 88.0),
    "sur_durga_sham": ("hindustani", "durga", 138.6, 92, "keherwa", 22, "sitar", 80.0),
    "sahyadri_jatra": ("folk", "shivranjani", 155.6, 118, "dholki", 31, "harmonium", 72.0),
    "sahyadri_ghat_varta": ("folk", "durga", 164.8, 126, "dholki", 32, "harmonium", 70.0),
    "dakkhan_highway": ("fusion", "megh", 130.8, 100, "dhol", 41, "sitar", 78.0),
    "dakkhan_night_haul": ("fusion", "bhupali", 123.5, 96, "dhol", 42, "harmonium", 80.0),
}


def render(track_id: str) -> np.ndarray:
    style, raga, sa, bpm, groove, seed, lead, seconds = TRACKS[track_id]
    tr = Track(seconds, seed)
    rng = tr.rng
    scale = RAGAS[raga]
    beat = 60.0 / bpm
    cyc_beats, pattern = GROOVES[groove]
    total_beats = seconds / beat
    intro = 8.0 if style != "score" else 24.0
    outro_at = total_beats - 10.0
    # Drone: tanpura cycle Pa Sa' Sa' Sa through the whole track (warm bed, not a dominant buzz).
    tb = 0.0
    tan = [7 - 12, 0, 0, -12]
    i = 0
    drone_gain = 0.28 if style in ("score", "hindustani") else 0.16
    while tb < total_beats - 2:
        f = hz(sa, tan[i % 4])
        tr.add(pluck(f, 2.8, rng, bright=0.68, jawari=0.55, decay=1.9), tb * beat, pan=-0.35 + 0.2 * (i % 2), gain=drone_gain)
        tb += max(1.0, 1.2 * bpm / 80.0) * (2.0 if i % 4 == 3 else 1.0)
        i += 1
    # Percussion: from the end of the intro to the outro, with fills every 4th cycle.
    perc_gain = 0.55 if style in ("score", "hindustani") else 0.75
    start = intro if style != "score" else 32.0
    b0 = start
    cyc_i = 0
    while b0 + cyc_beats <= outro_at + 0.01:
        for pb, name in pattern:
            sig, pan, g = stroke(name, rng, sa)
            humanise = rng.normal(0, 0.008)
            tr.add(sig, (b0 + pb) * beat + humanise, pan=pan, gain=g * perc_gain * (1.15 if pb == 0 else 1.0))
        if style == "folk":                       # tasha rolls on the off-beats, a burst every 4th cycle
            for k in range(cyc_beats * 2):
                if k % 2 == 1 or (cyc_i % 4 == 3 and k >= cyc_beats):
                    tr.add(tasha_hit(0.15, rng), (b0 + k * 0.5) * beat, pan=0.45, gain=0.22)
        if style == "fusion":                     # bass on Sa and Pa
            for k, semi in ((0, -12), (3, -5), (4, -12), (6, -5)):
                tr.add(bass(hz(sa, semi) / 2, beat * 1.4), (b0 + k) * beat, gain=0.55)
        b0 += cyc_beats
        cyc_i += 1
    # Melody: call and response phrases in an A-B-A' form.
    lead_gain = 0.9 if lead == "sitar" else 1.0
    bar = 4.0
    b = intro - (0 if style != "score" else 16.0)
    section = 0
    motif = phrase(rng, scale, 2 * bar, 0, 14)
    while b + 2 * bar <= outro_at:
        sec = (section // 4) % 3                  # 0 = A, 1 = B (higher, denser), 2 = A'
        if section % 2 == 0:
            notes = motif if sec != 1 else phrase(rng, scale, 2 * bar, 7, 19)
        else:
            notes = phrase(rng, scale, 2 * bar, 0 if sec != 1 else 5, 14 if sec != 1 else 21)
        for nb, nd, semi in notes:
            f = hz(sa, semi)
            t0 = (b + nb) * beat + rng.normal(0, 0.006)
            if lead == "sitar":
                tr.add(pluck(f, max(nd * beat * 1.8, 0.9), rng, bright=1.0, jawari=0.6), t0, pan=0.15, gain=lead_gain)
                if nd >= 1.5:                     # a krintan-style grace note
                    tr.add(pluck(hz(sa, semi + 2), 0.4, rng, jawari=0.4), t0 + 0.09, pan=0.15, gain=0.35)
            else:
                tr.add(harmonium(f, nd * beat * 0.95, rng), t0, pan=0.1, gain=lead_gain)
        if style == "score" and section % 2 == 1:   # the score adds a harmonium bed under the response
            tr.add(harmonium(hz(sa, 0), 2 * bar * beat, rng) * 0.35, b * beat, pan=-0.2)
        b += 2 * bar
        section += 1
    # Final Sa.
    end_t = outro_at * beat
    tr.add(pluck(hz(sa, 0), 5.0, rng, jawari=0.7, decay=3.0), end_t, pan=0.1, gain=1.0)
    tr.add(pluck(hz(sa, -12), 5.0, rng, jawari=0.9, decay=3.0), end_t, pan=-0.3, gain=0.6)
    # Mix: room, level, soft limiter, fades.
    L, R = reverb(tr.L), reverb(tr.R)
    st = np.stack([L, R], axis=1)
    rms = float(np.sqrt(np.mean(st ** 2))) + 1e-12
    st *= 10 ** (TARGET_RMS_DB / 20) / rms
    st = np.tanh(st / CEILING) * CEILING
    fade_in, fade_out = int(0.02 * SR), int(3.0 * SR)
    st[:fade_in] *= np.linspace(0, 1, fade_in)[:, None]
    st[-fade_out:] *= np.linspace(1, 0, fade_out)[:, None] ** 2
    return st


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--track", default="all")
    a = ap.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    for tid in TRACKS:
        if a.track not in ("all", tid):
            continue
        st = render(tid)
        path = OUT / f"{tid}.ogg"
        # Block writes: libsndfile's Vorbis encoder can crash on one huge write.
        data = st.astype(np.float32)
        with sf.SoundFile(path, "w", SR, 2, format="OGG", subtype="VORBIS", compression_level=1.0 - VORBIS_QUALITY) as f:
            for i in range(0, len(data), SR):
                f.write(data[i: i + SR])
        rms = 20 * math.log10(float(np.sqrt(np.mean(st ** 2))) + 1e-12)
        peak = 20 * math.log10(float(np.max(np.abs(st))) + 1e-12)
        # Gaps: longest stretch under -50 dBFS (100 ms windows) outside the fades.
        win = int(0.1 * SR)
        e = np.sqrt(np.mean(st[: len(st) // win * win].reshape(-1, win, 2) ** 2, axis=(1, 2)))
        quiet = (20 * np.log10(e + 1e-12) < -50)[5:-35]
        longest = 0
        run = 0
        for q in quiet:
            run = run + 1 if q else 0
            longest = max(longest, run)
        print(f"{tid}: {len(st) / SR:.0f} s, rms {rms:.1f} dBFS, peak {peak:.1f} dBFS, longest gap {longest * 0.1:.1f} s, "
              f"{path.stat().st_size / 1024:.0f} KiB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
