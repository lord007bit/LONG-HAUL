# QA & Testing Strategy (Godot 4.7.2, headless-first)

**Status:** Proposed (Stage 0, revision 2). **No game tests exist yet.** The only tests run so far are Stage 0 sandbox feasibility checks (research log §6, T1–T12). They verify the *environment and tools*, not the game.

---

## 1. Honesty rules for reporting (brief §21)

Every feature in a stage report carries two labels:

- **Implementation:** Fully implemented / Partially implemented / Prototype / Placeholder / Not implemented.
- **Verification:** Tested–passed (with test IDs and evidence) / Not tested / Failed (with issue link).

**When a feature counts as "fully implemented":** it must be reachable in normal gameplay, have no placeholder content in its critical path, and have passing automated or recorded manual tests. An existing interface does **not** count as implementation (directive rule 12).

**Performance claims** require a measured report on named hardware (`technical/performance-strategy.md` §5).

## 2. Framework selection

| | **GUT 9.7.1 (selected)** | GdUnit4 6.2.3 (alternative) |
|---|---|---|
| Godot 4.7 support | Dedicated `godot_4_7` branch; README: "9.7.1 … 4.7.x" | Compatibility table: 4.7, 4.7.1 (v6.2.x) |
| Licence | MIT | MIT |
| Headless CLI | `-s addons/gut/gut_cmdln.gd` with `-gdir`, `-ginclude_subdirs`, `-gexit`, `-gjunit_xml_file` (verified in `gut_cli.gd` @ v9.7.1) | `addons/gdUnit4/runtest.sh` |
| Strengths | Pure GDScript; doubles, stubs and spies; parameterised tests; input simulation (`InputSender`); orphan reporting | Fluent assertions; fuzzers; scene runner; **C# test support** |
| Why selected | Explicit 4.7.x branch, simplest headless CLI, no C# dependency (C# can't be built in the sandbox) | Re-evaluate if C# is adopted (D-14) |

**Runtime confirmation:** test T11 in the research log **passed**. A sample GUT 9.7.1 suite ran headless on our 4.7.2 build, reporting a deliberate failure with exit code 1 and a clean run with exit code 0, and wrote JUnit XML. GdUnit4 was not run.

## 3. Test pyramid

| Layer | Tooling | Scope | Stage |
|---|---|---|---|
| Static | Godot script parsing (`--check-only` with `-s <script>`; the flag exists in 4.7.2 `main.cpp`) with warnings-as-errors for untyped code; **boundary lint** (`Sim/**` must not touch Node/SceneTree/Engine/OS/Time/Input/global RNG); **deprecated-API lint** (from the 4.7.2 XML); **localization lint** (CSV integrity, no hard-coded strings); data validation of all `Data/**` resources | Every commit | 1+ |
| Unit (pure sim) | GUT, `Tests/Unit`, **no scene tree needed** | RPG XP, levels, attribute and skill points, skill unlocking; contract generation, eligibility, rewards and penalties; ledger postings, reconciliation, loans, insurance; `InrFormat` (thousands, lakh, crore, negatives, rounding); fuel and toll calculations; driver assignment validation; fleet operating costs; depot capacity and costs; save serialise/deserialise | 1+ |
| Property-style (seeded) | GUT parameterised tests over N seeds | Invariants: ledger always balances; no money created without a posting cause; XP monotonic; contract pricing within bounds; save→load round-trip `state_hash` equality; route costs non-negative | 1+ |
| Determinism | GUT | Same seed + same command script + same tick count → identical `SimWorld.state_hash()` | 1+ |
| Vehicle model | GUT on `Sim/VehicleModel` (pure) | Torque curve lookup, gearbox and clutch, differential split, Pacejka curves, brake thermal fade | 1 (basic), 3 |
| Physics scenarios | Headless Godot scenes (Jolt runs without rendering) | Gradeability, braking distance, rollover SSF, trailer sway and jackknife, cargo shift (vehicles-physics §9); `VehicleBody3D` vs custom spike | 1 (spike), 3 |
| Integration | GUT, `Tests/Integration` | `SimHost` + services: accept contract → physical or autopilot delivery → payment + XP + reputation posted; save/load with services | 4+ |
| Fleet parity | Headless | Macro-sim trip vs physically simulated autopilot trip: time ±10%, fuel ±8% *(initial tolerances)* | 5 |
| Balance (Monte Carlo) | Headless GDScript runner (`tools/balance`) | 1,000 simulated careers by archetype; compare with GDD §5 pacing; exploit detection | 4–7 |
| UI components | GUT, `Tests/UI` (headless-capable: Controls lay out and receive simulated input without rendering) | Every kit component: render with fixtures, simulate input, assert signals and state; "no dead controls" crawler per screen | 1+ |
| Localization | GUT + `tools/loc` | Zero missing keys; pseudo-locale and 2× stress layouts with an overflow detector; language switch persists; Devanagari fixture shaping (Stage 1 typography check); full EN/HI audit at Stage L | 1+, L |
| Asset import | GUT import tests after `godot --headless --import` | Name conventions, collision shapes created as specified, LOD counts, material and texture budgets | 1+ |
| Save compatibility | Golden saves per version + migration tests | Every schema change | 1+ |
| Rendered / visual | CI (Mesa) or user machine: screenshot diff of fixed scenes | Visual regressions | 2+ (if D-3 allows) |
| Performance | Sandbox CPU benchmarks; benchmark route on user hardware | performance-strategy §2 | Every stage |
| Soak | Headless 2-hour sim run + user-hardware long play | Memory growth, orphans, drift | 5, 7 |
| Manual playtest | Scripted checklists + free play; user sessions | Feel, fun, authenticity, clarity | Every stage |
| Cultural / language review | Reviewers (D-9) | Depictions, signage, clothing; Hindi quality at Stage L | 2, 6, L |

