# Physics (Jolt) API

## Engine and stepping

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `physics/3d/physics_engine` | `Jolt Physics` is active in this project | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `physics/3d/default_linear_damp` / `physics/3d/default_angular_damp` | Default **0.1** each; bodies COMBINE it unless overridden. Jolt applies it as `v *= max(1 − c·dt, 0)` each step, i.e. a drag of about m·c·v: on a 7.6 t truck at 30 km/h that is about 6.3 kN of phantom drag | [SRC] | `servers/physics_3d/physics_server_3d.cpp` (GLOBAL_DEF, line 1144); `modules/jolt_physics/objects/jolt_body_3d.cpp` (line 157) |
| `RigidBody3D.linear_damp_mode` / `RigidBody3D.DAMP_MODE_REPLACE` | Set REPLACE + `RigidBody3D.linear_damp` = 0 (and the angular pair) when all resistance is modelled explicitly. Without it the truck topped out at 31.8 km/h | [RUN] | `game/Tests/Bench/vehicle_bench.gd` |
| `Engine.physics_ticks_per_second` / `Engine.max_physics_steps_per_frame` | Settable at runtime; the bench uses 120 Hz and 1 step per frame with `--fixed-fps 120` | [RUN] | `game/Tests/Bench/vehicle_bench.gd` |
| Determinism | Same scene + same inputs → bitwise-identical speed traces and final transforms across separate processes (16/16 runs) and within one process when every run starts from the same callback context | [RUN] | `tools/bench.sh` |

## Custom truck: RigidBody3D + `_integrate_forces`

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `RigidBody3D._integrate_forces` | Receives `PhysicsDirectBodyState3D`; forces applied there act for that step | [RUN] | `game/Game/Vehicles/truck_body.gd` |
| `PhysicsDirectBodyState3D.apply_force` | Position argument is the offset from the body origin in **global** axes | [RUN] | `game/Tests/Bench/vehicle_bench.gd` |
| `PhysicsDirectBodyState3D.apply_central_force` / `PhysicsDirectBodyState3D.step` | Used for aero drag; `step` is the tick length | [RUN] | `game/Game/Vehicles/truck_body.gd` |
| `PhysicsDirectBodyState3D.get_space_state` / `PhysicsDirectSpaceState3D.intersect_ray` | Ray per wheel; result `Dictionary` has position, normal, collider | [RUN] | `game/Tests/Integration/test_verification_area.gd` |
| `PhysicsRayQueryParameters3D.exclude` | Exclude the truck's own RID (`CollisionObject3D.get_rid`) | [RUN] | `game/Game/Vehicles/truck_body.gd` |
| `RigidBody3D.center_of_mass_mode` / `RigidBody3D.center_of_mass` | CUSTOM CoG from `TruckSpec.cog_z_m()` | [RUN] | `game/Tests/Unit/Vehicle/test_vehicle_models.gd` |
| Wheel-spin integration | Explicit Euler on the tyre/wheel coupling is unstable once C·r²·dt/(I·v) > 2 (≈33 km/h for LP1109 at 240 Hz substeps); use the semi-implicit update in `TruckBody.wheel_substep` | [RUN] | `game/Tests/Unit/Vehicle/test_vehicle_models.gd` |

## VehicleBody3D (baseline) behaviour

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `VehicleBody3D` | Extends `RigidBody3D`; generic ray-cast vehicle | [SRC] | `scene/3d/physics/vehicle_body_3d.h` |
| `VehicleBody3D.engine_force` | The setter assigns the **full** value to **each** traction wheel; divide by the traction wheel count for a given axle force | [SRC] | `scene/3d/physics/vehicle_body_3d.cpp` (set_engine_force, line 1011) |
| `VehicleWheel3D.brake` | A per-step impulse cap (N·s), not N·m; **ignored** on a wheel whose engine force is non-zero. Brake N·m → (T / r) · dt | [SRC] | `scene/3d/physics/vehicle_body_3d.cpp` (_update_friction, line 789) |
| `VehicleWheel3D.wheel_friction_slip` | Coulomb cap = suspension force · dt · friction_slip, forward impulse weighted 0.5 → longitudinal μ = 2 × friction_slip | [SRC] | `scene/3d/physics/vehicle_body_3d.cpp` (line 807) |
| `VehicleWheel3D.suspension_stiffness` / `VehicleWheel3D.damping_compression` | Multiplied by chassis mass internally: N/m = stiffness × mass | [SRC] | `scene/3d/physics/vehicle_body_3d.cpp` (_update_suspension, line 578) |
| `VehicleWheel3D.suspension_max_force` | Clamps the suspension force; set from the static wheel load | [SRC] | `scene/3d/physics/vehicle_body_3d.cpp` (line 957) |
| `VehicleWheel3D.get_contact_body` / `VehicleWheel3D.get_rpm` | Surface lookup and engine-speed feedback | [RUN] | `game/Tests/Bench/vehicle_bench.gd` |
| No drag or rolling resistance | Neither is modelled; the baseline adds both with `RigidBody3D.apply_central_force` | [RUN] | `game/Tests/Bench/vehicle_bench.gd` |

## Joints (fifth wheel)

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `Generic6DOFJoint3D` (Jolt) | Linear axes locked by default; `Generic6DOFJoint3D.set_flag_y` with `Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT` false frees yaw; `Generic6DOFJoint3D.set_param_x` with `Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT` / `Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT` limits pitch. Yaw rate matched the parallel-axis prediction (0.294 rad/s) and the kingpin stayed within 5 cm | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `PhysicsServer3D.joint_get_type` | Returns `PhysicsServer3D.JOINT_TYPE_6DOF` for the joint above | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `ConeTwistJoint3D` (Jolt) | Holds its anchor within 5 cm under a 3 m/s lateral impulse | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| Jolt joint implementations | 6DOF, cone-twist, hinge, pin and slider joints exist in the Jolt module | [SRC] | `modules/jolt_physics/joints/jolt_generic_6dof_joint_3d.cpp` |
| `Joint3D.node_a` / `Joint3D.node_b` | NodePaths relative to the joint | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |

## Jolt project settings

| Setting | Fact | Tag | Evidence |
|---|---|---|---|
| `physics/jolt_physics_3d/*` | Jolt-specific settings namespace (simulation, queries, limits); none overridden yet | [XML] | `ProjectSettings` members |
