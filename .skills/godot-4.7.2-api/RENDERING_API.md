# Rendering API

Rendering *behaviour* cannot be verified in the sandbox: headless runs use the dummy
renderer. Entries below are names and defaults ([XML]) or construction-only checks
([RUN]); visual and performance checks happen on the user's hardware
(`docs/technical/performance-strategy.md`).

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `rendering/renderer/rendering_method` | Project uses `forward_plus` (alternatives `mobile`, `gl_compatibility`) | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `rendering/anti_aliasing/quality/msaa_3d` | Project sets 2 (2× MSAA) | [XML] | `ProjectSettings` member |
| `WorldEnvironment` / `Environment` | Built at runtime by the verification area; constructs headless without errors | [RUN] | `game/Tests/Integration/test_verification_area.gd` |
| `DirectionalLight3D` | Sun light of the verification area; `DirectionalLight3D.directional_shadow_mode` and `DirectionalLight3D.directional_shadow_max_distance` control cascades and range | [XML] | `DirectionalLight3D` |
| `Viewport.scaling_3d_mode` | Enum `Viewport.Scaling3DMode`: BILINEAR, FSR, FSR2, METALFX_SPATIAL, METALFX_TEMPORAL, NEAREST | [XML] | `Viewport` |
| `Viewport.scaling_3d_scale` | Render scale used with the scaling mode | [XML] | `Viewport` |
| `rendering/scaling_3d/mode` / `rendering/scaling_3d/scale` | Project-level defaults for the two above | [XML] | `ProjectSettings` members |
| `Viewport.mesh_lod_threshold` | Screen-space error threshold for automatic mesh LODs | [XML] | `Viewport` |
| `GeometryInstance3D.visibility_range_begin` / `GeometryInstance3D.visibility_range_end` | Distance-based switching for hand-made HLOD proxies (`<asset>_hlod`) | [XML] | `GeometryInstance3D` |
| `GeometryInstance3D.visibility_range_fade_mode` | Fade between LOD levels | [XML] | `GeometryInstance3D` |
| `OccluderInstance3D` | Occlusion culling (with `rendering/occlusion_culling/use_occlusion_culling`) | [XML] | `OccluderInstance3D`, `ProjectSettings` |
| `ArrayOccluder3D.set_arrays` | Per-tile building occluders built at runtime from box geometry (`OccluderInstance3D.occluder`); project enables `rendering/occlusion_culling/use_occlusion_culling` | [RUN] | `game/Tests/Unit/World/test_world_streaming.gd` |
| `HeightMapShape3D.map_data` / `HeightMapShape3D.map_width` / `HeightMapShape3D.map_depth` | Terrain collision per 1 km tile (81 × 81 samples, scaled by the collision shape's basis); ray hits match the visual ground within 0.6 m | [RUN] | `game/Tests/Unit/World/test_world_streaming.gd` |
| `MultiMeshInstance3D` / `MultiMesh` | Instanced props and vegetation | [XML] | `MultiMeshInstance3D` |
| `StandardMaterial3D.albedo_color` / `StandardMaterial3D.roughness` | Greybox materials; wet patches use lower roughness | [RUN] | `game/Game/World/test_track_builder.gd` |
