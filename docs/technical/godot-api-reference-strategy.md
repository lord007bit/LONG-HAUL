# Godot 4.7.2 API Reference Strategy (`.skills/godot-4.7.2-api/`)

**Status:** Proposed (Stage 0). **The directory is not created yet.** Per the directive, Stage 0 plans it and Stage 1 creates it. Unverified content must never be placed in `.skills/` as authoritative.

---

## 1. Goal

Give every coding pass a short, **version-exact** reference for the Godot 4.7.2 APIs LONG HAUL depends on. This prevents API drift, Godot 3 syntax, outdated tutorials and invented members.

## 2. Sources of truth (in priority order)

| Rank | Source | Licence | How it is used |
|---|---|---|---|
| 1 | **Engine source at tag `4.7.2-stable`** (commit `ed1daf0bf001b61586d9930840f2f1394092c079`), including `doc/classes/*.xml` (810 class files) and `modules/*/doc_classes/` | MIT | Authoritative class, member, signal, enum and default-value names; project setting names; importer options |
| 2 | **`--doctool` output from our own 4.7.2 binary** (if the T8 build succeeds) and minimal **runtime probes** (`godot --headless -s probe.gd`) | — | Confirms behaviour, not just names |
| 3 | Official manual, `godotengine/godot-docs` branch `4.7` (observed `9adca4c…`) | **CC BY 3.0** | Explanatory context. Notes paraphrase and link; any quotation carries attribution |
| 4 | Pinned skill repos (e.g. `gamedev-skills/awesome-gamedev-agent-skills` `skills/godot/*`, which state "last verified against Godot 4.7.2-stable") | Apache-2.0 | Secondary. Cross-checked against ranks 1–2 before anything is copied into our notes |
| ✗ | Tutorials, forum posts, AI memory | — | Never authoritative |

## 3. Verification levels (every entry is tagged)

| Tag | Meaning | Authoritative? |
|---|---|---|
| `[RUN]` | Behaviour reproduced in a Godot 4.7.2 headless probe or test (path to the probe/test given) | Yes |
| `[SRC]` | Confirmed in the 4.7.2 engine source (file + function given) | Yes, for names and logic |
| `[XML]` | Confirmed in the 4.7.2 class reference XML | Yes, for names, signatures and defaults |
| `[DOC]` | Only in the 4.7 manual | Provisional. Listed in `API_VERIFICATION.md` → *Pending* until upgraded |

Unverified claims live **only** in the *Pending* section of `API_VERIFICATION.md`, never in the topical notes.

## 4. Planned files

| File | Contents |
|---|---|
| `INDEX.md` | Purpose, how to use, file map, verification tags, "check before you code" checklist |
| `VERSION_LOCK.md` | Engine tag + SHA; required `project.godot` features; renderer and physics engine settings; GDScript typing rules (`untyped_declaration` etc. warnings as errors; exact warning setting names verified in Stage 1); **banned / deprecated API list** generated from the 4.7.2 XML (411 `deprecated` attributes found, T9); Godot 3 → 4 pitfalls (e.g. `yield` → `await`, `KinematicBody` → `CharacterBody3D`, `instance()` → `instantiate()`) |
| `PHYSICS_API.md` | `RigidBody3D` (`_integrate_forces`, `custom_integrator`, mass/inertia/center_of_mass), `CharacterBody3D` (on-foot locations), `StaticBody3D`, `CollisionShape3D`, `PhysicsMaterial`, `ShapeCast3D` / ray queries, joints for the fifth wheel (`Generic6DOFJoint3D`, `ConeTwistJoint3D`), Jolt settings (`physics/jolt_physics_3d/*`, 33 names extracted, T9), physics ticks and interpolation settings, and the custom truck architecture vs `VehicleBody3D` |
| `RENDERING_API.md` | Rendering methods (`forward_plus`, `mobile`, `gl_compatibility`, `dummy`), `Environment` / `WorldEnvironment`, `DirectionalLight3D` shadows (cascades, distance), `Viewport.scaling_3d_mode` (Bilinear / FSR / FSR2 / MetalFX), `mesh_lod_threshold`, visibility ranges, `OccluderInstance3D`, `MultiMeshInstance3D`, performance-related project settings |
| `SUBVIEWPORT_API.md` | `SubViewport` (`render_target_update_mode`, size, `own_world_3d`), `SubViewportContainer.stretch`; uses: minimap, mirror views (RHD mirrors), the 3D truck preview in the garage UI, skill-tree render targets; cost guidance |
| `UI_CONTROL_API.md` | `Control` anchors, offsets and size flags, Containers, `Theme` + type variations, `StyleBoxFlat`, focus neighbours and modes, `NOTIFICATION_TRANSLATION_CHANGED`, `auto_translate_mode`, `Label.autowrap_mode` / `text_overrun_behavior`, `RichTextLabel` BBCode, `Tree` / `ItemList`, custom `_draw` controls, UI scaling (`display/window/stretch/*`) |
| `INPUT_API.md` | `InputMap` actions, `Input` (`get_action_strength`, joypad axes, `start_joy_vibration`), SDL-based joypads, wheel-as-joypad calibration, rebinding persistence, input glyph mapping, simulated input for tests (`Input.parse_input_event`) |
| `ASSET_IMPORT_API.md` | glTF/GLB import options (`nodes/apply_root_scale`, `meshes/generate_lods`, `meshes/create_shadow_meshes`, `lods/normal_merge_angle`, per-node `generate/physics`, `physics/shape_type` enum); **name hints** (`col`, `convcol`, `colonly`, `convcolonly`, `navmesh`, `occ`, `occonly`, `rigid`, `vehicle`, `wheel`, `noimp`, `vcol`, `alpha`; matched as `-x`, `_x` or `$x` after stripping trailing digits and underscores, from `_teststr()` [SRC]); texture import (VRAM compression, mipmaps); import scripts (`EditorScenePostImport`) |
| `TESTING_API.md` | Headless execution (`--headless`, `-s`, `--path`, `--import`, exit codes); GUT 9.7.1 CLI options (from `gut_cli.gd` @ v9.7.1, T10) and `.gutconfig.json`; JUnit output; patterns for testing `RefCounted` sim classes; input simulation for UI tests; known headless limitations |
| `API_VERIFICATION.md` | The verification log (date, API, claim, tag, evidence path), the **Pending** queue, corrections log ("note X was wrong; fixed on date Y"), and the procedure in §5 |

