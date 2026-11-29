# LONG HAUL — Stage 0 Report: Research, Assessment & Master Plan (revision 2)

**Date:** 2026-11-29 · **Branch:** `arena/930926a0-long-haul` · **Base commit:** `ccb28e0` (Initial commit) · **PR:** #1

**Stage 0 scope (as authorised):** research, assessment and planning only. **No gameplay code, no final assets, no project restructuring, no cloning into the repository.**

**Revision 2** incorporates two user directives received 2026-11-29:

1. **Godot 4.7.2 Technology & Architecture Directive.** It replaces the web stack (ADR-001) with Godot 4.7.2 (ADR-002). It also mandates simulation/rendering separation, headless tests, the `.skills/godot-4.7.2-api/` reference, a reusable Control UI kit and a Blender 5.3 → glTF pipeline.
2. **Localization & Multi-Language Architecture Directive.** English is the source language, there are String IDs only, all text lives in a master CSV, and Hindi comes only at a dedicated Localization Stage triggered by the exact phrase `INITIATE LOCALIZATION STAGE`.

**Outcome:** design documents updated (16 documents + research log + this report). **Awaiting explicit user approval before Stage 1.**

## Document index

| # | Document | Path | Rev. 2 change |
|---|---|---|---|
| — | Research log (R1–R36, tests T1–T12, open questions) | `docs/research/research-log.md` | R31–R36, T8–T12 added |
| 1 | Game Design Document | `docs/design/game-design-document.md` | Platform → native Godot |
| 2 | **Technical Architecture (Godot 4.7.2)** | `docs/technical/architecture.md` | **Rewritten** |
| 3 | **Localization Architecture** | `docs/technical/localization-architecture.md` | **New** |
| 4 | **Godot 4.7.2 API Reference Strategy** | `docs/technical/godot-api-reference-strategy.md` | **New** |
| 5 | Performance Strategy | `docs/technical/performance-strategy.md` | Rewritten for Godot |
| 6 | World & Geography | `docs/design/world-geography.md` | Unchanged |
| 7 | Indian Authenticity & Visual Reference | `docs/design/indian-authenticity-reference.md` | §6.1 localisation revised |
| 8 | Vehicles & Physics | `docs/design/vehicles-physics.md` | Godot RigidBody3D / Jolt architecture |
| 9 | RPG Progression | `docs/design/rpg-progression.md` | Unchanged (logic is engine-agnostic) |
| 10 | Contracts & Cargo | `docs/design/contracts-cargo.md` | Unchanged |
| 11 | Business & Economy | `docs/design/business-economy.md` | Unchanged |
| 12 | Story & Characters | `docs/design/story-characters.md` | Dialogue → String-ID dialogue graphs |
| 13 | UI/UX Plan | `docs/design/ui-ux-plan.md` | **Native Godot UI kit** catalogue |
| 14 | Asset & Repository Acquisition Plan | `docs/production/asset-repository-plan.md` | Godot repos; Blender → GLB → Godot conventions |
| 15 | Risk Register | `docs/production/risk-register.md` | RK-21 to RK-28 added; web risks retired |
| 16 | QA & Testing Strategy | `docs/qa/testing-strategy.md` | Headless Godot + GUT |

---

## 1. Project assessment

**Repository state** (verified with `git log` / `git ls-files`):

- 2 commits: `ccb28e0` Initial commit, and `c02f832` Stage 0 revision 1 (docs only).
- Tracked files: `README.md` (2 lines) and `docs/**`.
- **No code, no Godot project, no assets, no tests, no CI configuration.**
- The repository is private. The GitHub Actions permission check returned 403 (T5), so whether Actions runs is unknown.

**Previous web-stack assumptions found and replaced:**

- Revision 1 (`c02f832`) had web-stack terms on many lines: by case-insensitive grep, 44 lines in the architecture doc, 19 in this report, 11 in performance and 8 in QA, plus mentions in the GDD, vehicles, UI, asset-plan, story and risk docs.
- All are now replaced. The final grep results are recorded in §13.
- See architecture §4 for the replacement map.

**Production environment** (verified):

- **Machine:** Debian 12, 2 vCPU, 3.8 GiB RAM, **no GPU**, gcc 12, Python 3.11, no .NET, no Xvfb/Mesa, no git-lfs.
- **Downloads:** GitHub *release binaries* are blocked (T1), so there are no official Godot editor or export-template downloads here.
- **Godot 4.7.2 from source (T8):** the tarball came from codeload (allowed) and SCons 4.11.1 + pkgconf from PyPI. The headless-only editor build (`x11=no wayland=no accesskit=no`, SCU build) **passed** (§1.1).
- **Engine source checks (T9):** the 4.7.2 source and core class reference (810 XML files, 411 `deprecated=` entries) were used to verify every engine fact the plan relies on (API reference strategy §7).
- **Repositories (T10):** GUT 9.7.1 and GdUnit4 6.2.3 metadata, licences and CLI options were checked through the GitHub API.

