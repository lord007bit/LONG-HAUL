# Recorded Engine Sound Guide

**Status:** the slot is implemented and tested (Stage 4). **No recordings ship yet.** Every truck plays the procedural engine (`EngineSynth`) until a bank is added for it.
**Why:** this is the Stage 3 review decision of 2026-11-29: "keep a place for recorded sound, and write a detailed guide".
**Audience:** sound recordists, the audio implementer, and the reviewer who approves a bank.

This guide covers:

- how the game uses recorded engine loops;
- how to record them;
- how to cut and export them;
- how to add them to the repository;
- how to check them before merging.

---

## 1. How the slot works

| Part | File | What it does |
|---|---|---|
| Bank loader and mixer | `game/Game/Vehicles/Audio/recorded_engine_bank.gd` (`RecordedEngineBank`) | Finds the truck's `engine.json`. Checks it and loads the loops. Works out the gain and pitch of each loop from the engine state. |
| Player | `game/Game/Vehicles/Audio/truck_audio.gd` (`TruckAudio`) | If a bank loads, plays each loop on its own `AudioStreamPlayer` (SFX bus) and mutes the synth's engine tone (`EngineSynth.engine_gain = 0`). |
| Procedural layers | `game/Game/Vehicles/Audio/engine_synth.gd` | Always synthesised, even when a bank is used: turbo whistle, air-brake hiss, tyre/road rumble and the two-tone horn. Without a bank it also makes the engine sound. |
| Tests | `game/Tests/Unit/Vehicle/test_recorded_engine_bank.gd` | Cover manifest lookup, validation, the fallback, the crossfade maths, synth muting, and loading a real manifest. |

### 1.1 Where the game looks

The game looks in two places, in this order:

1. **The explicit path.** In `game/Data/Vehicles/trucks.json`, the truck's `sound.recorded` can name a folder (the file is `engine.json` inside it) or a `.json` file:
   ```json
   "sound": { "cyl": 4, "disp_l": 3.8, "turbo": true, "growl": 0.45, "recorded": "res://Assets/Audio/Trucks/lp1109/" }
   ```
2. **The convention path.** If there is no explicit path, the game uses `res://Assets/Audio/Trucks/<truck id>/engine.json`, which is `game/Assets/Audio/Trucks/<truck id>/engine.json` in the repository.

Use the convention path unless two trucks share one engine. For a shared engine, point both trucks' `sound.recorded` at one folder.

### 1.2 Fallback rules

The synth is always the safe default. A broken bank never plays half a sound set:

| Situation | Result |
|---|---|
| No `engine.json` | Synth engine (silent fallback; this is the normal case today) |
| `engine.json` is not valid JSON, or fails validation (§4.2) | Synth engine, plus one `push_warning` naming the problem |
| Any loop file is missing or cannot be loaded | Synth engine, plus one `push_warning` naming the file |
| Bank loads | Recorded engine, plus synth turbo, hiss, rumble and horn |

### 1.3 How the loops are mixed

`RecordedEngineBank.mix(rpm, throttle, exhaust_brake, running)` works out a gain and a pitch for every loop, every frame:

- **Layers.**
  - `on` loops were recorded under load (throttle open).
  - `off` loops were recorded on overrun (throttle closed, in gear, engine driven by the wheels).
  - The two layers are crossfaded by throttle, keeping the same total power: `on = √share`, `off = √(1 − share)`.
  - The exhaust brake counts as overrun.
  - If a bank has no `off` loops, the `on` layer plays at all times.
- **Between loops.** Inside a layer, the two loops on either side of the engine rpm are crossfaded with the same constant-power curve (`cos` / `sin` of the position between them). Below the lowest loop or above the highest, only that end loop plays.
- **Pitch.** Every loop is pitched by `pitch = engine rpm / loop rpm`, limited to 0.5–2.0. `AudioStreamPlayer.pitch_scale` changes speed and pitch together, which is what we want for engine loops (the firing rate scales with rpm).
- **Loudness.** The bank's `gain_db` is added to every loop. A loop with gain ≈ 0 is set to −80 dB.

