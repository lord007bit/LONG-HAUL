# Vehicle & Physics Design Document

**Status:** Proposed (Stage 0). Every number below is either a physical constant, a value derived from first principles (the calculation is shown), or a **design calibration value marked *(cal)***. Calibration values get tuned and validated in Stages 1 and 3. They are not claims about any real vehicle.

---

## 1. Design goals

1. **Heavy means heavy.** Mass, inertia, torque limits and brake capacity dominate the driving feel. Throttle and brake are planning tools, not reflexes.
2. **Load changes everything.** Empty vs. loaded, high vs. low centre of gravity, rigid vs. sloshing cargo: each is a different drive.
3. **The road matters.** Surface friction, potholes, gradients, water, ghats and heat all feed the physics.
4. **Honest simulation, accessible controls.** Assists (auto-clutch, automatic gearbox, ABS, steering filtering, predicted-braking HUD) change *controls and information*, never the underlying physics truth.
5. **Testable.** The powertrain, tyre, brake and wear maths is a pure, deterministic typed-GDScript module (`res://Sim/VehicleModel/`, `extends RefCounted`, no Node dependency). It is unit-tested headless with GUT. The Godot-side `RigidBody3D` adapter is validated by headless physics scenarios (`architecture.md` §6.2 rule 6).

## 2. Vehicle roster (launch target)

All models are fictional (see `indian-authenticity-reference.md` §2.2). Category bands follow MoRTH classification [R2] and 2018 axle norms [R1].

| Model | Class / config | GVW / GCW | Engine *(cal)* | Gearbox *(cal)* | New price *(cal)* | Role |
|---|---|---|---|---|---|---|
| Ganga **Chhota Sathi** | N1 mini truck | 1.8 t | 0.8 L 2-cyl, 15 kW | 5-speed | ₹5.5 lakh | City errands, side jobs, traffic |
| Narmada **Pro 3.5** | N2A LCV, 4×2 | 7.0 t | 3.0 L 4-cyl, 75 kW, 300 N·m | 5-speed | ₹14 lakh | Parcel, produce, reefer variant |
| Sahyadri **LP 1109 "Purana Sathi"** *(starter, used)* | N2B ICV, 4×2, 6 tyres | 11.0 t | 3.8 L 4-cyl NA/turbo, 92 kW, 390 N·m | 5-speed manual | Used ₹3.8 lakh (2010, 7.2 lakh km) | **Starting truck** |
| Sahyadri **LP 1613** | N3A MCV, 4×2 | 18.5 t [R1] | 5.7 L 6-cyl, 100 kW, 450 N·m | 6-speed | ₹26 lakh / used ₹6–15 lakh [R15] | Classic workhorse |
| Kaveri **Ecostar 1918** | N3A MCV, 4×2, tilt day cab | 18.5 t | 5.0 L 4-cyl turbo, 130 kW, 600 N·m | 6-speed | ₹29 lakh | Efficient regional haul |
| Narmada **Pro 2819** | N3B 10-wheeler 6×2 | 28.5 t [R1] | 5.1 L 6-cyl, 145 kW, 700 N·m | 6-speed + crawler | ₹37 lakh | Long-haul rigid |
| Kaveri **Hauler 2825 Tipper** | N3B 6×4 tipper | 28.5 t | 5.7 L 6-cyl, 186 kW, 950 N·m | 9-speed, hub reduction | ₹42 lakh | Mining, construction |
| Sahyadri **Signa 3523** | N3C 12-wheeler 8×2 | 35 t | 6.7 L 6-cyl, 170 kW, 850 N·m | 9-speed | ₹45 lakh | MXL container, open body |
| Kaveri **Captain 4423** | N3C 14-wheeler 10×2 | 43.5 t [R1] | 6.7 L 6-cyl, 190 kW, 1,000 N·m | 9-speed | ₹49 lakh | Heavy rigid |
| Vajra **VH 4038 Tractor** | N3D 4×2 tractor + semi | 40 t GCW (4-axle TT [R1]) | 7.7 L 6-cyl, 280 kW, 1,900 N·m | 12-speed AMT | ₹58 lakh | Premium long-haul, container |
| Kaveri **Ultra 5530 Tractor** | N3D 6×4 tractor | 55 t GCW [R1] | 7.2 L 6-cyl, 260 kW, 1,700 N·m | 9-speed manual | ₹52 lakh | Heavy haul, low-bed |