**Conclusion:** this is a greenfield project. Every game requirement is **Not implemented / Not tested**. Godot 4.7.2 is feasible as the engine. Logic, UI-logic, physics-scenario, localization and import tests can run headless here: the toolchain is proven by T8, T11 and T12 (§1.1). Rendered and visual verification must happen on the user's hardware or CI.

### 1.1 Godot 4.7.2 build and headless test feasibility (T8, T11)

| Test | Result | What it proves | What it does **not** prove |
|---|---|---|---|
| **T8** Godot 4.7.2 source build | **Passed**: exit 0, SCons-reported time 30 min 11 s on 2 vCPU; `--headless --version` → `4.7.2.stable.custom_build` | The pinned engine can be built reproducibly here, so headless import, scripts and tests are possible | Rendering, display, GPU performance, export templates (not built) |
| **T11** GUT 9.7.1 headless run | **Passed**: 4/4 passing (exit 0), and a deliberate failure was reported (exit 1); JUnit XML written | The test toolchain and CI exit-code contract work on 4.7.2 | Any project functionality (the probe was throwaway, not project code) |
| **T12** Master CSV import probe | **Passed**: `_` metadata columns create no locales; `en` messages resolve; named `{placeholder}` formatting works | The core of the localization design works at runtime | `?plural`/`?context`, live switching, Devanagari fallback (Stage 1 probes) |

The build and probes lived only in `/tmp`. Nothing was added to the repository, and `/tmp` does not persist, so Stage 1 rebuilds the engine with a committed script (`tools/godot/build_godot.sh`, about 30 minutes).

## 2. Requirements coverage matrix

Legend:

- **Impl** = implementation status.
- **Test** = verification status.
- **Plan** = where the requirement is designed and in which stage it is built (S1–S7; **SL** = Localization Stage).

| Brief area | Requirement (summary) | Impl | Test | Evidence today | Plan (doc → stage) |
|---|---|---|---|---|---|
| §1–2 Vision | Realistic 3D Indian trucking RPG + business sim | Not implemented | Not tested | No game code | GDD → S1–S7 |
| **Engine** | **Godot 4.7.2 is the actual engine; no web stack** | Decision made (ADR-002); not implemented | Toolchain proven: T8 build, T9 static, T11/T12 runtime (§1.1) | `architecture.md` §1–4 | S1 |
| Engine | Version lock; no legacy/unverified APIs | Plan | Not tested | Architecture §1, API strategy | S1 (lints) → all |
| **Simulation** | RPG, contracts, INR ledger, fleet, depots as engine-light, deterministic modules with defined I/O | Design (module contracts) | Not tested | Architecture §6 | S1 (foundations), S4, S5 |
| **Testing** | Headless automated tests (GUT/GdUnit4) | Framework selected (GUT 9.7.1); toolchain only | T11: headless run works on 4.7.2 (exit codes, JUnit); no project tests exist yet | `testing-strategy.md` §2 | S1 → all |
| **API refs** | `.skills/godot-4.7.2-api/` (10 files) | Plan only (Stage 0 must not create it) | n/a | `godot-api-reference-strategy.md` | S1 |
| **UI kit** | Reusable native Control component library + theme | Design (catalogue) | Not tested | `ui-ux-plan.md` §5 | S1, composed in S4–S6 |
| **Asset pipeline** | Blender 5.3 → glTF/GLB → Godot import conventions (collision, LOD, naming) | Design; import hints verified in source | Not tested (runtime probe in S1) | Asset plan §5.3 | S1 (pipeline), S2+ |
| **Localization** | String IDs only; master CSV; English source; Hindi at SL; live switching; audit | Design | CSV design runtime-probed (T12); framework not implemented | `localization-architecture.md` | S1 (framework + lints) → SL |
| World | ≥5 interconnected regions, real cities and highways, compressed but believable | Design (6 regions, 19 corridors) | Not tested | `world-geography.md` | S2 |
| World | Map footprint, scale, streaming | Design (≈52×47 km, 1:20, 1 km tiles) | Not tested | `world-geography.md` §2, architecture §3 | S1 (prototype), S2 |
| Roads | Expressways, NH, SH, village, ghats, tolls, junctions | Design | Not tested | `world-geography.md` §5 | S2 |
| Authenticity | Left-hand traffic, RHD, Indian trucks, signage, regional languages, no stereotypes | Design | Not tested | Authenticity doc (regional text → D-13) | S2, S3, S6 |
| Vehicles | Indian truck roster, bodies, trailers | Design (11 models) | Not tested | `vehicles-physics.md` §2 | S3 |
| Physics | Mass, CoG, torque, gearbox, diff, suspension, tyres, articulation, sway, cargo | Design (custom RigidBody3D vs VehicleBody3D benchmark) | Not tested | `vehicles-physics.md` §3–4, §9 | S1 (spike), S3 |
| Damage/maintenance | Wear, failures, workshops | Design | Not tested | `vehicles-physics.md` §5 | S3 |
| Upgrades/customisation | Functional upgrades; visual customisation on the 3D truck | Design | Not tested | `vehicles-physics.md` §6 | S3 |
| Truck mastery | Per-truck mastery | Design | Not tested | `vehicles-physics.md` §7 | S3–S4 |
| RPG | 6 attributes, 5 skill trees, XP curve, reputation, achievements, fatigue | Design | Not tested | `rpg-progression.md` | S4 |
| Contracts | Cargo catalogue, contract types, generation, pricing, scoring | Design (≈45 cargo, 16 types) | Not tested | `contracts-cargo.md` | S4 |
| Economy | INR, lakh/crore formatting (separate from calculation), integer paise | Design | Not tested | Architecture §6.3 C, localization §4 | S1 (formatter + ledger core), S4–S5 |
| Business | 7 business stages | Design | Not tested | `business-economy.md` §5 | S5 |
| Fleet | Individual AI drivers on real routes; **no fake passive income** | Design | Not tested | `business-economy.md` §6–7, architecture §6.3 D | S5 |
| Depots | Physical, upgradeable depots | Design | Not tested | `business-economy.md` §8 | S5 |
| Finance | Ledger, reports, loans, insurance | Design | Not tested | `business-economy.md` §4, §9 | S1 (core), S5 |
| Story | Chapters, characters, choices, missions | Design (6 chapters) | Not tested | `story-characters.md` | S6 |
| Dynamic world | Day/night, weather, seasons, closures, events | Design | Not tested | GDD §6 | S2, S4–S6 |
| Traffic | Indian traffic mix, AI behaviour | Design | Not tested | Architecture §3, performance §4 | S2 |
| UI/UX | All screens functional, no decorative UI | Design | Not tested | `ui-ux-plan.md` | S1–S6 |
| Audio | Vehicle, world, music (licensed/original only) | Design | Not tested | GDD §9, asset plan §6 | S3, S6 |
| Save/load | Robust, versioned saves; language preference persisted | Design | Not tested | Architecture §6.5 | S1 |
| Assets | Readymade + Blender 5.3; licences | Plan | T3 (`bpy` needs Py 3.13) | Asset plan | S1 → S6 |
| Skills/repos | Recommendations; clone to root `.skills/` and `.github-resources/` later | Recommendation only (**nothing cloned into the repo**) | n/a | Asset plan §2–3 | S1 |
| Performance | Targets and strategy | Plan only; **no target met** | Not tested | `performance-strategy.md` | Every stage |
| QA | Testing strategy, honest reporting | Plan only | n/a | `testing-strategy.md` | Every stage |