The shorter the pitch shift, the better the sound. With loops spaced at most **1.3×** apart in rpm (§3.3), no loop is shifted by more than about ±15 %. That is where resampling still sounds natural.

---

## 2. What to record

### 2.1 Vehicles

LONG-HAUL's brands and models are **fictional** (authenticity rule: no real trademarks). The *sound* of a real engine family is not a trademark. Recording a real truck of the right class is the intended source. Two rules apply:

- The recording must not contain spoken brand or model names, radio, music or identifiable private conversations.
- The owner must sign a **recording release** (the same consent standard as `asset-repository-plan.md` §6).

The table below is the roster from `trucks.json`. The rpm figures are the in-game engine model, so recordings should cover this range.

| Truck id | Cyl | Displacement (L) | Idle rpm | Redline rpm | Turbo | Exhaust brake | Recording note |
|---|---|---|---|---|---|---|---|
| chhota_sathi | 2 | 0.8 | 800 | 4000 | no | no | Small 2-cyl mini truck; uneven firing is the character |
| narmada_pro35 | 4 | 3.0 | 750 | 3200 | yes | yes | Light commercial 4-cyl |
| **lp1109** (starter) | 4 | 3.8 | 700 | 2800 | yes | yes | **First priority.** The player hears this truck for the first hours |
| lp1613 | 6 | 5.7 | 650 | 2700 | yes | yes | Older medium 6-cyl |
| ecostar_1918 | 4 | 5.0 | 650 | 2700 | yes | yes | Large 4-cyl, low-revving |
| pro_2819 | 6 | 5.1 | 650 | 2600 | yes | yes | |
| hauler_2825 | 6 | 5.7 | 650 | 2500 | yes | yes | |
| signa_3523 | 6 | 6.7 | 600 | 2500 | yes | yes | Modern cab; record the interior too (§2.3) |
| captain_4423 | 6 | 6.7 | 600 | 2500 | yes | yes | Tractor |
| vh4038 | 6 | 7.7 | 600 | 2200 | yes | yes | AMT gearbox: shifts are fast, so overrun loops matter |
| ultra_5530 | 6 | 7.2 | 600 | 2300 | yes | yes | |

Trucks with the same engine family can share one bank (§1.1). For example, `signa_3523` and `captain_4423` both use 6.7 L six-cylinder engines.

### 2.2 Takes

Each take is a **steady state**: hold the rpm constant for at least 10 seconds. Engine sweeps (run-ups) are useful as reference but are **not** used as loops.

| Layer | How to hold it | Takes |
|---|---|---|
| `on` (load) | Best: a chassis dyno, holding rpm at **full** throttle. Without a dyno: a loaded truck on a long, steady, closed or private uphill road, holding the rpm with the gear chosen. | One per rpm step (§3.3) |
| `off` (overrun) | In gear, throttle fully closed, downhill or on the dyno's motoring mode, rpm held steady | One per rpm step, from idle + 200 rpm to redline − 200 |
| Idle | Parked, warm engine, nothing else running (AC off) | 1 take of 60 seconds. Use it as the lowest `on` and `off` loop. |
| Reference (not mapped yet) | Exhaust brake engaged at 3 rpm points; cold start; shut-down; turbo spool-up with no load; air-brake release; gear changes | 3 takes each. Archive them with the masters for later stages. |

**Safety comes first.** Never hold full throttle against the brakes. Use a dyno, or real load on a closed road with a marshal. Follow the owner's and the site's safety rules.

### 2.3 Microphone positions

Record **all positions at the same time** on a multitrack recorder, so the takes line up.

