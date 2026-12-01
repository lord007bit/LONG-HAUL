# Asset & Repository Acquisition Plan

**Status:** Stage 0 plan, updated in Stage 1. §2–3 record the Stage 0 survey; what Stage 1 actually vendored, with pinned SHAs and licences, is in `docs/production/cloned-repos.md`, `.github-resources/README.md` and `THIRD_PARTY.md` (those files take precedence over the Stage 0 SHAs below). §5.2.1 and §5.3.6 describe Stage 1 pipeline work.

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
| Road kit: straights and curves (20 m module) | ≤ 1k | Shared road material library only (2048 px tiling/trim sets, 512–1024 px/m); ≤ 2 materials, ≤ 2 surfaces | Per region set (§5.2.1) |
| Road kit: junctions | ≤ 3k | Same as the road kit | Per region set |
| Props | 50–5k | Atlas | ≈ 800 |
| Vegetation species | 2–15k + impostor | Atlas | ≈ 40 species |

#### 5.2.1 Road kit budget (decided 2026-11-29; enforced by `validate_asset.py`)

The user asked for road-kit limits chosen for performance and visual quality, given the camera, the art style and the modular setup. The limits must have fewer triangles than buildings, use minimal materials (draw calls), and keep textures crisp at camera distance. These are the limits, now enforced by the validator (categories `road_kit` for `game/Assets/Roads/` and `road_junction` for `game/Assets/RoadJunctions/`):

| Limit | `road_kit` (straight / curve, 20 m module) | `road_junction` | Validator error if exceeded |
|---|---|---|---|
| LOD0 visual triangles | **≤ 1,000** | **≤ 3,000** | `LOD0 triangles N > max` |
| Materials | **≤ 2** (from the shared road library, e.g. `M_asphalt_worn` + `M_paint_white`) | ≤ 2 | `materials N > 2` |
| Surfaces (= draw calls per instance) | **≤ 2**: one merged mesh, one surface per material | ≤ 2 | `surfaces N > 2` |
| Textures in the piece | **None.** Pieces reference the shared road material library; no per-piece images | None | `embedded image(s)` |
| UVs | `TEXCOORD_0` required on every visual primitive | Same | `no TEXCOORD_0` |
| Texel density | **512–1,024 px/m** against the shared **2048 px** sets (1 % tolerance) | Same | `texel density … < 512` / `> 1024` |
| Collision | One trimesh collider (`-col` on the deck), carrying the `surface` custom property for the tyre model | Same | (collision count reported) |

**Reasons:**

- **Camera.** The chase camera sits 14 m behind and 5 m above the truck (`chase_camera.gd`) with Godot's default 75° vertical FOV. At 1080p the screen shows about 704 / d px per metre at distance d (2160p: 1,407 / d).
  - Chase view: the nearest visible road beside the truck is about 6–14 m away, which is 50–120 px/m on screen.
  - Cab view: the road is first visible about 5 m ahead, which is about 140 px/m at 1080p and 280 px/m at 4K.
  - The 512 px/m floor therefore keeps at least about 1.8 texels per screen pixel in the worst realistic case (cab view, 4K). The road stays crisp, and mipmaps handle the distance.
  - Above 1,024 px/m, texels would only be resolved within about 1.4 m of the lens at 4K, so the detail would be wasted and the tiling would show. The band is a check on the UVs; the sample module maps 4 m per UV unit, which is 512 px/m.
- **Draw calls.** Roads are the most-instanced kit in an open world. A 2 km highway tile is about 100 modules.
  - With ≤ 2 surfaces each, that is at most 200 draw calls. Godot 4's Forward+ renderer does not merge separate 3D meshes automatically, so the per-instance surface count is the draw-call count. Shared materials let the renderer sort by material and avoid shader and state changes. Merging far tiles into MultiMesh or chunk meshes is a Stage 2 option.
  - With 7 separate marking objects (the old sample), the same tile cost 700.
  - Markings are therefore modelled as coplanar face columns of the deck mesh with the paint material: crisp at any distance, no z-fighting, no decal cost.
