class_name SettingsScreen
extends ScreenBase
## Settings (ui-ux-plan §5.3): language (live, persisted), UI scale, graphics
## tier, audio volumes, key rebinding. Every control calls SettingsService.

var tabs: TabNav
var pages: Dictionary = {}   # tab id -> Control
var language: Dropdown
var ui_scale: HSlider
var ui_scale_value: LocLabel
var graphics: Dropdown
var volume_sliders: Dictionary = {}   # bus -> HSlider
var bind_buttons: Dictionary = {}     # action -> LocButton
var reset_bindings_button: LocButton
var back_button: LocButton
var _waiting_action: StringName = &""


func _init() -> void:
	super()
	var v: VBoxContainer = Kit.vbox(12)
	set_body(v)
	v.add_child(LocLabel.new(&"UI_MAIN_SETTINGS", {}, &"LabelTitle"))
	tabs = TabNav.new()
	v.add_child(tabs)
	var page_host: PanelContainer = PanelContainer.new()
	page_host.theme_type_variation = &"PanelCard"
	page_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page_host)
	var stack: VBoxContainer = Kit.vbox()
	page_host.add_child(stack)
	pages[&"general"] = _general_page()
	pages[&"graphics"] = _graphics_page()
	pages[&"audio"] = _audio_page()
	pages[&"controls"] = _controls_page()
	for p: Control in pages.values():
		stack.add_child(p)
	back_button = LocButton.new(&"UI_COMMON_BACK", &"ButtonSecondary")
	back_button.pressed.connect(func() -> void: go(&"back"))
	v.add_child(back_button)
	tabs.tab_changed.connect(func(_i: int, id: StringName) -> void:
		for k: StringName in pages.keys():
			(pages[k] as Control).visible = k == id)
	tabs.set_tabs([
		{"id": &"general", "key": &"SET_TAB_GENERAL"}, {"id": &"graphics", "key": &"SET_TAB_GRAPHICS"},
		{"id": &"audio", "key": &"SET_TAB_AUDIO"}, {"id": &"controls", "key": &"SET_TAB_CONTROLS"},
	])


func _row(label_key: StringName, control: Control) -> HBoxContainer:
	var h: HBoxContainer = Kit.hbox()
	var l: LocLabel = LocLabel.new(label_key)
	l.custom_minimum_size = Vector2(200, 0)
	h.add_child(l)
	Kit.expand(control)
	h.add_child(control)
	return h


func _general_page() -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox()
	language = Dropdown.new()
	var items: Array[Dictionary] = []
	for code: String in LocaleService.available_languages:
		items.append({"id": StringName(code), "key": StringName("SET_LANGUAGE_NAME_" + code.to_upper())})
	if OS.is_debug_build():
		items.append({"id": &"pseudo", "key": &"SET_LANGUAGE_NAME_PSEUDO"})
	language.set_items(items)
	language.value_changed.connect(func(id: StringName) -> void: SettingsService.set_language(String(id)))
	v.add_child(_row(&"SET_LANGUAGE", language))
	var scale_box: HBoxContainer = Kit.hbox()
	ui_scale = HSlider.new()
	ui_scale.min_value = SettingsService.UI_SCALE_MIN
	ui_scale.max_value = SettingsService.UI_SCALE_MAX
	ui_scale.step = 0.05
	Kit.expand(ui_scale)
	scale_box.add_child(ui_scale)
	ui_scale_value = LocLabel.new()
	scale_box.add_child(ui_scale_value)
	ui_scale.value_changed.connect(func(val: float) -> void:
		SettingsService.set_ui_scale(val)
		ui_scale_value.set_key(&"UI_COMMON_PERCENT_VALUE", {"value": int(round(val * 100.0))}))
	v.add_child(_row(&"SET_UI_SCALE", scale_box))
	return v


func _graphics_page() -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox()
	graphics = Dropdown.new()
	var items: Array[Dictionary] = []
	for tier: String in SettingsService.GRAPHICS_TIERS:
		items.append({"id": StringName(tier), "key": StringName("SET_GRAPHICS_TIER_" + tier.to_upper())})
	graphics.set_items(items)
	graphics.value_changed.connect(func(id: StringName) -> void: SettingsService.set_graphics_tier(String(id)))
	v.add_child(_row(&"SET_GRAPHICS_TIER", graphics))
	v.add_child(LocLabel.new(&"SET_GRAPHICS_NOTE", {}, &"LabelCaption"))
	return v


func _audio_page() -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox()
	for bus: String in SettingsService.AUDIO_BUSES:
		var s: HSlider = HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.value_changed.connect(func(val: float) -> void: SettingsService.set_volume(bus, val))
		volume_sliders[bus] = s
		v.add_child(_row(StringName("SET_AUDIO_" + bus.to_upper()), s))
	return v


func _controls_page() -> VBoxContainer:
	var v: VBoxContainer = Kit.vbox()
	var list: ScrollList = ScrollList.new()
	list.custom_minimum_size = Vector2(0, 280)
	v.add_child(list)
	for action: StringName in InputSetup.ACTIONS.keys():
		var b: LocButton = LocButton.new(&"SET_KEY_BINDING_VALUE", &"ButtonSecondary", {"key": OS.get_keycode_string(InputSetup.key_for(action))})
		b.pressed.connect(begin_rebind.bind(action))
		bind_buttons[action] = b
		list.add_item(_row(StringName("SET_ACTION_" + String(action).to_upper()), b))
	reset_bindings_button = LocButton.new(&"SET_KEY_RESET_DEFAULTS", &"ButtonGhost")
	reset_bindings_button.pressed.connect(func() -> void:
		SettingsService.reset_bindings()
		_refresh_bindings())
	v.add_child(reset_bindings_button)
	return v


func _ready() -> void:
	language.select_id(&"pseudo" if LocaleService.is_pseudo_active() else StringName(LocaleService.current_language()))
	ui_scale.set_value_no_signal(float(SettingsService.get_value("general", "ui_scale")))
	ui_scale_value.set_key(&"UI_COMMON_PERCENT_VALUE", {"value": int(round(ui_scale.value * 100.0))})
	graphics.select_id(StringName(SettingsService.get_value("graphics", "tier")))
	for bus: String in volume_sliders.keys():
		(volume_sliders[bus] as HSlider).set_value_no_signal(float(SettingsService.get_value("audio", bus)))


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
