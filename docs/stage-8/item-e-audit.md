# Stage 8 item E: performance and quality audit

Date: 2026-12-01. Inputs:
- the owner's performance notes (section 6, copied verbatim);
- the owner's screen recording `Screen Recording 2026-12-01 213859.mp4` (57 s, 1918×1028, from "New journey", iGPU, Ultra);
- a code review of the areas involved.

Every finding gives:
- **Evidence:** a recording timestamp (`rec 0:21`) or a code location;
- **Severity:** testing-strategy §8 (S1 crash/data loss, S2 broken with a workaround, S3 minor, S4 polish);
- **Fix:** how it will be fixed;
- **Phase:** E1 to E5 (section 7).

The owner's summary of the recording: the core driving loop, gear progression, camera switching and the morning light direction work; nearly everything else is prototype level. The review agrees, and most visual problems trace back to a few root causes (V1, V2, V4).

## 1. Rendering and visuals

| ID | Problem | Evidence | Sev | Fix | Phase |
|---|---|---|---|---|---|
| V1 | **Every Stage 2/3 kit model exports flat default grey (0.8).** This affects roads, lane paint, trees and shrubs, traffic, props and the early houses, shops and dhaba. The visible results are icy blue-grey asphalt, white "snowball" trees, **white lane dashes that can't be seen** (paint and asphalt are the same grey), and grey wheels and trim on traffic. | `tools/blender/export_glb.py` `_mat()` sets only `diffuse_color`, Blender's viewport colour, which glTF never exports. All 19 of these GLBs have baseColor 0.8 and roughness 0.5. The intended colours are in the script: asphalt (0.23, 0.25, 0.27), neem leaf (0.22, 0.42, 0.16). rec 0:00–0:57 | S2 | `_mat()` writes the Principled BSDF base colour and roughness. Re-export the kit through bpy. Add a `validate_asset` rule that rejects untouched 0.8/0.5 materials. | E1 |
| V2 | **The ground looks washed out** (pale mauve-grey instead of black cotton soil). | `world_kit.gd` terrain material: `vertex_color_use_as_albedo` is on but `vertex_color_is_srgb` is never set, so the sRGB soil colours are read as linear, which makes them much lighter. | S3 | Set the flag. Then add regional colour variation: post-monsoon green field patches, field bunds, dry stubble. Use deterministic noise from the tile seed. | E1 (flag), E3 (variation) |
| V3 | **The cockpit doesn't read as a cockpit.** The steering wheel is white and huge and fills the lower third. The dashboard and gauges are hidden below the view. The wheel's rotation works. Right-hand drive is correct: the seat, door and A-pillar are on the right. | rec 0:17–0:24 | S3 | Set an eye point per truck: about 0.75 m above the seat and 0.45–0.55 m behind the wheel rim, FOV 65–70. Give the wheel a dark material. Add a dashboard with speedometer and RPM needles driven by telemetry, and a fuel gauge. Keep the steering ratio and rotation code. | E3 |
| V4 | **Traffic vehicles are two-box blockouts** (body mesh of 48 vertices, 168–324 tris), which is why they read as red or grey cuboids. | rec 0:31 (red slab), 0:30 (white cube). `Assets/Traffic/*` | S3 | Build seven new low-poly vehicles (600–1,500 tris each) through the item C truck pipeline: palette colours, cab, wheels, emissive head and tail lights. Keep the single-MultiMesh rendering so the draw-call cost doesn't change. | E3 |
| V5 | **Very little traffic is visible:** the HUD counts 30–32 vehicles, but only 2 pass in 57 s. | rec HUD vs view | S3 | Check the spawn distribution and lane choice near the player, then tune density per road class and per tier (E2). | E2/E3 |
| V6 | **The world is empty.** It's a flat plain with no villages, fields, poles, milestones or guardrails. Every tree is the same model at the same scale. The petrol pump sits on bare ground with no driveway. Nothing urban appears "near Dharashiv". | rec 0:00–0:12, 0:26–0:57 | S3 | Add a deterministic roadside dressing pass in `TileBuilder`: km stones (1 km and 200 m), utility-pole lines, guardrails on embankments and bridges, bushes. Vary vegetation scale, rotation and tint. Add a paved apron and driveway from every POI to the shoulder. Add field patches and a low distant-hill skyline. Check town frontage density near Dharashiv. The road network and its fingerprint stay unchanged. | E3 |
| V7 | **Road rendering artefacts:** a jagged shadow "comb" along the road edge, and lane paint missing over some near stretches. | rec 0:46 (left edge, yellow line gone) | S3 | Tune the sun shadow bias, normal bias and cascade blending. Give the markings a depth offset. Find the segment type that drops its markings. | E2/E3 |
| V8 | **The sky is a plain gradient** with no visible sun disc and no clouds. | rec throughout | S4 | Add a cheap sky shader with a sun disc, horizon haze and one scrolling cloud layer. Tie cloud cover to the weather (`overcast`). | E3 |
| V9 | **The mirrors show nothing.** The arms are modelled but there's no reflection. | rec 0:17–0:24 | S3 | Render the mirrors from SubViewport cameras at low resolution, scaled by preset: High/Ultra live at 30 Hz, Medium at 15 Hz, Low a static tint. | E3 |