## 3. Indian world design proposal (unchanged; detail in `world-geography.md`)

**"Paschim–Dakshin Corridor".** Six interconnected regions:

1. Mumbai Metropolitan & Konkan
2. Pune & the Western Ghats
3. **Marathwada & Solapur (start: Dharashiv)**
4. Vidarbha
5. Gujarat Industrial Corridor & Kutch
6. Southern Deccan

- **Scale:** 1:20 open country; ghats 1:6–1:10; cities 1:4–1:6.
- **Footprint:** about 52 × 47 km, about 1,900 one-kilometre tiles.
- **Roads:** 19 corridors (≈6,040 real km → ≈312 game km of trunk road).
- **Economy:** priced on real-equivalent distance (`econScale`).
- **Off-map trade:** border transfer yards.
- **To verify:** NH numbers marked *(verify)*, before any appear in-game.

## 4. Engine / architecture (ADR-002: Godot 4.7.2; detail in `architecture.md`)

| Topic | Decision |
|---|---|
| Engine | **Godot 4.7.2-stable** (`ed1daf0…`), Forward+, built-in **Jolt** physics (the default for new 4.7.2 projects, verified in source) |
| Language | **Strictly typed GDScript**. C# only by ADR with a ≥3× benchmark gain and a verification path; the sandbox cannot compile C#. GDExtension C++ is the alternative (D-14) |
| Web stack | **Removed entirely.** Replacement map in architecture §4 (three.js → Forward+; Jolt WASM → built-in Jolt; Preact → Control UI kit; inkjs → String-ID dialogue graphs; IndexedDB → `user://` compressed saves; Vitest → GUT; Electron → native exports) |
| Project layout | Godot project in `game/` (`res://`): `Data/` (incl. `Localization/MasterText.csv`), `Sim/` (pure), `Game/` (Node adapters), `UI/` (Theme, Components, Screens), `Assets/`, `Tests/`, `addons/gut/` |
| **Simulation / rendering boundary** | `Sim/**` extends `RefCounted` only. No Node, SceneTree, Engine/OS/Time/Input or global RNG (lint-enforced). Injected `SimClock` and named seeded `SimRng` streams. **Commands in, events out** through the `SimHost` autoload. UI binds to immutable view-models. Saves hold sim state only. Integer paise. Determinism is tested by `state_hash` |
| Modules | A RPG · B Contract Generator · C Indian Financial Ledger · D AI Fleet & Drivers · E Depot Economy, each with explicit input/output contracts (architecture §6.3) |
| Physics | Custom `RigidBody3D` truck (shape-cast wheels; pure `Sim/VehicleModel` maths), **benchmarked against `VehicleBody3D`** before committing |
| Testing | **GUT 9.7.1** headless (`godot --headless --path game -s addons/gut/gut_cmdln.gd …`). GdUnit4 6.2.3 is the evaluated alternative. **Stages 4–5 are testable without the 3D world** |
| API context | `.skills/godot-4.7.2-api/` (10 files) created in Stage 1 from rank-1 sources (4.7.2 source + XML), tagged `[RUN]/[SRC]/[XML]/[DOC]`; deprecated-API lint (411 `deprecated=` entries in the 4.7.2 core class XML) |
| UI | Native Control UI kit + single `Theme` with type variations; String-ID-only component API |
| Localization | Master CSV (`keys,en,?plural,_meta…`; `_` columns ignored by the importer, verified); named `{placeholders}`; our own placeholder-safe pseudolocalizer (the built-in one only protects `%s`-style, verified); Hindi only at SL |
| Distribution | The user opens `game/project.godot` in the official Godot 4.7.2 editor, or runs CI-exported builds (Windows / Linux / macOS, D-2) |