| Mic | Position | Purpose |
|---|---|---|
| EXH | 50–100 cm from the exhaust outlet, 45° off-axis (out of the gas stream), with a windscreen | Main exterior character |
| ENG | Engine bay, about 30 cm from the block on the intake side, away from belts and fan, on heat-proof mounting | Mechanical clatter and injector tick |
| INT | Cab, between the driver's ears at head height, windows closed | Interior mix (future: an interior/exterior blend) |
| AMB (optional) | 10 m to the side | Distance and pass-by reference |

**Today the game uses one mix.** Make the delivered loops from a blend of mostly EXH with some ENG (start at about 70 / 30 and judge by ear). Keep every position separate in the masters. An interior/exterior filter is planned for the audio pass (Stage 7), and the INT tracks will be needed then.

### 2.4 Equipment and settings

- **Recorder:** 24-bit, 48 kHz, multitrack, with matched gain staging across the session. Write down every input gain.
- **Microphones:**
  - EXH: dynamic, or a high-SPL condenser rated ≥ 140 dB SPL.
  - INT: small-diaphragm condenser.
  - Use windscreens and shock mounts.
- **Headroom:** peaks at −12 dBFS on the loudest take. Do not use limiters or auto-gain.
- **Rpm log:** read the true rpm from OBD-II or the dyno for each take, and say it on the slate track. If no tacho is available, measure it from a spectrum: firing frequency (Hz) = rpm / 60 × cylinders / 2. For example, a 4-cyl at 1,500 rpm fires at 50 Hz.
- **Environment:** no rain, wind under 10 km/h, no other traffic, no horns.
- **Paperwork:**
  - a signed recording release from the owner;
  - a site permission;
  - a session sheet (date, place, vehicle, engine, odometer, mic list, gains, take list with rpm and layer).

---

## 3. Editing the loops

### 3.1 Masters

Keep the 24-bit / 48 kHz multitrack masters **outside the Git repository** (project storage per `asset-repository-plan.md`; they are large). The repository only gets the cut, exported loops.

### 3.2 Cutting a seamless loop

1. Choose the steadiest part of the take, at least 4 seconds in, after the rpm settles.
2. **Loop length.** The loop should hold a whole number of engine cycles, so it does not "jump" at the seam. One 4-stroke cycle is 2 revolutions, which is `120 / rpm` seconds. Choose N cycles giving a loop of **2–6 seconds**. For example, 1,500 rpm gives 0.08 s per cycle, so 50 cycles = 4.0 s.
3. Cut at zero crossings. Then apply a short (10–30 ms) equal-power crossfade at the seam, or use your editor's loop-crossfade tool.
4. Listen to the loop repeating for 30 seconds. No click, no thump, no rhythm jump.
5. Do **not** pitch-correct the loops. The game pitches them.

### 3.3 Rpm steps

- Space the loops so that each is at most **1.3×** the rpm of the one below. For example, for the lp1109 (700–2800 rpm): 700 (idle), 900, 1150, 1450, 1850, 2350, 2800.
- 5–8 loops per layer is typical. More loops sound smoother but use more memory (§3.6).

### 3.4 Levels

- Treat the bank as one piece: **apply the same gain to every loop of a bank.** Do not normalise loops one by one, because the natural rise in loudness with rpm and load is part of the sound.
- After the bank gain, the loudest `on` loop should peak at about −3 dBFS. Use `gain_db` in the manifest for the final in-game balance against the synth's horn and rumble.

### 3.5 Export

| Property | Value |
|---|---|
| Format | **Ogg Vorbis** (`.ogg`), quality 6 (about 190 kbps) |
| Sample rate | 48 kHz (44.1 kHz acceptable) |
| Channels | **Mono.** Engine loops are positioned by the game, and stereo doubles the size for no benefit. |
| Names | `<layer>_<rpm, 4 digits>.ogg`, for example `on_0900.ogg`, `off_1850.ogg`, `on_0700.ogg` (idle) |

### 3.6 Size budget

Aim for **≤ 3 MB per bank** (about 14 loops of 4 s in mono Vorbis q6). If a bank is larger, send the reason to the reviewer.

---