## 2. Performance

| ID | Problem | Evidence | Sev | Fix | Phase |
|---|---|---|---|---|---|
| P1 | **Presets change only 4 viewport fields** (render scale, MSAA, mesh LOD, FSR2 vs bilinear). The world never reads the tier, despite a comment saying it does. | `settings_service.gd` `apply_graphics_tier` | S2 | Build a full tier table: shadows, draw distances per object class, vegetation density, traffic visible and physical counts, mirror rate, sky radiance size, upscaler. **Ultra = today's look, unchanged.** | E2 |
| P2 | **Sun shadows are the same on every tier:** 4 cascades, 4096 shadow map, 250 m. | `sky_controller.gd`; project defaults | S3 | Per tier: Low 2 cascades / 1024 / 80 m; Medium 2 / 2048 / 120 m; High 4 / 4096 / 200 m; Ultra unchanged. Vegetation stops casting shadows beyond a set distance on Low and Medium. | E2 |
| P3 | **Low and Medium use FSR2,** a costly compute pass on an iGPU. | same | S3 | Use FSR1 (or bilinear) on Low and Medium, then measure. | E2 |
| P4 | **Physics is 2–4 ms per 120 Hz step** against a 1 ms budget (vehicles-physics §9). That's about 4 steps per frame at 28 fps, so 8–17 ms of CPU per frame. | owner data, `project.godot` | S3 | Profile the step: Jolt, 24 traffic bodies, wheel raycasts. Reduce physical traffic per tier and let idle bodies sleep. **Keep 120 Hz**, because the handling is tuned to it. | E2 |
| P5 | **Hitches of 678 ms (about 3 s at 0:38–0:42) and 204 ms (0:46). The audio cuts out completely at the same moments** (24.5 s, 37.5–42.5 s, 49 s, 55.5 s; spectrogram). Traffic is already pooled (one MultiMesh plus 24 pre-made bodies), so the traffic-count change is a coincidence. | rec, owner data, `traffic_system.gd` | S2 | Measure first: `hitch_probe` and the benchmark record per-frame tile-streaming and traffic cost. Likely fixes: attach tiles over several frames within a time budget, build collision off the main thread, warm up shaders for all kit materials on the loading screen, and spread out the floating-origin rebase. Pass when no frame exceeds 50 ms after loading. | E1 (measure), E2 (fix) |
| P6 | **The sky's lighting is recomputed every 0.5 s,** because the sky colours change on every environment refresh. | `open_world.gd` `ENV_REFRESH`, `sky_controller.gd` | S3 | Measure. Change sky colours only when the change is visible, and set the radiance size per tier. | E2 |
| P7 | **The F3 numbers are misleading.** "Frame time" is the slowest process+render frame in the last second, without physics. "Physics time" is per step. "Memory" is always 0 in release builds, and the benchmark JSON's `memory_peak` is too. | `perf_hud.gd`; Godot 4.7.2 `main.cpp` | S3 | Show average and worst frame from `delta`, GPU time and CPU render time (viewport measure-render-time), and physics per frame. Hide Memory in release and write `null` to the JSON. | E1 |

Targets the owner accepted (iGPU, 1080p, exported release build, no recording, measured with `--bench-route`):

| Preset | Average fps | 1% low | Worst frame after load |
|---|---|---|---|
| Low | ≥ 60 | ≥ 45 | ≤ 50 ms |
| Medium | ≥ 45 | ≥ 30 | ≤ 50 ms |
| High | ≥ 30 | ≥ 24 | ≤ 50 ms |
| Ultra | no iGPU target; the look is unchanged; GTX 1660 ≥ 60 fps / 1% low ≥ 45 (D-4) | | ≤ 50 ms |

## 3. Gameplay and UX