- **Triangles.** A road module needs few triangles. Its silhouette is a cross-section strip: crown camber, marking columns and deck-edge skirts that hide terrain seams.
  - The scripted sample has 162 triangles.
  - 1,000 leaves room for curves (more rings), kerbs, a drain channel and shoulder breaks, while staying 8× under the building module (8k).
  - Junctions need more topology, so they get 3,000, which is still under buildings.
  - Surface wear, patches and potholes come from the shared materials (Stage 2) and are not added as geometry.
- **Art style.** The style is stylised-realistic Indian highways: wear and dust come from shared tiling and trim textures, not unique bakes. This also keeps VRAM flat as the road network grows.

**Status:**

- Implemented and tested:
  - `tools/blender/validate_asset.py`, which computes per-triangle texel density from the GLB's POSITION, TEXCOORD_0 and index accessors.
  - Seven road-specific negative cases in `tools/blender/test_validate_asset.py`, plus a budget-ordering assertion.
  - The road sample, re-exported to the budget (1 mesh, 162 tris, 2 materials, 2 surfaces, 512 px/m).
- Not yet done:
  - The shared road material library and its textures are a Stage 2 production task. The 2048 px reference size is the plan for those textures.
  - Curve and junction pieces do not exist yet.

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
   - `game/Assets/Trucks/truck_lp1109/truck_lp1109.glb` (truck_exterior; 4 materials, 7 surfaces; replaced in Stage 6 by the production model, §5.3.7);
   - `game/Assets/Roads/road_nh2lane_straight20/road_nh2lane_straight20.glb` (road_kit; one merged `-col` deck mesh with crown camber, geometry markings and skirts: 162 tris, 2 materials, 2 surfaces, 512 px/m, plus a `surface` extra; meets §5.2.1).
2. `tools/blender/validate_asset.py --all game/Assets` implements the §5.3.4 gate: naming, per-category triangle/material/texture budgets, power-of-two textures, surfaces (draw-call estimate), collision shape count and convex vertex count, VRAM estimate. For road pieces it also checks the §5.2.1 surface, embedded-texture, UV and texel-density limits. `tools/blender/test_validate_asset.py` proves it rejects 16 kinds of bad asset (9 general, 7 road-kit). Both run in `tools/test.sh`.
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

- **`road_kit` budget: decided** (2026-11-29, user-delegated). See §5.2.1; enforced by the validator.
- **Milestone cap convex hull: 1,104 vertices** (above the 256-vertex warning). Deliberately kept: the probe asset exercises the warning path, and the validator reports it as a warning, not a failure. Production props must stay at or below 256 (use fewer segments or a primitive shape).

**Blender availability (RK-07):**

- `bpy` 5.3.0 needs Python 3.13 (the sandbox has 3.11, T3), and the Blender binary download from GitHub is blocked (T1).
- **Plan A (Stage 1: works).** CPython 3.13 built from source plus the `bpy` 5.3.0 wheel from PyPI. Missing system X11/GL libraries are replaced by link stubs (`tools/blender/build_x11_stubs.sh`), and `_ctypes` is built by `tools/blender/build_ctypes.sh`. Setup: `tools/blender/setup_bpy.sh`. Exports work headless; the Draco and MeshOptimizer "ERROR" lines printed at start-up are harmless (those optional libraries are absent, and they are not used).
- **Plan B:** an allow-list change for download.blender.org (not needed now).
- **Plan C:** author on the user's machine and commit the sources (still the route for real art; the sandbox route is for scripted greybox assets and validation).

#### 5.3.7 Stage 6 production truck models

`tools/blender/export_glb.py --truck all` builds every catalog truck with `tools/blender/truck_models.py`, straight from `game/Data/Vehicles/trucks.json`: dimensions, axle list, seat point, cab type (day, sleeper, high roof), dash (analogue or digital) and model year (round or rectangular lamps). Each model has:

- a cab-over shell made of panels with real thickness, so the cab camera sees walls rather than culled back faces;
- glazing, exterior trim (bumper with the yellow commercial plate, grille, lamps, mirrors, steps, mudguards, side and rear underrun guards with red and white retro-reflective tape);
- the chassis (rails, crossmembers, fuel tank, battery box, air tanks, exhaust, axles and springs; catwalk and trailer lines on tractors);
- a right-hand-drive interior (dashboard and binnacle, music system, column, pedals, driver seat and helper bench, gear lever, sleeper bunk, linings, the windscreen fringe).

The roster is 4.7k–7.4k triangles per truck, with 3 materials (`M_paint_cab`, painted at run time; `M_truck_palette`, a 64 px palette with a matching ORM map in 8 px cells so the mips stay exact; and `M_glass_tint`, made transparent at run time) and 6 surfaces. `--preview p.png [--view cab]` renders a Cycles still for review without a display. `Tests/Unit/Assets/test_truck_models.gd` checks every model against its spec (length, front overhang, roof height, cab width, axle lines, tyre radius, track) and checks that the driver's view over the dashboard is clear.

**Stage 8 C rebuild (production detail).** The roster now meets the §5.2 targets. Each truck has two files:
- `truck_<id>.glb` (exterior): 83k–120k triangles as rendered, wheels included. The file holds 66k–82k, because the tyres are stored once as the `_tyre_single`/`_tyre_dual` templates that TruckVisual instances per wheel.
- `truck_<id>_interior.glb`: 60k–73k triangles. It is loaded only for the player's truck and holds the `_dash_fan`, the `_ac_unit` (shown from `ac_from_year`), the `_steering` and the `_acc_tassels`.

Materials are `M_paint_cab`, `M_truck_atlas`, `M_glass_tint` and `M_truck_decals` (exterior), and `M_truck_cabin` plus `M_paint_cab` (interior). They use three 2K sheet sets in `Assets/Trucks/_shared/`: atlas, cabin and decals (albedo + normal + ORM; the decals have albedo + ORM). The sheets are generated by `tools/art/truck_textures.py` and bound at run time by `TruckMaterials`. The GLBs carry no images (`export_image_format="NONE"`, no tangents), so each file is 2.2–3.6 MB.

The exterior carries:
- `_decal_base` (plates, OEM badge, tape, permit);
- one `_decal_<item>` per decal set (the four slogans plus `art_northern`, `art_rajasthani`, `art_maharashtrian`, `art_southern`);
- `_acc_<item>` for each accessory (`chrome_bumper` replaces `_bumper`).

`TruckLook` picks the parts that show.

Load bodies are `Assets/Bodies/body_<id>/body_<id>.glb` (`tools/blender/truck_bodies.py`, `export_glb.py --body all`): front, 1 m mid and rear modules that TruckVisual repeats to the body length. Front- and rear-facing art keeps its proportions on narrow bodies. `body_modules.json` gives the module lengths. Trailers use the `trailer_frame` modules (frame, legs) plus the container, reefer, bulker, tanker or flatbed body. The surface warning (20 surfaces in an exterior file) counts every optional part; at run time one decal set and only the owned accessories are shown.

#### 5.3.8 Stage 6 yard buildings (Tier A)

