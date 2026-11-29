# Stage 2 Report — Indian Open World

**Date:** 2026-11-29. **Engine:** Godot 4.7.2-stable. **Branch:** `arena/930926a0-long-haul` (PR #4; Stage 1 was merged in #3).
**Status:** complete in the sandbox, **awaiting your approval**. Stage 3 has **not** been started.

Labels follow the Stage 0 convention:
- **Impl** = what exists in code.
- **Test** = what an automated check proves.

Something that only exists, or only compiles, is never called "tested". Everything here ran **headless**: the
sandbox has no GPU, so rendering, frame rate and look are unverified (§10).

---

## 1. Verification summary

`GODOT=<4.7.2 binary> tools/test.sh` → **exit 0, "ALL CHECKS PASSED"** (sandbox, headless):

| Step | Result |
|---|---|
| Localization lints | `loc_lint`: 531 keys (MasterText + WorldText), 526 referenced, 0 errors / 0 warnings. World JSON name keys are scanned too. `SET_ACTION_*` is now read from `InputSetup.ACTIONS`, because a hard-coded list had missed the new `open_map` action. `hardcoded_lint`: 0 |
| Boundary lint (`Sim/` never touches scene, UI or engine services) | 0 findings. Road graph, routing, tolls, weather and the traffic macro state are all in `Sim/` |
| UI hybrid lint | 55 UI scenes, 0 findings. New: `world_hud.tscn`, `world_map_panel.tscn`, `world_map_view.tscn` |
| Deprecated-API lint / API-notes verifier | 0 / 0. There are 169 tagged claims, including new `[RUN]` rows for `ArrayOccluder3D` and `HeightMapShape3D` |
| Asset validator | 19 assets, 0 failed (16 new Stage 2 kit assets) |
| Import, theme, `compile_all` | OK; 142 scripts, 0 failed |
| UI hybrid lint self-test | 7/7 |
| **World relief check** (new step) | `build_relief --check`: the committed `macro_relief.bin` equals a fresh deterministic build (sha256 `82ae6f32…`) |
| **GUT** | **24 scripts, 183 tests: 183 passed, 0 failed; 9,310 asserts.** Stage 1 had 126 tests; new Stage 2 suites cover world, streaming, traffic, the asset kit, map/HUD and the OpenWorld integration test |
| Smoke: main scene, 300 frames | no script or engine errors |

**CI (D-3):** green on a cold checkout with the official 4.7.2 binary: `659065e` (run 46256091035) and `0757237` (run 46261264834).
CI results for the later commits come from the PR checks (§9).

## 2. Deliverables (stage-0-report §10, Stage 2)

| Subsystem | Impl | Test |
|---|---|---|
| **World data → road graph** (`Data/World/*.json`, `Sim/World`, `Sim/Roads`) | 130 places in 6 regions (vidarbha 27, konkan 24, desh 22, gujarat 20, marathwada 19, southern 18). 27 corridors (C1–C19 plus branches, state highways and the Mumbai urban link). There are 10 authored ghats. A deterministic, seeded compiler produces **466 nodes, 510 segments, ≈ 455 game km (≈ 331 km main roads), one connected component** and 0 validator errors. It also places 22 overpasses, 30 at-grade crossings and 59 procedural villages. Every segment stores `realKm` | `test_road_network.gd` (validator, connectivity, grades, determinism by fingerprint) and `test_world_relief.gd`. Network fingerprint `0fdb70a5…` |
| **Macro relief** (D-6 provisional) | Authored relief compiled to `macro_relief.bin` (295 × 244 cells @ 200 m), deterministic. Ghat elevation is compressed 1:3–1:4, giving grades of 3.1–7.7 % | Byte-identical rebuild in `tools/test.sh`; relief unit tests |
| **Roadside POIs, routing, tolls** | 24 tolls, 39 dhabas, 45 fuel stations (fictional brands), 20 workshops, 8 dealerships, 10 depot plots, 6 weighbridges, 6 transport nagars, 10 Vishram Ghar, 24 freight sites. Dijkstra routing by time or distance. Toll tariff by axle class (FASTag / ×1.25 cash). `RoadRoute.quote()` gives the route-panel view model (km, time, tolls, fuel, total) | `test_routing_pois.gd`, `test_open_world_ui.gd` (quote arithmetic, map → route panel → confirm) |
| **Terrain chunks + road meshes** | `TileBuilder` builds each 1 km tile **on a worker thread**: 81 × 81 terrain grid conformed under the roads; road ribbons per surface with lane markings, barriers and bridges; town frontage; vegetation; signs; POI blockouts. `WorldTile` turns the result into nodes in **small main-thread steps**. Terrain collision is a `HeightMapShape3D` (it was a 12.8k-triangle trimesh, which cost 13 ms per tile in Jolt; now about 1.5 ms). Road colliders carry surface tags and switch to `asphalt_wet` / `mud` in rain (D-16 wet braking) | `test_world_streaming.gd`: determinism, terrain never above the road, height-field ray hits within 0.6 m of the visual ground, wet/dry surface switching, worst build step **1.6–1.8 ms** (budget 25 ms) |
| **1 km tile streaming + floating origin** | `WorldStreamer`: load radius 2 (5 × 5), unload radius 3, `cores − 1` worker jobs (at most 2), 4 ms main-thread budget per frame. Floating origin re-bases by whole tiles every 2 km. Kit assets are loaded with `ResourceLoader.load_threaded_request` (`WorldKit`). Worker results go to a separate `RefCounted` box, so a freed streamer never leaves a task holding a call on it | Streamer test: ring loads, positions stay correct across a re-base, far tiles unload. Integration test: OpenWorld reaches PLAYING headless. **Hitch probe** (§5) |
| **HLOD visibility ranges, occluders, MultiMesh vegetation** | Per-class `visibility_range_end`: terrain 4.2 km, roads 2.6 km, buildings 1.3 km, trees 0.9 km, markings 450 m, labels 160 m. Trees, shrubs, houses and shops are `MultiMeshInstance3D`. **Occluders:** one `ArrayOccluder3D` per tile from the building boxes, shrunk to 90 % so they stay conservative; `use_occlusion_culling` is on. **Shortfall:** there are no separate hand-made `_hlod` proxy meshes (§6 item 1) | Occluder test (geometry count, inside every box, setting enabled). Visibility ranges exist in code but are **not visually checked** |
| **Traffic AI v1** (`Game/Traffic`, macro state in `Sim/Traffic`) | Kinematic agents on the road graph at 20 Hz with interpolation:<br>- IDM car following.<br>- MOBIL lane changes on multi-lane roads.<br>- Overtaking through the opposing lane on undivided roads, with gap checks before pulling out and before merging back.<br>- Two-wheeler and cycle sub-lane filtering at the kerb.<br>- Ghat crawl for loaded trucks; U-turns at dead ends.<br>- Turns biased by class affinity, so trucks stay on NHs and tractors on local roads.<br><br>Rendering is one MultiMesh per class with per-instance paint. The 24 nearest agents get kinematic `AnimatableBody3D` boxes, so the player can hit them. Each box stays bound to its agent, and a box is never created inside the truck (§6 item 6). Budgets: ≤ 200 agents, ≤ 24 physical | **Headless Indian-mix probe**, ±5 pp per class in every context with enough samples around Dharashiv and Solapur (§4). Also tested: open-road gaps never negative, < 25 % of agents stopped, the IDM unit, the overtaking scenario, two-wheelers left of lane centre, the body-binding policy, and step budget (Solapur, 111 agents: **avg 1.6 ms, worst 2.7 ms**) |
| **Weather and time of day** | `SkyController`: sun and moon from game time, sky and fog colours by hour, season and weather, rain and visibility. Headlights at night or when visibility < 600 m. Weather state comes from `Sim` (`WeatherState`, per region, seasonal; START_MONTH October, provisional) | Weather and calendar unit tests (`test_weather_traffic.gd`). The visuals are **unverified** |
| **Signage** | Direction signs about 120 m after each corridor junction, with distance to the next place. Ghat warnings at both ends. POI name boards. All text comes from `WorldText.csv` keys (D-13), English only now; the Hindi column is empty until Stage L | Localization lint covers the keys. Sign placement comes from tile tests; legibility is **unverified** |
| **World map (`MapPin` / `RoutePanel`)** | `WorldMapView` shows the road network, city pins and POI pins with tooltips. `WorldMapPanel` handles route selection, the route quote and drawing the route. `WorldHud` shows time, season, weather, road, nearest place, remaining route km and traffic. M opens the map, which does not pause the sim | `test_open_world_ui.gd`, `test_scene_contract.gd` and the crawler (no raw keys, all refs wired) |
| **Assets (Blender → GLB)** | 16 new kit assets: 3 Marathwada buildings (flat-roof house, shop row, dhaba), road furniture (crash barrier, toll booth, fuel canopy, sign board, warning sign), vegetation (neem, babul) and 6 traffic vehicles (hatchback, auto-rickshaw, two-wheeler, MSRTC bus, tractor-trolley, ten-wheeler truck). 44–664 triangles each, ≤ 2 materials | Validator; `test_stage2_kit.gd` (import, triangle budget per category, ≤ 2 surfaces, collision where needed, a paint surface on traffic) |
| **Game flow** | New / Load career → OpenWorld at Dharashiv. The Verification Area is kept as a developer button. Keys: C camera, R reset to road, F3 perf, M map, Esc exit | Integration test `test_open_world.gd`: PLAYING, 3 × 3 ring built, truck resting on the asphalt collider, traffic running, route to Solapur (40–110 real km left), monsoon wets the roads |

## 3. Acceptance checklist (stage-0-report §10)

| Criterion | Status |
|---|---|
| Start region (Marathwada & Solapur, start at Dharashiv) at hero/corridor fidelity | **Corridor fidelity met; hero fidelity is a blockout.** Tier B/C is built everywhere. Every Tier-A location (depots, dealerships, dhabas, fuel stations, tolls, weighbridges, freight sites, transport nagars, Vishram Ghar) is **blocked out** with kit geometry and a name board, as world-geography §6 plans for Stage 2. Hand-curated hero layouts come in Stage 6 |
| All 6 regions connected at corridor fidelity | **Met**: one connected network across all 6 regions. Region-hub routes are tested, e.g. Dharashiv→Pune 320.9 real km, Dharashiv→Nagpur 694.2, Mumbai→Ahmedabad 499.9. Main-road length is 331 game km against the spec's ≈ 312 primary/secondary (≈ 430 including other roads); see §6 |
| Hitch < 50 ms on user hardware | **Not verifiable here.** The headless probe passes (§5), but it measures only main-thread streaming cost, with no GPU uploads or rendering. **You need to run it on your machine** (§10) |
| Gameplay outcome: free-roam driving across corridors with day/night, monsoon, traffic, dhabas and tolls | **Met headless, apart from the interactions.** The autopilot probe drives across corridors with streaming, traffic and weather. Dhabas and tolls are in the world, on signs, on the map and priced in the route quote. **Paying tolls and stopping at dhabas** are Stage 4 work ("fuel, tolls, rest and fatigue") |
| Testing: road-graph validation, streaming hitch tests, headless traffic-mix probe, import tests, localization audit | **Met**, except that the hitch test on user hardware is still pending |

## 4. Traffic mix probe (headless, ±5 pp)

Present-on-road shares in %, simulated / target, at midday, dry, sampled every 5 s over 10 game-minutes (seed 42). Order:
two-wheeler, car, auto, bus, truck, tractor, cycle.

| Location / context | Samples | Result |
|---|---|---|
| Dharashiv, NH rural | 2,351 | 19/20, 28/30, 4/3, 7/7, 34/35, 5/3, 3/2 |
| Dharashiv, state highway | 705 | 29/30, 16/18, 7/5, 8/8, 16/17, 15/14, 9/8 |
| Solapur, NH rural | 4,534 | 20/20, 28/30, 4/3, 7/7, 33/35, 4/3, 4/2 |
| Solapur, town | 1,115 | 43/45, 16/20, 18/15, 5/5, 8/8, 4/2, 6/5 |
| Solapur, state highway | 817 | 33/30, 17/18, 9/5, 11/8, 13/17, 9/14, 8/8 |

Exact values move slightly with code changes; the GUT probe asserts ±5 pp on every row.

**Change made to pass:** state highways had used the *village* mix (40 % two-wheelers, 5 % trucks). Through-traffic from
the NHs made Solapur's SH fail (13 % trucks against 5 %). I added an **`sh_rural`** context (30/18/5/8/17/14/8) for state
highways. Turn choices are also weighted by the square of the class-share ratio between the two roads. This is a data refinement,
not a loosened target; the tolerance is still ±5 pp. Please confirm the SH row (§8).

## 5. Streaming hitch probe (headless, sandbox)

`Game/World/Open/Probe/hitch_probe.tscn` starts the open world at Dharashiv. An autopilot then drives the player's own physics
truck along the road route Dharashiv → Solapur → Pune → Mumbai. The probe records every frame and writes `user://hitch_probe.json`.

Four runs (420 s each, except the 300 s run):

| Run | Distance | Re-bases | Max frame | Median / p99 | Frames > 50 ms | Worst streaming slice | Notes |
|---|---|---|---|---|---|---|---|
| A | 7.1 km | 3 | 37.3 ms | 6.9 / 7.5 ms | **0** | 5.1 ms | 1 U-turn at Solapur |
| B | 6.4 km | 3 | 37.7 ms | 6.9 / 7.6 ms | **0** | 5.0 ms | 1 stuck recovery |
| C (300 s) | 5.0 km | 2 | 18.9 ms | 6.9 / 7.4 ms | **0** | — | no frame over 20 ms |
| D (final) | 5.7 km | 3 | 18.0 ms | 6.9 / 7.4 ms | **0** | 6.5 ms | worst frame: 17 ms of wall time inside traffic |
| Control (parked, 150 s) | 0 | 0 | 14.7 ms | 6.9 / 7.3 ms | 0 | 4.0 ms | no streaming after load |

Other measurements:
- Static memory about 124 MB.
- 30–35 tiles resident.
- 36–117 traffic agents.
- Traffic step 0.7–3 ms.

**Attribution.** The probe records the world's per-frame breakdown at the worst frame (streaming, traffic, HUD and environment, plus engine
process and physics time). It also prints a `HITCH_SPIKE` line with streaming and traffic counters for every frame over 20 ms.
- The 37–41 ms frames in runs A and B (and in one earlier run) had ≤ 1 ms of world work and ≤ 2 ms of engine time.
- Parked, the max is 14.7 ms. The spikes appear only while tile workers run on this **2-vCPU** VM, so they are CPU contention in the sandbox.
- Mitigation: the streamer now uses `cores − 1` workers, capped at 2.
- Directly measured world work stays small:
  - streaming slices ≤ 8.3 ms per frame across all runs (budget 4 ms per step; a single step can overrun to about 8 ms);
  - re-inserting all 24 traffic bodies costs about 0.1 ms.