| ID | Problem | Evidence | Sev | Fix | Phase |
|---|---|---|---|---|---|
| G1 | **The story opening never reaches the player.** The game drops you on the highway with "No route": no Datta hand-over, no *Pehla Load* prompt, no objective. The how-to-play guide promises that opening. | `sim_host.gd` `new_career` runs `StartStory` directly on the world, and before the open world exists, so its events (quest_started, chapter_started, dialogue_opened) are thrown away. rec 0:00–0:57 | S2 | Emit the start events once the open world is ready: a chapter card, the objective, and the journal hint. Show which key opens the journal and the jobs board. Add a first-run controls tutorial as part of *Pehla Load*. | E1 (events), E5 (tutorial) |
| G2 | **The HUD is a debug table.** There are two panels and two different control-hint lists. Developer rows ("Physics model: Custom truck model", "Surface") are shown. The "Road" label is broken over two lines as "Roa / d". The ui-ux-plan HUD items are missing: fuel, warning lamps, indicators, nav strip, mini-map, contract and ETA, fatigue. | rec 0:00 | S3 | E1: fix the label, keep one hint line, move the developer rows to F3. E5: redesign the HUD with a speedometer and RPM dial cluster, fuel and lamps, a nav strip and mini-map, a contract card, a compact time and weather chip, and hints only during the tutorial or on F1. | E1/E5 |
| G3 | **There's no free look** with mouse, keys or gamepad. | `chase_camera.gd` has no look input | S2 | Mouse look in the cab and chase views. Hold-to-look keys (default ones that don't clash) and right-stick look. Auto-recentre after a pause while moving. Sensitivity and invert-Y settings. Clamped yaw and pitch in the cab so you can look out of the side windows and at the mirrors. | E1 |
| G4 | **The OS cursor is always visible** while driving. | rec 0:00–0:57 | S3 | Capture the cursor while driving. Release it for the pause menu, map, screens and toasts. | E1 |
| G5 | **Toasts sit top-right on top of F3, and "Dismiss" needs the mouse while driving.** This breaks ui-ux-plan rule 6 (no mouse while moving). | rec 0:20–0:24 | S3 | Stack toasts at top-centre. They already auto-dismiss; add a key to dismiss and keep them clear of F3. | E1 |
| G6 | **Missing truck controls:** no indicators, hazards, headlight toggle (the headlights are automatic), wipers or cruise control. | `input_setup.gd` | S3 | Add the actions, HUD lamps, settings rows and Hindi labels. | E5 |
| G7 | **The gear readout shows N during every shift,** even at 39 km/h. | rec 0:09–0:11 | S4 | While a shift is in progress, show "4→5" (target gear) instead of N. | E5 |
| G8 | **The third camera looks straight down from 45 m,** which isn't much use for driving. | rec 0:25–0:28 | S4 | Replace it with a far/high chase view. Keep a top view for parking only. | E5 |

## 4. Audio

| ID | Problem | Evidence | Sev | Fix | Phase |
|---|---|---|---|---|---|
| A1 | **A steady, loud tone at about 550–650 Hz runs through the whole clip,** whatever the rpm (1,200–2,700). That matches the "harsh buzz". | spectrogram of the recording | S3 | Find its source: the rendered engine bank, a synth layer, or the music drone. Then remove or filter it. | E4 |
| A2 | **Total audio drop-outs during hitches** (P5). | spectrogram | S2 | Fix P5. If drop-outs remain, enlarge the generator buffer (0.12 s now) and move the synth layers to loops that play on the audio thread. | E2 |
| A3 | **Diesel engine** (replaces the item A synth acceptance). The owner's decision: a CC0 recording if one can be found, otherwise a code-generated sound. | first search of GitHub, PyPI and npm: no verified CC0 diesel recording yet. The ATS/ETS mod extracts on GitHub have no licence and can't be used. | S3 | Keep searching in E4. A recording goes into the existing bank format (on/off loops at steady rpm, `RecordedEngineBank`). Otherwise, rework `tools/audio/render_engine_banks.py`: low-passed firing pulses, a correct low fundamental, intake and exhaust resonances, no fixed tone. | E4 |
| A4 | **The radio clashes with the engine.** | owner | S3 | A radio EQ (band-limited "speaker" colour) on the Music bus, with gentle sidechain-style ducking against engine load. | E4 |

## 5. Repository and process

- R1: the 19 MB recording is in the repo root on main (the upload commit). Its future (keep, move or delete) is the owner's decision.
- R2: this recording shows only driving. The map, job board, garage, dealer, dhaba and fuel stops, night, rain and the menus still need a look (a second recording or screenshots) before E5.
- New UI strings (F3, free look, controls) get Hindi drafts for the owner's review, as before.

