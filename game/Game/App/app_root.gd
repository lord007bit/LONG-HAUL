class_name AppRoot
extends Node
## Main scene: owns the current screen, the verification area, and the global
## notification stack. Screens request navigation by id; nothing else switches.

var ui_layer: CanvasLayer
var screen_host: Control
var notifications: NotificationStack
var current_screen: Control
var world_area: VerificationArea
var history: Array[StringName] = []
var current_id: StringName = &""


func _ready() -> void:
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	screen_host = Control.new()
	screen_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_host.theme = load(ThemeFactory.THEME_PATH) as Theme if ResourceLoader.exists(ThemeFactory.THEME_PATH) else ThemeFactory.build(UiTokens.Variant.DARK)
	ui_layer.add_child(screen_host)
	var toast_layer: CanvasLayer = CanvasLayer.new()
	toast_layer.layer = 10
	add_child(toast_layer)
	var toast_root: Control = Control.new()
	toast_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	toast_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_root.theme = screen_host.theme
	toast_layer.add_child(toast_root)
	notifications = NotificationStack.new()
	notifications.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	notifications.position = Vector2(-420, 16)
	notifications.custom_minimum_size = Vector2(400, 0)
	toast_root.add_child(notifications)
	show_screen(&"main_menu")


func make_screen(id: StringName) -> Control:
	match id:
		&"main_menu":
			return MainMenuScreen.new()
		&"settings":
			return SettingsScreen.new()
		&"gallery":
			return ComponentGallery.new()
		&"ledger":
			return LedgerScreen.new()
	return null


func show_screen(id: StringName, params: Dictionary = {}, push_history: bool = true) -> void:
	match id:
		&"back":
			var prev: StringName = history.pop_back() if not history.is_empty() else &"main_menu"
			show_screen(prev, {}, false)
			return
		&"quit":
			get_tree().quit()
			return
		&"new_career":
			# Stage 1: a new career starts the verification drive with a fresh,
			# seeded sim world (seed from wall clock is injected here, not in Sim).
			SimHost.new_world(int(Time.get_unix_time_from_system()), Money.rupees(500000))
			_enter_world()
			return
		&"load_career":
			var w: SimWorld = SaveService.load_world(String(params.get("career", "")))
			if w == null:
				_on_notify(&"ERR_SAVE_NOT_FOUND", {}, StatusBadge.Status.ERROR)
				return
			SimHost.replace_world(w)
			_enter_world()
			return
	var s: Control = make_screen(id)
	if s == null:
		push_error("AppRoot: unknown screen %s" % id)
		return
	_leave_world()
	if current_screen != null:
		if push_history and current_id != &"":
			history.append(current_id)
		current_screen.queue_free()
	current_screen = s
	current_id = id
	if s is ScreenBase:
		(s as ScreenBase).navigate.connect(show_screen)
		(s as ScreenBase).notify.connect(_on_notify)
	screen_host.add_child(s)


func _enter_world() -> void:
	if current_screen != null:
		history.append(current_id)
		current_screen.queue_free()
		current_screen = null
		current_id = &""
	world_area = VerificationArea.new()
	world_area.exit_requested.connect(func() -> void: show_screen(&"main_menu", {}, false))
	world_area.docked.connect(func() -> void: _on_notify(&"HUD_DOCKED", {}, StatusBadge.Status.OK))
	add_child(world_area)
	world_area.hud.theme = screen_host.theme
	world_area.perf.theme = screen_host.theme
	SimHost.paused = false


func _leave_world() -> void:
	if world_area != null:
		SimHost.paused = true
		world_area.queue_free()
		world_area = null


func _on_notify(key: StringName, args: Dictionary, severity: StatusBadge.Status) -> void:
	notifications.push(key, args, severity)