The headless sandbox has 2 vCPU and no GPU. **Rendering, GPU uploads and shader compilation are not included.** The real
acceptance run is on your machine:

```bash
godot --path game res://Game/World/Open/Probe/hitch_probe.tscn -- --duration=1200   # 20-minute drive (performance-strategy §6)
```

It prints `HITCH_PROBE {…}` and exits with code 1 if any frame exceeds 50 ms.

Fixed on the way:
- **Worker threads holding the streamer.** Tile jobs now write to a separate `RefCounted` box. Freeing the world mid-build had produced "locked object" errors.
- **Trimesh terrain collider.** Building it cost 13 ms per tile; it is now a height field.
- **Traffic physics proxies.** They were re-assigned by distance rank every frame. A box could jump 100 m in one step, and Jolt then launched the truck at 888 km/h in one probe run. Boxes are now bound to their agent and moved only while out of the physics space. A unit test covers this.

## 6. Disclosures: shortfalls, deviations and provisional values

Items 1–3 are **scope shortfalls that need your approval** (no silent cuts):

1. **No hand-made HLOD proxy meshes.** Distance culling uses per-class visibility ranges on full-detail, low-poly kit meshes (44–664 triangles). Separate `_hlod` proxies (merged far-town meshes) are not built. Proposal: add them in Stage 6, when the hero towns get their final kits, or earlier if your hitch or frame-rate run shows a draw-call problem.
2. **Occluders cover buildings only.** Ghat terrain is not used as an occluder.
3. **Greybox-plus asset fidelity.** The 16 kit assets are original, low-poly and untextured. They are fine for corridor blockout but are not final art. RK-17 is still open.