**Bodies (swappable at body builders):** open high-side, half-body, container (19 ft – 32 ft MXL), reefer (diesel reefer unit), tipper (box or rock body), tanker (single or multi-compartment), bulker.
**Trailers:** 20/40 ft skeletal (container), 40 ft flatbed, low-bed (3-axle), 2-level car carrier, cement bulker, reefer semi, **modular hydraulic trailer** (axle lines, ODC, exempt from caps [R1]).

**Indian-specific details in the data:**

- Tyre counts as trade names (6-, 10-, 12-, 14-, 18-, 22-wheeler).
- AC cabin only on post-Oct-2025 models [R3]. The starter and older used trucks have no AC, so cabin heat raises fatigue in summer, and an AC retrofit is available.
- Bias-ply vs. radial tyres.
- An analogue dashboard on older trucks.
- Speed limiters, which are a legal expectation for many commercial vehicles *(verify current rule)*. Implemented as an equipment item that prevents over-speed fines.

## 3. Simulation model

### 3.1 Integration and timing

- **Engine:** Godot 4.7.2 with the built-in **Jolt Physics** module (`physics/3d/physics_engine = "Jolt Physics"`).
- **Architecture (proposed; benchmarked before commitment):** a **custom `RigidBody3D` truck**. Each wheel uses a `ShapeCast3D` (cylinder/sphere) or ray probe for contact.
  - The pure `Sim/VehicleModel` computes suspension, tyre, drivetrain and brake forces.
  - The adapter applies them in `_integrate_forces` through `PhysicsDirectBodyState3D.apply_force` (verified members).
- **Rates:**
  - Physics tick: **120 Hz** proposed (`physics/common/physics_ticks_per_second`).
  - Truck model: sub-stepped ×2 (240 Hz) inside each tick for the tyre and drivetrain integration.
  - Physics interpolation is enabled for smooth rendering.
- **Comparison baseline:** Godot's built-in `VehicleBody3D` / `VehicleWheel3D`, which is a generic raycast vehicle (`VehicleBody3D extends RigidBody3D`, verified in source) and is **not assumed** to be adequate for multi-axle Indian trucks.
  - A Stage 1 spike benchmarks both: cost per tick, stability at 28.5 t / 43.5 t, gradeability and braking envelopes, and multi-axle support.
  - The production choice is made in Stage 3, based on the measurements.
- Determinism: fixed dt, no wall-clock dependence, seeded RNG for stochastic wear and failures. Same inputs give the same telemetry, which is tested.

### 3.2 Bodies and mass properties

- **Chassis body:** mass = kerb mass + fuel + driver + body + cargo. Composite centre of gravity (CoG) and inertia tensor are computed from a component list (frame, cab, engine and gearbox, body, fuel tanks, cargo blocks).
- **Cargo blocks** carry a mass, footprint, height, **securing rating** and **damage profile** (§4).
- **Cab motion:** a visual-only spring-damper (cab mounts) adds believable pitch and roll in the cockpit camera without affecting chassis physics.

### 3.3 Suspension

- Per-axle **leaf-spring** model with a progressive rate (helper leaves engage under load) and inter-leaf friction (hysteresis). Telescopic dampers.
- **Tandem bogies** share load through a balance beam, either walking-beam or 4-spring.
- **Air suspension** (premium/upgrade) has height levelling and a softer rate.
- Wheel contact uses a **cylinder shape-cast** against colliders. This handles kerbs and potholes better than a ray, and returns the contact normal, penetration and surface material.

