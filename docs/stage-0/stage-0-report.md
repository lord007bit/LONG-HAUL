# LONG HAUL — Stage 0 Report: Research, Assessment & Master Plan

**Date:** 2026-11-29 · **Branch:** `arena/930926a0-long-haul` · **Base commit:** `ccb28e0` (Initial commit)
**Stage 0 scope (as authorised):** research, assessment and planning only. **No gameplay code, no final assets, no restructuring, no cloning.**
**Outcome:** 13 design documents + research log + this report. **Awaiting explicit user approval before Stage 1.**

## Document index

| # | Document | Path |
|---|---|---|
| — | Research log (citations R1–R30, sandbox tests T1–T7, open questions) | `docs/research/research-log.md` |
| 1 | Game Design Document | `docs/design/game-design-document.md` |
| 2 | Technical Architecture | `docs/technical/architecture.md` |
| 3 | World & Geography | `docs/design/world-geography.md` |
| 4 | Indian Authenticity & Visual Reference | `docs/design/indian-authenticity-reference.md` |
| 5 | Vehicles & Physics | `docs/design/vehicles-physics.md` |
| 6 | RPG Progression | `docs/design/rpg-progression.md` |
| 7 | Contracts & Cargo | `docs/design/contracts-cargo.md` |
| 8 | Business & Economy | `docs/design/business-economy.md` |
| 9 | Story & Characters | `docs/design/story-characters.md` |
| 10 | UI/UX Plan | `docs/design/ui-ux-plan.md` |
| 11 | Asset & Repository Acquisition Plan | `docs/production/asset-repository-plan.md` |
| 12 | Risk Register | `docs/production/risk-register.md` |
| 13 | QA & Testing Strategy | `docs/qa/testing-strategy.md` |
| + | Performance Strategy | `docs/technical/performance-strategy.md` |

---

## 1. Project assessment

**Repository state (verified by `git log`, `git ls-files`, `cat -A README.md`):**

- 1 commit (`ccb28e0`), 1 tracked file: `README.md`, containing 2 lines (title only).
- No source code, assets, build system, tests, CI configuration, licences or documentation existed before Stage 0.
- `repos/lord007bit/LONG-HAUL` is a **private** repository. The GitHub Actions permissions endpoint returned **403** to this integration (T5), so it is **unknown** whether CI will run.

**Production environment (verified, T1–T7):**

- Debian 12, 2 vCPU, 3.8 GiB RAM, **no GPU**, about 20 GB free disk.
- Node 22.22.3, Python 3.11.2, gcc/make, gh. No cmake, Blender, Godot or git-lfs.
- Network allow-list: github.com (git and API only; **release binaries blocked**, T1), npm, PyPI.
- Headless Chromium 158 runs here with **WebGL2 and WebGPU on SwiftShader** (T2). Correct for functional and visual testing, **not** for performance.
- Blender as a Python module (`bpy` 5.3.0) needs Python 3.13 (T3). Not yet tested.

**Conclusion:** this is a greenfield project. Every requirement in the brief is currently **Not implemented / Not tested**. The environment strongly favours a toolchain that installs from npm and can be rendered headlessly. This drove the engine recommendation (§4).

## 2. Requirements coverage matrix

Legend: **Impl** = implementation status · **Test** = verification status · **Plan** = where it is designed and in which stage it will be built.

