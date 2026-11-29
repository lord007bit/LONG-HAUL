# Technical Architecture: Godot 4.7.2

**Status:** Proposed (Stage 0, revision 2, 2026-11-29). **Nothing here is implemented.** It becomes the baseline when the user approves Stage 1.

**Decision record:**

- **ADR-001 (superseded):** web-native TypeScript + three.js (Stage 0 revision 1, commit `c02f832`).
- **ADR-002 (this document):** **Godot Engine 4.7.2-stable is the mandatory primary engine**, by user directive on 2026-11-29. The directive also mandates strictly typed GDScript, C# only where it gives a demonstrable advantage, simulation decoupled from rendering, headless automated tests, a locked 4.7.2 API reference, a reusable native Control UI kit, a Blender 5.3 → glTF/GLB pipeline, and a String-ID localization architecture.

Companion documents:

| Topic | Document |
|---|---|
| Localization architecture | `technical/localization-architecture.md` |
| Godot 4.7.2 API reference strategy | `technical/godot-api-reference-strategy.md` |
| Performance | `technical/performance-strategy.md` |
| Testing | `qa/testing-strategy.md` |
| Asset pipeline | `production/asset-repository-plan.md` |
| UI kit | `design/ui-ux-plan.md` |

---

## 1. Engine lock

| Item | Value | Evidence |
|---|---|---|
| Engine | Godot Engine **4.7.2-stable** | Tag `4.7.2-stable` → commit `ed1daf0bf001b61586d9930840f2f1394092c079`, released 2026-08-18 (GitHub API, research log T8) |
| Docs version | `4.7` (from `version.py`: `docs = "4.7"`) | Source tarball |
| Scripting | Strictly typed GDScript (primary). C# only per §9 | Directive |
| Physics engine | **Jolt Physics** (built-in module). `physics/3d/physics_engine = "Jolt Physics"`, the default the 4.7.2 editor writes for new projects (`EditorNode::get_initial_settings()`) | Source, T9 |
| Renderer | **Forward+** (`rendering/renderer/rendering_method = "forward_plus"`) on Vulkan / Direct3D 12 / Metal | Source (`main.cpp` renderer hints), T9 |
| Text server | `TextServerAdvanced` (HarfBuzz + ICU, both bundled in `thirdparty/`): required for Devanagari shaping | Source, T9 |
| Interchange | glTF 2.0 / GLB | Directive |

**Version-lock enforcement (Stage 1):**

1. `project.godot` has `config/features=PackedStringArray("4.7", "Forward Plus")`.
2. A boot-time check uses `Engine.get_version_info()` and fails tests on any version other than 4.7.2-stable.
3. A CI and pre-commit lint compares scripts against the **deprecated-API list extracted from the 4.7.2 class reference**: 411 `deprecated="…"` entries in `doc/classes/*.xml` (T9). For example, `TextServer.format_number` is deprecated in 4.7 in favour of `TranslationServer.format_number`.
4. All API usage follows `.skills/godot-4.7.2-api/` (see the API reference strategy).

## 2. Constraints and evidence

| Constraint | Evidence | Consequence |
|---|---|---|
| Sandbox: 2 vCPU, 3.8 GiB RAM, **no GPU**, Debian 12, gcc 12 | T7 | Headless only. Rendering cannot be verified here; logic and tests can |
| GitHub *release binaries* are blocked (Godot editor, export templates) | T1 | Official binaries can't be downloaded; the engine must be **built from source** (codeload tarball + SCons from PyPI) |
| Godot 4.7.2 source build in the sandbox | **T8** (see research log for result) | Determines whether headless tests can run *here* |
| No .NET SDK and no NuGet access | T7 / allow-list | **C# cannot be compiled or tested in this sandbox** (§9) |
| No Xvfb or Mesa via apt | T7 / allow-list | No windowed or rendered runs in the sandbox. Visual checks happen on the user's machine or in CI |
| GitHub Actions status unknown (permissions API returned 403) | T5 | CI is an open decision (D-3). It matters more now because CI runners can render (Mesa llvmpipe) and build exports |
| The live browser preview no longer applies (no web build) | Directive | The user play-tests by opening `game/project.godot` in the Godot 4.7.2 editor, or by running exported builds (§11) |