### 3.4 Tyres

- Dual wheels are simulated as one wheel with doubled width and load rating, and rendered as twins.
- A **simplified Pacejka "Magic Formula"** for longitudinal and lateral force, with parameters per tyre type (bias, radial highway, radial mixed, off-road) *(cal)*.
- **Load sensitivity:** peak μ falls as vertical load rises.
- **Combined slip** uses a friction ellipse.
- **Relaxation length** gives stable low-speed behaviour (no jitter when parked on slopes).
- **Surface table** *(cal)*, peak μ multiplier: dry asphalt 1.00 · dry concrete 0.95 · worn/polished asphalt 0.85 · wet asphalt 0.65 · standing water 0.35–0.55 (speed-dependent aquaplaning) · gravel 0.60 · dry earth 0.55 · mud 0.30 · oil/diesel spill 0.25.
- **Rolling resistance:** Crr *(cal)* about 0.006–0.008 for radial and 0.009–0.012 for bias, plus a surface roughness factor.
- **Tyre state:** tread depth (wear from slip energy and distance), temperature (overload and speed), punctures (sharp debris and potholes), and blowout risk (overheating from overload).

### 3.5 Drivetrain

- **Engine:** torque table T(rpm, throttle) from data. Friction and pumping losses give engine braking. First-order turbo boost lag on turbo engines. Idle governor and rev limiter. **Exhaust brake** (most trucks) and **retarder** (premium/heavy).
- **Clutch:** torque capacity × engagement curve, with a slip model. Slip energy feeds clutch wear and temperature. An auto-clutch assist is available.
- **Gearbox:** ratios from data, shift time with torque interruption, synchromesh assumption, and range/splitter logic for 9- and 12-speed boxes. **AMT** logic with eco and power maps on premium trucks.
- **Final drive and differentials:** open diffs, driver-toggled **diff lock**, an **inter-axle differential** with lock on 6×4, and hub reduction on tippers.
- **Fuel flow** = P_engine / (η_BSFC(rpm, load) × LHV), with diesel LHV ≈ 42.6 MJ/kg and density ≈ 0.835 kg/L (physical constants). The BSFC map is *(cal)*. **Economic consumption = physical consumption × segment `econScale`**, so the economy is charged for real-equivalent distance.
- **AdBlue/DEF** on BS-VI models only, at a small percentage of diesel use *(cal, verify)*. Running dry triggers a power-derate warning.

### 3.6 Brakes (air system)

- A compressor charges reservoirs (0 → about 8 bar *(cal)*). Brake application lag is about 0.3–0.5 s *(cal)*. Brake torque is proportional to line pressure × lining μ.
- **Thermal model:** each drum heats with absorbed energy and cools with airflow. **Fade:** lining μ drops above a temperature threshold, which is the core ghat-descent danger. Exhaust brake and gear choice are the player's tools against it.
- **Spring parking brakes** apply automatically when system pressure falls below a threshold. Air leaks are a failure mode.
- **ABS** on modern models, which affects lock-up only. Trailer brakes are linked pneumatically and have their own thermal state.

### 3.7 Steering

Ackermann geometry, rack ratio, maximum lock, and a power-steering assist curve. Speed-sensitive input filtering applies to keyboard and gamepad only. Self-aligning torque is exposed for future wheel force feedback.

### 3.8 Aerodynamics

Drag F = ½ ρ Cd·A v², with ρ = 1.2 kg/m³ and Cd·A *(cal)* about 4.5 m² (cab-over, closed body) to 7 m² (open high-side with tarpaulin). A crosswind term adds lateral force and yaw moment, which is relevant for empty high-sided bodies and car carriers on Kutch and coastal routes.

### 3.9 Trailers and articulation