| Brief area | Requirement (summary) | Impl | Test | Evidence today | Plan (doc → stage) |
|---|---|---|---|---|---|
| §1–2 Vision | Realistic 3D Indian trucking RPG + business sim | Not implemented | Not tested | Repo is a 2-line README | GDD → S1–S7 |
| Platform/engine | Engine choice justified by evidence | **Decision proposed** (doc) | Feasibility T1–T4: passed/failed as recorded | `architecture.md` §1–2, T1–T7 | S1 foundation |
| World | ≥5 interconnected regions, real cities and highways, compressed but believable | Design only (6 regions, 19 corridors) | Not tested | `world-geography.md` | S2 |
| World | Map footprint, scale, streaming | Design only (≈52×47 km, 1:20, 1 km tiles) | Not tested | `world-geography.md` §2, `architecture.md` §4 | S1 (streaming prototype), S2 |
| Roads | Expressways, NH, SH, village, ghats, tolls, junctions | Design only | Not tested | `world-geography.md` §5 | S2 |
| Authenticity | Left-hand traffic, RHD, Indian truck configs, signage, regional languages, no stereotypes | Design only | Not tested | `indian-authenticity-reference.md` | S2, S3, S6 (+ reviewers D-9) |
| Vehicles | Indian truck roster, bodies, trailers | Design only (11 models) | Not tested | `vehicles-physics.md` §2 | S3 |
| Physics | Mass, CoG, torque curve, gearbox, diff, suspension, tyres, articulation, sway, cargo stability | Design only | Not tested | `vehicles-physics.md` §3–4, §9 | S1 (prototype), S3 |
| Damage/maintenance | Wear, failures, workshops | Design only | Not tested | `vehicles-physics.md` §5 | S3 |
| Upgrades/customisation | Functional upgrades; visual customisation on the 3D truck | Design only | Not tested | `vehicles-physics.md` §6, `ui-ux-plan.md` §3 | S3 |
| Truck mastery | Per-truck mastery | Design only | Not tested | `vehicles-physics.md` §7 | S3–S4 |
| RPG | 6 attributes | Design only | Not tested | `rpg-progression.md` §4 | S4 |
| RPG | 5 skill trees, XP and level curve, specialisations | Design only | Not tested | `rpg-progression.md` §5–6 | S4 |
| RPG | Reputation, achievements, fatigue | Design only | Not tested | `rpg-progression.md` §7–9 | S4 |
| Contracts | Cargo catalogue, contract types, generation, pricing, scoring | Design only (≈45 cargo, 16 types) | Not tested | `contracts-cargo.md` | S4 |
| Economy | INR, lakh/crore formatting, costs | Design only | Not tested | `business-economy.md` §2, §4 | S1 (formatter), S4–S5 |
| Business | 7 business stages | Design only | Not tested | `business-economy.md` §5 | S5 |
| Fleet | Individual AI drivers simulating real routes; **no fake passive income** | Design only | Not tested | `business-economy.md` §6–7 | S5 |
| Depots | Physical, upgradeable depots | Design only | Not tested | `business-economy.md` §8 | S5 |
| Finance | Ledger, reports, loans, insurance | Design only | Not tested | `business-economy.md` §4, §9 | S5 |
| Story | Chapters, characters, choices, missions | Design only (6 chapters) | Not tested | `story-characters.md` | S6 |
| Dynamic world | Day/night, weather, seasons, closures, events | Design only | Not tested | GDD §6 | S2 (time/weather), S4–S6 |
| Traffic | Indian traffic mix, AI behaviour | Design only | Not tested | `architecture.md` §4, authenticity §4, performance §4 | S2 |
| UI/UX | All screens functional, no decorative UI | Design only | Not tested | `ui-ux-plan.md` | S1–S6 |
| Audio | Vehicle, world, music (licensed/original only) | Design only | Not tested | GDD §9, asset plan §6 | S3, S6 |
| Localisation | Initial language strategy | Design only (EN/HI/MR UI at launch) | Not tested | authenticity §6 | S1 (framework), S6 |
| Save/load | Robust saves | Design only | Not tested | `architecture.md` §6 | S1 |
| Settings/accessibility | Controls, graphics, accessibility | Design only | Not tested | GDD §7, UI §3 | S1, S6 |
| Assets | Readymade + Blender 5.3; licences | Plan only | Not tested (T3: bpy needs Py 3.13) | `asset-repository-plan.md` | S1 (pipeline spike) → S6 |
| Skills/repos | Recommendations; clone to `.skills/`, `.github-resources/` later | Recommendation only (**nothing cloned**) | n/a | Asset plan §2–3 | S1 |
| Performance | Targets and strategy | Plan only; **no target met** | Not tested | `performance-strategy.md` | Every stage |
| QA | Testing strategy, honest reporting | Plan only | n/a | `testing-strategy.md` | Every stage |

## 3. Indian world design proposal (summary; detail in `world-geography.md`)

**"Paschim–Dakshin Corridor".** Six interconnected regions of western India and the Deccan:

1. Mumbai Metropolitan & Konkan
2. Pune & the Western Ghats (Desh)
3. **Marathwada & Solapur (start region, Dharashiv)**
4. Vidarbha (Nagpur–Chandrapur)
5. Gujarat Industrial Corridor & Kutch
6. Southern Deccan (Hubballi–Belagavi and the Hyderabad gateway)

- **Scale:** 1:20 for open country. Ghats are 1:6–1:10 so climbs keep their character; cities are 1:4–1:6 to keep density.
- **Footprint:** about 52 × 47 km bounding box, about 1,900 km² of land, about 1,900 one-kilometre tiles (≈700 of them corridor-detail tiles).
- **Roads:** 19 corridors (C1–C19), about 6,040 real km mapped to about 312 game km of trunk road, about 430 game km including secondary roads.
- **Economic distance:** the economy uses real-equivalent km (`econScale`), so ₹ values stay realistic on a compressed map. The longest haul (Mundra → Chandrapur) is about 75–90 real minutes of driving.
- **Off-map trade:** border transfer yards connect to the rest of India without pretending to model it.
- **Production budget:** fidelity tiers (hero / corridor / countryside / horizon), kit-based buildings, OSM-derived roads with manual curation of ghats and junctions.
- **Facts still to verify** before any NH number appears in-game: research log §7.1, plus *(verify)* flags in the corridor table.

## 4. Engine / architecture recommendation (summary; detail in `architecture.md`)

**Recommendation:** a **web-native TypeScript stack**:

- three.js r187 `WebGPURenderer` with an automatic WebGL2 fallback.
- Jolt Physics (WASM) + a custom deterministic truck model (240 Hz sub-steps).
- Vite/Vitest, Preact + signals UI, inkjs dialogue, zod-validated data, IndexedDB saves, Web Workers for streaming and fleet simulation.

**Weighted evaluation (max 185):**

| Option | Score |
|---|---|
| UE5.8 | ≈104 |
| Unity 6.3 | ≈107 |
| Godot 4.7 | ≈122 |
| **Web** | **≈164** |

**Decisive evidence:**

- **Web:** it is the only option that can be installed, built, run, screenshotted and regression-tested **inside this environment** (T2, T4). The user can play every stage instantly through the live preview on their own GPU.
- **UE5 / Unity:** installers are not reachable.
- **Godot:** binaries are blocked (T1), and its web export is WebGL2-only (R28).

**Honest trade-off:** the visual ceiling is below UE5 (no Nanite/Lumen; RK-01), and the browser memory model needs strict budgets.

**Fallback:** Godot 4.7 native via GitHub Actions, if the user rejects the web platform and Actions is available. The simulation design is engine-agnostic.

## 5. Vehicle physics approach (summary; detail in `vehicles-physics.md`)

- **Chassis and integration:** Jolt rigid bodies at 60 Hz, with a custom truck model sub-stepped at 240 Hz.
- **Powertrain:** engine torque curves from data tables, turbo lag, engine/exhaust brake; a clutch model; gearboxes (5–9 speed manual, splitter/range, AMT); open/locking differentials; tandem bogies.
- **Tyres:** Pacejka Magic Formula with load sensitivity, combined slip and surface μ (dry, wet, gravel, mud, standing water).
- **Suspension:** multi-leaf springs with inter-leaf friction hysteresis, or air suspension.
- **Brakes:** an air brake system with compressor and reservoir pressure, brake fade from temperature, spring brakes.
- **Trailers:** fifth-wheel and drawbar articulation, trailer sway and jack-knife physics.
- **Cargo:** behaviour classes (rigid, shifting, liquid slosh, hanging, fragile, temperature-sensitive) that change CoG and load per axle.
- **Validation:** test envelopes (gradeability, braking distance, SSF rollover threshold, determinism, ≤1 ms per step).

## 6. RPG & business architecture (summary)

**RPG** (`rpg-progression.md`):

- 6 attributes: Driving, Endurance, Logistics, Negotiation, Mechanical, Business.
- 5 skill trees: Professional Driver, Heavy Transport, Logistics, Mechanic, Entrepreneur, each with specialisations at L15 and L30.
- XP curve `XP_to_next(L) = 800 + 450 × (L−1)^1.5`, capped at L50 (≈110–130 h), followed by "Ustad ranks".
- Reputation tracks, ≈120 achievements, and a fatigue model.

