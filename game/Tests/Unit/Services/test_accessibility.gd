extends GutTest
## Stage 7 S7-E (GDD §7): accessibility options. High-contrast theme, reduce
## motion (chase / cab cameras), menu narration (TTS), tap-to-toggle
## handbrake and clutch, one-handed keyboard presets; all persisted in
## settings.cfg and reachable from the Settings > Accessibility tab.

var _settings_path: String


func before_each() -> void:
	_settings_path = SettingsService.path
	SettingsService.path = "user://test_access_%d.cfg" % Time.get_ticks_usec()


func after_each() -> void:
	for key: String in SettingsService.ACCESS_TOGGLES:
		SettingsService.set_access(key, false)
	SettingsService.reset_bindings()
	DirAccess.remove_absolute(SettingsService.path)
	SettingsService.path = _settings_path
	for a: StringName in [&"handbrake", &"clutch"]:
		Input.action_release(a)


func test_options_default_off_and_persist() -> void:
	for key: String in SettingsService.ACCESS_TOGGLES:
		assert_false(bool(SettingsService.defaults()["access"][key]), "%s is off by default" % key)
	assert_true(SettingsService.set_access("reduce_motion", true))
	assert_false(SettingsService.set_access("no_such_option", true), "unknown option refused")
	var on_disk: ConfigFile = ConfigFile.new()
	assert_eq(on_disk.load(SettingsService.path), OK)
	assert_true(bool(on_disk.get_value("access", "reduce_motion")), "written to disk")
	ChaseCamera.reduce_motion = false   # simulate a fresh start
	SettingsService.load_settings()
	SettingsService.apply_all()
	assert_true(ChaseCamera.reduce_motion, "restored on start")


func test_each_option_reaches_its_system() -> void:
	SettingsService.set_access("reduce_motion", true)
	SettingsService.set_access("menu_narration", true)
	SettingsService.set_access("toggle_handbrake", true)
	SettingsService.set_access("toggle_clutch", true)
	assert_true(ChaseCamera.reduce_motion)
	assert_true(MenuNarrator.enabled)
	assert_true(TruckControls.toggle_handbrake)
	assert_true(TruckControls.toggle_clutch)


func test_high_contrast_swaps_the_project_theme_and_back() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	var dark: Dictionary = UiTokens.palette(UiTokens.Variant.DARK)
	var hc: Dictionary = UiTokens.palette(UiTokens.Variant.HIGH_CONTRAST)
	var name: StringName = &""
	for k: StringName in dark.keys():
		if hc.has(k) and hc[k] != dark[k] and theme.has_color(k, &"LongHaul"):
			name = k
			break
	assert_ne(name, &"", "a palette colour that differs between the variants")
	if name == &"":
		return
	assert_eq(theme.get_color(name, &"LongHaul"), dark[name], "dark by default")
	SettingsService.set_access("high_contrast", true)
	assert_eq(theme.get_color(name, &"LongHaul"), hc[name], "high contrast on the shared theme")
	SettingsService.set_access("high_contrast", false)
	assert_eq(theme.get_color(name, &"LongHaul"), dark[name], "and back")


func test_colour_blind_palette_swaps_status_colours() -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	var dark: Dictionary = UiTokens.palette(UiTokens.Variant.DARK)
	var cb: Dictionary = UiTokens.palette(UiTokens.Variant.DARK, true)
	assert_ne(cb[&"ok"], dark[&"ok"])
	# ok vs error must differ on the blue/yellow axis or in lightness, which
	# survive red/green colour blindness (not just in hue).
	var ok: Color = cb[&"ok"]
	var err: Color = cb[&"error"]
	assert_gt(absf((ok.b - ok.r) - (err.b - err.r)), 0.5, "ok and error apart on blue vs red")
	for v: UiTokens.Variant in [UiTokens.Variant.DARK, UiTokens.Variant.LIGHT, UiTokens.Variant.HIGH_CONTRAST]:
		assert_true(UiTokens.COLOUR_BLIND.has(v), "every variant has a colour-blind set")
	SettingsService.set_access("colour_blind", true)
	assert_eq(theme.get_color(&"ok", &"LongHaul"), cb[&"ok"], "on the shared theme")
	SettingsService.set_access("high_contrast", true)
	assert_eq(theme.get_color(&"ok", &"LongHaul"), UiTokens.palette(UiTokens.Variant.HIGH_CONTRAST, true)[&"ok"],
		"combines with high contrast")
	SettingsService.set_access("high_contrast", false)
	SettingsService.set_access("colour_blind", false)
	assert_eq(theme.get_color(&"ok", &"LongHaul"), dark[&"ok"], "and back")