- The semi-trailer is a separate `RigidBody3D`. The **fifth wheel** is a `Generic6DOFJoint3D` (or `ConeTwistJoint3D`) at the kingpin: free yaw, limited pitch and roll (both joint classes verified in 4.7.2; Jolt joint behaviour validated in the Stage 1 spike). Trailer axles have their own suspension, tyres and brakes from the same `Sim/VehicleModel`.
- **Emergent behaviours:** off-tracking in turns, trailer sway (yaw oscillation at speed and in crosswinds), **jackknife** (tractor drive wheels lock or spin while the trailer pushes), and trailer swing (trailer wheels lock).
- **Coupling:** reverse under the kingpin within tolerances (lateral, angle, height). Air lines and electrical connect as a short interaction. Landing legs and a parking brake on the trailer. Uncoupling reverses the sequence.

## 4. Cargo physics

| Cargo behaviour class | Model | Driving consequence | Examples |
|---|---|---|---|
| **Secured rigid** | Mass blocks with securing rating. If acceleration exceeds the rating in any axis, the block *shifts* (CoG moves) and damage accumulates. | Harsh braking, cornering or potholes shift the load, causing pull, higher rollover risk and damage | Machinery, crates, pallets, steel coils (coil cradles = high rating) |
| **Bulk loose** | Fixed block; heaping raises CoG; spillage if overloaded and uncovered | Heavy, stable, but brakes and tyres suffer; covered vs. uncovered rule | Sand, aggregates, coal, grain bags |
| **Liquid** | Pendulum slosh model per compartment; baffles reduce amplitude; partial fills are worst | Surging under braking, lateral slosh in curves causing rollover risk | Milk, water, edible oil, (fictional-brand) fuel tankers |
| **Fragile** | Damage driven by vertical acceleration spectra (potholes, speed-breakers) and jerk | Must slow for speed-breakers and choose better roads | Electronics, glass, ceramics (Morbi) |
| **Temperature-controlled** | Reefer unit with its own fuel use; cargo temperature drifts with ambient heat, door-open events and unit failure | Plan refuelling; heat waves stress the unit; spoilage timer | Dairy, frozen food, pharma (Hyderabad) |
| **Over-dimensional (ODC)** | Envelope check against the route (bridges, flyover clearances, toll-lane widths); escort and night-movement rules *(game rules, verify real norms)* | Route planning, slow speeds, very high or wide loads | Transformers, wind-turbine blades, boilers |
| **Livestock** | **Not included**, for animal-welfare sensitivity | — | — |

**Overloading** is possible on some (story-relevant) jobs. It increases mass beyond legal GVW and brings faster brake fade, tyre and suspension wear, chassis fatigue, rollover risk and **fines at weighbridges** [R1]. It is a deliberate moral and economic choice (see `story-characters.md`).

## 5. Wear, damage and maintenance

| Component | Wear drivers | Failure modes | Player-visible symptoms |
|---|---|---|---|
| Engine | Hours, load, overheating, missed oil changes | Power loss, overheating, seizure (rare, only after warnings) | Smoke, temperature gauge, lower power |
| Cooling | Age, dust (Kutch, coal), summer heat, steep climbs | Overheating → derate | Gauge climbs on ghats in May |
| Clutch | Slip energy (hill starts, overloaded starts) | Slip | RPM flare, smell warning |
| Gearbox | Shock loads, missed shifts | Gear pop-out, grinding | Noise, gear refuses |
| Brakes | Energy absorbed, heat cycles | Fade, lining worn, air leak | Longer stopping distance, pressure warning |
| Tyres | Distance, slip, overload, heat, road quality | Puncture, blowout | Pull, vibration, flat |
| Suspension | Potholes, overload | Leaf crack and break | Lean, harsh ride, cargo damage |
| Chassis | Overload fatigue, collisions | Frame crack (expensive) | Inspection finding |
| Electrical | Age, monsoon water | Lights fail, starter fails | Dark headlamp, no-start |
| Body/cab | Collisions | Visual damage, door, mirror loss | Mirror view lost |