## 4. Test environments

1. **Sandbox (agent):** Debian 12, 2 vCPU, 3.8 GiB RAM, no GPU. Godot 4.7.2 **built from source** in headless-only configuration (T8). Unit, integration, UI-logic, physics-scenario, localization and import tests run here. **No rendered tests** (no GPU, no display server).
2. **User hardware:** opens `game/project.godot` in the official Godot 4.7.2 editor, or runs exported builds. Benchmark-route reports go to `docs/qa/performance/<date>-<machine>.json`.
3. **CI (if enabled, D-3):** GitHub Actions on Ubuntu with the official 4.7.2 Linux editor (downloadable on the runner). It runs the same `tools/test.sh`, plus rendered screenshot tests under a virtual display with Mesa, plus exports.

## 5. Commands (planned)

| Command | Does |
|---|---|
| `tools/test.sh unit` | `godot --headless --path game -s addons/gut/gut_cmdln.gd -gdir=res://Tests/Unit -ginclude_subdirs -gexit -gjunit_xml_file=<abs>/test-results/unit.xml` |
| `tools/test.sh all` | Unit + integration + UI + localization + import suites + lints |
| `tools/bench.sh` | Benchmark suite → JSON in `docs/qa/benchmarks/` |
| `python3 tools/loc/loc_lint.py` | CSV and hard-coded string checks (also invoked by `test.sh`) |

## 6. Debug and verification tools (Stage 1, extended later)

- **Dev console** (dev builds only, compiled out of release via feature tags): teleport, spawn vehicle or cargo, set time and weather, give money (through ledger-posted "dev grant" entries that are flagged in saves).
- **Overlays:** road-graph and lane view, physics debug (contacts, tyre forces, CoG, axle loads), traffic AI state, streaming tiles and memory, perf HUD (`Performance` monitors).
- **Deterministic replay:** record commands + seed → replay to reproduce a bug.
- **Local telemetry log** (no network): exportable with the save for bug reports.

## 7. Stage acceptance (summary)

Each stage closes with:

1. A stage report (`docs/stage-N/stage-N-report.md`) with a feature table using the honesty labels.
2. All automated suites green, with results archived and counts reported.
3. A manual test checklist with pass/fail per item, including who tested and on what hardware.
4. A known-issues list with severity.
5. User approval before the next stage. The Localization Stage starts only on the exact trigger phrase.

## 8. Bug severity

| Severity | Definition | Release rule |
|---|---|---|
| S1 Blocker | Crash, save corruption, progression block, data loss | Must fix before stage sign-off |
| S2 Major | Feature broken with a workaround; major exploit; broken placeholder or BBCode in a shipped language | Fix or explicit user waiver |
| S3 Minor | Cosmetic or rare issues; minor text overflow with a tooltip fallback | Tracked |
| S4 Trivial | Polish | Backlog |
