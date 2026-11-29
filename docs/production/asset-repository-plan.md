# Asset & Repository Acquisition Plan

**Status:** Proposed (Stage 0). **Nothing has been cloned or downloaded into the repository yet** (Stage 0 rule). All SHAs below are as observed on 2026-11-29 via the GitHub API and must be re-verified at clone time.

---

## 1. Repository layout and conventions (from Stage 1)

```
/.skills/                  # cloned agent-skill repos + our own godot-4.7.2-api/ notes (root-level, not nested)
/.github-resources/        # other cloned reference/source repos (root-level, pinned SHAs)
/docs/                     # design, technical, production, qa, localization docs
/docs/reference/           # visual reference library (Stage 2+), with licences and attributions
/tools/                    # Python tools: blender/, loc/, godot/, world/
/assets-src/               # editable sources: .blend, layered textures (size-guarded)
/game/                     # Godot 4.7.2 project (res://), see technical/architecture.md §5
/THIRD_PARTY.md            # licence and provenance register for every external asset/library
```

**Rules:**

1. **No Git LFS** (not available, T6). The repository holds **source data, Godot project files and pipeline scripts**.
   - Godot's `.godot/` import cache, exported builds and the custom engine binary are git-ignored.
   - Imported GLB and texture *sources* in `game/Assets/` are committed only within the size guard.
   - Larger source art goes to an external store (open decision D-10).
2. **Per-file size guard:** a pre-commit check rejects files over 10 MB unless allowlisted. The cumulative repo size is tracked per stage.
3. **Every external asset** gets a `THIRD_PARTY.md` row: name, source URL, author, licence (SPDX), version or commit SHA, date acquired, modifications, attribution text, and integration status (*evaluated / integrated / removed*).
4. **Cloned repos** in `.skills/` and `.github-resources/`:
   - are pinned to a commit SHA, recorded in `docs/production/cloned-repos.md` (created in Stage 1);
   - are never auto-updated and are excluded from the game build;
   - are hidden from the Godot editor, because the project root is `game/`.
   Repositories whose licences are incompatible with redistribution are used as *reference only*. Repos are never cloned just to increase the count.

## 2. Agent-skill repositories (`.skills/`)

| Repo / directory | SHA (observed 2026-11-29) | Licence | Use | Priority |
|---|---|---|---|---|
| **`.skills/godot-4.7.2-api/`** (our own notes, not a clone) | — | Project-owned | Version-locked API reference (`technical/godot-api-reference-strategy.md`) | **Required (Stage 1)** |
| `gamedev-skills/awesome-gamedev-agent-skills` | `c6ca6c41c839b68319ffc08430b99ab768debc32` | Apache-2.0 | **16 Godot skills** (`skills/godot/`: gdscript, gdscript-headless-testing, physics, ui-control, resources, nodes-scenes, signals-groups, 3d-essentials, shaders, audio, animation, export, csharp …). Their notes say they target Godot 4.7 and were verified against 4.7.2-stable on 2026-11-11. They are cross-checked against our API notes before use. Discipline skills: game-ai, procedural-gen, save, rpg, ui-ux, performance | High (Stage 1) |
| `anthropics/skills` | `e4bb5d960d87126ff3b3a8af1a104b7db67560ba` | Per skill (verify) | Generic skills only (e.g. document/report generation). `webapp-testing` is **no longer relevant** (no web build) | Low |
| `VoltAgent/awesome-agent-skills`, `sickn33/agentic-awesome-skills` | Pin at clone | MIT (verify) | Discovery indexes; **reference only, cloned only if a concrete skill is needed** | Low |
| `rondorkerin/gamestack` | Pin at clone | MIT (verify) | Evaluate only | Low |

Skills are evaluated in Stage 1 and **adopted only if they demonstrably help**, with a one-paragraph evaluation each.

## 3. Reference / source repositories (`.github-resources/`)