- **Hazard model:** failure probability per km = base × f(condition) × f(maintenance overdue) × f(stress, overload, heat). It is seeded and reproducible.
- **Maintenance loop (designed to avoid tedium):** service intervals are shown on the dashboard. A one-click "full service" at a workshop sits alongside itemised repairs for players who want control. Depot workshops automate fleet servicing. Inspections (free at workshops) reveal hidden wear, and the Mechanic skills reveal more.
- **Roadside events:** change a puncture yourself (a short interaction, faster with skill) or call a mistri. Limp mode to the next town. Tow (expensive; distance-based).

## 6. Upgrades (all change real parameters)

| Upgrade | Parameter change *(cal)* | Trade-off |
|---|---|---|
| Engine overhaul / rebuild | Restores the torque curve; resets the engine wear curve | Cost, downtime |
| ECU remap (BS-VI) / pump tuning (older) | Torque +8–12% | Fuel use up, engine wear up, possible emissions-check fine *(verify)* |
| Engine swap (same family) | New torque table | Expensive; changes mastery profile |
| Gearbox (5→6-speed, 9-speed with crawler) | New ratios | Cost, weight |
| Final drive ratio (economy ↔ torque) | Axle ratio | Top speed vs. gradeability |
| Diff lock / inter-axle lock | Enables lock | Driveline stress if misused |
| Brake liners (heavy-duty) | Higher fade threshold | Cost, wear rate |
| Exhaust brake upgrade / retarder (heavy trucks) | Adds braking torque | Cost |
| Heavy-duty leaf pack / air suspension | Spring rate, damping, levelling | Ride vs. capacity vs. cost |
| Chassis reinforcement | Lowers chassis fatigue rate | Weight (less payload) |
| Radial tyres; tread type | μ table, Crr, wear rate | Cost per tyre |
| Larger fuel tank (160 → 300 L) | Capacity | Weight |
| Cooling upgrade (radiator, fan clutch) | Heat rejection | Cost |
| AC retrofit / cab insulation | Cab temperature model | Cost, small fuel use |
| Air-suspension seat | Fatigue gain rate down | Cost |
| Sleeper berth | Rest quality in cab (no dhaba needed) | Cost; old cabs need a cab extension |
| Mirrors (wide-angle, kerb) | Blind-spot geometry in the camera system | Visual clutter |
| LED headlamps / fog lamps | Light range and intensity in renderer and AI visibility | Cost; fog lamps help in fog |
| GPS navigator | Unlocks route planner features (turn-by-turn, live closures) | Cost |
| Reverse camera, speed limiter, telematics | Information and assists; telematics feeds fleet reports | Cost |
| Horns, lights, decorations, paint, truck art | Cosmetic + identity (reputation flavour) | Cost |

## 7. Truck mastery

- **Mastery is per truck instance** (your "Purana Sathi") and per model family (collection).
- **Mastery XP** comes from economic km driven in that truck, weighted by job difficulty, clean driving, and challenge completion.
- **Levels 1–10.** Unlocks are information, configuration, challenges and prestige, never stealth physics buffs:

| Level | Unlock |
|---|---|
| 2 | "Knows her quirks": condition hints on the dashboard (e.g. "clutch beginning to slip") before failures |
| 3 | Custom gear-shift points (AMT) / shift lights (manual) |
| 4 | Truck-specific challenge chain (e.g. "Kasara climb loaded, no stops") |
| 5 | Tuning slot: fine-tune final drive, tyre pressure presets, brake bias within legal ranges |
| 6 | Signature horn/paint options for this truck |
| 7 | Specialist contracts that request "an experienced driver of this class" |
| 8 | Heritage livery and nameplate |
| 9 | Mastery challenge: endurance run (a long haul with strict quality score) |
| 10 | "Sathi" title. The truck is listed in the company "hall"; mastery achievements are recorded |

- **The original truck** can never be force-sold by the story. A **restoration questline** (Chapter 3–4) lets the player rebuild it into a reliable classic, keeping its mastery. The restored truck unlocks heritage events.