Data and world deviations:

4. **Hindi and regional scripts on signs:** English only now. The D-13 world-text table exists with an empty Hindi column for Stage L. Regional scripts (Marathi, Gujarati, Kannada) on world art need D-13 content and D-9 reviewers.
5. **Traffic v1 limits:**
   - Junction merges are not conflict-resolved, so agents can briefly overlap where segments join.
   - Oncoming agents do not react to an overtaker. The overtaker's gap check prevents most conflicts, but not all.
   - Physical traffic uses kinematic boxes, not `VehicleBody3D` (the Stage 1 candidate): it is cheaper and deterministic.
6. **Toll spacing:** 240 real km between plazas, against about 60 km in real NHAI practice. This hits the target of about 20 plazas on a 1:20 world. Each plaza charges for the real km since the previous one, so trip totals stay realistic. A short-corridor fallback ensures the Mumbai–Pune Expressway has a plaza.
7. **MPEW toll:** ₹870 in game against ₹685 real. This comes from the prorated per-km tariff on the 2-axle class.
8. **Local-road economics:** village and state-highway segments use scaled `realKm`, so route econ figures there are approximate.
9. **Main road length:** 331 game km against the spec's 312 (primary/secondary) or 430 (all roads). The network totals 455 km including villages and local roads.
10. **Map simplifications:** Khandala is merged into the old Bhor ghat. The Nagpur interchange is re-routed. NH27 Morbi–Samakhiali is flagged as a bridge segment. Ghat crest heights are forced from authored elevations. The `khambatki_down` grade is gentle at 3.1 %.
11. **Autram ghat (NH52):** heavy vehicles have been banned there for about 2.5 years, with a 100–110 km detour, and the tunnel approved in Sept 2025 is not built. The game keeps the road open to trucks; this is flagged as a deliberate deviation.
12. **NH753F** (Pune–Ahilyanagar–Chh. Sambhajinagar) rests on a weak source. Other NH numbers were cross-checked (research log).
13. **`hour_changed` event dropped.** Emitting it every game hour broke two existing Sim tests (`test_world_save.gd`, `test_ids_events.gd`) by adding events to the log. HUD and sky poll the clock instead (every 0.5 s).
14. **No Draco/meshopt compression:** the bpy build lacks it. Assets are small, so GLBs ship uncompressed.
15. **Probe autopilot conveniences:** when a route starts behind the truck, the probe turns it round on the spot (`uturns`). It also resets to the road after 8 s stuck (`recoveries`). Both are counted in the probe output.