## 6. Owner's performance notes (verbatim copy, 2026-12-01)

Test environment: integrated GPU. Route: Solapur – Dharashiv – Sambhajinagar. Recording length: 46.7 s (Ultra).

| Metric | High (iGPU) | Ultra (iGPU) | Delta |
|---|---|---|---|
| FPS | 28.0 | 25.0 | -3.0 (-10.7%) |
| Frame time (ms) | 38.2 | 40.7 | +2.5 ms (+6.5%) |
| Physics time (ms) | 4.3 | 2.1 | -2.2 ms |
| Draw calls | 238 | 225 | -13 |
| Objects drawn | 718 | 702 | -16 |
| Video memory (MB) | 324.9 | 373.9 | +49.0 (+15.1%) |
| Memory (MB) | 0.0 | 0.0 | disabled in release |

Ultra during the recording:

| Metric | Typical | Min | Max |
|---|---|---|---|
| FPS | 11–17 | 6 | 23 |
| Frame time (ms) | 63.8–121.3 | 44.8 | 678.1 |
| Physics time (ms) | 2.0–3.5 | 2.0 | 31.8 |
| Draw calls | 151–247 | 151 | 247 |
| Objects drawn | 592–761 | 592 | 761 |
| Video memory (MB) | 365.4–365.5 | | |

Spikes:

| When | Event | Details |
|---|---|---|
| 0:38–0:42 | freeze | 6 fps, 678.1 ms |
| 0:45 | physics spike | 31.8 ms |
| 0:46 | hitch | 9 fps, 204 ms, traffic count changes (30) |

## 7. Phases (agreed 2026-12-01; this audit adds items to each)

- **E1, measure and quick wins:** P7 F3 fixes; G3 free look; G4 cursor; G5 toasts; G1 story-start events; G2 HUD clean-up; V1 colour export and V2 sRGB flag (cheap and very visible, so brought forward). Then the owner runs the benchmark on all 4 presets plus `hitch_probe`.
- **E2, preset scaling and hitches:** P1–P6, A2, V5 density, V7 shadow artefacts.
- **E3, visuals:** V2 variation, V3 cockpit, V4 traffic models, V6 world dressing and POI aprons, V7 markings, V8 sky, V9 mirrors; asphalt texture and normal map with roughness about 0.9, varied greens for trees.
- **E4, audio:** A1, A3, A4.
- **E5, HUD and UX completion:** G2 redesign, G6, G7, G8, the first-run tutorial (G1), and the screens from R2.

## 8. E1 status (2026-12-01)

Owner decisions: free look has both modes (always-on mouse look by default, "hold right button" in Settings › Controls); the root screen recording is deleted; the new strings ship with **draft Hindi, pending the owner's review** (`tools/loc/rows/stage8_e1.py`).

