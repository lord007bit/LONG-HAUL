# Vehicle physics spike: custom `RigidBody3D` vs `VehicleBody3D`

**Stage 1 deliverable 8** (stage-0-report §10; `design/vehicles-physics.md` §9). Status: **measured and decided**.
**D-17 (user decision, 2026-11-29): the player truck uses the custom `RigidBody3D` model.**
**D-16 (wet braking) is implemented** (§3a); the §9 targets are unchanged.

## 1. Setup

| Item | Value |
|---|---|
| Engine | Godot 4.7.2-stable (sandbox source build `ed1daf0`), headless, Jolt Physics |
| Timestep | 120 Hz physics, `--fixed-fps 120`, 1 physics step per frame |
| Harness | `game/Tests/Bench/vehicle_bench.gd`, run by `tools/bench.sh` → `.test-out/vehicle_bench.json` |
| Models | **custom** = `game/Game/Vehicles/truck_body.gd` (own tyre, brake, engine, gearbox and per-wheel model from `game/Sim/VehicleModel/`); **vehicle_body** = `game/Game/Vehicles/vehicle_body_truck.gd` (`VehicleBody3D` with the same engine, gearbox, brakes, drag and rolling resistance fed in, so both see identical inputs) |
| Vehicles | `TruckSpec.sahyadri_lp1109` (4.6 t + 3 t payload, 2 axles) and `TruckSpec.validation_28t` (28.5 t, 3 axles: tandem rear) |
| Driver input | Scripted, identical for both models (0.4 s actuator lag) |
| Surfaces | Dry and wet asphalt via `SurfaceTags`. Wet peak μ = 0.65 × dry for the reference tyre, × 0.70 for truck tyres; locked-wheel sliding μ, wheel lockup and load transfer modelled (D-16, §3a) |

The calibration values are **estimates** (vehicles-physics §3), not manufacturer data.

## 2. Results (two runs on 2026-11-29 after D-16, code as committed)

| Model / vehicle | 0→40 km/h | Brake 60→0 dry | Brake 60→0 wet | Brake 60→0 wet, ABS | Script µs per tick: mean / p95 |
|---|---|---|---|---|---|
| custom LP1109 | 9.40 s | 26.88 m | 49.61 m | — | 91–99 / ≤ 140 |
| custom 28t | 19.23 s | 35.10 m | 50.45 m | 43.96 m | 132–146 / ≤ 201 |
| vehicle_body LP1109 | 8.94 s | 26.12 m | 40.11 m | — | 24–26 / ≤ 34 |
| vehicle_body 28t | 18.88 s | 34.68 m | 41.87 m | — | 30–37 / ≤ 54 |

Before D-16 (the previous revision of this document), wet stops were 30.8 m (custom LP1109), 36.6 m (custom 28t), 30.3 m and 36.3 m (vehicle_body). Dry results did not change.

6 % grade, 28t steady speed: custom 18.52 km/h loaded / 54.52 km/h empty; vehicle_body 18.60 / 54.85.
Script times are wall-clock samples on the sandbox CPU and vary between runs; the physics
results do not (see determinism).

## 3. Verdicts against §9 (targets unchanged)

| §9 target | custom | vehicle_body |
|---|---|---|
| 6 % grade loaded 18–24 km/h | PASS 18.5 | PASS 18.6 |
| Empty/loaded grade ratio ≥ 2.5× | PASS 2.94× | PASS 2.95× |
| 60→0 dry in 35 m ±15 % | PASS 35.1 m | PASS 34.7 m |
| 60→0 wet in 50 m ±15 % | PASS 50.5 m | **FAIL 41.9 m** (no lockup model; see §3a) |
| Wet with ABS: shorter than locked, longer than dry | PASS 44.0 m | n/a (no ABS hook) |
| Bitwise determinism (in-process repeat) | PASS | PASS |
| Bitwise determinism (cross-process) | PASS: all 17 speed-trace and final-pose hashes identical between two separate runs (both models) | PASS |
| Script cost p95 ≤ 1 ms per tick | PASS 193–201 µs | PASS 43–54 µs |

### 3a. Wet braking (D-16): implemented

The first spike run failed the wet target in both models, and in the pure `LongitudinalSim`. The loaded truck is *brake-limited* (≈ 0.50 g) below the old wet grip (0.65 × dry ≈ 0.585 g), so the wet stop stayed close to the dry one. The user asked for "the best possible thing" without loosening the targets. The model now adds:

- the heavy-truck wet-grip factor 0.70;
- locked-wheel sliding friction (wet 0.77 × peak, dry 0.885 × peak);
- per-wheel lockup for non-ABS trucks;
- dynamic load transfer;
- an ABS option.