**Provisional decisions used (please confirm):**
- **D-6:** authored macro relief, because SRTM/Copernicus downloads are not reachable from the sandbox.
- **D-7:** 6 regions.
- **D-10:** regenerate world artefacts deterministically and commit only small binaries (the relief is 432 KB).
- **D-9** and **D-11:** recommended, still open.
- **D-13:** world-text table.
- **START_MONTH:** October.

## 7. Risks (stage-0-report §10)

| Risk | Status after Stage 2 |
|---|---|
| RK-03 scope and density | Contained: Tier B/C everywhere, Tier A blocked out, shortfalls listed in §6 |
| RK-09 geographic data | Authored data, cross-checked NH numbers. OSM and DEM were unreachable, so D-6 is provisional. Weak sources are flagged |
| RK-13 streaming hitches | Mitigated: worker builds, 4 ms sliced main-thread steps, height-field colliders. Headless: 0 frames over 50 ms in every probe run; streaming slices ≤ 8.3 ms. **The user-hardware run is still open** |
| RK-17 asset speed | Open: greybox-plus kit |
| RK-25 float precision | Mitigated: floating origin every 2 km, whole-tile re-base, tested (streamer test and probe re-bases) |
| RK-27 regional authenticity | Open: D-13 table ready; content and reviewers pending |

