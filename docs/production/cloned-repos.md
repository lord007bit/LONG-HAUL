# Cloned and vendored repositories

**Status:** Stage 1 (2026-11-29). Rules: `asset-repository-plan.md` §1 rule 4. Every pin
below was re-verified against the GitHub API on 2026-11-29, and every vendored copy is
checked byte-for-byte against its pin by `tools/fetch_resources.sh`.

## 1. Vendored into the repository (shipped or used by tooling)

| Location | Upstream @ pin | Licence | Contents | Provenance check |
|---|---|---|---|---|
| `game/addons/gut/` | `bitwes/Gut` @ `aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605` (v9.7.1) | MIT (`LICENSE.md` kept); bundled fonts OFL-1.1 (`fonts/OFL.txt`) | Test framework (D-15). Editor/test only, excluded from release exports (Stage 7 export preset) | `diff -r` vs upstream `addons/gut`: identical (only Godot-generated `*.uid` files added) |
| `.skills/awesome-gamedev-agent-skills/` | `gamedev-skills/awesome-gamedev-agent-skills` @ `c6ca6c41c839b68319ffc08430b99ab768debc32` | Apache-2.0 (`LICENSE` and `NOTICE` kept) | Subset: 13 Godot skills + 3 discipline skills (16 `SKILL.md`), README | Every file `cmp`-identical to upstream |
| `game/Assets/Fonts/NotoSans-Variable.ttf` | `google/fonts` `ofl/notosans/NotoSans[wdth,wght].ttf` (blob `7557504`, v2.015), observed at `google/fonts` @ `5026800` | OFL-1.1 (`OFL-NotoSans.txt`) | UI font | Git blob hash equals upstream |
| `game/Assets/Fonts/NotoSansDevanagari-Variable.ttf` | `google/fonts` `ofl/notosansdevanagari/NotoSansDevanagari[wdth,wght].ttf` (blob `163f04b`, v2.007) | OFL-1.1 (`OFL-NotoSansDevanagari.txt`) | Devanagari fallback (shaping verified) | Git blob hash equals upstream |
| `game/Assets/Fonts/NotoSansMath-Arrows.ttf` | npm `@fontsource/noto-sans-math@5.3.0` `files/noto-sans-math-latin-400-normal.woff2` (sha256 `c39a9444…4a01f`; Noto Sans Math v3.000), **subset** to U+2190–21FF with fontTools `pyftsubset --unicodes=U+2190-21FF --flavor= --no-hinting --layout-features='*'` (Stage L, 2026-11-30) | OFL-1.1 (`OFL-NotoSansMath.txt`; Noto has no Reserved Font Name, so the subset keeps the name) | Arrows fallback (`→` in `{from} → {to}` and before/after values: in neither Noto Sans nor Noto Sans Devanagari) | Re-run the subset command on the pinned file: Git blob `43aabd6` |

## 2. Reference clones (`.github-resources/`, git-ignored, fetched by script)

| Directory | Upstream @ pin | Licence | Stage 1 use |
|---|---|---|---|
| `godot/` | `godotengine/godot` @ `ed1daf0bf001b61586d9930840f2f1394092c079` (4.7.2-stable), sparse: `doc/classes`, `modules/{jolt_physics,gltf}`, `editor/import`, `core/{string,config}`, `scene/3d/physics`, `servers/physics_3d`, `drivers/sdl`, `main` | MIT | Engine-source evidence for `.skills/godot-4.7.2-api/`; `verify_api_notes.py --src`. (The full source used for the engine build and for `api_extract.py index` lives in ephemeral `/tmp/gdbuild`.) |
| `Gut/` | `bitwes/Gut` @ `aeb5d4f` | MIT | Provenance check of the vendored addon |
| `awesome-gamedev-agent-skills/` | @ `c6ca6c4` | Apache-2.0 | Provenance check of the vendored skills |

## 3. Considered and deliberately not cloned (no clone padding)

