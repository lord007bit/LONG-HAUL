# Performance Strategy (Godot 4.7.2)

**Status:** Proposed (Stage 0, revision 2). **No performance target has been met. Nothing is built yet.** A target counts as verified only when measured on named hardware (brief §21).

---

## 1. Target hardware tiers (preliminary)

| Tier | Example hardware (to be confirmed with the user's actual machines, D-4) | Renderer | Target |
|---|---|---|---|
| **Minimum** | Laptop iGPU class: Intel Iris Xe / AMD Radeon 680M; 4-core CPU; 8 GB RAM; Vulkan 1.x or D3D12 driver | Forward+ at **Low** preset, `scaling_3d_mode` FSR2 at about 67% | 1080p output, **30 fps** sustained (P1 ≥ 24 fps) |
| **Recommended** | Desktop GTX 1660 / RTX 3050 / RX 6600 class; 6-core CPU; 16 GB RAM | Forward+ **High** | 1080p native, **60 fps** (P1 ≥ 45 fps) |
| **High** | RTX 3060 Ti / RX 6700 XT or better; 8-core; 16–32 GB RAM | Forward+ **Ultra** (SDFGI, volumetric fog, SSR) | 1440p, 60 fps |

**OS:** Windows 10/11, Linux (Vulkan) and macOS (Metal) are export targets (D-2). The Compatibility renderer (OpenGL 3.3) is **not** a supported tier for v1.0, because it lacks too many Forward+ features for the visual target. It may be evaluated as an emergency low-end fallback.

## 2. Frame budget (Recommended tier, 16.6 ms)

| Area | Budget | Notes |
|---|---|---|
| Render (CPU-side: culling, draw submission) | 4.5 ms | ≤ 2,000 draw calls after `MultiMeshInstance3D` batching; visibility ranges; occlusion culling |
| Physics (Jolt step at 120 Hz → 2 steps/frame avg) | 2.5 ms | Player truck + trailer + ≤ 24 dynamic bodies; static colliders only near active vehicles |
| Truck model script (`_integrate_forces` + `Sim/VehicleModel`) | 1.0 ms | Per the vehicle validation budget; the hot path is in typed GDScript |
| Traffic (kinematic agents) | 1.5 ms | ≤ 200 agents; update-rate LOD (near 30 Hz, mid 10 Hz, far 2 Hz); `MultiMesh` rendering for far agents |
| Gameplay sim (10 Hz, amortised) | 0.8 ms | Contracts, RPG, events, through `SimHost` |
| World streaming (main-thread part) | 0.8 ms | `ResourceLoader.load_threaded_request` + time-sliced scene instancing |
| UI | 1.0 ms | View-model diffing; HUD updates at 20 Hz; virtualised tables |
| Audio | 0.3 ms | Bus mixing on the audio thread |
| Slack | 4.2 ms | Spikes, OS |
| **GPU** | ≤ 14 ms | Shadows ≤ 3 ms, post (glow, SSAO, TAA/FSR2) ≤ 2.5 ms, terrain + roads ≤ 3 ms, props/buildings/vegetation ≤ 4 ms |

**Fleet macro-simulation** runs in `WorkerThreadPool` tasks against a sim snapshot and is budgeted separately: 500 trucks advancing one game-hour ≤ 50 ms of worker time. Results are merged on the main thread through commands.

## 3. Memory and install size

| Resource | Recommended | Minimum |
|---|---|---|
| System RAM used by the game | ≤ 4 GB | ≤ 3 GB |
| VRAM (textures + buffers) | ≤ 2.5 GB | ≤ 1.5 GB |
| Static memory monitor (`Performance` singleton) | Tracked in the perf HUD | — |

**Install size estimate:**

- Kits: ≈ 300–500 MB (VRAM-compressed textures + meshes).
- Corridor tiles: ≈ 250–450 MB.
- Countryside tiles: ≈ 120 MB.
- Audio: ≈ 200–400 MB.

Total ≈ **0.9–1.5 GB** in `.pck` files. This is an estimate, re-measured each stage.

## 4. Techniques (Godot-native)

- **World streaming:** 1 km tiles as packed scenes, loaded with `ResourceLoader.load_threaded_request` and prioritised by distance, heading and planned route. Instancing is time-sliced and tiles are evicted under memory pressure. A **floating origin** re-bases every 2 km (single-precision engine build).
- **LOD:**
  - Automatic importer mesh LODs (`meshes/generate_lods`), tuned with `Viewport.mesh_lod_threshold` per quality tier.
  - Per-tile **HLOD** proxies switched with `GeometryInstance3D.visibility_range_begin/end` and fade modes.
  - Impostor billboards for trees and far buildings.
  - Terrain as chunked meshes with LODs (a clipmap shader is evaluated in Stage 2).
- **Culling:** frustum culling (built-in), `OccluderInstance3D` for city blocks (`-occonly` assets), per-class visibility ranges.
- **Instancing:** `MultiMeshInstance3D` for vegetation, props and distant traffic.
- **Materials:** a small set of `ShaderMaterial` uber-shaders + `StandardMaterial3D`, texture atlases and trim sheets, VRAM-compressed textures (`compress/mode`), and a shared material library to reduce pipeline variants. Shader pre-compilation (ubershader / pipeline cache behaviour) is verified in Stage 1.
- **Lighting:** one dynamic sun with tuned `DirectionalLight3D` shadow cascades per tier; bounded night-light counts (clustered Forward+ lights: headlights, streetlights, dhaba bulbs); SDFGI only at High+.
- **Physics:** colliders only near active vehicles (others disabled); simplified collision (`-colonly` proxies); sleeping enabled (`physics/jolt_physics_3d/simulation/allow_sleep`); kinematic traffic until contact.
- **Traffic AI budgets:** agent caps per tier; update-rate LOD; spatial hashing for neighbour queries; macro density beyond 1.5 km.
- **Traffic-mix tuning method** (targets in `design/indian-authenticity-reference.md` §4):
  - Each road context (expressway, NH 4-lane, state highway, city arterial, town bazaar, village road) has a target share by vehicle class (two-wheeler, car, auto, bus, LCV, truck, tractor, bicycle/cart).
  - The spawner draws from these shares *weighted by per-class cost* (physics/AI/render cost units). The density slider scales total agents, not the mix.
  - A headless counting probe (a GUT integration test, which needs no rendering) logs observed shares at fixed cross-sections over 10 game-minutes. The suite fails if any class deviates by more than ±5 percentage points from target at the "High" density setting.
  - On lower tiers, two-wheelers and bicycles are rendered as cheap `MultiMesh` agents (sub-lane model, no physics), so the *visible* mix stays authentic within budget. Heavy vehicles keep priority for physical promotion.
- **GDScript hot paths:**
  - Static typing everywhere (typed opcodes).
  - `Packed*Array` storage for agent state; no per-frame allocations or lambdas in hot loops.
  - Built-in C++ helpers (`AStar3D`, physics queries) preferred.
  - Escalation to C# or GDExtension only by ADR (`architecture.md` §9).
- **Save system:** serialisation on a `WorkerThreadPool` task from an immutable snapshot; `FileAccess.open_compressed`.

## 5. Measurement plan

| Measurement | Where | Tool |
|---|---|---|
| CPU sim benchmarks (vehicle model step, traffic tick, fleet sim, route search, ledger posting throughput, contract generation) | **Sandbox, headless Godot 4.7.2** (if T8 succeeds), every stage | `tools/bench.sh` → GUT benchmark tests using `Time.get_ticks_usec`; results in `docs/qa/benchmarks/<date>-<sha>.json`. Valid only as *relative* CPU numbers on 2 vCPU |
| Rendered smoke and screenshot tests | CI (Mesa llvmpipe, if Actions is enabled) or the user's machine | Correctness only. **Software-rasteriser fps is not a performance metric** |
| **Real GPU frame time, draw calls, VRAM, streaming hitches** | User's hardware: the editor's Play or an exported build | Built-in **benchmark route** (scripted drive: Pune → Solapur, dusk to night, light rain, dense traffic). A perf HUD reads the `Performance` monitors (FPS, process/physics time, draw calls, object counts, video memory) and exports a JSON report, recorded in `docs/qa/performance/` with exact hardware, OS, driver, renderer, resolution and settings. The editor's profiler / visual profiler can be used for deep dives |
| Long-session stability (memory growth, leaks) | User hardware + headless soak tests (sim-only) | 2-hour soak; `Performance` memory monitors; orphan-node checks (GUT reports orphans) |

## 6. Performance gates per stage

| Stage | Gate |
|---|---|
| 1 | Verification area at 60 fps on Recommended (user-measured); truck model ≤ 1.0 ms per tick (sandbox headless); `VehicleBody3D` vs custom benchmark recorded |
| 2 | Corridor drive with streaming: no hitch > 50 ms over a 20-minute drive (Recommended); memory within budget. **Tool:** `Game/World/Open/Probe/hitch_probe.tscn -- --duration=1200`. Headless sandbox result in `docs/stage-2/stage-2-report.md` §5; the user-hardware run is pending |
| 3 | Tractor-trailer + 100 traffic agents within physics and traffic budgets |
| 5 | Fleet sim of 500 trucks within the worker budget; business screens update in < 16 ms |
| L | Hindi mode: no additional frame cost beyond 0.2 ms in UI-heavy screens (font shaping cache warm) |
| 7 | Full benchmark route meets tier targets on the user's Minimum and Recommended machines (or the deviation is documented with a mitigation) |