Each value has a source, recorded in `docs/design/vehicles-physics.md` §9 (D-16 note).

At full pedal on wet, the front brake demand exceeds the front wheels' wet peak grip even with load transfer. Debug run: demand 23.1 kN against 21.7 kN peak on a 55.6 kN front wheel load. All six wheels lock, and the truck slides at about 3.1 m/s². This is the expected physics of a non-ABS truck, and `test_wet_lockup_and_load_transfer` asserts it.

**`VehicleBody3D` now fails wet (41.9 m).** Its tyre is a single Coulomb cap with no lock or slide branch and no ABS hook, so it only sees the lower wet peak. It was not tuned further because it is not the chosen model (D-17). It remains a benchmark and traffic reference only.

## 4. Findings recorded during the spike

1. **Default damping.** Jolt bodies combine `physics/3d/default_linear_damp` = 0.1 (and the same
   angular value). On a 7.6 t truck this is about m·c·v ≈ 6.3 kN of phantom drag at 30 km/h: the custom truck stalled at
   31.8 km/h. Fix: `DAMP_MODE_REPLACE` with damp 0, since all resistances are modelled
   explicitly (`.skills/godot-4.7.2-api/PHYSICS_API.md`).
2. **`VehicleBody3D` semantics (verified in source).** `engine_force` is applied in full to
   *each* traction wheel. `brake` is a per-step impulse cap, ignored while the engine force is
   non-zero. Longitudinal μ = 2 × `wheel_friction_slip` (single Coulomb cap: no slip curve).
   Suspension stiffness and damping are multiplied by the chassis mass. No drag, rolling
   resistance or surface metadata is modelled. The baseline compensates for all of these to keep
   the comparison fair; without that, every traction wheel would have received the full engine force (N× too much drive for N traction wheels).
3. **Wheel-spin integration.** Explicit Euler on the tyre–wheel coupling became unstable above
   ≈33 km/h at 240 Hz substeps. `TruckBody.wheel_substep()` uses a semi-implicit update.
   **Regression proof:** removing the implicit terms makes 4 tests fail (rc = 1); restored and verified with `cmp`.
4. **Run-start nondeterminism.** In-process repeats first diverged because runs began from
   different callback contexts. Fix: start every run on a physics frame and free the previous
   world immediately. Afterwards all repeats were bitwise identical.
5. **The `SurfaceTags` refactor** (surface read from glTF extras on the visual node or its
   parent) left every speed trace bitwise identical to the run before it. The refactor changed
   no physics.

## 5. Decision (D-17, approved by the user 2026-11-29)

**Player truck: the custom `RigidBody3D` model** ("Do the custom truck"). The `VehicleBody3D` baseline stays as the
benchmark reference and as a candidate for physical AI traffic. The reasoning that led to the recommendation follows.

- **Accuracy was not the discriminator at recommendation time.** With equal inputs, both models landed within 5 % of
  each other on dry braking, acceleration and grade. After D-16 they differ on wet braking, which only the custom model can express (lockup, sliding friction, ABS).
- **The custom model can express what Stage 3 needs; `VehicleBody3D` cannot without
  re-implementing most of it:** throttle and brake together (hill starts, exhaust/engine
  braking), a slip-curve tyre with combined slip, per-surface grip from world data, tandem-axle
  load sharing, brake fade from the `Sim/VehicleModel` brake model, and leaf-spring tuning in
  real units. It also shares `Sim/VehicleModel` with the pure `LongitudinalSim`, so its behaviour
  is unit-testable without the 3D world.
- **Cost.** About 4× the script time of `VehicleBody3D`, but the player truck's p95 is ≤ 201 µs
  against a 1 ms budget. D-16 added about 20–30 µs mean. **Caveat:** at the performance plan's ≤ 24 *physical* traffic
  agents, the custom model would cost about 24 × 0.14 ms × 2 ticks per frame ≈ 6.7 ms per frame (sandbox CPU),
  compared with about 1.5 ms for `VehicleBody3D`. Physical traffic should therefore use the cheaper model (or a
  reduced custom model). Decide this with a Stage 2 traffic benchmark on user hardware. C# or
  GDExtension (D-14) remains a fallback if the player truck grows past budget.
- **Not yet verified:** handling feel, steering, lateral dynamics, rollover (SSF 0.50 vs 0.77)
  and articulation in motion. These are Stage 3 work. The Stage 1 spike measured longitudinal
  behaviour, grade, determinism and cost; the fifth-wheel joint was proven separately
  (`game/Tests/Integration/test_engine_probes.gd`).