## 8. Controls

All actions are rebindable: steering, throttle, brake, clutch, gear up and down, direct gear (H-shifter on wheels), range/splitter, reverse, engine start/stop, parking brake, exhaust brake, retarder stages, diff lock, indicators left/right/hazard, headlights (off, park, low, high), flash high-beam, horn (air and electric), wipers (stages), cruise/limiter, trailer couple and uncouple, cab interactions, camera switching, look-left/right/mirrors, interior camera adjust, map, route planner, phone.

**Input devices:**

- Keyboard and mouse: mouse steering is optional.
- Gamepad: standard mapping.
- **Steering wheels and pedals** as Godot joypad devices (SDL-based input bundled in 4.7.2): calibration UI, per-axis inversion and deadzones.
- **Force feedback:** Godot exposes only rumble (`Input.start_joy_vibration`). True wheel force feedback would need a GDExtension, so it is out of scope for v1.0 (RK-21).

## 9. Validation plan (Stage 1 and Stage 3 acceptance tests)

Expected values are first-principles estimates that the simulation must land *near*. Tolerances are set in Stage 1.

| Test | Setup | Expected (derivation) |
|---|---|---|
| **Gradeability, loaded vs. empty** | 28.5 t vs. 10 t truck, 130 kW, drivetrain η 0.85, Crr 0.007, steady 6% grade, aero ignored | Wheel power 110.5 kW = m·g·v·(sin θ + Crr·cos θ). Loaded: 28,500 × 9.81 × 0.0669 ≈ 18,700 N → **v ≈ 5.9 m/s ≈ 21 km/h**. Empty: ≈ 6,560 N → v ≈ 16.8 m/s, so the empty truck is **limited by gearing and aero, not power**. The test passes if the loaded truck sustains 18–24 km/h and the empty truck is at least 2.5× faster. |
| **Braking distance from 60 km/h, dry** | Loaded, healthy brakes, target mean deceleration 5 m/s² *(cal; verify vs. Indian/ECE references)*, lag 0.4 s | d = v·t_lag + v²/(2a) = 16.7×0.4 + 278/10 ≈ **6.7 + 27.8 ≈ 35 m**. Wet: ≈ **50 m**, for a non-ABS truck on wet asphalt, grip-limited with wheel lockup. The Stage 0 shorthand was "μ × 0.65"; see the D-16 note below the table for how 50 m is reached. |
| **Brake fade on descent** | Loaded, 7% grade, 5 km, service brakes only | Drum temperature exceeds the fade threshold, and achievable deceleration drops by ≥ 30%. With exhaust brake + a low gear, the temperature stays below the threshold. |
| **Quasi-static rollover** | Track width 2.0 m, CoG height 2.0 m (high load) vs. 1.3 m (low load), steady circle with increasing speed | SSF = T/2h → 0.50 g vs. 0.77 g static thresholds. Dynamic rollover must occur *below* the static values, with the high-CoG truck rolling at a markedly lower lateral g. |
| **Liquid slosh** | Tanker 50% vs. 95% fill, step steer | 50% fill shows larger lateral-load oscillation and a lower rollover margin. |
| **Trailer jackknife** | Tractor-semi, wet, hard braking with tractor drive-axle lock | Articulation angle diverges. With ABS, it stays bounded. |
| **Fuel sanity** | ICV loaded on flat NH at 60 km/h | Economic consumption within a calibrated band *(cal; research log §7.3)* |
| **Determinism** | Fixed input script, 60 s | `Sim/VehicleModel` telemetry is bitwise identical across runs (pure GDScript, headless). The full Jolt rigid-body run is checked for repeatability on the same machine and build; cross-machine determinism is **not** claimed. |
| **Performance** | 1 player truck + trailer, sub-steps included | ≤ 1.0 ms of script time per 120 Hz physics tick (headless Godot on the sandbox CPU; final confirmation on user hardware) *(budget)* |

