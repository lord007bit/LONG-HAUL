# Testing API (headless Godot + GUT)

Framework: **GUT 9.7.1** (MIT), vendored at `game/addons/gut/` (decision D-15).
Runner: `tools/test.sh` (lints → asset checks → import → theme → compile_all → GUT → smoke).

## Godot command line

| Flag | Fact | Tag | Evidence |
|---|---|---|---|
| `--headless` | Display driver headless + dummy audio; rendering uses the dummy renderer (no pixels) | [SRC] | `main/main.cpp` (line 626) |
| `--import` | Starts the editor, imports resources, quits. Required after adding a `class_name` or asset, before compile or tests | [RUN] | `tools/test.sh` |
| `--path <dir>` / `-s <script>` | Run a `SceneTree` script in the project (`tools/godot/compile_all.gd`, `tools/godot/gen_theme.gd`) | [RUN] | `tools/test.sh` |
| `--quit-after <n>` | Smoke test: the main scene runs 300 iterations with no script errors | [RUN] | `tools/test.sh` |
| `--fixed-fps <n>` | Deterministic frame stepping for the vehicle bench | [RUN] | `tools/bench.sh` |

## GUT command line (`res://addons/gut/gut_cmdln.gd`)

| Option | Fact | Tag | Evidence |
|---|---|---|---|
| `-gdir` / `-ginclude_subdirs` | Test discovery (`res://Tests`) | [SRC] | `game/addons/gut/cli/gut_cli.gd` (line 114) |
| `-gtest` / `-gunit_test_name` / `-gselect` | Run one script / matching tests | [SRC] | `game/addons/gut/cli/gut_cli.gd` (line 116) |
| `-gexit` | Quit when done; **exit code 1 on any failure** (CI gate) | [RUN] | `tools/test.sh` |
| `-glog` | Log level | [SRC] | `game/addons/gut/cli/gut_cli.gd` (line 136) |
| `-gjunit_xml_file` | JUnit XML report (`.test-out/junit.xml`) | [RUN] | `tools/test.sh` |

## GUT test API (used in this repo)

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `GutTest` | Base class of every test script (`extends GutTest`) | [RUN] | `game/Tests/Unit/Sim/test_ledger.gd` |
| `GutTest.assert_eq` / `GutTest.assert_almost_eq` / `GutTest.assert_true` / `GutTest.assert_gt` | Core assertions | [RUN] | `game/Tests/Unit/Sim/test_ledger.gd` |
| `GutTest.add_child_autofree` | Adds the node to the tree and frees it after the test | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `GutTest.wait_physics_frames` / `GutTest.wait_process_frames` | Use with `await`; physics tests advance real Jolt steps headless | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| Unexpected `push_error` | Fails the test; `GutTest.assert_push_error` declares an expected engine or script error | [RUN] | `game/Tests/Unit/Sim/test_clock_rng.gd` |
| `GutTest.pending` | Marks a test pending, reported separately (wet braking, D-16) | [RUN] | `game/Tests/Unit/Vehicle/test_vehicle_models.gd` |
| `GutTest.watch_signals` / `GutTest.assert_signal_emit_count` | Signal assertions | [RUN] | `game/Tests/UI/test_components.gd` |

## Headless limitations (sandbox)

| Limitation | Consequence | Tag | Evidence |
|---|---|---|---|
| Dummy renderer | No pixel or GPU-timing tests; rendering checks are manual on hardware (Stage 2 / 7) | [RUN] | `game/Tests/Integration/test_engine_probes.gd` (SubViewport probe checks API only) |
| No devices | Joypad and steering-wheel tests use `Input.parse_input_event` only | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| Physics is real | Jolt runs fully headless, so vehicle and joint tests are real simulations | [RUN] | `game/Tests/Unit/Vehicle/test_vehicle_models.gd` |