func test_tap_to_toggle_handbrake_and_clutch() -> void:
	var c: TruckControls = TruckControls.new()
	TruckControls.toggle_handbrake = true
	TruckControls.toggle_clutch = true
	Input.action_press(&"handbrake")
	Input.action_press(&"clutch")
	c.read_player_input()
	assert_true(c.handbrake, "a tap puts the handbrake on")
	assert_eq(c.clutch, 1.0, "a tap puts the clutch down")
	Input.action_release(&"handbrake")
	Input.action_release(&"clutch")
	await wait_process_frames(1)
	c.read_player_input()
	assert_true(c.handbrake, "it stays on after the key is released")
	assert_eq(c.clutch, 1.0, "the clutch stays down")
	Input.action_press(&"handbrake")
	Input.action_press(&"clutch")
	c.read_player_input()
	assert_false(c.handbrake, "the next tap releases it")
	assert_eq(c.clutch, 0.0)
	Input.action_release(&"handbrake")
	Input.action_release(&"clutch")
	TruckControls.toggle_handbrake = false
	TruckControls.toggle_clutch = false
	await wait_process_frames(1)
	Input.action_press(&"handbrake")
	c.read_player_input()
	assert_true(c.handbrake, "hold mode: on while held")
	Input.action_release(&"handbrake")
	c.read_player_input()
	assert_false(c.handbrake, "hold mode: off when released")


func test_one_handed_presets_have_no_clashes() -> void:
	for preset: StringName in InputSetup.PRESETS.keys():
		InputSetup.apply_preset(preset)
		var seen: Dictionary = {}
		for action: StringName in InputSetup.ACTIONS.keys():
			var k: Key = InputSetup.key_for(action)
			assert_ne(k, KEY_NONE, "%s: %s has a key" % [preset, action])
			assert_false(seen.has(k), "%s: %s and %s share %s" % [preset, action, seen.get(k, &""), OS.get_keycode_string(k)])
			seen[k] = action
	InputSetup.register_defaults()


func test_presets_apply_and_persist() -> void:
	assert_true(SettingsService.set_controls_preset("right_hand"))
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_UP)
	assert_eq(InputSetup.key_for(&"steer_left"), KEY_LEFT)
	assert_eq(InputSetup.key_for(&"open_map"), KEY_M, "unchanged keys stay")
	var on_disk: ConfigFile = ConfigFile.new()
	assert_eq(on_disk.load(SettingsService.path), OK)
	assert_eq(int(on_disk.get_value("input", "accelerate", 0)), int(KEY_UP), "bindings saved")
	assert_eq(String(on_disk.get_value("access", "controls_preset")), "right_hand")
	assert_true(SettingsService.set_controls_preset("left_hand"))
	assert_eq(InputSetup.key_for(&"accelerate"), KEY_W, "left hand keeps WASD")
	assert_eq(InputSetup.key_for(&"horn"), KEY_B)
	assert_false(SettingsService.set_controls_preset("feet"), "unknown preset refused")
	SettingsService.reset_bindings()
	assert_eq(String(SettingsService.get_value("access", "controls_preset")), "default")
	assert_eq(InputSetup.key_for(&"horn"), KEY_H)