**Honest trade-offs:**

- The visual ceiling is below UE5 (RK-01).
- GDScript hot-path performance must be benchmarked (RK-22).
- The sandbox can't render, so visual QA depends on the user or CI (RK-24).
- The engine must be built from source here (RK-07).

## 5. Vehicle physics approach (detail in `vehicles-physics.md`)

- **Physics engine:** Godot's built-in Jolt (`RigidBody3D`, joints), with a 120 Hz physics tick and the truck model sub-stepped to 240 Hz.
- **Pure `Sim/VehicleModel`** (unit-tested headless):
  - torque-curve tables, turbo lag, engine/exhaust brake;
  - clutch; 5–9-speed gearboxes, splitter/range, AMT;
  - open/locking differentials, tandem bogies;
  - Pacejka tyres with load sensitivity and surface μ;
  - multi-leaf / air suspension;
  - air brakes with thermal fade.
- **Trailer:** a separate `RigidBody3D`, with the fifth wheel as a `Generic6DOFJoint3D` / `ConeTwistJoint3D`.
- **Cargo:** behaviour classes that shift the CoG and axle loads.
- **Validation:** gradeability ≈21 km/h loaded at 6%, braking ≈35 m from 60 km/h, the SSF rollover threshold, slosh, jackknife, and determinism of the pure model.
- **`VehicleBody3D` is not assumed adequate.** The Stage 1 spike compares it with the custom model, and the decision is made in Stage 3.

## 6. RPG & business architecture (designs unchanged; implementation now in `Sim/`)

- **RPG:** 6 attributes; 5 skill trees with specialisations at L15 and L30; `XP_to_next(L) = 800 + 450 × (L−1)^1.5`; reputation, about 120 achievements, fatigue. → `Sim/Rpg`.
- **Contracts:** industry-driven generation, pricing `max(rate × t × km, floor × km) × modifiers`, seeded and deterministic. → `Sim/Contracts`.
- **Ledger:** double-entry, integer paise, reconciliation invariant; the formatter `InrFormat` is separate (`₹12,34,567`, `₹4.25 lakh`, `₹1.30 crore`; suffixes are String IDs). → `Sim/Ledger`.
- **Fleet:** macro simulation on the real road graph (segment-by-segment fuel, tolls, rest, events). AI trucks are promoted to physical traffic near the player. Parity tests vs physical trips. **No income without a trip.** → `Sim/Fleet`, running on `WorkerThreadPool` against snapshots.
- **Depots:** capacity, utilisation, operating costs, cross-docking. → `Sim/Depots`.

## 7. Asset strategy (detail in `asset-repository-plan.md` §5)

- **Sources, in order:** original Blender 5.3 assets → CC0 → vetted CC-BY → paid (compiled-game licences) → procedural kits.
- **Pipeline:** `assets-src/*.blend` → `tools/blender/export_glb.py` → `game/Assets/**.glb` → Godot import with committed `.import` settings + an `EditorScenePostImport` script → validator + GUT import tests.
- **Conventions:**
  - Names: `<category>_<asset>_<part>`, `M_<surface>`, `T_<asset>_<map>`, `<asset>_<action>-loop`.
  - Collision: **verified 4.7.2 hints** `-col / -convcol / -colonly / -convcolonly / -navmesh / -occ / -occonly / -noimp`; explicit per-node `generate/physics` + `physics/shape_type` preferred for production.
  - LODs: automatic importer LODs (`meshes/generate_lods`, default true). **There is no manual LOD naming in 4.7.2**, so HLOD uses visibility ranges.
- **Optimisation gate per asset:** triangles, materials, texture resolution, draw calls, collision complexity, LOD, memory, streaming fit.
- **Rules:** no LFS; size guard; `THIRD_PARTY.md`; fictional OEMs only.
- **Audio:** original / CC0 / licensed only. Voice production is D-8.

## 8. GitHub skills & repository recommendations (nothing cloned into the repo)