**Business** (`business-economy.md`):

- 7 business stages.
- Employees with traits, training and a company driving-hours policy based on the MTW Act [R17].
- A **fleet macro-simulation on the actual road graph**: segment-by-segment travel time, fuel, tolls, rest stops, wear and events. Trucks are promoted to physical traffic near the player, and parity tests against physically driven trips prove there is no fake income.
- Physical depots with modules (workshop, fuel, rest house, warehouse/cross-docking, dispatch).
- A double-entry ledger in integer paise with INR lakh/crore formatting.

**Contracts** (`contracts-cargo.md`):

- Industry-node-driven generation with seasonality.
- Pricing: `max(rate × t × km, floor × km) × modifiers`, calibrated to ₹3.78/t-km [R12].

## 7. Asset strategy (summary; `asset-repository-plan.md`)

**Sources, in order:**

1. Original assets made in Blender 5.3 (headless `bpy` pipeline).
2. CC0 libraries (Poly Haven, ambientCG, Kenney, Quaternius).
3. Vetted CC-BY assets.
4. Paid assets with web-redistribution-compatible licences.
5. Procedural kits.

**Rules:**

- Fictional OEMs only.
- No NC/ND licences.
- A `THIRD_PARTY.md` register from Stage 1.
- **No Git LFS:** a source-only repo; generated artefacts are excluded or held in an external store (D-10).

**Audio:** original recordings and synthesis plus CC0. Music is original or explicitly licensed. Voice production is open (D-8).

## 8. GitHub skills & repository recommendations (nothing cloned)

| Destination | Repositories (SHA observed 2026-11-29) |
|---|---|
| `.skills/` | `anthropics/skills` @ `e4bb5d9…` (webapp-testing, frontend-design); `gamedev-skills/awesome-gamedev-agent-skills` @ `c6ca6c4…` (Apache-2.0; three.js + game-system skills); index repos VoltAgent/awesome-agent-skills, sickn33/agentic-awesome-skills; `rondorkerin/gamestack` (evaluate) |
| `.github-resources/` | `jrouwe/JoltPhysics.js` @ `9d1d7aa…` (vehicle examples); `mrdoob/three.js` r187 (WebGPU/TSL examples); `eclipse-sumo/sumo` (EPL-2.0, *reference only*); recast-navigation-js; inkjs; OSM tooling |

Each repo will be pinned, licence-checked, and evaluated with a written note before adoption (asset plan §1–3).

## 9. Performance strategy & preliminary targets (`performance-strategy.md`)

| Tier | Hardware class | Target |
|---|---|---|
| Minimum | iGPU class (Iris Xe / 680M), 8 GB RAM | 1080p at 70–75% render scale, Low, 30 fps |
| Recommended | GTX 1660 / RTX 3050 class, 16 GB RAM | 1080p High, 60 fps |
| High | RTX 3060 Ti class or better | 1440p Ultra, 60 fps |

- **Frame budget:** 16.6 ms split across systems; ≤200 kinematic and ≤24 physical traffic agents.
- **Memory budget:** JS heap ≤1 GB, GPU memory ≤1.5 GB (Recommended).
- **Download estimate:** ≈0.6–0.95 GB total, with an initial boot download of ≤120 MB.
- **None of these targets is verified.** GPU performance will be measured only on user hardware via the built-in benchmark route. Sandbox SwiftShader fps is not a metric.

## 10. Seven-stage roadmap

Durations are not estimated in calendar time. Each stage ends with a stage report and **requires separate user approval**.

### Stage 1 — Foundation & Verification Area

- **Goals:** prove the stack end-to-end. Project skeleton, tooling, test harness, and a small (≈2 × 2 km) verification area with one drivable truck.
- **Dependencies:** user approval of the web platform (D-1); answers on CI (D-3) and hardware (D-4).
- **Subsystems:**
  - Monorepo (`apps/game`, `sim/*`, `render/`, `physics/`, `ui/`, `input/`, `save/`, `devtools/`, `tools/`).
  - Renderer bootstrap (WebGPU + WebGL2 fallback); camera rigs (cab, chase, free).
  - Input (keyboard/mouse, gamepad, wheel via the Gamepad API); Jolt integration.
  - Prototype truck model (engine/gearbox/tyre/suspension v0); time-of-day.
  - Tile streaming prototype with floating origin.
  - Save/load v1; settings v1; i18n framework with an INR formatter; perf HUD; benchmark-route harness.
