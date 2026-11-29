# Input API

`[RUN]` means a test asserts the behaviour; `[XML]` means the name and signature are verified.

| API | Fact | Tag | Evidence |
|---|---|---|---|
| `InputMap.add_action` / `InputMap.action_add_event` / `InputMap.action_erase_events` | Driving and UI actions are registered in code (`InputSetup.register_defaults`), not hand-edited in project.godot; default `accelerate` = W | [RUN] | `game/Tests/Unit/Services/test_locale_settings.gd` (test_rebind_and_reset) |
| `InputEventKey.physical_keycode` | Bindings use physical keys (layout-independent) | [RUN] | `game/Tests/Unit/Services/test_locale_settings.gd` |
| `InputMap.action_get_events` / `InputMap.action_erase_event` | Rebinding replaces only the keyboard event | [RUN] | `game/Tests/Unit/Services/test_locale_settings.gd` (test_rebind_and_reset) |
| `ConfigFile.set_value` / `ConfigFile.get_value` / `ConfigFile.save` | A rebind is written to the settings file and restored after a simulated restart | [RUN] | `game/Tests/Unit/Services/test_locale_settings.gd` (test_rebinding_is_persisted_and_restored) |
| `Input.parse_input_event` + `Input.flush_buffered_events` | Simulated events drive actions like a device: `Input.is_action_pressed` and `Input.get_action_strength` follow press and release | [RUN] | `game/Tests/Integration/test_engine_probes.gd` (test_parse_input_event_drives_actions) |
| `InputEventJoypadMotion.axis` / `InputEventJoypadMotion.axis_value` / `InputEventJoypadButton.button_index` | Gamepad defaults per action (no device in the sandbox) | [XML] | `InputEventJoypadMotion`, `InputEventJoypadButton` |
| `Input.get_axis` / `Input.get_joy_axis` / `Input.start_joy_vibration` | Analogue steering, raw axes, rumble; steering-wheel calibration is Stage 3 | [XML] | `Input` |
| SDL joypad backend | Godot 4.7.2 bundles SDL for joypads | [SRC] | `drivers/sdl/joypad_sdl.cpp` |
| `Node._unhandled_input` / `InputEvent.is_action_pressed` | Verification-area hotkeys (camera, reset, performance HUD) | [XML] | `Node`, `InputEvent` |