| Repo | Reason |
|---|---|
| `godotengine/godot-docs` (branch 4.7, CC BY 3.0) | Not needed: every note is verified against the engine source, class XML or a runtime probe, which rank above the manual. Clone if a manual-only topic comes up (would be attributed) |
| `godot-gdunit-labs/gdUnit4` v6.2.3 | D-15 chose GUT; gdUnit4 only matters if C# tests are adopted (D-14) |
| `Scony/godot-gdscript-toolkit` (gdtoolkit) | Not yet verified against 4.7 syntax; the compile_all gate with warnings-as-errors covers the main need. Re-evaluate for formatting in Stage 2 |
| `anthropics/skills` | Only generic document skills; none needed for Stage 1 |
| `VoltAgent/awesome-agent-skills`, `sickn33/agentic-awesome-skills`, `rondorkerin/gamestack` | Discovery indexes; no concrete skill needed |
| `godotengine/godot-cpp` | Only if D-14 picks GDExtension (benchmarks show no need yet) |
| `eclipse-sumo/sumo` | Reference for Stage 2 traffic; nothing to read in Stage 1 |

## 4. Skills evaluation (`.skills/awesome-gamedev-agent-skills/`)

**Licence.** Apache-2.0 permits redistribution with modifications, provided `LICENSE` and
`NOTICE` are kept and changes are marked. We keep both and made no changes (verified).
The skills are agent guidance, not shipped in the game, so they create no obligation in
the game build. The `NOTICE` states they were written from primary documentation without
copying other collections. Verdict: **compatible**.

**Mechanical cross-check.** `python3 tools/godot/verify_api_notes.py --audit .skills/awesome-gamedev-agent-skills/skills`
checked 1,990 backticked tokens against the 4.7.2 name index: 59 flags, **none a wrong Godot
4.7 API**. The flags are Unity/Unreal names in the multi-engine discipline skills, .NET names in
`godot-csharp`, and shorthand under the skills' own conventions (`RigidBody` meaning
`RigidBody2D`/`RigidBody3D`; `HingeJoint` "(3D)" meaning `HingeJoint3D`; `BlendSpace2D`
meaning `AnimationNodeBlendSpace2D`). **Caveat:** copying such shorthand literally breaks code; the
project's own `.skills/godot-4.7.2-api/` notes take precedence.

| Skill | Verdict | Evaluation |
|---|---|---|
| `godot-gdscript` | Adopted (reference) | Static typing, await, warnings guidance matches our strict settings; compile-every-script advice is what `tools/godot/compile_all.gd` does |
| `godot-gdscript-headless-testing` | Adopted (reference) | Headless runner patterns and exit-code discipline match `tools/test.sh`; we use GUT rather than its bare SceneTree runner |
| `godot-ui-control` | Adopted (reference) | Containers, theme and focus guidance agrees with the UI kit design; no conflict with the single-framework rule |
| `godot-physics` | Adopted with caveat | Layers, masks and query guidance correct; uses suffix shorthand (see caveat). Vehicle-specific facts come from our PHYSICS_API notes (Jolt damping, `VehicleBody3D` semantics) |
| `godot-resources` | Adopted (reference) | Custom Resource patterns fit the data-driven Sim specs |
| `godot-nodes-scenes`, `godot-signals-groups` | Adopted (reference) | Generic structure guidance; consistent with the architecture doc |
| `godot-3d-essentials` | Reference for Stage 2 | Environment, lights and camera setup; rendering cannot be verified headless |
| `godot-shaders`, `godot-animation`, `godot-audio` | Reference for Stages 2–3 | Not used in Stage 1 |
| `godot-export` | Reference for Stage 7 | Export presets; templates must match 4.7.2 exactly |
| `godot-csharp` | Not adopted | C# is not used (D-14 open; GDScript meets the tick budget per the spike) |
| `physics-tuning` (discipline) | Reference | Multi-engine; its timestep/CCD notes agreed with our fixed 120 Hz choice |
| `save-systems` (discipline) | Reference | Temp-file/backup advice matches our A/B slot save design |
| `game-ui-ux` (discipline) | Reference | Multi-engine layout rules; Godot-specific parts consistent with ui-ux-plan |
