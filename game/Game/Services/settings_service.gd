extends Node
## Autoload "SettingsService": player preferences in user://settings.cfg
## (ConfigFile), separate from career saves (architecture §6.5). Applies
## language, UI scale, graphics tier, audio volumes, key bindings and the
## accessibility options (Stage 7 S7-E, GDD §7): high-contrast theme, reduce
## motion, menu narration (text to speech), tap-to-toggle handbrake / clutch
## and one-handed control presets.

signal setting_changed(section: String, key: String, value: Variant)

const DEFAULT_PATH: String = "user://settings.cfg"
const UI_SCALE_MIN: float = 0.75
const UI_SCALE_MAX: float = 2.0
const GRAPHICS_TIERS: PackedStringArray = ["low", "medium", "high", "ultra"]
const AUDIO_BUSES: PackedStringArray = ["Master", "Music", "SFX", "Voice"]
## Accessibility on/off options (section "access"), in Settings order.
const ACCESS_TOGGLES: PackedStringArray = ["high_contrast", "colour_blind", "reduce_motion", "menu_narration", "toggle_handbrake", "toggle_clutch"]
## Free look (Stage 8 E1, item-e-audit G3), section "controls".
const LOOK_MODES: PackedStringArray = ["always", "hold"]
const LOOK_SENSITIVITY_MIN: float = 0.25
const LOOK_SENSITIVITY_MAX: float = 2.0

var path: String = DEFAULT_PATH
var _cfg: ConfigFile = ConfigFile.new()


func _ready() -> void:
	_ensure_audio_buses()
	load_settings()
	apply_all()


func defaults() -> Dictionary:
	return {
		"general": {"language": LocaleService.default_language(), "ui_scale": 1.0},
		"graphics": {"tier": "medium"},
		# radio_station: the in-cab radio's tuned station or "off" (MusicDirector).
		"audio": {"Master": 0.8, "Music": 0.6, "SFX": 0.8, "Voice": 0.9, "radio_station": "sur_sangam"},
		"access": {"high_contrast": false, "colour_blind": false, "reduce_motion": false, "menu_narration": false,
			"toggle_handbrake": false, "toggle_clutch": false, "controls_preset": "default"},
		"controls": {"look_mode": "always", "look_sensitivity": 1.0, "look_invert_y": false},
	}


func load_settings() -> void:
	_cfg = ConfigFile.new()
	var err: Error = _cfg.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("SettingsService: could not read %s (%s); using defaults" % [path, error_string(err)])
	var d: Dictionary = defaults()
	for section: String in d.keys():
		for key: String in (d[section] as Dictionary).keys():
			if not _cfg.has_section_key(section, key):
				_cfg.set_value(section, key, d[section][key])


func save_settings() -> Error:
	return _cfg.save(path)


func get_value(section: String, key: String) -> Variant:
	return _cfg.get_value(section, key, (defaults().get(section, {}) as Dictionary).get(key))


func set_value(section: String, key: String, value: Variant) -> void:
	_cfg.set_value(section, key, value)
	save_settings()
	setting_changed.emit(section, key, value)


func apply_all() -> void:
	apply_language(String(get_value("general", "language")))
	apply_ui_scale(float(get_value("general", "ui_scale")))
	apply_graphics_tier(String(get_value("graphics", "tier")))
	for bus: String in AUDIO_BUSES:
		apply_volume(bus, float(get_value("audio", bus)))
	InputSetup.load_bindings(_cfg)
	for key: String in ACCESS_TOGGLES:
		apply_access(key, bool(get_value("access", key)))
	apply_look(String(get_value("controls", "look_mode")), float(get_value("controls", "look_sensitivity")),
		bool(get_value("controls", "look_invert_y")))


# --- Free look (Stage 8 E1) ----------------------------------------------------
func set_look_mode(mode: String) -> bool:
	if not LOOK_MODES.has(mode):
		return false
	set_value("controls", "look_mode", mode)
	_apply_look_settings()
	return true


func set_look_sensitivity(v: float) -> void:
	set_value("controls", "look_sensitivity", clampf(v, LOOK_SENSITIVITY_MIN, LOOK_SENSITIVITY_MAX))
	_apply_look_settings()


func set_look_invert_y(on: bool) -> void:
	set_value("controls", "look_invert_y", on)
	_apply_look_settings()


func _apply_look_settings() -> void:
	apply_look(String(get_value("controls", "look_mode")), float(get_value("controls", "look_sensitivity")),
		bool(get_value("controls", "look_invert_y")))


func apply_look(mode: String, sensitivity: float, invert_y: bool) -> void:
	ChaseCamera.look_mode = ChaseCamera.LookMode.HOLD if mode == "hold" else ChaseCamera.LookMode.ALWAYS
	ChaseCamera.look_sensitivity = clampf(sensitivity, LOOK_SENSITIVITY_MIN, LOOK_SENSITIVITY_MAX)
	ChaseCamera.look_invert_y = invert_y


# --- Accessibility (Stage 7 S7-E) ----------------------------------------------
func set_access(key: String, on: bool) -> bool:
	if not ACCESS_TOGGLES.has(key):
		return false
	apply_access(key, on)
	set_value("access", key, on)
	return true