## 4. Adding a bank to the game

### 4.1 Files

```
game/Assets/Audio/Trucks/lp1109/
    engine.json
    on_0700.ogg  on_0900.ogg  on_1150.ogg  on_1450.ogg  on_1850.ogg  on_2350.ogg  on_2800.ogg
    off_0900.ogg off_1150.ogg off_1450.ogg off_1850.ogg off_2350.ogg off_2800.ogg
    SOURCE.md        (session sheet summary, release reference, licence)
```

`engine.json`:

```json
{
  "version": 1,
  "truck": "lp1109",
  "gain_db": 0.0,
  "loops": [
    { "file": "on_0700.ogg",  "rpm": 700,  "layer": "on"  },
    { "file": "on_0900.ogg",  "rpm": 905,  "layer": "on"  },
    { "file": "off_0900.ogg", "rpm": 898,  "layer": "off" }
  ]
}
```

- `rpm` is the **measured** rpm of that take, not the target rpm.
- `layer` is `on` or `off`. If left out, it is `on`.
- The loader does not read any other keys. You may add `"source"` or `"notes"` strings for people.

### 4.2 Validation (what the loader rejects)

The loader rejects a bank if:

- `version` is not 1;
- a loop has no `file`, or its `rpm` is not above 0;
- a `layer` is not `on` or `off`;
- the bank has fewer than **two `on` loops at different rpm**;
- any listed file is missing or does not load as an `AudioStream`.

### 4.3 Godot import

Open the project in the editor once (or run `godot --headless --path game --import`). This creates the `.import` files. For each `.ogg`, open the Import dock and set:

- **Loop: on.** Without it the loop plays once and stops.
- Leave **BPM / beat count** unset.

Then re-import and commit the `.import` files with the audio.

### 4.4 Licence and provenance (in the same commit)

- `SOURCE.md` in the bank folder: who recorded it, when and where; the vehicle (no brand names needed); the release-form reference number; the licence (our own recording; or CC0 with its URL).
- `THIRD_PARTY.md`: add an entry if anything is not our own recording (only CC0 is accepted for engine audio, per `asset-repository-plan.md` §6).
- The licence checklist in `asset-repository-plan.md` §7 must pass.

---

## 5. Checks before merging

1. **Automated.**
   - Run `GODOT=… tools/test.sh`. `test_recorded_engine_bank.gd` checks that every roster truck's bank loads, covers idle to redline in both layers with steps at most 1.3x apart, and imports with loop on (since Stage 6 every truck ships a rendered bank, so a recording replaces one).
   - Add a test that the new bank has at least one `on` loop near idle and one near redline.
2. **Warnings.** Run the game from a terminal. There must be no `RecordedEngineBank:` warnings.
3. **Listening test in game.** Drive the starter route:
   - idle for 10 s;
   - a slow full-throttle pull in 2nd and 3rd gear through the whole rpm range;
   - a coast downhill in gear (overrun layer);
   - the exhaust brake;
   - gear changes up and down.

   You should hear no clicks at loop seams, no audible "steps" between loops, no phasing (two loops audibly beating), and no volume jump between the on and off layers. The horn and turbo must stay balanced against the engine (adjust `gain_db`).
4. **A/B with the synth.** Temporarily rename `engine.json` and confirm the synth comes back (the fallback still works).
5. **Size.** Check the bank size against §3.6.

---

## 6. Current limitations (honest list)

- Today the synth stays procedural for **turbo whistle, air hiss, road rumble and horn**. The mapping does not use reference takes (start, stop, exhaust brake, spool, shifts) yet. They are archived for the audio pass.
- There is **one mix**. The interior/exterior blend (INT microphone) waits for the Stage 7 audio pass.
- The loops are pitched by resampling. Banks with widely spaced loops (more than 1.3× apart) will sound "chipmunk" or "slowed".
- There is no distance attenuation or doppler yet. The player truck is heard at the listener; AI traffic has no engine audio.