| Destination | Recommendation |
|---|---|
| `.skills/godot-4.7.2-api/` | **Our own verified notes** (Stage 1) |
| `.skills/` | `gamedev-skills/awesome-gamedev-agent-skills` @ `c6ca6c4…` (Apache-2.0; **16 Godot skills stated as verified against 4.7.2**, cross-checked before use). `anthropics/skills` only for generic skills (`webapp-testing` dropped) |
| `.github-resources/` | `godotengine/godot` @ `4.7.2-stable` (sparse: `doc/`, importers, Jolt module); `godotengine/godot-docs` branch `4.7` (CC BY 3.0); `bitwes/Gut` @ `v9.7.1` (vendored addon); `godot-gdunit-labs/gdUnit4` @ `v6.2.3` (evaluation); `gdtoolkit` (verify 4.7 syntax); `eclipse-sumo/sumo` (reference only); `godot-cpp` only if D-14 picks GDExtension |
| Not adopted | `godot_dialogue_manager` (its translation flow conflicts with the master CSV); `inkgd` (stale); all web-stack repos |

**Note on Stage 0 research activity:** the Godot 4.7.2 source was downloaded and built in `/tmp` purely as a feasibility test (T8). It is **outside the repository**, not committed, and not persistent.

## 9. Performance strategy & preliminary targets (`performance-strategy.md`)

| Tier | Hardware class | Target |
|---|---|---|
| Minimum | Iris Xe / Radeon 680M, 8 GB | 1080p output with FSR2 at about 67%, Low, 30 fps |
| Recommended | GTX 1660 / RTX 3050, 16 GB | 1080p High, 60 fps |
| High | RTX 3060 Ti+ | 1440p Ultra, 60 fps |

- **Budgets:** 16.6 ms frame budget split by system; ≤ 2,000 draw calls; ≤ 200 kinematic and ≤ 24 physical traffic agents; a fleet worker budget of 50 ms per game-hour for 500 trucks; an install size estimate of ≈0.9–1.5 GB.
- **None of these targets is verified.** GPU performance will be measured only on the user's hardware with the built-in benchmark route and perf HUD (`Performance` monitors). Sandbox benchmarks are CPU-relative only.

## 10. Roadmap (seven stages + the Localization Stage)

Each stage ends with a stage report and **requires separate user approval**. The Localization Stage starts **only** on the exact trigger `INITIATE LOCALIZATION STAGE`.

### Stage 1 — Technical Foundation & Verification Area

- **Goals:** a genuine Godot 4.7.2 project with the four directive foundations, plus a small verification area with one drivable prototype truck.
- **Dependencies:** user approval; D-3 (CI), D-4 (hardware). T8/T11 have passed, so the sandbox toolchain is viable (§1.1).
- **Subsystems / deliverables:**
  1. **Engine and project:** `tools/godot/build_godot.sh` (reproducible sandbox build); `game/project.godot` (4.7 features, Forward+, Jolt, physics interpolation); version-check test; folder layout.
  2. **API reference:** `.skills/godot-4.7.2-api/` (10 files) from rank-1 sources; `api_extract.py`, deprecated-API lint, first runtime probes (import hints, CSV import, Jolt joints, translation switching).
  3. **Simulation foundations:** `Sim/Core` (SimClock, SimRng streams, events, Result, IDs, Money/paise, `InrFormat`), `SimWorld` command/event skeleton, `Sim/Ledger` core (double-entry, reconciliation), `Sim/Save` (A/B compressed JSON, migrations), boundary lint.
  4. **Headless testing:** GUT 9.7.1 vendored; `tools/test.sh`; JUnit output; unit tests for all foundations; determinism test.
  5. **UI kit:** Theme + tokens + fonts (Noto Sans + Noto Sans Devanagari fallback); the full component catalogue (ui-ux-plan §5.2); component gallery; working main menu, settings (language list = English), ledger prototype; component tests and the "no dead controls" crawler.
  6. **Localization framework:** `MasterText.csv` (English only), `LocaleService`, CSV lint, hard-coded-string scan, runtime pseudo-locale, Devanagari typography fixture test.
  7. **Asset pipeline:** Blender export script (subject to the `bpy` / Python 3.13 build), import conventions verified by probe, validator, 2–3 sample assets (greybox truck, road kit piece, prop).
  8. **Rendering and physics validation:** a verification scene (test track with a ghat gradient, speed-breaker, wet/dry patches, docking bay); custom `RigidBody3D` truck v0 vs `VehicleBody3D` benchmark; Forward+ environment setup; perf HUD + benchmark harness.
- **Gameplay outcome:** drive a prototype Indian rigid truck (RHD, left-hand traffic) around the verification area on the user's machine; save and reload; change settings.
- **Assets:** greybox / prototype, clearly labelled placeholders; CC0 test textures.
- **Testing:** all unit, UI and localization tests headless in the sandbox; physics spike scenarios headless; the visual check and 60 fps check on the user's hardware.
- **Acceptance:**
  - The project opens and runs in Godot 4.7.2.
  - All headless suites are green, with counts reported.
  - Zero boundary, deprecated-API or localization lint violations.
  - The UI kit gallery is fully interactive.
  - API notes exist with verification tags.
  - The physics benchmark is recorded.
  - Skills/repos are cloned, pinned and documented, and `THIRD_PARTY.md` exists.