- **Technical approach:** TypeScript strict, Vite, Vitest; headless Chromium visual smoke tests; zod schemas; determinism hash tests.
- **Gameplay outcome:** drive a prototype Indian rigid truck (RHD, left-hand traffic) around a test track with a ghat-style gradient, a speed-breaker, wet and dry surfaces, and a docking bay. Save and reload. Change settings.
- **Assets:** placeholder/prototype (CC0 + greybox), clearly labelled as placeholders. Blender `bpy` pipeline spike (Python 3.13 build).
- **Testing:** unit tests (formatters, gearbox, tyre), physics validation v0 (acceleration, braking, gradeability), save round-trip, UI crawler, screenshot smoke tests in WebGL2 and WebGPU, CPU benchmarks.
- **Acceptance:** all automated suites green; truck physics within initial envelopes; the user runs the preview on their hardware and shares a perf report; skills/repos cloned, pinned and documented; `THIRD_PARTY.md` exists.
- **Risks:** RK-01, RK-02, RK-04, RK-07, RK-08.

### Stage 2 — Open World

- **Goals:** a playable world pipeline. Start with the **Marathwada & Solapur** region fully built, then the remaining regions at corridor level.
- **Dependencies:** Stage 1; DEM decision (D-6); verified NH numbers (research log §7.1); reference library (D-9 reviewers, user-supplied photos).
- **Subsystems:**
  - OSM → road graph pipeline; road mesh generation (cross-section templates, junctions, ghats, tolls).
  - Terrain from DEM with compression and manual curation; building and prop kits; vegetation scattering.
  - Full streaming, LOD, HLOD and impostors.
  - Traffic AI v1 (IDM/MOBIL, two-wheeler sub-lane, Indian mix).
  - Weather and seasons v1; signage system (IRC styles); world map v1.
- **Technical approach:** offline tile baking in `tools/pipeline`; workers for decoding; route look-ahead prefetch.
- **Gameplay outcome:** free-roam drive Dharashiv → Solapur → Pune and other corridors, with day/night, monsoon rain, traffic, dhabas and toll plazas.
- **Assets:** regional building kits (Marathwada first), road furniture, signage, vegetation, traffic vehicles v1.
- **Testing:** pipeline validation (graph connectivity, lane continuity); hitch tests; traffic-mix probe; visual regression; user perf report on a 20-minute drive.
- **Acceptance:** the start region at hero/corridor fidelity; all 6 regions connected and drivable at corridor fidelity (or any shortfall reported with user approval); streaming hitch < 50 ms (user hardware).
- **Risks:** RK-03, RK-09, RK-13, RK-17.

### Stage 3 — Vehicles

- **Goals:** a production-quality vehicle simulation and roster.
- **Dependencies:** Stage 1 physics, Stage 2 roads.
- **Subsystems:**
  - Full truck sim (Pacejka, leaf and air suspension, air brakes with fade, differential locks, retarders).
  - Trailers and articulation; cargo physics classes; damage and wear.
  - Workshops, dealerships, upgrades, customisation (truck-art decal editor), mastery; cockpits.
  - Vehicle audio.
- **Technical approach:** data-driven vehicle specs, a tuning devtool, physics validation suite v2.
- **Gameplay outcome:** buy, drive, maintain, upgrade and customise Indian trucks, from the 2010 starter ICV to tractor-trailers, with loads that change handling.
- **Assets:** 11 truck models with interiors (staged), bodies and trailers, workshop and dealership locations, engine sound sets.
- **Testing:** physics envelopes (vehicles-physics §9); determinism; damage→repair→cost tests; UI tests for garage, dealer and workshop.
- **Acceptance:** all roster trucks drivable with validated envelopes; no placeholder trucks in the critical path (or listed honestly).
- **Risks:** RK-04, RK-06, RK-17.

