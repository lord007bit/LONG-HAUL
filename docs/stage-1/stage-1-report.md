# Stage 1 Report — Technical Foundation & Verification Area

**Date:** 2026-11-29. **Engine:** Godot 4.7.2-stable (`ed1daf0`). **Branch:** `arena/930926a0-long-haul`.
**Status:** complete, **awaiting user approval**. Stage 2 has **not** been started.

Labels follow the Stage 0 convention:
- **Impl** = what exists in code.
- **Test** = what an automated check proves.

Something that only exists, or only compiles, is never called "tested".

---

## 1. Verification summary

`GODOT=<4.7.2 binary> tools/test.sh` → **exit 0, "ALL CHECKS PASSED"** (sandbox, headless):

| Step | Result |
|---|---|
| Localization lints | `loc_lint`: 285 keys defined (280 MasterText + 5 WorldText), 279 referenced, 0 errors / 0 warnings; `hardcoded_lint`: 0 findings |
| Boundary lint (`Sim/` must not touch scene/UI/engine services) | 0 findings |
| Deprecated-API lint (467 deprecated members, 13 deprecated classes of 4.7.2) | 0 findings |
| API notes verifier (`tools/godot/verify_api_notes.py`) | 0 findings; 162 tagged claims checked; negative tests 9/9 |
| Asset validator | 3 assets, 0 failed (1 deliberate warning); negative tests 9/9 |
| Import + theme generation | OK |
| `compile_all` (every script; strict warnings as errors) | 103 scripts, 0 failed |
| **GUT** | **14 scripts, 116 tests: 115 passed, 0 failed, 1 pending** (wet braking, D-16) |
| Smoke: main scene, 300 frames | no script or engine errors |

Also run separately:
- `tools/bench.sh`, the vehicle spike (§5).
- `tools/fetch_resources.sh`: pins fetched; vendored GUT and skills are byte-identical to upstream.

**CI (D-3):** `.github/workflows/tests.yml` runs the same `tools/test.sh` on the **official**
Godot 4.7.2 Linux binary, verified against the release's `SHA512-SUMS.txt`. The result of its
first run is recorded in §9.

## 2. Deliverables (stage-0-report §10, Stage 1 items 1–8)

| # | Deliverable | Impl | Test | Evidence |
|---|---|---|---|---|
| 1 | Engine + project: reproducible build, `project.godot` (4.7, Forward+, Jolt 120 Hz, interpolation), version check, layout | Done | Version and settings asserted at runtime | `tools/godot/build_godot.sh`, `game/Tests/Integration/test_engine_probes.gd` |
| 2 | API reference `.skills/godot-4.7.2-api/` (10 files) + `api_extract.py`, deprecated lint, probes (import hints, CSV import, Jolt joints, translation switching) | Done: 10 files, every claim tagged `[RUN]`/`[SRC]`/`[XML]`; unverifiable items under *Pending* | Verifier checks every API name against the 4.7.2 index and that every cited evidence file exists; 7 engine probes + 9 import tests | §3 below |
| 3 | Simulation foundations: SimClock, SimRng streams, events, Result, IDs, Money/paise, `InrFormat`, `GameTimeFormat`, SimWorld command/event skeleton, Ledger (double entry, reconciliation), Save codec (versioned, checksummed, migrations) | Done | 41 unit tests (`game/Tests/Unit/Sim/`): determinism by state hash, RNG resume, ledger balance + tamper detection + journal replay, codec tamper rejection + ordered migrations, lakh/crore formatting | `game/Sim/` |
| 4 | Headless testing: GUT 9.7.1 vendored, `tools/test.sh`, JUnit, unit tests, determinism test | Done | Runner exits non-zero on any failure, including script errors that Godot does not turn into an exit code. Proven by deliberate breaks (`inr_format.gd`; `wheel_substep`; Ledger layout, §6) | `tools/test.sh`, `.test-out/junit.xml` |
| 5 | UI kit: theme, tokens, fonts; full component catalogue; gallery; main menu, settings, ledger prototype; component tests; "no dead controls" crawler | Done: **39 components** (all of ui-ux-plan §5.2), 4 screens + driving HUD + perf HUD | 14 component tests; crawler on 4 screens + pseudo-locale; **overflow detector on 4 screens × 4 logical sizes × 3 text lengths (new)** | `game/UI/`, `game/Tests/UI/` |
| 6 | Localization framework: `MasterText.csv` (English only), `LocaleService`, lints, pseudo-locale, Devanagari fixture | Done; D-13 `WorldText.csv` (en + empty hi) linked from the top of the master file | Live switch, persistence, named and nested placeholders, token protection, missing-key capture, Devanagari shaping with fallback | `game/Data/Localization/`, `test_locale_settings.gd` |
| 7 | Asset pipeline: Blender export script, import conventions verified, validator, 2–3 sample assets | Done: bpy 5.3 headless export; 3 samples (greybox truck, road kit piece, prop) | Validator + 9 negative cases; 9 Godot import tests (hint results, axes, materials, extras) | asset plan §5.3.6 |
| 8 | Rendering and physics validation: test track (ghat, speed-breaker, wet/dry, dock), custom truck v0 vs `VehicleBody3D` benchmark, Forward+ environment, perf HUD + bench harness | Done | 6 integration tests drive the trucks through each track feature headless; benchmark recorded (§5). **Rendering is not verified** (no GPU in the sandbox) | `game/Game/World/`, `docs/stage-1/vehicle-physics-spike.md` |