- **Risks:** RK-02, RK-04, RK-07, RK-08, RK-22, RK-23, RK-24.

### Stage 2 — Indian Open World

- **Goals:** a playable world on the established Godot world, rendering and asset architecture. The start region is fully built; the other regions are built at corridor level.
- **Dependencies:** Stage 1; D-6 (DEM), D-7 (map scope), D-13 (diegetic regional text), D-9 (reviewers); verified NH numbers.
- **Subsystems:**
  - OSM → road graph (`tools/world`, `Sim/Roads`); road mesh generation from imported kits; terrain chunks.
  - 1 km tile streaming (`load_threaded_request`), floating origin, HLOD visibility ranges, occluders, `MultiMesh` vegetation.
  - Traffic AI v1 (kinematic, IDM/MOBIL, two-wheeler sub-lane, Indian mix probe).
  - Weather and time of day (`Environment`, sky, fog); signage system; world map component (UI kit `MapPin`/`RoutePanel`).
- **Boundary:** streaming, geometry and traffic stay independent from business calculations; traffic macro state lives in `Sim/`.
- **Gameplay outcome:** free-roam driving across corridors with day/night, monsoon, traffic, dhabas and tolls.
- **Assets:** Marathwada building kits, road furniture, signage, vegetation, traffic vehicles v1 (Blender → GLB pipeline).
- **Testing:** road-graph validation, streaming hitch tests (user hardware), traffic-mix probe (headless), import tests, new-string localization audit.
- **Acceptance:** the start region at hero/corridor fidelity; all 6 regions connected at corridor fidelity (any shortfall reported with user approval); hitch < 50 ms on user hardware.
- **Risks:** RK-03, RK-09, RK-13, RK-17, RK-25, RK-27.

### Stage 3 — Trucking & Vehicle Physics

- **Goals:** a production vehicle simulation and roster.
- **Approach:** decide between custom `RigidBody3D` and `VehicleBody3D` from benchmarks (cost per tick, stability at 28.5 t / 43.5 t, multi-axle support, envelope accuracy); then build the full `Sim/VehicleModel` (Pacejka, leaf/air suspension, air brakes with fade, diff locks, retarders), trailers and fifth wheel, cargo physics, damage and wear; workshops, dealerships, upgrades and customisation (UI kit screens); cockpits; vehicle audio.
- **Gameplay outcome:** buy, drive, maintain, upgrade and customise Indian trucks, with loads that change handling.
- **Assets:** 11 truck models with interiors (staged), bodies and trailers, workshop and dealer locations, engine sound sets.
- **Testing:** pure-model unit tests; physics envelopes (vehicles-physics §9); repeatability; UI component tests for the garage, dealer and workshop.
- **Acceptance:** all roster trucks drivable within validated envelopes; any placeholder trucks listed honestly.
- **Risks:** RK-04, RK-06, RK-17, RK-21, RK-22.

### Stage 4 — RPG & Contract Systems

- **Goals:** the career loop, implemented as independent simulation modules.
- **Subsystems:**
  - `Sim/Economy` industries and stockpiles; `Sim/Contracts` generation, pricing, negotiation, scoring.
  - Route planning on the graph; fuel, tolls, rest and fatigue; weighbridges.
  - `Sim/Rpg` XP and levels, attributes, 5 skill trees, reputation, achievements.
  - Quest engine core (`Sim/Story`).
  - **UI composed from the Stage 1 kit:** job board, contract compare, delivery result, profile, skill trees.
- **Testing:** **headless GUT suites with seeded fixtures, without the 3D world**: XP and levelling, skill unlocking, contract generation determinism, rewards and penalties, pricing bounds; an integration test (accept → autopilot deliver → payment + XP); Monte-Carlo balance v1.
- **Acceptance:** every skill node has a tested, observable effect; contract generation is reproducible by seed; balance within ±25% of the pacing table; all new strings in the CSV with metadata.
- **Risks:** RK-10, RK-26.

### Stage 5 — Business & Logistics

- **Goals:** the logistics empire, independent of rendering.
- **Subsystems:**
  - `Sim/Ledger` (full: reports, loans, insurance, tax abstraction); `Sim/Fleet` (assignments, driver simulation, routing, scheduling, fuel, maintenance, events, outcomes, revenue, expenses; `WorkerThreadPool`); `Sim/Depots` (capacity, utilisation, demand, operating and property costs, efficiency, revenue).
  - Physical promotion of fleet trucks into traffic.
  - **Business screens composed from the UI kit:** dashboard, fleet, drivers/HR, dispatch, depots, finance.
- **Testing:** headless GUT: financial transactions, reconciliation, lakh/crore formatting, driver assignments, fleet operating costs, fuel calculations, depot economics, save/load; macro↔physical parity; the 500-truck benchmark; soak.
- **Acceptance:** no income without simulated trips (test-proven); parity within tolerances; repeatable results; the fleet benchmark within budget.
- **Risks:** RK-10, RK-11, RK-22.