func test_reduce_motion_levels_the_cab_view() -> void:
	var target: Node3D = Node3D.new()
	add_child_autofree(target)
	target.rotation = Vector3(deg_to_rad(8.0), 0.3, deg_to_rad(6.0))   # pitched and rolled body
	var cam: ChaseCamera = ChaseCamera.new()
	add_child_autofree(cam)
	cam.target = target
	cam.mode = ChaseCamera.Mode.CAB
	ChaseCamera.reduce_motion = false
	cam._physics_process(1.0 / 60.0)
	var pitch_normal: float = -cam.global_transform.basis.z.y
	ChaseCamera.reduce_motion = true
	cam._physics_process(1.0 / 60.0)
	var fwd: Vector3 = -cam.global_transform.basis.z
	assert_almost_eq(fwd.y, -1.2 / Vector3(fwd.x * 30.0, -1.2, fwd.z * 30.0).length(), 0.02, "fixed, level look-down")
	assert_ne(snappedf(pitch_normal, 0.001), snappedf(fwd.y, 0.001), "the body's pitch no longer tilts the view")
	assert_almost_eq(cam.global_transform.basis.x.y, 0.0, 0.001, "no roll")
	ChaseCamera.reduce_motion = false


func test_narrator_reads_controls_only_when_on() -> void:
	var n: MenuNarrator = MenuNarrator.new()
	add_child_autofree(n)
	var b: Button = Button.new()
	b.text = "Resume"
	add_child_autofree(b)
	assert_eq(MenuNarrator.text_of(b), "Resume")
	# A settings line is read with its caption and the switch state.
	var row: SettingRow = SettingRow.create(SettingRow.TOGGLE_SCENE, &"SET_ACCESS_REDUCE_MOTION")
	add_child_autofree(row)
	await wait_process_frames(1)
	assert_eq(MenuNarrator.text_of(row.control), "%s: %s" % [LocaleService.text(&"SET_ACCESS_REDUCE_MOTION"), LocaleService.text(&"UI_COMMON_OFF")])
	(row.control as CheckButton).set_pressed_no_signal(true)
	assert_string_ends_with(MenuNarrator.text_of(row.control), LocaleService.text(&"UI_COMMON_ON"))
	var vol: SettingRow = SettingRow.create(SettingRow.VOLUME_SCENE, &"SET_AUDIO_MUSIC")
	add_child_autofree(vol)
	await wait_process_frames(1)
	assert_string_starts_with(MenuNarrator.text_of(vol.control), LocaleService.text(&"SET_AUDIO_MUSIC") + ": ", "a slider names its line")
	MenuNarrator.enabled = false
	assert_false(n.speak("Resume"), "silent when off")
	assert_eq(n.last_text, "")
	MenuNarrator.enabled = true
	n.speak("Resume")
	assert_eq(n.last_text, "Resume", "read when on (spoken if the system has a voice)")
	MenuNarrator.enabled = false


func test_settings_screen_accessibility_tab() -> void:
	var s: SettingsScreen = SettingsScreen.create()
	add_child_autofree(s)
	await wait_process_frames(2)
	assert_eq(s.access_buttons.size(), SettingsService.ACCESS_TOGGLES.size(), "one switch per option")
	s.tabs.select(SettingsScreen.TABS.size() - 1)
	await wait_process_frames(1)
	assert_true(s.access_page.visible, "the Accessibility page opens")
	(s.access_buttons["reduce_motion"] as CheckButton).button_pressed = true
	assert_true(bool(SettingsService.get_value("access", "reduce_motion")), "the switch sets the option")
	s.controls_preset.select_id(&"left_hand")
	s.controls_preset.item_selected.emit(s.controls_preset.selected)
	assert_eq(InputSetup.key_for(&"horn"), KEY_B, "the layout dropdown applies the preset")
	assert_eq((s.bind_buttons[&"horn"] as LocButton).text.contains("B"), true, "the bindings list shows it")
