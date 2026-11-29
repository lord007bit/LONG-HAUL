# SubViewport API

Planned uses: minimap, RHD mirror views, the garage 3D truck preview. Stage 1 verifies
the API at runtime headless; **pixel output is not verifiable** with the dummy renderer.

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `SubViewport.size` | Sets the render-target size; `ViewportTexture.get_size` reports it (256×128 probe) | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `Viewport.own_world_3d` | true gives the SubViewport its own `World3D` (differs from the root's) | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `SubViewport.render_target_update_mode` | Modes `SubViewport.UPDATE_DISABLED`, `SubViewport.UPDATE_ONCE`, `SubViewport.UPDATE_WHEN_VISIBLE`, `SubViewport.UPDATE_WHEN_PARENT_VISIBLE`, `SubViewport.UPDATE_ALWAYS`; use ONCE/WHEN_VISIBLE for mirrors and previews to save cost | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `Viewport.get_texture` | Returns a `ViewportTexture` for UI display | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `Viewport.get_camera_3d` | The `Camera3D` child becomes the SubViewport's active camera | [RUN] | `game/Tests/Integration/test_engine_probes.gd` |
| `SubViewportContainer.stretch` | Stretches the SubViewport to the container's size | [XML] | `SubViewportContainer` |
| `SubViewportContainer.stretch_shrink` | Integer downscale for cheap previews | [XML] | `SubViewportContainer` |
| `SubViewport.render_target_clear_mode` | Clear behaviour of the render target (`SubViewport.CLEAR_MODE_ALWAYS`, `SubViewport.CLEAR_MODE_NEVER`, `SubViewport.CLEAR_MODE_ONCE`) | [XML] | `SubViewport` |