| Repo | Pin | Licence | Purpose | Stage |
|---|---|---|---|---|
| `godotengine/godot` | Tag `4.7.2-stable` = `ed1daf0bf001b61586d9930840f2f1394092c079` (sparse checkout of `doc/`, `editor/import/`, `modules/jolt_physics/` and `scene/` headers is sufficient) | MIT | Rank-1 API truth: class reference XML, importer behaviour, project settings; deprecated-API extraction | 1 |
| `godotengine/godot-docs` | Branch `4.7` (observed `9adca4c1c72917bfe1b7be3108abed5ce26696a6`) | CC BY 3.0 (docs) | Manual context; paraphrase + attribution | 1 |
| `bitwes/Gut` | Tag `v9.7.1` = `aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605` | MIT | **Selected test framework.** The addon is vendored into `game/addons/gut/` | 1 |
| `godot-gdunit-labs/gdUnit4` | Tag `v6.2.3` = `f2e4f8679ebd28e27ef523a4fb7b09e8337bfce9` | MIT | Evaluated alternative; not vendored unless C# tests are adopted | 1 (evaluation only) |
| `Scony/godot-gdscript-toolkit` (PyPI `gdtoolkit` 4.5.0) | Pin at install | MIT | gdlint / gdformat; **must be verified against 4.7 syntax** before CI use | 1 |
| `godotengine/godot-cpp` | Branch/tag matching 4.7 (verify at clone) | MIT | Only if D-14 picks GDExtension for hot paths | 3+ |
| `nathanhoad/godot_dialogue_manager` | v4.2.0 (2026-10-30) | MIT | Evaluated; **not adopted**, because its own translation flow conflicts with the single master CSV | — |
| `eclipse-sumo/sumo` | Pin | EPL-2.0 | **Reference only** for traffic-model behaviour (IDM/MOBIL); no code copied | 2 |
| OSM tooling (Python, e.g. `osmium`) | Pin | Varies (verify) | Offline road-graph extraction in `tools/world/` | 2 |

**Removed from revision 1** (web stack): `jrouwe/JoltPhysics.js`, `mrdoob/three.js`, `inkle/inkjs`, `recast-navigation-js` and every npm dependency. Godot's built-in Jolt module and its `NavigationServer3D` (Recast-based; `thirdparty/recastnavigation` is bundled, verified) replace them.

## 4. Data sources

| Data | Source | Licence | Notes |
|---|---|---|---|
| Road network, place names, landuse | OpenStreetMap (Geofabrik India extracts) | ODbL 1.0: attribution "© OpenStreetMap contributors"; derived-database share-alike obligations to be reviewed (the produced work is generally OK; distributed derived DB → share-alike) | Download to an external store; only processed, compressed graph data in the build |
| Elevation | **Open decision D-6:** Copernicus GLO-30 (licence terms to verify) vs. SRTM 30 m (public domain, NASA) vs. ALOS AW3D30 (JAXA terms) | — | Heightfields for compressed terrain (ghats are hand-tuned) |
| Climate normals | IMD published normals (verify terms) or derived values written by us | — | Monthly rain, temperature and fog tables (values only, no copying of documents) |
| Signage specs | IRC:67-2022 / IRC:67-2012 (purchase/read) | Standards; reproduce *styles*, not documents | Signage design system |
| Fonts | Noto family | OFL 1.1 | UI and in-world signage |

## 5. 3D asset strategy

### 5.1 Sources (priority order)

1. **Original assets made in Blender 5.3** (headless `bpy` pipeline for batch processing; art by contributors). This covers all trucks, cabs, bodies, trailers, signature buildings (dhabas, toll plazas, transport nagars, mandis), truck-art decals and vernacular architecture kits.
2. **CC0 libraries:** Poly Haven (HDRIs, textures, some models), ambientCG (PBR materials), Kenney (prototype props), Quaternius (prototype/vegetation where style fits). These need no attribution but get recorded anyway.
3. **CC-BY assets** (e.g. Sketchfab downloads under CC-BY): only with attribution tracking and a quality review. **No CC-BY-NC / ND** in shipped content.
4. **Paid marketplace assets** (e.g. CGTrader, TurboSquid, Fab) with licences permitting redistribution inside a compiled game. Check each licence's "real-time / interactive" terms and any asset-extraction protection clauses (Godot `.pck` packs can be encrypted with a custom-built export template if a licence requires it).
5. **Procedural generation:** building facades from kits, road meshes from the graph, vegetation scattering, decal-based truck art, traffic liveries.