### Stage 4 — Contracts & RPG

- **Goals:** a career loop.
- **Dependencies:** Stages 2–3.
- **Subsystems:**
  - Industry nodes and stockpiles; contract generation, pricing, negotiation, scoring.
  - Route planner; fuel, tolls (FASTag), rest and fatigue; weighbridges.
  - XP and levels, attributes, 5 skill trees, reputation, achievements.
  - Delivery result screens; quest engine v1 (for Stage 6).
- **Technical approach:** pure `sim/*` modules + balance simulator v1.
- **Gameplay outcome:** take jobs across the map, earn money and XP, unlock skills and certifications, and build reputation.
- **Assets:** loading and unloading sites (industry kits), cargo props, UI art.
- **Testing:** property tests (pricing bounds, ledger), Monte-Carlo balance against the pacing table, integration test (accept → drive autopilot → deliver).
- **Acceptance:** every skill node has a tested, observable effect (no dead nodes); balance simulator within ±25% of the pacing table.
- **Risks:** RK-10.

### Stage 5 — Business

- **Goals:** a logistics empire on the same simulation.
- **Dependencies:** Stage 4.
- **Subsystems:**
  - Company registration; recruitment and HR; fleet macro-simulation (worker) + physical promotion.
  - Dispatch and automation rules; depots and modules; cross-docking.
  - Finance (ledger browser, reports, loans, insurance); company dashboard.
- **Technical approach:** event-driven segment simulation; parity tests; worker-thread budgets.
- **Gameplay outcome:** hire drivers, assign trucks, watch them on the map (and meet them on the road), build depots, and manage cash flow.
- **Assets:** depot kits, office interiors (light), employee portraits/models (fictional, diverse).
- **Testing:** macro↔physical parity, 500-truck benchmark, ledger reconciliation invariant, balance v2, soak test.
- **Acceptance:** no income without simulated trips (verified by test); parity within tolerances; fleet benchmark within the worker budget.
- **Risks:** RK-10, RK-11.

### Stage 6 — Story, Content & Presentation

- **Goals:** a narrative campaign and final presentation quality.
- **Dependencies:** Stages 4–5; voice decision (D-8); cultural reviewers (D-9).
- **Subsystems:**
  - Six chapters (Ink), characters, choices and endings; side stories; world events.
  - Final UI pass; localisation (EN/HI/MR UI + regional barks); music and radio; photo mode.
  - Final art pass on hero locations.
- **Gameplay outcome:** a complete story from *Purana Sathi* to the empire, with meaningful choices.
- **Assets:** character models, voice and subtitles, original music, final regional dressing.
- **Testing:** quest-state tests, full-campaign autopilot runs, localisation and glyph tests, cultural review sign-off.
- **Acceptance:** the campaign is completable start to finish; all three launch UI languages are complete; reviewer issues are resolved or documented.
- **Risks:** RK-05, RK-15, RK-19.

### Stage 7 — Integration & QA

- **Goals:** a release-candidate build.
- **Dependencies:** all earlier stages.
- **Subsystems:** performance optimisation, bug fixing, save migration, accessibility audit, legal/licence audit, packaging (web + optional desktop wrapper, D-2).
- **Testing:** full regression suites, soak tests, performance on the user's Minimum and Recommended hardware, licence audit.
- **Acceptance:** zero S1/S2 bugs (or a user waiver); performance targets met on measured hardware or deviations documented; a complete `THIRD_PARTY.md`; a final honest feature-status report.
- **Risks:** all, especially RK-02, RK-06, RK-12.

## 11. Risks & mitigations (top risks; full register in `risk-register.md`)

| ID | Risk | Score | Key mitigation |
|---|---|---|---|
| RK-03 | Scope and content density | 25 | Fidelity tiers, kits, procedural generation, vertical slices, no silent cuts |
| RK-10 | Economy exploits and imbalance | 16 | Monte-Carlo balance simulator, ledger invariants |
| RK-17 | Asset production speed | 16 | Modular cabs and bodies, CC0 bases, decals |
| RK-02 | No GPU in the sandbox | 15 | Benchmark route + user perf reports |
| RK-04 | Truck physics stability/feel | 15 | Validation envelopes, incremental replacement of Jolt parts |
| RK-05 | Cultural misrepresentation | 15 | Sensitivity rules, regional reviewers |
| RK-06 | IP/licensing | 15 | Fictional OEMs, compliance checklist |
| RK-01 | Web visual ceiling | 12 | Art direction, Godot fallback |