## 3. Godot 4.7.2 capability assessment

| Area | Capability (verified in 4.7.2 source and class reference unless marked) | Limitation / risk | Our approach |
|---|---|---|---|
| Rendering | Forward+ clustered renderer; `Environment` (SDFGI, VoxelGI, SSR, SSAO, SSIL, volumetric fog, glow, tonemapping); `Viewport.scaling_3d_mode` supports Bilinear, FSR1, **FSR2**, MetalFX spatial and temporal | No virtualised geometry (Nanite-class); SDFGI cost on large open worlds | Baked sky and ambient plus a dynamic sun; SDFGI only at High+; FSR2 for performance tiers |
| Large world | `GeometryInstance3D.visibility_range_begin/end/fade_mode` (HLOD), auto mesh LOD (`meshes/generate_lods`), `OccluderInstance3D`, `MultiMeshInstance3D`, threaded loading (`ResourceLoader.load_threaded_request`), `WorkerThreadPool` | No built-in world partition; single precision by default (`precision=double` exists but needs custom engine *and* export-template builds) | Custom 1 km tile streamer; **floating origin** every 2 km (single precision kept) |
| Physics | Jolt module (≈33 `physics/jolt_physics_3d/*` settings); `RigidBody3D` with `_integrate_forces` and `custom_integrator`; `ShapeCast3D`; `PhysicsDirectSpaceState3D.intersect_ray/cast_motion`; `Generic6DOFJoint3D`, `ConeTwistJoint3D`; physics interpolation (`physics/common/physics_interpolation`) | `VehicleBody3D` is a generic raycast vehicle (a `RigidBody3D` subclass), not Jolt's native vehicle constraint; not tuned for multi-axle heavy trucks | **Custom RigidBody3D truck** with shape-cast wheels and a pure-logic drivetrain/tyre model; benchmark against `VehicleBody3D` in Stage 1 (spike) and Stage 3 (decision) |
| Scripting speed | Typed GDScript compiles to typed opcodes | Interpreted; heavy numeric loops are slower than C#/C++ | Budgeted hot paths; built-in C++ helpers (`AStar3D`, `PackedFloat64Array`, physics queries); escalation path in §9 |
| UI | Control nodes, Containers, `Theme` with type variations, `RichTextLabel` (BBCode), `Tree`, `ItemList`, `GraphEdit`, focus navigation | Large virtualised tables need custom work | UI kit (§7) with a virtualised `DataTable` component |
| Localization | CSV translation importer: first column = keys, **`_`-prefixed columns ignored**, `?context` and `?plural` columns, `?pluralrule` row; `tr()`, `tr_n()`, `Node.auto_translate_mode`; built-in pseudolocalization | Built-in pseudolocalization skips only `%s`-style placeholders, **not `{named}`** placeholders (T9) | Named placeholders with `String.format(dict)`, plus our own placeholder-safe pseudolocalizer (localization architecture) |
| Input | Input map; joypads via bundled SDL (`thirdparty/sdl`); `Input.start_joy_vibration` | No native steering-wheel force feedback API (rumble only) | Wheels as joypad axes; FFB is a post-v1.0 GDExtension option (RK-21) |
| Audio | Audio buses and effects; `AudioStreamGenerator` for synthesis; 3D audio | Advanced granular engine audio needs care | Crossfaded RPM/load loop layers + generator-based details |
| Import | glTF/GLB importer; node-name hints (verified list in §8); per-node `generate/physics` + `physics/shape_type`; `meshes/generate_lods`, `meshes/create_shadow_meshes`, `lods/normal_merge_angle` | Hints and options must be verified per version | Naming conventions in the asset plan, verified against 4.7.2 source |
| Testing | `--headless` uses the dummy renderer and display; scripts run via `-s`; `OS.get_cmdline_user_args()` | Rendering-dependent tests can't run headless | Pure sim tests headless; rendered tests on CI or the user's machine |
| Licence | MIT | — | — |