> Image search and reference hosts were partially unreachable from the sandbox in Stage 0 (research log §7.7). Visual reference collection happens in Stage 2 under the attribution rules in `design/indian-authenticity-reference.md` §9.

### 5.2 Asset budgets (Recommended tier)

| Asset class | LOD0 tris | Textures | Count (launch) |
|---|---|---|---|
| Player truck exterior (cab + chassis) | 80–150k | 2–4 × 2K texture sets + decal atlas | 11 models |
| Player truck interior | 60–120k | 2K | 11 (variants share parts) |
| Bodies and trailers | 10–40k | 1–2K | ≈ 20 |
| Traffic vehicles | 5–25k (LOD0), 3 LODs + impostor | Atlas | ≈ 45 models + liveries |
| Building kits | 0.5–8k per module | Trim sheets + texture arrays | ≈ 30 kits, ≈ 600 modules |
| Props | 50–5k | Atlas | ≈ 800 |
| Vegetation species | 2–15k + impostor | Atlas | ≈ 40 species |

### 5.3 Blender 5.3 → glTF/GLB → Godot 4.7.2 pipeline

**Flow:**

`assets-src/<category>/<asset>.blend` → `tools/blender/export_glb.py` (headless `bpy`, a fixed export preset) → `game/Assets/<Category>/<asset>/<asset>.glb` → Godot import (with the committed `.import` settings and an optional `EditorScenePostImport` script) → `tools/blender/validate_asset.py` + a GUT import test (budgets, names, collisions, LODs, materials) → used in scenes.

#### 5.3.1 Export standard (Blender side)

| Item | Convention |
|---|---|
| Units / axes | Metric, 1 unit = 1 m; +Y up on export (glTF standard); apply transforms; origin at the logical pivot (wheel hubs on wheel centres, cab pivot at the cab-tilt hinge) |
| Format | `.glb` (binary), glTF 2.0; embedded images only for small assets, otherwise external textures in `textures/` |
| Object names | `<category>_<asset>_<part>` in lower snake case, e.g. `cab_sahyadri_lp_body`, `chassis_lp1109_frame`, `wheel_10r20_front_l` |
| Mesh names | Same as the object, with a `_mesh` suffix |
| Material names | `M_<surface>_<variant>` (e.g. `M_paint_body`, `M_chrome`, `M_glass_tinted`, `M_tarpaulin_blue`); **≤ 4 materials per hero vehicle part**, ≤ 2 per kit piece |
| Texture names | `T_<asset>_<map>` with map ∈ `albedo`, `normal`, `orm` (occlusion-roughness-metallic packed), `emission`, `mask`; power-of-two sizes |
| Animation names | `<asset>_<action>`, plus a `-loop` suffix for looping clips (`loop`, `cycle` and `loop_mode` hints verified in the importer) |
| Collision meshes | See 5.3.2. Collision objects are named after the visual object plus the hint suffix |
| LODs | **Automatic importer LODs** (`meshes/generate_lods`, default **true**, verified) for most meshes. The 4.7.2 importer has **no manual LOD naming convention** (verified: no LOD hints in `_teststr`). Hand-made far proxies (HLOD) are separate objects named `<asset>_hlod` and switched with `GeometryInstance3D.visibility_range_*` at scene level |

#### 5.3.2 Import hints and collision (verified in 4.7.2 source, `resource_importer_scene.cpp`)

**How hints match:**

- A hint matches as the suffix `-hint` or `_hint`, or as the token `$hint`.
- Trailing digits, spaces and underscores are stripped first, so Blender duplicates such as `.001` (exported as `_001`) still match.
- These rules come from `_teststr()` in 4.7.2.

