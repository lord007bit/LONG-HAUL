extends Node
## Autoload "SettingsService": player preferences in user://settings.cfg
## (ConfigFile), separate from career saves (architecture §6.5). Applies
## language, UI scale, graphics tier, audio volumes and key bindings.

signal setting_changed(section: String, key: String, value: Variant)

const DEFAULT_PATH: String = "user://settings.cfg"
const UI_SCALE_MIN: float = 0.75
const UI_SCALE_MAX: float = 2.0
const GRAPHICS_TIERS: PackedStringArray = ["low", "medium", "high", "ultra"]
const AUDIO_BUSES: PackedStringArray = ["Master", "Music", "SFX", "Voice"]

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
	save_settings()