**Honest trade-off (unchanged in spirit):** Godot will not deliver Unreal-level photorealism. It *can* deliver a believable, well-lit and well-performing Indian road world if art direction and content density carry the look (RK-01).

## 4. Web stack → Godot replacement map

Every web-stack component from revision 1 is **removed**. None remains as primary game technology.

| Removed (rev. 1) | Godot 4.7.2 replacement |
|---|---|
| TypeScript packages `sim/*` | Typed GDScript classes under `res://Sim/` (`extends RefCounted`, no Node dependency, §5) |
| three.js `WebGPURenderer` / WebGL2, TSL materials | Forward+ renderer, `StandardMaterial3D` / `ShaderMaterial` (Godot shading language), `Environment`, `WorldEnvironment` |
| Jolt WASM (JoltPhysics.js) | Godot's built-in Jolt module through `RigidBody3D` / `StaticBody3D` / joints |
| `BatchedMesh` / instancing | `MultiMeshInstance3D`, visibility ranges, auto LOD |
| Web Workers | `WorkerThreadPool`, `Thread`, `ResourceLoader.load_threaded_request` |
| Preact + signals DOM UI | Native Control UI kit (`res://UI/`), `Theme` resources, Godot signals |
| ICU MessageFormat, `@fontsource/noto-*` | Godot `TranslationServer` + master CSV; Noto font files (OFL) imported as `FontFile` with fallbacks |
| inkjs dialogue | Data-driven dialogue graphs (`res://Data/Dialogue/`, String IDs only); a custom runner in `Sim/Story` (§6.6) |
| zod schemas | Typed `Resource` classes plus a GDScript `DataValidator` run by tests and at load time |
| IndexedDB / OPFS / `CompressionStream` | `FileAccess.open_compressed` under `user://saves/`, versioned JSON payloads |
| Vite, npm workspaces | Godot project + SCons-built engine; `tools/` Python scripts (Blender pipeline, CSV linter) |
| Vitest, fast-check | GUT (selected, §10) + seeded property-style tests in GDScript |
| Puppeteer / headless Chromium visual QA | Godot headless for logic; rendered screenshot tests on CI / user machine (`--write-movie` or viewport capture) |
| Gamepad API | Godot Input (SDL joypads) |
| WebAudio | Godot audio buses, `AudioStreamPlayer3D`, `AudioStreamGenerator` |
| gltf-transform / meshopt / KTX2 encoder | Godot importer (LOD generation, VRAM compression) + Blender export presets |
| Electron wrapper | Native Godot exports (Windows / Linux / macOS) |
| `npm run preview` live preview | Opening the project in the editor, or exported builds (§11) |

## 5. Project layout (planned; created in Stage 1)

```
LONG-HAUL/                       (repository root)
├─ .skills/                      cloned skill repos + godot-4.7.2-api/ (Stage 1)
├─ .github-resources/            cloned reference repos (pinned SHAs)
├─ docs/                         design, technical, production, qa, stage reports
├─ tools/                        Python: blender/ (bpy export), loc/ (CSV lint, pseudo), godot/ (engine build script), world/ (OSM → road graph)
├─ assets-src/                   Blender .blend sources + texture sources (size-guarded)
└─ game/                         ← Godot project root (res://)
   ├─ project.godot
   ├─ Data/                      authored content (Resources .tres / JSON)
   │  ├─ Localization/MasterText.csv   ← single authoritative player-facing text file
   │  ├─ Vehicles/ Cargo/ Industries/ Skills/ Achievements/ Regions/ Depots/ Dialogue/ Missions/
   ├─ Sim/                       PURE simulation (no Node, no SceneTree, no rendering)
   │  ├─ Core/                   SimClock, SimRng, SimEventLog, Ids, Money (paise), Result types
   │  ├─ Rpg/  Contracts/  Ledger/  Fleet/  Depots/  Economy/  Roads/  VehicleModel/  Weather/  Story/  Save/
   ├─ Game/                      Node-side adapters (Godot-dependent)
   │  ├─ Services/               autoload façades: SimHost, LocaleService, SaveService, SettingsService
   │  ├─ World/  Vehicles/  Traffic/  Camera/  Input/  Audio/
   ├─ UI/
   │  ├─ Theme/                  theme.tres, tokens, fonts, icons
   │  ├─ Components/             reusable UI kit (§7)
   │  └─ Screens/                compositions of components
   ├─ Assets/                    imported GLB, textures, audio, fonts (+ .import files)
   ├─ Tests/                     Unit/ Integration/ UI/ Fixtures/ (GUT)
   └─ addons/gut/                pinned GUT 9.7.1 (vendored addon, MIT)
```

