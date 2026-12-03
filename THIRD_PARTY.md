# Third-party register

Every external library, font, asset, skill and data source in this repository
(`docs/production/asset-repository-plan.md` §1 rule 3). Integration status:
*integrated* (in the game or toolchain), *tooling* (development only, not shipped),
*reference* (not in the repo or build).

| Name | Location | Source | Author | Licence (SPDX) | Version / pin | Acquired | Modifications | Attribution | Status |
|---|---|---|---|---|---|---|---|---|---|
| Godot Engine | built from source (not committed) | https://github.com/godotengine/godot | Godot Engine contributors | MIT | 4.7.2-stable `ed1daf0` | 2026-11-29 | None | "Godot Engine" licence text in credits (Stage 7) | integrated (engine) |
| GUT (Godot Unit Test) | `game/addons/gut/` | https://github.com/bitwes/Gut | Tom "Butch" Wesley and contributors | MIT | v9.7.1 `aeb5d4f` | 2026-11-29 | None (Godot `*.uid` files added) | `game/addons/gut/LICENSE.md` | tooling (excluded from exports) |
| Anonymous Pro (bundled with GUT) | `game/addons/gut/fonts/AnonymousPro-*` | via GUT | Mark Simonson | OFL-1.1 | as in GUT v9.7.1 | 2026-11-29 | None | `game/addons/gut/fonts/OFL.txt` | tooling |
| Courier Prime, Lobster Two (bundled with GUT) | `game/addons/gut/fonts/` | via GUT | not stated in the addon | **Unverified**: upstream GUT ships no licence text for these two (generally published under OFL-1.1) | as in GUT v9.7.1 | 2026-11-29 | None | — | tooling only. **Open item:** confirm the licence, or strip `game/addons/gut/` from release exports (planned anyway, Stage 7) |
| Noto Sans | `game/Assets/Fonts/NotoSans-Variable.ttf` | https://github.com/google/fonts (`ofl/notosans`) | The Noto Project Authors | OFL-1.1 | v2.015, blob `7557504` | 2026-11-29 | None (renamed file) | `game/Assets/Fonts/OFL-NotoSans.txt` | integrated |
| Noto Sans Devanagari | `game/Assets/Fonts/NotoSansDevanagari-Variable.ttf` | https://github.com/google/fonts (`ofl/notosansdevanagari`) | The Noto Project Authors | OFL-1.1 | v2.007, blob `163f04b` | 2026-11-29 | None (renamed file) | `game/Assets/Fonts/OFL-NotoSansDevanagari.txt` | integrated |
| Noto Sans Math (arrows subset) | `game/Assets/Fonts/NotoSansMath-Arrows.ttf` | npm `@fontsource/noto-sans-math@5.3.0` (`noto-sans-math-latin-400-normal.woff2`) | Google LLC / The Noto Project Authors | OFL-1.1 | v3.000, subset U+2190–21FF, blob `43aabd6` | 2026-11-29 | Subset to the Arrows block with fontTools (see `docs/production/cloned-repos.md` §1) | `game/Assets/Fonts/OFL-NotoSansMath.txt` | integrated |
| awesome-gamedev-agent-skills (subset) | `.skills/awesome-gamedev-agent-skills/` | https://github.com/gamedev-skills/awesome-gamedev-agent-skills | Abhishek Barali and contributors | Apache-2.0 | `c6ca6c4` | 2026-11-29 | None (subset only) | `LICENSE` + `NOTICE` kept | tooling (agent guidance) |
| bpy (Blender as a Python module) | not committed; installed by `tools/blender/setup_bpy.sh` | https://pypi.org/project/bpy/ | Blender Foundation | GPL-3.0-or-later | 5.3.0 | 2026-11-29 | None | Not distributed; GLB outputs are our own work | tooling |
| CPython | not committed; built by `tools/blender/setup_bpy.sh` | https://github.com/python/cpython | Python Software Foundation | PSF-2.0 | 3.13 | 2026-11-29 | None | Not distributed | tooling |

**Not in the repository:** no OpenStreetMap data, no elevation data (D-6 settled on authored relief) and no
CC0 texture or model libraries are used. If any is added later, it gets a row here first.

## Our own assets (Stage 7 audit)

All of these are original work of the LONG-HAUL project, made from code in this repository. They contain no
third-party content and use the project's licence. `tools/audit/release_audit.py` checks this list against
the tree on every gate run, together with the provenance rules below.

<!-- own-asset-counts: glb=68 ogg=152 png=65 -->

| What | Where | How it is made | Provenance check |
|---|---|---|---|
| 68 models: 11 truck exteriors and 11 interiors (Stage 8 C), 11 load bodies, 14 buildings (4 service yards, 7 Stage 8 D dhaba / fuel / toll buildings), 5 story landmarks, 5 props, 7 traffic vehicles, 2 trees, 1 road piece, 1 milestone probe | `game/Assets/{Trucks,Bodies,Buildings,Landmarks,Props,Traffic,Vegetation,Roads,Probes}/*/*.glb` | `tools/blender/export_glb.py` (`truck_models.py`, `truck_bodies.py`, `yard_buildings.py`, `story_buildings.py`, `traffic_vehicles.py`) in Blender 5.3 (bpy) | glTF generator is "Khronos glTF Blender I/O". `tools/blender/validate_asset.py` checks all 68 |
| 53 textures: albedo, ORM and emission palettes of the 4 yards, 7 roadside buildings, 5 landmarks and 7 traffic vehicles, plus shared road surface textures | next to their GLB (`*_T_*_{albedo,orm,emission}.png`) and `game/Assets/Roads/_shared/` | Painted by the generator scripts and extracted from the GLB on import (`tools/art/road_textures.py` for roads) | Each PNG sits next to its own GLB or `SOURCE.md` |
| 8 truck texture sheets: exterior trim, cabin and truck-art decal atlas (2K) | `game/Assets/Trucks/_shared/` | Generated by `tools/art/truck_textures.py` (procedural, deterministic) | `SOURCE.md` names the generator |
| 145 engine samples: 11 engine banks | `game/Assets/Audio/Trucks/<truck>/` | Rendered by `tools/audio/render_engine_banks.py` from the catalogue engine data. **They are synthesised, not recorded** (see the Stage 7 placeholder list) | Each folder has a `SOURCE.md` |
| 7 music tracks | `game/Assets/Audio/Music/` | Composed and rendered by `tools/audio/render_music.py`. No samples, loops or melodies from others | `SOURCE.md` |
| Voice | `game/Assets/Audio/Voice/` | **No recordings yet.** All lines are text with subtitles. Sessions and release forms are logged in `SOURCE.md` | `SOURCE.md` |
| World data: 130 places, 27 corridors, ghats, sites, macro relief | `game/Data/World/*.json`, `macro_relief.bin` | Hand-authored and cross-checked against public NH numbering. The relief is compiled by `tools/world/build_relief.gd`. It is not derived from OSM or DEM data | Byte-identical rebuild in `tools/test.sh` |
| Game data (trucks, cargo, finance, career, story, localisation) | `game/Data/**` | Hand-authored | — |

GUT and its fonts (Anonymous Pro, Courier Prime, Lobster Two) are excluded from release exports
(`game/export_presets.cfg` excludes `addons/gut/*` and `Tests/*`). The Courier Prime / Lobster Two licence
question therefore does not affect the shipped game.
