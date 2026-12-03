class_name InputSetup
extends RefCounted
## Default input actions and rebinding persistence (INPUT_API.md). Actions are
## registered at runtime so defaults live in reviewable code, and bindings are
## stored in settings.cfg as keycodes / joypad indices.

const ACTIONS: Dictionary = {
	&"accelerate": {"key": KEY_W, "joy_axis": JOY_AXIS_TRIGGER_RIGHT},
	&"brake": {"key": KEY_S, "joy_axis": JOY_AXIS_TRIGGER_LEFT},
	&"steer_left": {"key": KEY_A, "joy_axis": JOY_AXIS_LEFT_X, "axis_sign": -1.0},
	&"steer_right": {"key": KEY_D, "joy_axis": JOY_AXIS_LEFT_X, "axis_sign": 1.0},
	&"shift_up": {"key": KEY_E, "joy_button": JOY_BUTTON_RIGHT_SHOULDER},
	&"shift_down": {"key": KEY_Q, "joy_button": JOY_BUTTON_LEFT_SHOULDER},
	&"handbrake": {"key": KEY_SPACE, "joy_button": JOY_BUTTON_A},
	&"horn": {"key": KEY_H, "joy_button": JOY_BUTTON_LEFT_STICK},
	&"camera_next": {"key": KEY_C, "joy_button": JOY_BUTTON_Y},
	&"reset_vehicle": {"key": KEY_R, "joy_button": JOY_BUTTON_BACK},
	&"toggle_perf_hud": {"key": KEY_F3},
	&"pause_menu": {"key": KEY_ESCAPE, "joy_button": JOY_BUTTON_START},
	&"open_map": {"key": KEY_M, "joy_button": JOY_BUTTON_X},
	&"clutch": {"key": KEY_SHIFT},
	&"parking_brake": {"key": KEY_P, "joy_button": JOY_BUTTON_DPAD_DOWN},
	&"retarder_up": {"key": KEY_PERIOD, "joy_button": JOY_BUTTON_DPAD_RIGHT},
	&"retarder_down": {"key": KEY_COMMA, "joy_button": JOY_BUTTON_DPAD_LEFT},
	&"diff_lock": {"key": KEY_L},
	&"lift_axle": {"key": KEY_U},
	&"trailer_couple": {"key": KEY_T, "joy_button": JOY_BUTTON_DPAD_UP},
	&"engine_toggle": {"key": KEY_I},
	&"open_garage": {"key": KEY_G},
	&"open_jobs": {"key": KEY_J},
	&"open_skills": {"key": KEY_K},
	&"open_profile": {"key": KEY_O},
	&"open_journal": {"key": KEY_N},
	&"rest_stop": {"key": KEY_Z},
	&"roadside_fix": {"key": KEY_F},
	&"radio_next": {"key": KEY_V},
	&"photo_mode": {"key": KEY_F2},
	&"photo_capture": {"key": KEY_ENTER},
	# Stage 8 E1 free look (item-e-audit G3): numpad and the right stick
	# (the mouse is handled by ChaseCamera); no preset uses the numpad.
	&"look_left": {"key": KEY_KP_4, "joy_axis": JOY_AXIS_RIGHT_X, "axis_sign": -1.0},
	&"look_right": {"key": KEY_KP_6, "joy_axis": JOY_AXIS_RIGHT_X, "axis_sign": 1.0},
	&"look_up": {"key": KEY_KP_8, "joy_axis": JOY_AXIS_RIGHT_Y, "axis_sign": -1.0},
	&"look_down": {"key": KEY_KP_2, "joy_axis": JOY_AXIS_RIGHT_Y, "axis_sign": 1.0},
	# Closes the newest toast without the mouse (item-e-audit G5).
	&"dismiss_toast": {"key": KEY_DELETE},
	# Stage 8 E5 (item-e-audit G2, G6): F1 controls help and cab electricals / cruise.
	&"toggle_help": {"key": KEY_F1},
	&"indicator_left": {"key": KEY_BRACKETLEFT},
	&"indicator_right": {"key": KEY_BRACKETRIGHT},
	&"hazard_lights": {"key": KEY_0},
	&"headlight_mode": {"key": KEY_B},
	&"wipers": {"key": KEY_X},
	&"cruise_toggle": {"key": KEY_EQUAL},
}