The Godot project lives in `game/` so that `docs/`, `tools/` and the hidden `.skills/` and `.github-resources/` directories are never scanned or imported by the editor.

## 6. Simulation / rendering separation

### 6.1 Boundary

```
 ┌──────────────── Presentation (Godot-dependent) ────────────────┐
 │ UI/Screens + UI/Components  ← read view-models, send commands  │
 │ Game/World, Game/Vehicles (RigidBody3D), Traffic, Audio, Camera│
 └───────────────▲───────────────────────────────┬────────────────┘
          events │ (signals emitted by SimHost)   │ commands (typed objects)
 ┌───────────────┴───── Game/Services/SimHost (autoload) ─────────┴┐
 │ owns SimWorld, fixed-step ticking, translates SimEvents→signals │
 └───────────────▲───────────────────────────────┬─────────────────┘
                 │ SimEvent[] / query results     │ execute(cmd) / tick(dt)
 ┌───────────────┴──────────────── Sim/ (pure) ───┴────────────────┐
 │ SimWorld: Ledger · Rpg · Contracts · Economy · Fleet · Depots · │
 │ Roads (graph + routing) · Weather · Story · VehicleModel (math) │
 │ inputs injected: SimContext{clock, rng streams, config, content}│
 └─────────────────────────────────────────────────────────────────┘
```

### 6.2 Rules (enforced by tests)

1. **Every `Sim/**` script `extends RefCounted`** (or `Resource` for data definitions). None of them may reference `Node`, `SceneTree`, `get_tree()`, `Engine`, `OS`, `Time`, `Input`, `DisplayServer`, `RenderingServer`, `PhysicsServer3D`, autoload singletons, or the global RNG (`randi()`, `randf()`, `randomize()`).
   - A static **boundary-lint test** scans `Sim/**/*.gd` for these tokens and fails the suite on any match.
2. **Injected inputs only.**
   - Time comes from `SimClock`: integer game-seconds, advanced only by `tick()`.
   - Randomness comes from named `SimRng` streams, each wrapping its own `RandomNumberGenerator` with an explicit `seed` and a persisted `state` (both verified members). Streams are `contracts`, `fleet_events`, `weather`, `traffic_macro`, `recruitment` and `story`.
   - Economic variables (fuel index, regional prices, rate tables) come from `EconomyConfig` resources and from the deterministic economy state.
3. **Commands in, events out.** The presentation layer never mutates sim state directly.
   - It calls `SimHost.execute(cmd: SimCommand) -> SimResult`. `SimResult` carries `ok`, an error code (a localization String ID), and the produced `SimEvent`s.
   - Example commands: `AcceptContract`, `AllocateSkillPoint`, `PurchaseVehicle`, `AssignDriver`, `BuildDepotModule`, `TakeLoan` and `SetHoursPolicy`.
4. **Queries return immutable view-models** (typed data objects or `Dictionary` snapshots), for example `LedgerSummaryView`, `ContractOfferView` and `DriverCardView`.
   - UI components bind only to view-models, so changing a screen never touches sim logic.
5. **Authoritative state lives only in `Sim/`.**
   - Rendering and UI hold caches that can always be rebuilt from sim queries.
   - Saves serialise `Sim/` state only; the scene graph is never serialised.
