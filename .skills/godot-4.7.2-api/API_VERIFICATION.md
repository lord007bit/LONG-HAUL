# API verification log

Procedure: `docs/technical/godot-api-reference-strategy.md` §5. Every claim in the topical
files carries a tag; `tools/godot/verify_api_notes.py` checks every backticked API name
against the 4.7.2 name index, checks that cited evidence files exist, rejects `[DOC]`
outside *Pending*, and confirms that `✗` (removed) names really are absent.
With `--src <godot-4.7.2 checkout>` it also checks that cited engine source files exist.

## Tooling (actual paths)

| Planned in strategy §6 | Actual Stage 1 path | Note |
|---|---|---|
| `tools/godot/api_extract.py` | `tools/godot/api_extract.py` | as planned; `index` sub-command added |
| `tools/godot/deprecated_lint.py` | `tools/lint/deprecated_api_lint.py` | renamed; data in `tools/lint/godot_4.7.2_deprecated.json` |
| `tools/godot/probes/` | `game/Tests/Integration/test_engine_probes.gd` (+ `game/Tests/Unit/Assets/test_import_hints.gd`) | probes are GUT tests, so they run on every `tools/test.sh` |
| (not planned) | `tools/godot/verify_api_notes.py`, `tools/lint/godot_4.7.2_api_index.json` | enforces "verified content only" in CI without the engine source |

## Verification log (Stage 1, 2026-11-29, Godot 4.7.2-stable `ed1daf0`)

| # | Claim | Method | Result |
|---|---|---|---|
| V-01 | Engine version and project settings | probe | pass |
| V-02 | Jolt is the active engine; default damping 0.1 | probe + source | confirmed; cause of the 31.8 km/h stall |
| V-03 | `VehicleBody3D` engine force, brake, friction slip, suspension semantics | source reading | confirmed (see PHYSICS_API.md) |
| V-04 | Jolt `Generic6DOFJoint3D` fifth wheel holds the kingpin and yaws freely | probe | pass after correcting the expected rate (see C-02) |
| V-05 | Jolt `ConeTwistJoint3D` holds its anchor | probe | pass |
| V-06 | Devanagari shaping with font fallback | probe | pass |
| V-07 | glTF name hints `-col`, `-convcol`, `-colonly`, `-navmesh`, `-noimp`; materials | GLB from bpy 5.3 imported headless | pass |
| V-08 | Axes and extras → meta on the visual node | sample truck and road GLBs | pass; extras are not on the collider |
| V-09 | CSV importer columns, `compress` default | source + runtime | confirmed; `compress=0` needed |
| V-10 | `SubViewport` own world, texture, camera | probe | pass (API only; no pixels headless) |
| V-11 | `Input.parse_input_event` drives actions | probe | pass |
| V-12 | Deprecated members (467) and classes | XML extraction → lint | lint caught `TranslationServer.get_translation_object` |
| V-13 | Every API token in these notes | `tools/godot/verify_api_notes.py` | 0 findings |

## Corrections (things believed earlier that turned out wrong)

| # | Earlier belief | Verified fact |
|---|---|---|
| C-01 | `TranslationServer.get_translation_object` is the way to fetch a table | Deprecated in 4.7.2; use `TranslationServer.find_translations` |
| C-02 | Setting angular velocity on a jointed trailer gives that yaw rate | Joint constrains rotation about the kingpin: ω = ω₀ · I_cg / (I_cg + m·d²); test asserts 0.294 rad/s |
| C-03 | Bodies have no damping unless set | Default linear and angular damp 0.1 (COMBINE); use `RigidBody3D.DAMP_MODE_REPLACE` |
| C-04 | `VehicleWheel3D.brake` is a torque | Per-step impulse cap, ignored while engine force is non-zero |
| C-05 | glTF extras land on the collider | They land on the visual `MeshInstance3D` |

## Pending

Items not yet verifiable in the sandbox; nothing here may be relied on until it moves up.

| Item | Why pending | Planned check | Tag |
|---|---|---|---|
| Rendering cost of FSR2, visibility ranges and occlusion culling | dummy renderer | Stage 2 hardware benchmark | [DOC] |
| SubViewport mirror pixel output and cost | dummy renderer | Stage 3 on hardware | [DOC] |
| Steering wheel and pedals through SDL | no devices | Stage 3 with hardware | [DOC] |
| `-vehicle` / `-wheel` import hints for a `VehicleBody3D` asset | not needed while D-14 is open | if the spike verdict picks `VehicleBody3D` | [DOC] |

## Corrections caught by the verifier itself

| # | Draft note | Verified fact |
|---|---|---|
| C-06 | SubViewport.clear_mode | The member is `SubViewport.render_target_clear_mode` |
| C-07 | Object.merge_meta_from as a script API | C++-only; not exposed to GDScript |