| Item | Done in E1 |
|---|---|
| P7 | The F3 overlay measures frame time itself over a one-second window (average and worst), shows GPU and CPU render time (viewport render-time measurement, on only while F3 is shown), the slowest physics step and physics steps per frame, plus the open world's streaming and traffic cost. Memory is shown in debug builds only. `--bench-route` now writes `static_mem_peak_mb: null` in release, `video_mem_peak_mb`, stream/traffic maxima and an `igpu_target` / `meets_igpu_target` verdict (section 2 targets, including no frame over 50 ms). `PERF_FRAME_MS` / `PERF_PHYSICS_MS` are retired. |
| G3 | `ChaseCamera` free look: mouse, numpad 4/6/8/2 (rebindable) and the right stick. The cab view clamps the head turn to ±150° yaw and −55°/+40° pitch; the chase view orbits the truck. The view eases back about 1.5 s after the last look input while the truck moves; in hold mode it springs back when the button is released. Sensitivity (25–200 %) and invert-Y are saved in the new `controls` settings section. The top view doesn't look around. |
| G4 | `DriveMouse`: the cursor is captured while mouse look is active, hidden otherwise while driving, and visible in the pause menu, on the map, in photo mode, on every screen and when the window loses focus. |
| G5 | Toasts stack top-centre. Delete (rebindable "Dismiss notification") closes the newest one. |
| G1 | `SimHost.new_career` keeps the Chapter 1 opening events and the open world emits them once the road is on screen, so the chapter card and the journal hint for Datta's call appear. |
| G2 | One control-hint line (the world HUD's). The physics-model and surface rows show only with F3. The key column of every `KeyValueRow` no longer wraps ("Roa / d"). |
| V1 | `export_glb._mat` builds a Principled BSDF (Base Color, plus roughness and metallic by material family). The 18 shipped samples were re-exported; `truck_greybox` was replaced in Stage 6 and isn't shipped. `validate_asset` now rejects an untextured material with Blender's untouched defaults (0.8 grey, roughness 0.5). |
| V2 | The terrain material sets `vertex_color_is_srgb`. |
| R1 | The 19 MB root screen recording is removed from the tree (it stays in history). |

**Next (owner):** run `--bench-route` on Low, Medium, High and Ultra, plus `hitch_probe`, ideally on the iGPU and on a dedicated GPU, with a second run in the same session to test the shader-compile theory. Then review the draft Hindi in the PR. E2 starts from those numbers.

## 9. E2–E5 status (2026-11-29)

| Phase / Item | Summary |
|---|---|
| **E2** (`P1–P6`) | `GraphicsProfile` scales shadow distance/cascades/atlas, per-class draw distances, tree shadows, sky radiance size (`Sky.RADIANCE_SIZE_128` on Low/Medium, `256` on High/Ultra), traffic physical count/density, and mirror resolution/rate while keeping **Ultra** identical to pre-E2 reference values. `TileBuilder` skips redundant terrain vertex tangent generation, builds deterministic POI gravel aprons, and places IRC:35 lane dashes (`6 m + 9 m` gap) plus deterministic roadside props. `WorldStreamer` / `WorldTile` split and unload over frames without altering `PINNED_NETWORK_FINGERPRINT` or `PINNED_RELIEF_SHA256`. |
| **E3** (`V2–V9`) | `TruckMaterials.paint` adds automotive clearcoat (`0.45`, roughness `0.34`). `tools/blender/traffic_vehicles.py` exports 7 contoured Indian traffic GLBs (`car_hatch`, `auto_rickshaw`, `two_wheeler`, `bus_state`, `truck_tenwheel`, `tractor_trolley`, `bicycle`) with `256×256` albedo/ORM/emission palettes (`0` validation errors across all `68` GLBs); `TrafficSim` / `TrafficSystem` add `van` + `tractor` classes, cane-season boosts, lane weave, spinning wheels, clearcoat body palettes, and brake-light glow. `TruckVisual` adds moving dashboard needles, cab-view glazing/pillar backface culling, and dual mirror glass planes; `CabMirrorRig` drives live `SubViewport` planar mirrors in `Mode.CAB` (30 Hz Ultra/High, 15 Hz Medium, static glass on Low). `SkyController` adds horizon warm scatter, procedural clouds, twilight glow, and night starfield. |
| **E4** (`A1, A3, A4`) | `tools/audio/render_engine_banks.py` renders multi-harmonic diesel banks with crank-order jitter, turbo compressor whistle, intake/mechanical clatter, and off-throttle overrun (`145` `.ogg` loops, `0` `--check` flags); `EngineSynth` adds mechanical valve-train clatter, exhaust-pulse resonance, and boost hiss. `tools/audio/render_music.py` synthesises plucked tumbi/tanpura/bansuri/dholak acoustic envelopes across all `7` regional tracks; `MusicDirector` applies cab-speaker `AudioEffectEQ6` + subtle stereo pan in `Mode.RADIO` and responds to truck RPM/speed load (`AppRoot` feeds live ratio). |
| **E5** (`G1, G2, G6, G7, G8`) | `HudGaugeCluster` (`_draw()` speedometer + RPM dials with eco/redline bands, fuel/air/fatigue bars, and cab telltales) and `HudMiniMap` (heading-up corridor/route/POI radar) replace raw table clutter on `DrivingHud` / `WorldHud`; `Powertrain.shift_from_gear` + `DrivingHud.gear_view_model` show `"4→5"` during shifts (`G7`). `InputSetup` / `TruckControls` / `TruckBody` add self-cancelling indicators (`[` / `]`), hazards (`0`), headlight modes (`B`), wipers (`X`), cruise control (`=`), and `F1` controls toggle (`G6`, `G2`), with full `left_hand` / `right_hand` accessibility preset coverage. `WorldHud` + `OpenWorld` add the active contract/ETA card and contextual *Pehla Load* (`ch1_pehla_load`) tutorial prompts (`G1`). `ChaseCamera` widens cab FOV to `69°`, adds `FAR_CHASE`, and restricts `TOP` to parking speeds or yards (`G8`). `33` EN + draft HI keys added via `tools/loc/rows/stage8_e5.py`. |