**Event log:** the planned SimEventLog is covered by `SimWorld.event_log`, a bounded log (last 500
events) that is serialised with the world. No separate class was added.

## 3. API reference: how "verified content only" is enforced

- `.skills/godot-4.7.2-api/` contains the 10 required files. INDEX defines the tags. `API_VERIFICATION.md`
  holds the log (V-01 to V-13), the corrections (C-01 to C-07) and the *Pending* queue. `[DOC]` (unverified) is allowed only there.
- `tools/godot/verify_api_notes.py` runs in `tools/test.sh` and fails the build if:
  - any backticked class, member, enum, project setting or importer option is missing from the 4.7.2 name index (`tools/lint/godot_4.7.2_api_index.json`, generated from the engine's class XML and source);
  - a `[RUN]`/`[SRC]` row cites no evidence, or cites a file that does not exist;
  - a table row is untagged;
  - a name marked as removed (`✗`) actually exists.
- `tools/godot/test_verify_api_notes.py` proves the verifier rejects 9 kinds of bad note.
- **It caught two errors in my own drafts:** `SubViewport.clear_mode` (the real member is
  `render_target_clear_mode`) and `merge_meta_from` (C++ only, not scriptable). Both were fixed and logged as C-06 and C-07.
- In the same pass, I downgraded several UI and Input claims from `[RUN]` to `[XML]`: the component
  only *uses* those APIs, and no test asserts their behaviour. For key-binding persistence I added
  a test instead (`test_rebinding_is_persisted_and_restored`).
- New probes this stage:
  - SubViewport: own world, texture and camera. API only; pixel output cannot be checked headless.
  - Simulated input: `Input.parse_input_event` drives InputMap actions.
- **Tool paths differ from the strategy document** (recorded in `API_VERIFICATION.md`):
  - `tools/godot/deprecated_lint.py` became `tools/lint/deprecated_api_lint.py`.
  - `tools/godot/probes/` became GUT tests (`test_engine_probes.gd`, `test_import_hints.gd`), so they run on every test pass.

## 4. Acceptance checklist (stage-0-report §10)

| Criterion | Status |
|---|---|
| Project opens and runs in Godot 4.7.2 | **Met headless**: import, compile and a 300-frame main-scene run with no errors. Opening it in the editor GUI on your machine is not verified |
| All headless suites green, with counts | **Met** (§1) |
| Zero boundary, deprecated-API and localization lint violations | **Met** |
| UI kit gallery fully interactive | **Met as far as testable**: the crawler proves every visible, enabled control is wired, plus behaviour tests and an interaction test. Visual quality is unreviewed |
| API notes exist with verification tags | **Met**, enforced by the verifier |
| Physics benchmark recorded | **Met** (§5); a decision is requested |
| Skills/repos cloned, pinned, documented; `THIRD_PARTY.md` exists | **Met**: `docs/production/cloned-repos.md`, `.github-resources/README.md` + `tools/fetch_resources.sh`, `THIRD_PARTY.md`. Clones are git-ignored per the existing `.gitignore` convention; vendored copies are verified byte-identical |
| Gameplay outcome: drive the prototype truck on your machine; save/reload; change settings | **Partly verifiable here.** Driving is proven by scripted headless integration tests, and save/reload and settings by unit tests. **Driving it yourself with rendering and 60 fps is not verified** and needs your hardware (D-4: tests run on the sandbox; visual checks remain yours) |

## 5. Vehicle physics spike (details: `docs/stage-1/vehicle-physics-spike.md`)

| §9 target (unchanged) | custom `RigidBody3D` | `VehicleBody3D` |
|---|---|---|
| 6 % grade loaded 18–24 km/h / empty ≥ 2.5× | PASS 18.5 km/h / 2.94× | PASS 18.6 / 2.95× |
| 60→0 dry 35 m ±15 % | PASS 35.1 m | PASS 34.7 m |
| 60→0 wet 50 m ±15 % | **FAIL 36.6 m** | **FAIL 36.3 m** |
| Determinism (in-process and cross-process) | PASS (bitwise) | PASS (bitwise) |
| Script p95 ≤ 1 ms per tick | PASS 152 µs | PASS 41 µs |

**Recommendation (needs your approval):**
- **Player truck:** the custom `RigidBody3D` model. Accuracy is equal; the custom model supports throttle and brake together, a slip-curve tyre, per-surface grip, tandem load sharing and brake fade, and it shares the unit-tested `Sim/VehicleModel`.
- **`VehicleBody3D`:** kept as the reference and as a candidate for *physical* AI traffic. The custom model costs about 4× more script time: at 24 physical agents that is about 5 ms per frame against about 1.3 ms, on the sandbox CPU.
- **Still unverified:** handling feel, lateral dynamics, rollover and articulation in motion (Stage 3).

## 6. Disclosures: deviations, recalibrations and test changes

1. **`unsafe_call_argument` lowered to warning (1).** All other strict warnings stay errors.
   Reason: reading typed values from JSON/`Dictionary` data is a Variant argument by nature
   (21 sites at first compile).
2. **Brake fade recalibrated.** Fade now starts at 250 °C and is full at 450 °C. With the
   earlier thresholds the §9 descent never faded. The fade target (≥ 30 % torque loss) is
   **unchanged**; the result is 382 °C and 64 % torque remaining (36 % loss).
3. **Wet braking (D-16) is marked *pending*, not passed** (§5). The target has not been loosened.
4. **CSV import `compress=0`.** The default compressed table drops source texts and broke the
   pseudo-locale (verified in engine source).
5. **Pseudo-locale length test redefined.** Padding is now asserted as ceil(40 %) of the
   *translatable* characters, excluding protected tokens (`{name}`, BBCode, `\n`); the
   earlier raw-length expectation counted the protected tokens.
6. **Other test corrections in Stage 1** (each fixed a wrong expectation; no behaviour was
   weakened):
   - `ProgressMeter` threshold signal count;
   - expected engine errors declared with `assert_push_error`;
   - brake energy-balance bounds (3 MJ into 18 kJ/°C);
   - settings persistence now reads the file on disk instead of memory;
   - **fifth-wheel probe rewritten.** The test expected the free-body yaw rate. A kingpin joint constrains rotation about the kingpin, so the test now asserts the parallel-axis prediction ω = 0.294 rad/s ± 0.02, with yaw > 0.25 after 120 frames.
7. **`wheel_substep` regression proof.** Removing the implicit terms makes 4 tests fail
   (rc = 1); the file was restored and verified with `cmp`.
8. **Overflow regression proof (new).** Putting back the old Ledger layout fails 7 of 12
   size/text combinations (rc = 1); restored and verified with `cmp`. The fix lives in the shared `ScreenBase.set_body()`:
   screens scroll vertically and never horizontally, and wide rows use a wrapping `Kit.flow()`.
   The detector reflects real window sizes: the stretch mode means any 16:9 window gives a 1600×900 logical
   area, 21:9 gives about 2150×900, and UI scales 1.25 and 2.0 give 1280×720 and 800×450.
9. **UI components are typed `class_name` scripts built in code, not `.tscn` + script** as
   ui-ux-plan §5.2 says. They are instantiated with `X.new()`, fully typed and headless-testable,
   and there is no scene/script drift. `.tscn` wrappers can be added if editor-authored layouts are wanted.
   **Please confirm or reject this deviation.**
10. **Validator rule added.** Godot's `_teststr()` also treats `_wheel`, `_occ` etc. at the end
    of a node name as import hints, so a part named `…_wheel` would silently become a
    `VehicleWheel3D`. The validator rejects such names, with 2 negative tests.
11. **Assumptions to confirm:**
    - The **`road_kit` budget** uses the building-kit row (8k triangles, 2 materials, 1024 px), because §5.2 has no road-kit row.
    - The **milestone probe's convex cap (1,104 vertices)** is kept on purpose to exercise the warning path; production props must stay at or below 256.
12. **Unverified licence:** GUT bundles Courier Prime and Lobster Two fonts without licence
    text. This only affects tooling, since GUT is excluded from release exports. Flagged in `THIRD_PARTY.md`.
13. **`diag_accel.gd` deleted.** It was temporary scaffolding; its finding (default damping) is in the notes and in the bench.
14. **CI found a real gap in the gate** (cold import cache). It is fixed and proven both ways; see §9.
15. **Calibration values are estimates** (LP1109 4.6 t, 390 N·m, etc.), not manufacturer data.

## 7. Updated requirements matrix (rows that changed in Stage 1)

| Requirement | Impl | Test |
|---|---|---|
| Godot 4.7.2 is the engine; no web stack | Implemented (`game/`) | Version and config probe; CI on the official binary (§9) |
| Version lock; no legacy or unverified APIs | Implemented: lock, deprecated lint, notes verifier | Lints at 0; verifier and negative tests |
| Engine-light deterministic simulation | Foundations implemented (Core, Ledger, Save, VehicleModel). RPG, contracts, fleet and depots are **not implemented** (S4–S5) | Foundations unit-tested; hash determinism |
| Headless automated tests | Implemented | 116 tests; runner proven to fail on breaks |
| `.skills/godot-4.7.2-api/` | Implemented (10 files) | Verifier (0 findings) |
| UI kit | Implemented (39 components, theme, 4 screens) | Component, crawler, pseudo-locale and overflow tests; **visuals unreviewed** |
| Asset pipeline | Implemented (export, validator, 3 samples) | Validator and negative tests; import tests |
| Localization framework | Implemented (English only; Hindi column absent, as directed) | Lints, live switch, persistence, Devanagari shaping |
| INR integer paise, lakh/crore formatting separate from calculation | Implemented (`Money`, `InrFormat`, Ledger) | Unit-tested |
| Save/load, language persisted | Implemented (A/B Zstd slots, checksum, migrations; settings file) | Unit-tested, including corrupt-slot fallback |
| Physics spike | Implemented (both models + bench) | Recorded; wet braking fails in both (D-16) |
| Skills/repos | Cloned (git-ignored), pinned, provenance-verified, documented | `tools/fetch_resources.sh` |
| Performance | Bench harness and perf HUD | CPU-side tick cost only; **no frame-rate claim** |
| World, roads, traffic, vehicles roster, RPG, contracts, business, story, audio | Not implemented (S2–S6) | Not tested |

## 8. Decisions needed

| ID | Question |
|---|---|
| **Spike** | Approve custom `RigidBody3D` for the player truck, with the physical-traffic model decided in Stage 2? |
| **D-16** | Wet braking: lower wet μ, model wet brake loss, or revise the 50 m target with a source? |
| **UI `.tscn`** | Accept code-built components (§6 item 9)? |
| **road_kit budget** | Confirm 8k triangles / 2 materials / 1024 px, or set a dedicated row |
| D-14 | C# or GDExtension: not needed on current numbers; stays open |
| D-2, D-6 to D-12 | Unchanged from Stage 0 |

## 9. CI status (D-3)

- **Workflow push permitted.** The token was allowed to push `.github/workflows/tests.yml`; Actions ran on push and on PR #3.
- **First run (`08992e2`): FAILED, and correctly so.** These steps passed:
  - download and SHA-512 verification of the official binary;
  - the exact-version check (`4.7.2.stable`);
  - the pin and provenance check.

  The test step failed. I reproduced it locally on a fresh clone. On a **cold import cache**, the
  editor loads `project.godot`, the theme and the translation list before their resources have been imported, and logs
  `Cannot open file … .translation / .fontdata` errors. `tools/test.sh` treats every `ERROR:` as a failure. The
  sandbox never saw this because its `.godot` cache was always warm. Every other step passed on the cold
  clone (compile 103/0, GUT 115/1).
- **Fix.** The import now runs in two passes:
  - **Pass 1 (cold):** scanned, with only those exact cold-cache signatures removed.
  - **Pass 2 (warm):** scanned with no exceptions.

  A first attempt that scanned only pass 2 was **too lenient**: a truncated GLB errors only in pass 1, and
  that attempt let it through. The final version was proven both ways on a cold clone: clean assets pass (rc = 0),
  and a truncated GLB fails at import (rc = 1).
- **Artifact upload.** `upload-artifact@v4` skips dot-directories, so `include-hidden-files: true` was added for `.test-out/`.
- **Second run:** see the PR checks for the commit after `08992e2`. Its result is stated in the PR conversation.

## 10. Not verified in the sandbox (needs your hardware)

- Rendering and visual quality.
- Frame rate and the 60 fps target.
- Driving feel.
- Editor GUI.
- Steering wheels and joypads.
- SubViewport pixel output.

Planned checks are in `.skills/godot-4.7.2-api/API_VERIFICATION.md` → *Pending*.

## How to reproduce

```bash
tools/godot/build_godot.sh            # or use the official 4.7.2 binary
tools/fetch_resources.sh              # pinned reference clones + provenance check
GODOT=/path/to/godot tools/test.sh    # full headless gate
GODOT=/path/to/godot tools/bench.sh   # vehicle spike → .test-out/vehicle_bench.json
```

**Stage 1 ends here. Stage 2 (Indian Open World) starts only after your explicit approval.**