func apply_access(key: String, on: bool) -> void:
	match key:
		"high_contrast":
			apply_high_contrast(on)
		"colour_blind":
			apply_colour_blind(on)
		"reduce_motion":
			ChaseCamera.reduce_motion = on
		"menu_narration":
			MenuNarrator.enabled = on
		"toggle_handbrake":
			TruckControls.toggle_handbrake = on
		"toggle_clutch":
			TruckControls.toggle_clutch = on


## Swaps the colours of the project theme (every screen, HUD and toast uses
## that one instance) between the dark and the high-contrast palette. The
## Devanagari line spacing is re-applied afterwards.
func apply_high_contrast(on: bool) -> void:
	var want: UiTokens.Variant = UiTokens.Variant.HIGH_CONTRAST if on else UiTokens.Variant.DARK
	_rebuild_theme(want, _theme_meta(&"colour_blind", false))


func apply_colour_blind(on: bool) -> void:
	_rebuild_theme(_theme_meta(&"variant", UiTokens.Variant.DARK), on)


func _theme_meta(key: StringName, fallback: Variant) -> Variant:
	var theme: Theme = ThemeDB.get_project_theme()
	return theme.get_meta(key, fallback) if theme != null else fallback


## Regenerates the shared project theme in place (every open screen picks it
## up) for a variant and status palette, then restores the script metrics.
func _rebuild_theme(variant: UiTokens.Variant, colour_blind: bool) -> void:
	var theme: Theme = ThemeDB.get_project_theme()
	if theme == null:
		return
	if theme.get_meta(&"variant", UiTokens.Variant.DARK) == variant and bool(theme.get_meta(&"colour_blind", false)) == colour_blind:
		return
	theme.merge_with(ThemeFactory.build(variant, colour_blind))
	theme.set_meta(&"variant", variant)
	theme.set_meta(&"colour_blind", colour_blind)
	LocaleService.apply_script_metrics(LocaleService.current_language())


## One-handed presets (GDD §7): every driving key on one side of the
## keyboard. Replaces the keyboard bindings (custom ones too) and saves them.
func set_controls_preset(preset: String) -> bool:
	if not InputSetup.PRESETS.has(StringName(preset)):
		return false
	InputSetup.apply_preset(StringName(preset))
	InputSetup.save_bindings(_cfg)
	set_value("access", "controls_preset", preset)
	return true


# --- Language (persisted, live switch, restored on load) ---------------------
func set_language(code: String) -> bool:
	if not LocaleService.set_language(code):
		return false
	if code != "pseudo":
		set_value("general", "language", code)
	return true


func apply_language(code: String) -> void:
	if not LocaleService.set_language(code):
		LocaleService.set_language(LocaleService.SOURCE_LOCALE)


# --- UI scale -----------------------------------------------------------------
func set_ui_scale(scale: float) -> void:
	var s: float = clampf(scale, UI_SCALE_MIN, UI_SCALE_MAX)
	apply_ui_scale(s)
	set_value("general", "ui_scale", s)


func apply_ui_scale(scale: float) -> void:
	var w: Window = get_tree().root if is_inside_tree() else null
	if w != null:
		w.content_scale_factor = clampf(scale, UI_SCALE_MIN, UI_SCALE_MAX)


# --- Graphics tier --------------------------------------------------------------
func set_graphics_tier(tier: String) -> bool:
	if not GRAPHICS_TIERS.has(tier):
		return false
	apply_graphics_tier(tier)
	set_value("graphics", "tier", tier)
	return true


## Tier presets touch only verified Viewport members; the world scene reads
## the tier for shadows/LOD when it loads. Values are (cal) until measured on
## user hardware (performance-strategy).
func apply_graphics_tier(tier: String) -> void:
	if not GRAPHICS_TIERS.has(tier):
		return
	GraphicsProfile.current = tier
	GraphicsProfile.apply_global(tier)
	if not is_inside_tree():
		return
	var vp: Viewport = get_tree().root
	match tier:
		"low":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.67
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.mesh_lod_threshold = 4.0
		"medium":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
			vp.scaling_3d_scale = 0.77
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.mesh_lod_threshold = 2.0
		"high":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_2X
			vp.mesh_lod_threshold = 1.0
		"ultra":
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			vp.mesh_lod_threshold = 0.5


# --- Audio --------------------------------------------------------------------
func set_volume(bus: String, linear: float) -> void:
	var v: float = clampf(linear, 0.0, 1.0)
	apply_volume(bus, v)
	set_value("audio", bus, v)


func apply_volume(bus: String, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus)
	if idx < 0:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.0)


func _ensure_audio_buses() -> void:
	for bus: String in AUDIO_BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus)
			AudioServer.set_bus_send(idx, "Master")


# --- Key bindings ---------------------------------------------------------------
func rebind(action: StringName, event: InputEvent) -> bool:
	if not InputSetup.rebind(action, event):
		return false
	InputSetup.save_bindings(_cfg)
	save_settings()
	setting_changed.emit("input", String(action), event)
	return true


func reset_bindings() -> void:
	InputSetup.reset_to_defaults()
	if _cfg.has_section("input"):
		_cfg.erase_section("input")
	_cfg.set_value("access", "controls_preset", "default")
	save_settings()