### Stage 6 — Story, Content & Presentation

- **Goals:** the narrative campaign and final presentation quality, using the established Control component library and simulation interfaces. **No second UI framework.**
- **Subsystems:**
  - Six chapters as String-ID dialogue graphs (`Sim/Story/DialogueRunner`); characters, choices, endings; side stories; world events.
  - Music and radio; photo mode; final art pass.
  - **Placeholder replacement (Stage 3 review condition, user decision 2026-11-29).** Greyboxes and screen-only services were accepted *only* if they are replaced with production assets later. This stage replaces:
    - all 11 greybox trucks (lp1109 GLB greybox plus 10 procedural box greyboxes) with final, production-ready models, including modelled interiors;
    - the screen-only workshop and dealer with 3D locations in the world (yards in towns and depots, which the player drives into);
    - the procedural engine sound with recorded engine banks, through the Stage 4 slot (`docs/production/recorded-engine-sound-guide.md`).
  - **English text authored in `MasterText.csv` with full metadata** (speaker, tone, context, translator notes).
- **Testing:** quest-state tests; full-campaign autopilot runs; localization lint and pseudo-locale on all new screens; cultural review.
- **Acceptance:** the campaign is completable; zero missing or hard-coded strings; reviewer issues resolved or documented. **Core development is then "locked"** and ready for the Localization Stage on user trigger.
- **Risks:** RK-05, RK-19, RK-26.

### Stage L — English + Hindi Localization (trigger: `INITIATE LOCALIZATION STAGE`)

- **Goals:** a complete, natural Hindi localization with in-game switching.
- **Process:** the 13-step procedure in `localization-architecture.md` §11: audit, English validation, metadata review, `hi` column, translation, placeholder/BBCode preservation, native review, coverage, Godot import, switching tests on every screen, typography QA, audit report, glossary and style guide.
- **Acceptance:** 100% coverage of active keys; zero broken placeholders or BBCode; no unintended English in Hindi mode; no clipping or overflow at supported resolutions; the language preference persists; **gameplay verified in both languages**.
- **Risks:** RK-15, RK-26.

### Stage 7 — Integration & Validation (final QA)

- **Goals:** a release-candidate Godot build.
- **Work:** run the full headless suite; verify all integrations in the real game; audit API compatibility (deprecated lint, version check), asset imports, UI functionality ("no dead controls") and performance on the user's Minimum and Recommended hardware; validate the packaged exports; licence audit (`THIRD_PARTY.md`); save migration; accessibility audit.
- **Placeholder check (Stage 3 review condition):** confirm that no greybox truck, screen-only workshop/dealer or synth-only engine remains in the shipped build. Any that remains is listed in the final report as an S2 issue that needs a user waiver.
- **Acceptance:** zero S1/S2 bugs (or user waivers); performance targets met on measured hardware (or deviations documented); exports run on target OSes; a final honest feature-status report.
- **Risks:** all, especially RK-02, RK-06, RK-24.

## 11. Risks & mitigations (top risks; full register in `risk-register.md`)

| ID | Risk | Score | Key mitigation |
|---|---|---|---|
| RK-03 | Scope and content density | 25 | Fidelity tiers, kits, procedural generation, vertical slices, no silent cuts |
| RK-07 | Tooling: Godot/Blender binaries blocked, source build needed | 16 | Scripted pinned build (T8); `bpy` Plans A–C |
| RK-10 | Economy exploits and imbalance | 16 | Monte-Carlo balance, ledger invariants |
| RK-17 | Asset production speed | 16 | Modular kits, CC0 bases, decals |
| RK-02 | No GPU in the sandbox | 15 | Benchmark route + user reports |
| RK-04 | Truck physics stability/feel | 15 | Spike benchmark; pure-model tests |
| RK-24 | Headless-only sandbox (no rendered tests) | 15 | CI with Mesa / user machine |
| RK-22 | GDScript hot-path performance | 12 | Benchmarks; ADR-gated C#/GDExtension |
| RK-23 | API drift / legacy syntax | 12 | Version lock, verified notes, deprecated lint |
| RK-26 | Hard-coded strings slipping in | 12 | Lints on every commit; String-ID-only components |

## 12. Key assumptions & open decisions

**Assumptions** (they stand unless the user corrects them):

- **A-1:** single-player, desktop-first, native Godot exports. Mobile, web and multiplayer are out of scope for v1.0.
- **A-2:** the agent is the primary developer; the user provides approvals, hardware testing (opening the project in Godot 4.7.2), reference photos, reviewers and, where possible, art and audio contributions.
- **A-3:** fictional OEM brands throughout.
- **A-4:** economy values are a calibrated fictional economy; grade-C sources are flagged.
- **A-5:** the 6-region western India/Deccan launch map.
- **A-6 (revised): language strategy.**
  - English is the only source language during core development.
  - Hindi is added at the Localization Stage on the exact trigger.
  - Marathi and other UI languages are post-launch.
  - Regional-language world content is decision D-13.