6. **The physics boundary.** The player truck's rigid-body dynamics are Godot-dependent (`Game/Vehicles`).
   - The **powertrain, tyre, brake and wear maths** live in pure `Sim/VehicleModel` classes (engine torque curve, clutch, gearbox, differential, Pacejka tyre and brake thermal) and are unit-tested headless.
   - The `RigidBody3D` adapter only gathers contact data (shape casts) and applies the forces the model returns.
   - Physical deliveries report outcomes (econ-km driven, fuel used, damage, time) to the sim as commands.
7. **Determinism.** The same seed + the same command sequence + the same tick count produce an identical `SimWorld.state_hash()`.
   - The economy uses integers only (`int` is 64-bit; money in **paise**).
   - Floats are allowed in vehicle and weather maths but are quantised at the sim boundary: whole game-seconds, whole millilitres of fuel, and wear in 1/10,000 units.

### 6.3 Module contracts (inputs → outputs)

| Module | Key inputs | Key outputs | Tests (headless) |
|---|---|---|---|
| **A. RPG Progression** (`Sim/Rpg`) | XP grants (source, amount), attribute and skill allocation commands, reputation deltas | Level, XP to next level, points, unlocked nodes, effect modifiers (`get_modifier(&"fuel_efficiency")`), achievement unlocks | XP curve values, level-up boundaries, point accounting, prerequisites, respec, reputation tiers, achievement triggers |
| **B. Contract Generator** (`Sim/Contracts`) | Industry stockpiles and demand, cargo definitions, player eligibility (level, certificates, reputation, truck), `SimRng(contracts)`, clock | `ContractOffer[]` (cargo, pickup/drop, weight, deadline, reward in paise, penalties, requirements); lifecycle transitions; delivery scoring | Same seed → identical offers; eligibility filters; pricing bounds and worked example; penalty maths; deadline handling |
| **C. Indian Financial Ledger** (`Sim/Ledger`) | Postings (`account_from`, `account_to`, `amount_paise`, `cause_id`, `timestamp`) | Balances, P&L by period and dimension (truck, driver, customer, depot), cash flow, loan schedules, insurance claims | Double-entry invariant (Σ debits = Σ credits), reconciliation (Σ postings = cash Δ), EMI schedules, rounding rules, **formatter separated** (`Sim/Core/InrFormat`: `₹12,34,567`, `₹4.25 lakh`, `₹1.30 crore`) |
| **D. AI Fleet & Drivers** (`Sim/Fleet`) | Road graph, assignments, driver profiles, truck specs and condition, hours policy, fuel prices, `SimRng(fleet_events)` | Segment-by-segment trip progress, fuel, tolls, rest stops, breakdowns, delivery outcomes, ledger postings | Assignment validation, route selection, fuel and toll cost maths, hours compliance, event probabilities (seeded), no income without a trip, parity with physical deliveries |
| **E. Depot Economy** (`Sim/Depots`) | Depot definitions and modules, regional demand, storage, staff, utilities | Capacity, utilisation, operating costs, cross-dock throughput, depot P&L | Capacity limits, cost accrual per game-day, warehouse in/out conservation, module effects |

These modules implement the designs in `design/rpg-progression.md`, `design/contracts-cargo.md` and `design/business-economy.md` unchanged.

### 6.4 Tick rates

| Loop | Rate |
|---|---|
| Physics | `physics/common/physics_ticks_per_second` = **120** proposed |
| Truck model | Sub-stepped to 240 Hz inside `_integrate_forces` (2 sub-steps). The Stage 1 spike benchmarks 60/120/240 |
| Sim gameplay | 10 Hz fixed accumulator |
| Fleet / macro | Per game-minute (event-driven segment boundaries) |
| Traffic AI v1 (Stage 2) | 20 Hz kinematic step (`TrafficSim`), interpolated per frame; 24 nearest agents mirrored as kinematic physics boxes |
| World streaming (Stage 2) | Tile geometry on `WorkerThreadPool` (≤ 2 jobs); node construction sliced at ≤ 4 ms per frame; environment refresh every 0.5 s |
| Rendering | Physics interpolation enabled |