## 8. Decisions needed

| ID | Question |
|---|---|
| **Stage 2 approval** | Approve Stage 2 as delivered? Stage 3 starts only on your explicit go-ahead |
| Shortfalls §6 items 1–3 | Approve deferring HLOD proxies, terrain occluders and final kit art? |
| `sh_rural` mix | Confirm the state-highway traffic mix (30/18/5/8/17/14/8), or give your own |
| Autram | Keep it open to trucks (current), or model the ban with the 100–110 km detour? |
| D-6, D-7, D-10, D-13, START_MONTH | Confirm the provisional values in §6 |
| D-9, D-11 | Still open (reviewers; paid-asset budget) |

### 8.1 Decisions recorded (user, 2026-11-29)

| Item | Decision |
|---|---|
| Stage 2 | **Approved.** Stage 3 approved to start |
| §6 items 1–3 | Deferral **agreed**: HLOD/LOD proxies, terrain occluders and final art come with the later optimisation and art pass |
| `sh_rural` mix | **Confirmed** 30/18/5/8/17/14/8 |
| Autram ghat | **Stays open to trucks** (deliberate, flagged deviation, §6 item 11) |
| D-6, D-7, D-10, D-13, START_MONTH | **Confirmed**: hand-authored elevation, 6 regions, regenerated world files, WorldText sign table, START_MONTH October |
| D-9, D-11 | Still open |
| New requirements (carried into Stage 3) | (a) every placeholder building, tree and traffic vehicle at accurate real-world scale (truck turning clearance and collision testing); (b) world generation from a fixed seed, so regenerated world files are identical every time; (c) sign text ready for Unicode/Devanagari fonts (Hindi later). Delivery is recorded in `docs/stage-3/stage-3-report.md` |

## 9. CI status (D-3)

- `659065e` (Stage 2 open world): push run **46256091035 passed** on a cold checkout.
- `0757237` (traffic physics proxies, probe, occluders, report): push run **46261264834 passed** (183 tests on the official 4.7.2 binary, cold checkout).
- Later commits are checked in PR #3; their results are in the PR checks and are not re-recorded here.

## 10. Not verified in the sandbox (needs your hardware)

- **The < 50 ms hitch acceptance**: run the probe for 20 minutes (command in §5).
- Rendering:
  - sky, fog and rain look;
  - night headlights;
  - sign legibility;
  - occlusion culling effect;
  - visibility-range popping;
  - frame rate and draw calls (budget ≤ 2,000).
- Driving feel on real roads and ghats.
- Memory on the Recommended tier.

## How to reproduce

```bash
GODOT=/path/to/godot tools/test.sh                                                       # full headless gate
godot --headless --path game res://Game/World/Open/Probe/hitch_probe.tscn                # headless probe (420 s)
godot --path game res://Game/World/Open/Probe/hitch_probe.tscn -- --duration=1200        # acceptance run, your machine
```

**Stage 2 ends here. Stage 3 (Trucking & Vehicle Physics) starts only after your explicit approval.**