| Hint | Use in LONG HAUL |
|---|---|
| `-col` | Visual mesh + trimesh static collision: small static props |
| `-convcol` | Visual mesh + convex collision: simple dynamic props |
| `-colonly` | Collision-only trimesh (no visual): **building and road kit collision proxies** |
| `-convcolonly` | Collision-only convex: simplified vehicle body hulls |
| `-navmesh` | Navigation mesh for depot yards and dhaba lots (on-foot areas) |
| `-occ` / `-occonly` | Occluders for city blocks and walls (occlusion culling) |
| `-noimp` | Exclude helper objects |
| `-rigid`, `-vehicle`, `-wheel` | **Not used yet.** The vehicle-model choice is open (Stage 1 spike result and D-14); the validator rejects part names that end in `_wheel` etc., because `_teststr()` would treat them as these hints |
| `-vcol`, `-alpha` | Material-hint usage evaluated in Stage 1 |

**Preferred approach for production assets:** explicit per-node import options in the Advanced Import Settings (`generate/physics` = true + `physics/shape_type` ∈ Decompose Convex / Single Convex / Trimesh / Box / Sphere / Cylinder / Capsule / Automatic, verified enum). These are committed in `.import` files and are reviewable. Name hints are reserved for simple kit pieces. **Stage 1 result:** behaviour verified at runtime by `game/Tests/Unit/Assets/test_import_hints.gd` (the planned `tools/godot/probes/` became GUT tests so they run on every `tools/test.sh`). Results are in §5.3.6.

#### 5.3.3 Import settings (Godot side)

- **Scenes:** `nodes/apply_root_scale` true; `meshes/ensure_tangents` true (normal maps); `meshes/generate_lods` true; `meshes/create_shadow_meshes` true; `meshes/light_baking` set per asset class (static kit = static lightmaps only if baking is adopted; otherwise dynamic); `lods/normal_merge_angle` tuned per class.
- **Textures:** `compress/mode` = VRAM Compressed for 3D; `mipmaps/generate` true; normal maps flagged with `compress/normal_map`; UI icons lossless.
- **Import scripts** (`import_script/path`, `EditorScenePostImport`): assign shared materials from `game/Assets/Materials/`, apply `visibility_range` presets, and tag nodes for streaming.

#### 5.3.4 Optimisation gate (every asset)

The validator records these and fails the asset when a budget in 5.2 is exceeded without an approved exception:

- triangle count (per LOD);
- material count and texture resolution;
- estimated draw calls (surfaces × instances);
- collision complexity (shape count, vertex count);
- LOD reduction ratio (importer LOD levels);
- memory (VRAM estimate);
- streaming suitability (fits a tile's budget, with no cross-tile dependencies).

#### 5.3.5 Modular asset categories

Indian truck cabs (per fictional OEM), interiors (RHD), chassis (by wheelbase), wheels and tyres (by size), bodies (half-body, high-side, tipper, container, tanker, reefer, car carrier), trailers, road segment kits (by road class and cross-section), highway infrastructure (barriers, signs, gantries, lamps), bridges, toll plazas, dhabas, fuel stations, industrial buildings, warehouses, village buildings (regional kits), props, vegetation (with impostor billboards), traffic vehicles and environmental objects.

#### 5.3.6 Stage 1 pipeline verification (round trip)

Round trip proven in the sandbox (bpy 5.3.0 → GLB → Godot 4.7.2 headless import):

1. `tools/blender/export_glb.py --sample {milestone,truck_greybox,road_straight} <out.glb>` builds three scripted greybox assets and exports them with the §5.3 naming:
   - `game/Assets/Probes/milestone/prop_milestone.glb` (prop; exercises every collision/nav/noimp hint);
   - `game/Assets/Trucks/truck_lp1109/truck_lp1109.glb` (truck_exterior; 4 materials, 7 surfaces);
   - `game/Assets/Roads/road_nh2lane_straight20/road_nh2lane_straight20.glb` (road_kit; `-colonly` proxy and a `surface` extra).
2. `tools/blender/validate_asset.py --all game/Assets` implements the §5.3.4 gate: naming, per-category triangle/material/texture budgets, power-of-two textures, surfaces (draw-call estimate), collision shape count and convex vertex count, VRAM estimate. `tools/blender/test_validate_asset.py` proves it rejects 9 kinds of bad asset. Both run in `tools/test.sh`.
3. `game/Tests/Unit/Assets/test_import_hints.gd` (9 tests) checks the imported scenes in Godot.

**Verified import results (4.7.2, runtime):**

| Item | Result |
|---|---|
| `-col` / `-convcol` | `MeshInstance3D` + `StaticBody3D` child with a trimesh / convex shape |
| `-colonly` / `-convcolonly` | `StaticBody3D` only |
| `-navmesh` / `-noimp` | `NavigationRegion3D` / node excluded |
| Names | Hint suffixes are stripped; material names survive unchanged |
| Axes | Blender −Y front, +Z up → Godot +Z front, +Y up |
| Custom properties | Blender custom properties → glTF `extras` → Godot meta `"extras"` on the **visual `MeshInstance3D`, not on the generated `StaticBody3D`**. Gameplay lookups therefore go through `SurfaceTags.surface_of()` (`game/Game/World/surface_tags.gd`), which checks the collider and then its parent |

**Not verified in Stage 1** (headless limits or not yet needed): `-occ`/`-occonly` (occlusion is a rendering feature), `-vcol`/`-alpha` visual effect, LOD reduction ratios (generated LODs need visual review), streaming-tile suitability (no tiles before Stage 2), real textures (the greybox samples have none; texture checks are proven by the negative tests).

**Open points:**

- **`road_kit` budget is an assumption.** §5.2 has no road-kit row; the validator uses the building-kit budget (8k triangles, 2 materials, 1024 px). To be confirmed with the user before Stage 2 road production.
- **Milestone cap convex hull: 1,104 vertices** (above the 256-vertex warning). Deliberately kept: the probe asset exercises the warning path, and the validator reports it as a warning, not a failure. Production props must stay at or below 256 (use fewer segments or a primitive shape).

**Blender availability (RK-07):**

- `bpy` 5.3.0 needs Python 3.13 (the sandbox has 3.11, T3), and the Blender binary download from GitHub is blocked (T1).
- **Plan A (Stage 1: works).** CPython 3.13 built from source plus the `bpy` 5.3.0 wheel from PyPI. Missing system X11/GL libraries are replaced by link stubs (`tools/blender/build_x11_stubs.sh`), and `_ctypes` is built by `tools/blender/build_ctypes.sh`. Setup: `tools/blender/setup_bpy.sh`. Exports work headless; the Draco and MeshOptimizer "ERROR" lines printed at start-up are harmless (those optional libraries are absent, and they are not used).
- **Plan B:** an allow-list change for download.blender.org (not needed now).
- **Plan C:** author on the user's machine and commit the sources (still the route for real art; the sandbox route is for scripted greybox assets and validation).

## 6. Audio strategy

| Category | Source | Notes |
|---|---|---|
| Engine and vehicle | **Original recordings** (preferred: field recordings of Indian trucks with owner consent and release forms) + **procedural/granular synthesis** layers; CC0 libraries (freesound CC0 only) | Each fictional OEM gets a distinct engine character |
| Ambience | Original field recordings (markets, dhabas, mandis, highway, monsoon) + CC0 | Recording consent and no identifiable private conversations |
| Horns | Original recordings; synthesised multi-tone horns | |
| UI sounds | Original | |
| Music | **Original commissioned score** + royalty-free tracks with explicit game licences | **No film/commercial songs without a licence** |
| Voice | **Open decision D-8:** human voice actors per language (preferred for main cast) vs. AI TTS (with consent-cleared voice licences) for barks and secondary lines | Credits and consent records |

## 7. Licence compliance checklist (every acquisition)

- [ ] Licence permits commercial redistribution in a compiled game (Godot export)
- [ ] Attribution text recorded
- [ ] No NC/ND clauses
- [ ] No trademarks (logos, brand names, distinctive grille designs) of real manufacturers [authenticity §3]
- [ ] Source and author verified; provenance URL archived
- [ ] Modifications noted
- [ ] `THIRD_PARTY.md` updated in the same commit