**Player truck model (D-17, decided by the user on 2026-11-29).** The player truck uses the custom `RigidBody3D` model: `game/Game/Vehicles/truck_body.gd` on top of `game/Sim/VehicleModel/`. `VehicleBody3D` (`vehicle_body_truck.gd`) stays as the benchmark reference and as a candidate for physical AI traffic, to be decided with the Stage 2 traffic benchmark. Evidence: `docs/stage-1/vehicle-physics-spike.md`.

**Wet braking model (D-16, implemented in Stage 1; the target was not loosened).** The Stage 0 shorthand "μ × 0.65" cannot give 50 m on its own. The loaded truck is *brake-limited* at about 0.50 g, below 0.65 × dry grip, so it stopped in about 36 m on wet. The model now includes the three effects below, each from a source. All factors are in `tyre_model.gd`, `truck_spec.gd` and `longitudinal_sim.gd`.

| Effect | Value | Source |
|---|---|---|
| Wet asphalt peak friction, passenger reference tyre | 0.65 × dry (`SURFACE_MU`) | Wong, *Theory of Ground Vehicles* Table 1.3 (as reproduced by hpwizard.com): dry 0.8–0.9 peak, wet 0.5–0.7 |
| Heavy-truck tyre on wet pavement | × **0.70** (`TRUCK_WET_GRIP_FACTOR`, applied to `WET_SURFACES` only) | Harwood 1993, as cited in heavy-vehicle geometric-design studies: truck-tyre friction ≈ 70 % of passenger-car tyres. UNECE WT-35-02 (wet grip of worn tyres) reports truck-tyre wet braking coefficients of "about half". TTI 1985/86 found lower truck-tyre friction, especially wet at speed. 0.70 is the *less* severe end |
| Locked-wheel (sliding) friction | Dry 0.885 × peak, wet **0.77** × peak (`SURFACE_SLIDE_RATIO`) | Sustainability 2023, 15(8), 6945: ABS raised measured braking friction by 13 % (dry) and 30 % (wet) over locked wheels (1/1.13, 1/1.30). Consistent with Smith 2016 (*Adv. Tribology*): locked-wheel f on wet asphalt 0.31–0.45 |
| Wheel lockup without ABS | A wheel locks when its brake demand exceeds peak grip and releases when the demand falls below sliding grip. Locked drums absorb no heat | Physics of the non-ABS Stage 1 trucks (`TruckSpec.has_abs = false`) |
| Dynamic load transfer | ΔW = m·a·h / L to the front axle, solved by a 4-step fixed-point iteration per tick | Standard longitudinal load transfer |
| ABS (per-truck option) | Holds 0.95 × peak (`ABS_EFFICIENCY`, *(cal)*) | Controller cycles just below peak slip |

**Result (28.5 t validation truck, 60→0 km/h):**

| Scenario | Pure `LongitudinalSim` (GUT) | Custom `RigidBody3D` (bench) |
|---|---|---|
| Dry | 34.8 m | 35.1 m |
| Wet | 51.6 m (all 6 wheels lock) | 50.5 m |
| Wet, ABS option | 43.3 m | 44.0 m |

- Dry is unchanged, because the truck stays brake-limited there.
- Wet with ABS must land between dry and wet-locked; the bench checks this (`abs_wet_shorter_than_locked_longer_than_dry`).
- The `VehicleBody3D` baseline has no lockup or ABS hook, so it now stops in 41.9 m on wet and **fails** the wet target. This is accepted, because that model was not chosen (D-17).
- Tests: `test_tyre_sliding_friction_and_truck_wet_grip`, `test_braking_distance_dry_and_wet`, `test_braking_with_abs`, `test_wet_lockup_and_load_transfer`, `test_duplicate_spec_keeps_abs_and_wet_grip` (`game/Tests/Unit/Vehicle/test_vehicle_models.gd`).