`tools/blender/export_glb.py --sample bld_yard_<role>` builds the building that stands behind each drive-in yard (`tools/blender/yard_buildings.py`, YardRules): **workshop** (an open two-bay motor garage with an inspection pit on the service bay, tyre stacks, oil drums, bench and tool board, office, painted fascia and a marigold toran), **dealer** (a glass-fronted showroom with a display cab and entrance canopy, brand-neutral fascia), **depot** (a transport company godown: corrugated cladding on a brick plinth, three rolling shutters with dock bumpers on the bay door, office windows, roof water tank) and **dock** (a freight shed with a raised 1.2 m loading dock: open door with seal, leveller lip, bumpers, hazard striping, dock light, goods on the platform). Freight sites and transport nagars share the dock shed. Each building is 22–24 m wide and 10.2 m deep, so its front wall sits on the bay's back line (`YardRules.BAY_BACK`) with the bay or dock door centred on it; 0.7k–2.6k triangles, one material (`M_yard_palette`: a 64 px palette plus ORM map, the truck palette scheme), one box collision hull. WorldTile hangs the site's name on the fascia (`YARD_SIGN_Y`). `--preview p.png` renders a Cycles still. Test: `test_yards.gd` (each role's building, fascia name, wall on the bay line).

**Stage 8 D shared module.** The palette kit (`Kit`, palette and ORM images, cell UVs) moved from `truck_models.py` to `tools/blender/palette_kit.py` when the Stage 8 C truck rebuild replaced that file; `yard_buildings.py` imports it from there (the yards re-export unchanged).

#### 5.3.9 Stage 8 D story landmarks and unique roadside buildings

`tools/blender/export_glb.py -- --buildings NAME|all` builds them from `tools/blender/story_buildings.py`, in the yard palette (15 cells appended, so existing UVs are untouched): one material, one box `-convcolonly` hull per closed block (never over a forecourt or apron a truck drives onto), Blender −Y facing the road.

**Landmarks** (`game/Assets/Landmarks/`, new `landmark` category in `validate_asset.py`: ≤ 30k triangles, ≤ 2 materials). Each is the hero building of a story place and replaces the generic building at its site (`WorldTile.LANDMARKS` by site name key, `LANDMARK_PLACES` by kind and place):

| Asset | Site | What it shows | Tris |
|---|---|---|---|
| `lmk_sahyadri_dhaba` | Sunanda's dhaba, Mohol (NH65), new `landmark` site | Mangalore-tiled family hall with veranda, open dining shed with charpais and thali planks, brick kitchen with tandoor, chulhas and degchis, matka stand, hand pump, tulsi vrindavan, toran, big painted board | 5.9k |
| `lmk_datta_stall` | Datta's puncture and tea stall, Dharashiv (NH52), new `landmark` site | tin lean-to on a brick wall, compressor, tube-testing tub, tyre stacks, painted-tyre PUNCTURE pole, tea counter with stove, kettle, glasses and biscuit jars, benches, neem | 2.6k |
| `lmk_anwar_works` | Solapur workshop (Anwar Shaikh's garage) | three open bays, chain-hoist gantry with an engine on the hook, cab on blocks, axle on trestles, lathe and benches, office and stores, fascia | 3.2k |
| `lmk_jnpa_gate` | JNPA gate (freight site) | four-booth gate canopy with boom barriers and RFID readers, port authority block, boundary wall, watch tower, container stacks, RTG crane, high masts | 29.2k |
| `lmk_tuljapur_mandi` | Tuljapur mandi (freight site) | arched APMC entrance over the bay, trussed auction shed with grain heaps and sack piles, auction desks, market committee office, weighbridge and scale cabin | 4.1k |

Landmarks on a yard site keep the yard building's front line (`YardRules.BAY_BACK`), so the drive-in bay and docking rules are unchanged.

**Unique roadside buildings** (`game/Assets/Buildings/`, `building_kit` ≤ 8k):

- **Dhabas.** Each dhaba picks one of `bld_dhaba_punjabi` (open hall, saffron columns, bright fascia, charpais, tandoor; 2.8k), `bld_dhaba_hotel` (Maharashtrian lime-washed "hotel", tiled veranda, tea counter; 1.2k) or the original tin shed, by a hash of its POI id (`WorldTile.POI_VARIANTS`). Vishram Ghar rest stops use the first two.
- **Fuel.** Each station is built in its fictional brand's colours (`bld_fuel_bharatjyot` red, `_surya` orange, `_narmada` teal; 0.8k each): an 18 × 10 m canopy with 5.8 m clearance, four dispensers on two islands, a sales kiosk, a toilet block, an air/water post and a price totem.
- **Tolls.** Each toll plaza gets an office beside the outer island with a 12 m clear gap, on a side chosen by POI id: `bld_toll_office` (two storeys, FASTag board, ambulance and crane bays) on expressways and NHs, and `bld_toll_office_small` (tiled, single storey, FASTag counter) on state highways.

Every one carries the site's localized name on its board (`WorldTile.BUILDING_SIGN`, from `story_buildings.SIGNS`). Two story places that had no world presence became `landmark` rows in `sites.json` (map pin: dhaba glyph). Tests: `test_story_buildings.gd` covers:
- every building is a kit asset with a board;
- every landmark is built exactly once, at its `story.json` place;
- variants are deterministic and all in use;
- hero tiles build with their name and collision;
- the toll office stays clear of the lanes.

## 6. Audio strategy

| Category | Source | Notes |
|---|---|---|
| Engine and vehicle | **Original recordings** (preferred: field recordings of Indian trucks with owner consent and release forms) + **procedural/granular synthesis** layers; CC0 libraries (freesound CC0 only) | Each fictional OEM gets a distinct engine character |
| Ambience | Original field recordings (markets, dhabas, mandis, highway, monsoon) + CC0 | Recording consent and no identifiable private conversations |
| Horns | Original recordings; synthesised multi-tone horns | |
| UI sounds | Original | |
| Music | **Original commissioned score** + royalty-free tracks with explicit game licences | **No film/commercial songs without a licence** |
| Voice | **Open decision D-8:** human voice actors per language (preferred for main cast) vs. AI TTS (with consent-cleared voice licences) for barks and secondary lines | Credits and consent records |

**Recorded engine sound slot (Stage 4).** Each truck can ship a bank of recorded engine loops in `game/Assets/Audio/Trucks/<truck id>/engine.json` (or at a path set in `trucks.json` `sound.recorded`). When a bank exists, `TruckAudio` plays it and the procedural `EngineSynth` keeps only the turbo, hiss, rumble and horn layers. With no bank, the synth plays the engine. How to record, cut, name, import, license and check a bank: **[recorded-engine-sound-guide.md](recorded-engine-sound-guide.md)**. The procedural engine is a placeholder accepted at the Stage 3 review; final production audio must replace it, at least for the starter LP1109 first.

**Rendered engine banks (Stage 6 E1).** No field recordings exist yet, so every roster truck ships a **rendered** bank in the recorded slot: `tools/audio/render_engine_banks.py` models each engine from its `trucks.json` data (firing pulses per cylinder count, exhaust pipe resonances, muffler, diesel knock, valvetrain and intake noise) and writes loops that follow the guide's rules (whole engine cycles, seamless, rpm steps at most 1.3x apart, one gain per bank; `--check` measures seams, firing frequency and levels). Each bank's `SOURCE.md` says "Rendered, not recorded". A field-recorded bank replaces a rendered one file for file; the LP1109 is still the first truck to record.

**Original music and radio (Stage 6 E2).** Until a score is commissioned, the music is **composed and synthesised in-house** by `tools/audio/render_music.py`: additive sitar, tanpura, harmonium, tabla, dholki, tasha and dhol models playing seeded raga phrases over tala grooves. No samples, recordings or third-party melodies are used (`game/Assets/Audio/Music/SOURCE.md` lists every track). `MusicDirector` plays the title score on menus and an in-cab radio with three fictional stations (Hindi, Marathi, Dakhni/Urdu) and fictional RJs from `game/Data/Audio/radio.json`; RJ lines and station names are world text (WorldText.csv). Commissioned or licensed tracks can replace any file.

## 7. Licence compliance checklist (every acquisition)

- [ ] Licence permits commercial redistribution in a compiled game (Godot export)
- [ ] Attribution text recorded
- [ ] No NC/ND clauses
- [ ] No trademarks (logos, brand names, distinctive grille designs) of real manufacturers [authenticity §3]
- [ ] Source and author verified; provenance URL archived
- [ ] Modifications noted
- [ ] `THIRD_PARTY.md` updated in the same commit