## One-handed keyboard presets (GDD §7, Stage 7 S7-E): keyboard keys that
## differ from ACTIONS. "left_hand" keeps every key within reach of the left
## hand (WASD side, number row, F1-F8); "right_hand" puts driving on the arrow
## keys and the rest around them. Gamepad bindings never change.
const PRESETS: Dictionary = {
	&"default": {},
	&"left_hand": {
		&"horn": KEY_B, &"open_map": KEY_TAB, &"parking_brake": KEY_X,
		&"retarder_down": KEY_1, &"retarder_up": KEY_2, &"diff_lock": KEY_3, &"lift_axle": KEY_4,
		&"engine_toggle": KEY_5, &"open_jobs": KEY_F5, &"open_skills": KEY_F6, &"open_profile": KEY_F7,
		&"open_journal": KEY_F8, &"photo_capture": KEY_CAPSLOCK, &"dismiss_toast": KEY_6,
		&"indicator_left": KEY_7, &"indicator_right": KEY_8, &"hazard_lights": KEY_9,
		&"headlight_mode": KEY_F4, &"wipers": KEY_QUOTELEFT, &"cruise_toggle": KEY_F9,
	},
	&"right_hand": {
		&"accelerate": KEY_UP, &"brake": KEY_DOWN, &"steer_left": KEY_LEFT, &"steer_right": KEY_RIGHT,
		&"shift_up": KEY_BRACKETRIGHT, &"shift_down": KEY_BRACKETLEFT, &"handbrake": KEY_END,
		&"horn": KEY_ENTER, &"camera_next": KEY_HOME, &"reset_vehicle": KEY_INSERT,
		&"pause_menu": KEY_BACKSPACE, &"trailer_couple": KEY_Y, &"open_garage": KEY_PAGEUP,
		&"rest_stop": KEY_SLASH, &"roadside_fix": KEY_APOSTROPHE, &"radio_next": KEY_MINUS,
		&"photo_mode": KEY_F12, &"toggle_perf_hud": KEY_F11, &"photo_capture": KEY_PAGEDOWN,
		&"toggle_help": KEY_F10, &"indicator_left": KEY_SEMICOLON, &"indicator_right": KEY_BACKSLASH,
	},
}


static func register_defaults() -> void:
	for action: StringName in ACTIONS.keys():
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, 0.2)
		var spec: Dictionary = ACTIONS[action]
		var k: InputEventKey = InputEventKey.new()
		k.physical_keycode = spec["key"]
		InputMap.action_add_event(action, k)
		if spec.has("joy_axis"):
			var a: InputEventJoypadMotion = InputEventJoypadMotion.new()
			a.axis = spec["joy_axis"]
			a.axis_value = float(spec.get("axis_sign", 1.0))
			InputMap.action_add_event(action, a)
		if spec.has("joy_button"):
			var b: InputEventJoypadButton = InputEventJoypadButton.new()
			b.button_index = spec["joy_button"]
			InputMap.action_add_event(action, b)


static func reset_to_defaults() -> void:
	register_defaults()


## Defaults, then the preset's keyboard keys.
static func apply_preset(preset: StringName) -> void:
	register_defaults()
	var keys: Dictionary = PRESETS.get(preset, {})
	for action: StringName in keys.keys():
		var k: InputEventKey = InputEventKey.new()
		k.physical_keycode = keys[action]
		rebind(action, k)


## Replaces the keyboard binding of an action (gamepad bindings unchanged).
static func rebind(action: StringName, event: InputEvent) -> bool:
	if not InputMap.has_action(action) or not (event is InputEventKey):
		return false
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	var k: InputEventKey = InputEventKey.new()
	var src: InputEventKey = event
	k.physical_keycode = src.physical_keycode if src.physical_keycode != KEY_NONE else src.keycode
	InputMap.action_add_event(action, k)
	return true


static func key_for(action: StringName) -> Key:
	for e: InputEvent in InputMap.action_get_events(action):
		if e is InputEventKey:
			return (e as InputEventKey).physical_keycode
	return KEY_NONE


static func save_bindings(cfg: ConfigFile) -> void:
	for action: StringName in ACTIONS.keys():
		cfg.set_value("input", String(action), int(key_for(action)))


static func load_bindings(cfg: ConfigFile) -> void:
	register_defaults()
	if not cfg.has_section("input"):
		return
	for action: StringName in ACTIONS.keys():
		var code: int = int(cfg.get_value("input", String(action), 0))
		if code != 0:
			var k: InputEventKey = InputEventKey.new()
			k.physical_keycode = code as Key
			rebind(action, k)