## 12. Key assumptions & open decisions

**Assumptions** (they stand unless the user corrects them):

- **A-1:** single-player, desktop-first. Mobile and multiplayer are out of scope for v1.0.
- **A-2:** the agent is the primary developer; the user provides approvals, hardware testing, reference photos and, where possible, reviewers and art/audio contributions.
- **A-3:** fictional OEM brands throughout (no IP licences).
- **A-4:** economy values are a *calibrated fictional economy*. Some sources are grade C (secondary) and are marked for re-verification.
- **A-5:** the launch map is the 6-region western India/Deccan corridor. Northern, eastern and southern expansions are post-launch.
- **A-6:** **language strategy:**
  - Launch UI in English, Hindi and Marathi.
  - NPC barks in regional languages (Marathi, Gujarati, Kannada, Telugu, Hindi, Dakhini, etc.) with subtitles.
  - Post-launch UI order: Gujarati, Kannada, Telugu, then Tamil, Bengali, Punjabi, Malayalam.
  - The ICU-based i18n framework and Noto fonts are in place from Stage 1.

**Open decisions (user input needed):**

| ID | Decision | Options | Recommendation | Needed by |
|---|---|---|---|---|
| D-1 | Platform/engine | Web-native (TS + three.js WebGPU + Jolt) vs. Godot 4.7 native via CI | **Web-native** | Stage 1 start |
| D-2 | Desktop wrapper | None (browser only) / Electron / Tauri | Browser first; decide by Stage 7 | Stage 7 |
| D-3 | CI | Enable GitHub Actions on the private repo? (permission check returned 403) | Enable if possible | Stage 1 |
| D-4 | Test hardware | User's PC/laptop specs for Minimum/Recommended verification | Share specs (GPU, CPU, RAM, browser) | Stage 1 |
| D-5 | Launch UI languages | EN/HI/MR (proposed) vs. other set | EN/HI/MR | Stage 1 (framework), Stage 6 (content) |
| D-6 | Elevation data source | SRTM 30 m (public domain) / Copernicus GLO-30 / ALOS AW3D30 | SRTM, or Copernicus after a licence check | Stage 2 |
| D-7 | Map scope confirmation | 6 regions as proposed / fewer regions with higher density | 6 regions as proposed, start region first | Stage 2 |
| D-8 | Voice production | Human actors per language / consent-cleared AI TTS / text-only with barks | Human for main cast, TTS for barks *(if licences allow)* | Stage 6 (prototype in Stage 4) |
| D-9 | Cultural and language reviewers | User-provided reviewers per region and language | Required before Stage 6 sign-off | Stage 2 |
| D-10 | Large-artefact storage | External bucket (S3/R2) / generated at build time only / other | Generated at build time + external cache | Stage 2 |
| D-11 | Paid asset budget | ₹0 (original + CC0 only) / limited marketplace budget | User to decide | Stage 2 |
| D-12 | Business model | Premium, no microtransactions (assumed) | Premium | Before release |

---

## Stage 0 honest status

| Item | Implementation | Verification |
|---|---|---|
| 13 design documents + research log + performance strategy + this report | **Fully implemented** (as documents) | Cross-references checked by grep; content **not reviewed by the user yet** |
| Any game feature | **Not implemented** | Not tested |
| Engine feasibility | Feasibility evidence only | T2 passed (headless WebGL2/WebGPU), T4 passed (npm licences), T1 failed (Godot download), T3 not tested (bpy), T5 unknown (CI), T6 failed (git-lfs unavailable) |
| Performance targets | Defined only | **Not measured** |
| Repos/skills | Recommended only | **Not cloned** (per Stage 0 rules) |

**Next step:** STOP. Awaiting explicit approval for Stage 1 and answers to D-1, D-3 and D-4 (minimum), plus D-5 if the language set should differ.
