class_name SettingsScreen
extends ScreenBase
## Settings (ui-ux-plan §5.3): language (live, persisted), UI scale, graphics
## tier, audio volumes, key rebinding, accessibility (Stage 7: high contrast,
## reduce motion, menu narration, tap-to-toggle pedals, one-handed keyboard
## layouts). Every control calls SettingsService.
## Scene: settings_screen.tscn (pages, static rows, captions, wiring). Tabs,
## dropdown items, one row per audio bus and one per input action are runtime
## content (Settings/volume_row.tscn, Settings/binding_row.tscn).

const SCENE: String = "res://UI/Screens/settings_screen.tscn"
const TABS: Array[Dictionary] = [
	{"id": &"general", "key": &"SET_TAB_GENERAL"}, {"id": &"graphics", "key": &"SET_TAB_GRAPHICS"},
	{"id": &"audio", "key": &"SET_TAB_AUDIO"}, {"id": &"controls", "key": &"SET_TAB_CONTROLS"},
	{"id": &"access", "key": &"SET_TAB_ACCESS"},
]

@export var tabs: TabNav
@export var general_page: Control
@export var graphics_page: Control
@export var audio_page: VBoxContainer
@export var controls_page: Control
@export var language: Dropdown
@export var ui_scale: HSlider
@export var ui_scale_value: LocLabel
@export var graphics: Dropdown
@export var bindings_list: ScrollList
@export var reset_bindings_button: LocButton
@export var access_page: Control
@export var access_toggles: VBoxContainer
@export var controls_preset: Dropdown
@export var back_button: LocButton
## Free look (Stage 8 E1): mouse mode, sensitivity, invert Y.
@export var look_mode: Dropdown
@export var look_sensitivity: HSlider
@export var look_sensitivity_value: LocLabel
@export var look_invert: CheckButton
var pages: Dictionary = {}   # tab id -> Control
var volume_sliders: Dictionary = {}   # bus -> HSlider
var bind_buttons: Dictionary = {}     # action -> LocButton
var access_buttons: Dictionary = {}   # access key -> CheckButton
var _waiting_action: StringName = &""


static func create() -> SettingsScreen:
	return Kit.instantiate(SCENE) as SettingsScreen


func _notification(what: int) -> void:
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_populate()


func _populate() -> void:
	pages = {&"general": general_page, &"graphics": graphics_page, &"audio": audio_page, &"controls": controls_page,
		&"access": access_page}
	for key: String in SettingsService.ACCESS_TOGGLES:
		var row: SettingRow = SettingRow.create(SettingRow.TOGGLE_SCENE, StringName("SET_ACCESS_" + key.to_upper()))
		var t: CheckButton = row.control as CheckButton
		t.toggled.connect(func(on: bool) -> void: SettingsService.set_access(key, on))
		access_buttons[key] = t
		access_toggles.add_child(row)
	var presets: Array[Dictionary] = []
	for p: StringName in InputSetup.PRESETS.keys():
		presets.append({"id": p, "key": StringName("SET_PRESET_" + String(p).to_upper())})
	controls_preset.set_items(presets)
	var look_modes: Array[Dictionary] = [{"id": &"always", "key": &"SET_LOOK_MODE_ALWAYS"}, {"id": &"hold", "key": &"SET_LOOK_MODE_HOLD"}]
	look_mode.set_items(look_modes)
	look_sensitivity.min_value = SettingsService.LOOK_SENSITIVITY_MIN
	look_sensitivity.max_value = SettingsService.LOOK_SENSITIVITY_MAX
	var langs: Array[Dictionary] = []
	for code: String in LocaleService.available_languages:
		langs.append({"id": StringName(code), "key": StringName("SET_LANGUAGE_NAME_" + code.to_upper())})
	if OS.is_debug_build():
		langs.append({"id": &"pseudo", "key": &"SET_LANGUAGE_NAME_PSEUDO"})
	language.set_items(langs)
	ui_scale.min_value = SettingsService.UI_SCALE_MIN
	ui_scale.max_value = SettingsService.UI_SCALE_MAX
	var tiers: Array[Dictionary] = []
	for tier: String in SettingsService.GRAPHICS_TIERS:
		tiers.append({"id": StringName(tier), "key": StringName("SET_GRAPHICS_TIER_" + tier.to_upper())})
	graphics.set_items(tiers)
	for bus: String in SettingsService.AUDIO_BUSES:
		var row: SettingRow = SettingRow.create(SettingRow.VOLUME_SCENE, StringName("SET_AUDIO_" + bus.to_upper()))
		var s: HSlider = row.control as HSlider
		s.value_changed.connect(func(val: float) -> void: SettingsService.set_volume(bus, val))
		volume_sliders[bus] = s
		audio_page.add_child(row)
	for action: StringName in InputSetup.ACTIONS.keys():
		var row: SettingRow = SettingRow.create(SettingRow.BINDING_SCENE, StringName("SET_ACTION_" + String(action).to_upper()))
		var b: LocButton = row.control as LocButton
		b.set_key(&"SET_KEY_BINDING_VALUE", {"key": OS.get_keycode_string(InputSetup.key_for(action))})
		b.pressed.connect(begin_rebind.bind(action))
		bind_buttons[action] = b
		bindings_list.add_item(row)
	tabs.set_tabs(TABS)