## 5. Procedure for every coding pass

1. **Look up** the API in `.skills/godot-4.7.2-api/`.
2. If it is missing or marked `[DOC]`, **check the 4.7.2 XML/source** (rank 1). Verify the class, method, property, signal and project-setting names and the default values.
3. If behaviour matters (physics, import, translation, threading), **write a minimal probe** (`tools/godot/probes/<topic>.gd`) and run it headless on 4.7.2.
4. **Record** the finding in the topical note with its tag and evidence, and log it in `API_VERIFICATION.md`.
5. If implementation reveals that a note is wrong, **correct it immediately** and log the correction.
6. The deprecated-API lint and boundary lint run in the test suite. A failure blocks the commit.

## 6. Tooling (Stage 1)

| Tool | Purpose |
|---|---|
| `tools/godot/api_extract.py` | Parses the 4.7.2 `doc/classes/*.xml` (from the pinned source, kept in `.github-resources/godot@4.7.2-stable` or a sparse checkout of `doc/` only) and emits compact signature tables for the classes we use, plus the deprecated list |
| `tools/godot/deprecated_lint.py` | Scans `game/**/*.gd` for deprecated members |
| `tools/godot/probes/*.gd` | Runtime probes; their outputs are archived in `docs/qa/api-probes/` |

## 7. Facts already verified in Stage 0 (seed list; re-verified at runtime in Stage 1)

`[RUN]` entries below come from Stage 0 feasibility runs on a sandbox-built 4.7.2 editor (research log T8, T11, T12). Their probe scripts lived in `/tmp` and were not committed. Stage 1 recreates them under `tools/godot/probes/`, with outputs archived in `docs/qa/api-probes/`.

| Fact | Tag | Evidence |
|---|---|---|
| New projects default to Jolt (`physics/3d/physics_engine = "Jolt Physics"`) | [SRC] | `editor/editor_node.cpp` `EditorNode::get_initial_settings()` |
| CSV translation import: column 0 = key; `_`-prefixed columns ignored; `?context` / `?plural` columns; `?pluralrule` row; options `compress`, `delimiter`, `unescape_keys`, `unescape_translations` | [SRC] | `editor/import/resource_importer_csv_translation.cpp` |
| A `keys,en,_context_note,_speaker,_tone,_max_length,_translator_note` CSV imports to exactly one `MasterText.en.translation` (no locales are created for `_` columns); `get_message` and `TranslationServer.translate` return the English text; `String.format({"amount": …})` fills a named placeholder in the translated text | [RUN] | T12 (research log) |
| `godot --headless --version` → `4.7.2.stable.custom_build`; `--headless --path <p> --import` exits 0 | [RUN] | T8 |
| GUT 9.7.1 runs headless via `-s addons/gut/gut_cmdln.gd -gdir=res://Tests -gexit -gjunit_xml_file=…`: process exit code 1 when any test fails, 0 when all pass; writes JUnit XML | [RUN] | T11 |
| Built-in pseudolocalization `skip_placeholders` covers only `%s %c %d %o %x %X %f` | [SRC] | `core/string/translation_domain.cpp` `_is_placeholder()` |
| `String.format(Dictionary)` replaces `{key}` placeholders | [XML] | `doc/classes/String.xml` |
| `TextServer.format_number` is deprecated → use `TranslationServer.format_number` | [XML] | `TextServer.xml`, `TranslationServer.xml` |
| glTF name hints list and matching rules | [SRC] | `editor/import/3d/resource_importer_scene.cpp` `_teststr()` |
| `VehicleBody3D extends RigidBody3D` (generic raycast vehicle) | [SRC] | `scene/3d/physics/vehicle_body_3d.h` |
| `Viewport.Scaling3DMode`: BILINEAR, FSR, FSR2, METALFX_SPATIAL, METALFX_TEMPORAL, NEAREST | [XML] | `Viewport.xml` |
| SDL bundled for joypads | [SRC] | `thirdparty/sdl` |
| `precision=double` is a build option (single by default) | [SRC] | `SConstruct` |
| Existence of 50+ members used in the architecture (e.g. `RigidBody3D._integrate_forces`, `ResourceLoader.load_threaded_request`, `WorkerThreadPool.add_task`, `FileAccess.open_compressed`, `RandomNumberGenerator.state`, `Node.auto_translate_mode`, `NOTIFICATION_TRANSLATION_CHANGED` = 2010, `Translation.add_message`, `Theme.set_type_variation`, `SubViewport.render_target_update_mode`, `DisplayServer.tts_speak`) | [XML] | Scripted check against `doc/classes`, T9 |