### 6.4a Open-world runtime (Stage 2)

| Piece | Where | Role |
|---|---|---|
| World data | `Data/World/*.json`, `Sim/World` | Places, corridors, ghats, sites, road classes, traffic mix; authored macro relief (`macro_relief.bin`, rebuilt and checked by `tools/world/build_relief.gd`) |
| Road graph | `Sim/Roads` | Deterministic network compiler, validator, router, tolls, roadside POIs, route quote (pure Sim) |
| Traffic macro state | `Sim/Traffic/traffic_macro.gd` | Class mix per context, diurnal / night / rain / cane-season factors, regional congestion (pure Sim) |
| Tile geometry | `Game/World/Open/tile_builder.gd` | Worker-thread arrays for one 1 km tile (terrain, roads, markings, buildings, vegetation, signs, POIs, occluder) |
| Tile nodes | `Game/World/Open/world_tile.gd` | Main-thread build in steps; height-field terrain collider; surface tags (wet switching); visibility ranges; MultiMesh; occluders |
| Streaming | `Game/World/Open/world_streamer.gd` | Load ring 2 / unload ring 3; floating origin re-base by whole tiles at 2 km |
| Sky / weather | `Game/World/Open/sky_controller.gd` | Sun, moon, sky, fog, rain from `SimClock` + `WeatherState` |
| Traffic | `Game/Traffic/*` | IDM / MOBIL / overtaking / sub-lane agents; MultiMesh rendering; physics proxies |
| Scene | `Game/World/Open/open_world.gd` | Phases LOADING_DATA → LOADING_TILES → PLAYING; truck, camera, HUDs, map, route |

Boundary: streaming, geometry and traffic never call business code; the route quote is a Sim view model that the map only displays.

### 6.5 Save system

- **Format:** `SimWorld.serialize() -> Dictionary`, written as JSON to `user://saves/<career>/slot_[A|B].lhsave` through `FileAccess.open_compressed` (Zstd/GZIP mode, verified enum in Stage 1).
- **Safety:** version field + migrations (`Sim/Save/Migrations/v{N}_to_v{N+1}.gd`); A/B atomic flip; SHA-256 checksum (`HashingContext`); autosave every 5 real minutes; a 30 s session journal.
- **Settings:** stored separately in `user://settings.cfg` (`ConfigFile`), including the **language preference**.
- **Testing:** golden-save fixtures in `Tests/Fixtures/saves/`.

### 6.6 Dialogue and story

- **Format:** dialogue graphs are data (`res://Data/Dialogue/ch01_*.tres` or JSON). Nodes contain a **String ID** (`DLG_CH01_MENTOR_INTRO_001`), a speaker ID, conditions and effects (sim commands), and choices that are also String IDs.
- **Runner:** `Sim/Story/DialogueRunner` is pure logic; presentation calls `tr()`.
- **Why not a plugin:** this keeps every line in `MasterText.csv`, as the localization directive requires.
- **Plugins evaluated, not adopted:**
  - `nathanhoad/godot_dialogue_manager` (MIT, active) uses its own text/translation flow.
  - `ephread/inkgd` (MIT) was last pushed in 2024-08, so it is stale for 4.7.

## 7. Reusable UI kit (Stage 1)

See `design/ui-ux-plan.md` §5 for the full catalogue.