func _ready() -> void:
	language.select_id(&"pseudo" if LocaleService.is_pseudo_active() else StringName(LocaleService.current_language()))
	ui_scale.set_value_no_signal(float(SettingsService.get_value("general", "ui_scale")))
	ui_scale_value.set_key(&"UI_COMMON_PERCENT_VALUE", {"value": int(round(ui_scale.value * 100.0))})
	graphics.select_id(StringName(SettingsService.get_value("graphics", "tier")))
	for bus: String in volume_sliders.keys():
		(volume_sliders[bus] as HSlider).set_value_no_signal(float(SettingsService.get_value("audio", bus)))
	for key: String in access_buttons.keys():
		(access_buttons[key] as CheckButton).set_pressed_no_signal(bool(SettingsService.get_value("access", key)))
	controls_preset.select_id(StringName(SettingsService.get_value("access", "controls_preset")))
	look_mode.select_id(StringName(SettingsService.get_value("controls", "look_mode")))
	look_sensitivity.set_value_no_signal(float(SettingsService.get_value("controls", "look_sensitivity")))
	_show_look_sensitivity(look_sensitivity.value)
	look_invert.set_pressed_no_signal(bool(SettingsService.get_value("controls", "look_invert_y")))


## {"tab": id} opens Settings on that tab (e.g. &"access").
func apply_params(params: Dictionary) -> void:
	var id: StringName = StringName(params.get("tab", ""))
	for i: int in TABS.size():
		if TABS[i]["id"] == id:
			tabs.select(i)


func _on_tab_changed(_i: int, id: StringName) -> void:
	for k: StringName in pages.keys():
		(pages[k] as Control).visible = k == id


func _on_language_changed(id: StringName) -> void:
	SettingsService.set_language(String(id))


func _on_ui_scale_changed(val: float) -> void:
	SettingsService.set_ui_scale(val)
	ui_scale_value.set_key(&"UI_COMMON_PERCENT_VALUE", {"value": int(round(val * 100.0))})


func _on_graphics_changed(id: StringName) -> void:
	SettingsService.set_graphics_tier(String(id))


func _on_look_mode_changed(id: StringName) -> void:
	SettingsService.set_look_mode(String(id))


func _on_look_sensitivity_changed(val: float) -> void:
	SettingsService.set_look_sensitivity(val)
	_show_look_sensitivity(val)


func _show_look_sensitivity(val: float) -> void:
	look_sensitivity_value.set_key(&"UI_COMMON_PERCENT_VALUE", {"value": int(round(val * 100.0))})


func _on_look_invert_toggled(on: bool) -> void:
	SettingsService.set_look_invert_y(on)


func _on_reset_bindings_pressed() -> void:
	SettingsService.reset_bindings()
	controls_preset.select_id(&"default")
	_refresh_bindings()


func _on_preset_changed(id: StringName) -> void:
	SettingsService.set_controls_preset(String(id))
	_refresh_bindings()


func begin_rebind(action: StringName) -> void:
	_waiting_action = action
	(bind_buttons[action] as LocButton).set_key(&"SET_KEY_PRESS_PROMPT")


func is_waiting_for_key() -> bool:
	return _waiting_action != &""


func _input(event: InputEvent) -> void:
	if _waiting_action == &"":
		return
	var k: InputEventKey = event as InputEventKey
	if k != null and k.pressed and not k.echo:
		if k.physical_keycode != KEY_ESCAPE:
			SettingsService.rebind(_waiting_action, k)
		_waiting_action = &""
		_refresh_bindings()
		get_viewport().set_input_as_handled()


func _refresh_bindings() -> void:
	for action: StringName in bind_buttons.keys():
		(bind_buttons[action] as LocButton).set_key(&"SET_KEY_BINDING_VALUE", {"key": OS.get_keycode_string(InputSetup.key_for(action))})