- **A-7:** the Godot 4.7.2 version lock holds for the whole project unless the user explicitly approves an upgrade.

**Open decisions:**

| ID | Decision | Options | Recommendation | Needed by |
|---|---|---|---|---|
| ~~D-1~~ | Platform/engine | — | **Resolved by user: Godot 4.7.2** | — |
| D-2 | Export targets | Windows only / Windows + Linux / + macOS | Windows + Linux first; macOS if hardware for testing exists | Stage 7 (CI earlier) |
| D-3 | CI | Enable GitHub Actions on the private repo? (permission check returned 403) | **Enable**: needed for rendered tests and exports | Stage 1 |
| D-4 | Test hardware | The user's GPU/CPU/RAM/OS, and confirmation that Godot 4.7.2 is installed | Share specs; install the official 4.7.2 editor | Stage 1 |
| ~~D-5~~ | Launch UI languages | — | **Resolved by user directive:** English source, Hindi at Stage L | — |
| D-6 | Elevation data source | SRTM 30 m / Copernicus GLO-30 / ALOS AW3D30 | SRTM, or Copernicus after a licence check | Stage 2 |
| D-7 | Map scope confirmation | 6 regions / fewer, denser regions | 6 regions, start region first | Stage 2 |
| D-8 | Voice production | Human actors / consent-cleared AI TTS / text-only with barks | Human for the main cast; TTS for barks if licences allow | Stage 6 |
| D-9 | Cultural and language reviewers (incl. a Hindi reviewer for Stage L) | User-provided | Required before Stage 6 and Stage L sign-off | Stage 2 |
| D-10 | Large-artefact storage | External bucket / regenerate only / other | Regenerate + external cache | Stage 2 |
| D-11 | Paid asset budget | ₹0 (original + CC0) / limited budget | User to decide | Stage 2 |
| D-12 | Business model | Premium, no microtransactions | Premium | Before release |
| **D-13** | Diegetic regional-language content (signage, shop boards, truck art, NPC barks) under the EN + HI model | (1) separate `DiegeticText.csv` world-art table + `_language_context` on subtitles; (2) English + Hindi only | **Option 1** (an exception to "one master file" that needs your approval) | Stage 2 |
| **D-14** | Hot-path escalation language | C# (needs the .NET Godot build; untestable in the sandbox) / GDExtension C++ (testable here) / GDScript only | Decide per benchmark; prefer GDExtension if needed | Stage 1 benchmarks |
| **D-15** | Test framework confirmation | GUT 9.7.1 (selected) / GdUnit4 6.2.3 | GUT (T11 passed on 4.7.2) | Stage 1 |

## 13. Revision-2 verification

- **Web-stack term grep** (case-insensitive) over `docs/`: `three.js|webgpu|webgl|vite|vitest|preact|inkjs|indexeddb|typescript|npm|chromium|electron|wasm|browser|ktx2`. All remaining hits fall into these categories:
  - (a) the explicit replacement map (architecture §4) and "removed/superseded" notes (architecture header, asset plan §3, this report §4);
  - (b) historical research entries R27–R30, T2 and T4, which are labelled as superseded;
  - (c) false positives ("speed-breakers", "electronics", "ledger browser").
- **Link check:** all relative markdown links and backticked `docs/**.md` paths resolve, except `docs/production/cloned-repos.md`, which is explicitly marked "(created in Stage 1)".
- **Table integrity:** no blank lines inside tables.
- **Localization rule check:** a Devanagari scan (U+0900–U+097F) over `docs/` returns zero hits. The two illustrative suffix words in rev. 1 were removed, so no Hindi exists anywhere before `INITIATE LOCALIZATION STAGE`.

---

## Stage 0 honest status (revision 2)

| Item | Implementation | Verification |
|---|---|---|
| Design documents (16) + research log + this report | **Fully implemented** (as documents) | Cross-references checked by script; **not yet reviewed by the user** |
| Any game feature, Godot project, UI kit, sim module or test suite | **Not implemented** | Not tested |
| `.skills/godot-4.7.2-api/` | **Not implemented** (planned for Stage 1 per the directive) | — |
| Localization framework / `MasterText.csv` | **Not implemented** (Stage 1) | — |
| Engine facts used in the plan | Researched | **[SRC]/[XML] verified** against the 4.7.2 source (T9); 3 facts [RUN] verified (T8, T11, T12); the rest are runtime-probed in Stage 1 |
| Godot 4.7.2 sandbox build | Feasibility test (`/tmp`, not in repo) | **T8 passed**: headless editor binary, `--version` 4.7.2 |
| GUT headless run / CSV import probe | Feasibility tests on throwaway projects (not project code) | **T11 and T12 passed** (§1.1) |
| Performance targets | Defined only | **Not measured** |
| Repos/skills | Recommended only | **Not cloned into the repository** |
| Hindi translations | **Not started, by design** (awaiting `INITIATE LOCALIZATION STAGE`) | — |

**Next step:** STOP. Awaiting explicit approval for Stage 1, plus D-3 and D-4 (minimum), and D-13 if possible.