- **Design system:** `UI/Theme/long_haul_theme.tres`, one `Theme` with **type variations** (`Theme.set_type_variation`, verified): `PanelCard`, `PanelInset`, `ButtonPrimary`, `ButtonSecondary`, `ButtonDanger`, `LabelCaption`, `LabelMoney`, `BadgeOk/Warn/Error` and others. A `UiTokens` script holds colour, spacing, radius and typography constants, which are used only to generate the theme.
- **Components:** each is a `.tscn` + typed script under `UI/Components/<Category>/`, using `class_name` and exposing typed setters and signals.
  - Data: `DataTable` (virtualised rows, `SortableHeader`), `TransactionRow`, `StatCard`, `FinancialSummaryCard`, `StatusBadge`, `ProgressMeter`.
  - Business: `LedgerCard`, `FleetVehicleCard`, `DriverCard`, `DepotCard`, `ContractCard`, `ReportChart`.
  - RPG: `AttributeRow`, `XpBar`, `SkillNode`, `SkillLink` (drawn in `_draw`), `AchievementCard`, `ReputationMeter`.
  - Map: `MapPin`, `MapTooltip`, `RoutePanel`.
  - General: `Dialog`, `ConfirmPanel`, `TabNav`, `Dropdown`, `FilterBar`, `Toast`, `Tooltip`, `SearchField`, `ScrollList`.
- **Localization-safe by construction.** Components take **String IDs** (`set_title_key(&"UI_FLEET_MANAGEMENT")`), never literal text. Labels use `autowrap_mode` and container-driven sizing, with no fixed widths.
- **Composition rule:** Stage 4–6 screens compose kit components. Any new component needs a short justification and must be added to the kit, not to a screen.
- **Verification:** a component gallery scene (`UI/Screens/Dev/ComponentGallery.tscn`), plus GUT tests that instantiate each component, feed fixture view-models, simulate input (`InputEventMouseButton` / actions) and assert the signals and state changes. A "no dead controls" crawler walks every `BaseButton` in each screen and asserts that a connection exists and has an observable effect.

## 8. Asset pipeline summary (detail in `production/asset-repository-plan.md`)

**Flow:** Blender 5.3 → glTF 2.0 / GLB (export preset script `tools/blender/export_glb.py`) → Godot importer, with `.import` settings committed → validation scripts (triangle, material and texture budgets).

**Node-name import hints verified in 4.7.2 source** (`editor/import/3d/resource_importer_scene.cpp`):

