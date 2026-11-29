# Godot 4.7.2 API reference for LONG HAUL

Version-exact notes for the engine APIs this project depends on, so coding passes
do not drift into Godot 3 syntax, outdated tutorials or invented members.
Strategy: `docs/technical/godot-api-reference-strategy.md`.

**Engine:** Godot `4.7.2-stable`, commit `ed1daf0bf001b61586d9930840f2f1394092c079`.
**Created:** Stage 1 (2026-11-29). **Verifier:** `python3 tools/godot/verify_api_notes.py`
(runs in `tools/test.sh`; fails the build on any unverified or wrong name).

## Verification tags

| Tag | Meaning |
|---|---|
| `[RUN]` | Behaviour reproduced headless on 4.7.2; the test or probe path is cited and exists |
| `[SRC]` | Confirmed in the 4.7.2 engine source (file cited) or in a vendored dependency |
| `[XML]` | Confirmed in the 4.7.2 class reference XML (via `tools/lint/godot_4.7.2_api_index.json`) |
| `[DOC]` | Manual only: allowed **only** in `API_VERIFICATION.md` → *Pending* |

Every backticked class name, class member (Class.member) and project-setting / importer-option path in these files
is checked against the 4.7.2 name index. Tokens written as `✗Name` are removed
APIs, and the verifier checks that they really are absent from 4.7.2.

## Files

| File | Use it for |
|---|---|
| `VERSION_LOCK.md` | Engine pin, project settings, GDScript strictness, deprecated/removed APIs, GDScript pitfalls |
| `PHYSICS_API.md` | Jolt, `RigidBody3D` truck adapter, ray queries, `VehicleBody3D` facts, joints (fifth wheel) |
| `RENDERING_API.md` | Renderer, environment, lights, scaling, LOD and visibility ranges |
| `SUBVIEWPORT_API.md` | Minimap, mirrors, garage preview render targets |
| `UI_CONTROL_API.md` | Controls, containers, theme, translation notifications, text shaping, fonts |
| `INPUT_API.md` | `InputMap` actions, rebinding, joypads, simulated input in tests |
| `ASSET_IMPORT_API.md` | glTF/GLB name hints, importer options, extras, CSV translation import |
| `TESTING_API.md` | Headless CLI, GUT 9.7.1, JUnit, known headless limitations |
| `API_VERIFICATION.md` | Log of every verification, the *Pending* queue, corrections |

## Check before you code

1. Look the API up here. If it is missing, check `tools/lint/godot_4.7.2_api_index.json`
   (names) or the 4.7.2 source (behaviour); never rely on memory or tutorials.
2. If behaviour matters (physics, import, translation), write a headless probe or test.
3. Add the fact here with its tag and evidence, and log it in `API_VERIFICATION.md`.
4. Run `tools/test.sh`: the deprecated-API lint, boundary lint and this verifier must pass.