- The hints are `col`, `convcol`, `colonly`, `convcolonly`, `navmesh`, `occ`, `occonly`, `rigid`, `vehicle`, `wheel`, `noimp`, `vcol`, `alpha`.
- Each hint matches as a `-hint` or `_hint` suffix, or as a `$hint` token. Trailing digits and underscores (e.g. Blender's `.001` → `_001`) are stripped before matching.
- Collision via per-node import options (`generate/physics`, `physics/shape_type`) is preferred for production assets because it is explicit and reviewable. Name hints are used for simple kit pieces.

## 9. C# policy

**Default:** typed GDScript everywhere.

**Using C# for a module requires an ADR showing all three of the following:**

1. A benchmark (GDScript vs C#) with ≥ 3× improvement on a budget-relevant hot path.
2. A verification path: the .NET-enabled Godot 4.7.2 build plus a .NET SDK on CI or the user's machine. **The sandbox cannot compile C#** (no .NET SDK, NuGet unreachable).
3. Interop cost assessed (marshalling between GDScript and C#).

**Alternative hot-path option:** a GDExtension in C++ (godot-cpp, MIT; gcc is available, so it can be built and tested in the sandbox). This is open decision D-14.

**Candidate hot paths to benchmark in Stage 1:** road-graph routing (first try the built-in `AStar3D`), traffic IDM updates for 200 agents, the 500-truck fleet tick, and the tyre-model sub-steps.

## 10. Headless testing architecture

| Item | Choice | Evidence |
|---|---|---|
| Framework | **GUT 9.7.1** (`bitwes/Gut`, tag `v9.7.1` → `aeb5d4f…`, MIT, maintained `godot_4_7` branch "for 4.7.x") | GitHub API (T10) |
| Alternative | GdUnit4 6.2.3 (`godot-gdunit-labs/gdUnit4`, tag `v6.2.3` → `f2e4f86…`, MIT). Its compatibility table lists 4.7 / 4.7.1; its C# test support is only useful if C# is adopted | GitHub API (T10) |
| Runner | `tools/test.sh` wraps `godot --headless --path game -s addons/gut/gut_cmdln.gd -gdir=res://Tests/Unit,res://Tests/Integration -ginclude_subdirs -gexit -gjunit_xml_file=<abs path>/test-results/junit.xml` | The option names `-gdir`, `-ginclude_subdirs`, `-gexit`, `-gjunit_xml_file` and `-gconfig` exist in `addons/gut/cli/gut_cli.gd` at tag v9.7.1 (T10). A headless run on our 4.7.2 build passed (T11: correct exit codes 0/1, JUnit XML written). |
| Suites | `Tests/Unit` (pure sim, no scene tree), `Tests/Integration` (sim + services + headless scenes), `Tests/UI` (component instantiation + input simulation, headless-capable), `Tests/Render` (CI / user machine only) | — |
| Fixtures | Seeded `SimContext` factories; golden saves; content fixtures | — |
| Reporting | JUnit XML + console summary; counts reported in stage reports | — |
| Lint | Boundary lint (§6.2), deprecated-API lint (§1), localization lint (no hard-coded player-facing strings, CSV integrity) | — |

**Stages 4 and 5 are fully testable without the 3D world:** `Tests/Unit` constructs a `SimWorld` from fixtures only.

## 11. Build, run and distribution

- **Engine binary:**
  - `tools/godot/build_godot.sh` reproduces the sandbox source build (pinned tag; SCons 4.11.1 from PyPI; `platform=linuxbsd target=editor`, and for the sandbox `x11=no wayland=no accesskit=no`).
  - The user and CI use the **official 4.7.2-stable editor** (same version) downloaded from godotengine.org or GitHub on their side.
- **Play-testing:**
  1. The user opens `game/project.godot` in Godot 4.7.2 and presses Play.
  2. Exported builds (Windows / Linux / macOS) come from CI, if Actions is enabled, using official export templates.
- **Performance verification** stays on the user's hardware (`performance-strategy.md`).

## 12. Data model highlights (unchanged from rev. 1)

- **IDs:** stable `StringName` slugs (`&"veh.sahyadri.lp1109"`).
- **Money:** integer paise.
- **Time:** integer game-seconds.
- **Distance:** each road segment carries `econScale`, and the economy uses real-equivalent km.
- **Ledger:** double-entry.
- **Player-facing text:** String IDs only (`technical/localization-architecture.md`).

## 13. Third-party dependencies (proposed; pinned in Stage 1)

| Item | Version / SHA | Licence | Use |
|---|---|---|---|
| Godot Engine | 4.7.2-stable `ed1daf0…` | MIT | Engine |
| GUT | 9.7.1 `aeb5d4f…` | MIT | Tests (vendored in `game/addons/gut/`) |
| GdUnit4 | 6.2.3 `f2e4f86…` | MIT | Evaluated alternative (not vendored) |
| SCons | 4.11.1 (PyPI) | MIT | Engine source build |
| Noto Sans + Noto Sans Devanagari (font files) | Pinned at acquisition | OFL-1.1 | UI typography (Latin + Devanagari) |
| Blender (`bpy` 5.3.0, PyPI, needs Python 3.13) | 5.3.0 | GPL (tool only; exported assets are not GPL-encumbered) | Asset pipeline |
| gdtoolkit (gdlint / gdformat) | 4.5.0 (PyPI) | MIT | Evaluate for 4.7 syntax compatibility before adoption |

## 14. Architectural risks (summary; full register in `production/risk-register.md`)

| Risk | Mitigation |
|---|---|
| Visual ceiling (RK-01) | Art direction, Forward+ features at tiers |
| GDScript performance on hot paths (RK-22) | Benchmarks; C++ helpers; ADR-gated C# or GDExtension |
| API drift / legacy syntax (RK-23) | Version lock, deprecated-API lint, verified API notes |
| No rendering in the sandbox (RK-02 / RK-24) | CI with Mesa or the user machine for rendered tests |
| Engine build cost (RK-07) | Scripted, cached source build |
| Large-world precision (RK-25) | Floating origin |
| Steering-wheel force feedback (RK-21) | Out of scope for v1.0 or a GDExtension |
