class_name AppRoot
extends Node
## Main scene: owns the current screen, the verification area, and the global
## notification stack. Screens request navigation by id; nothing else switches.

## Scene: main.tscn (UI layer + screen host, toast layer + notification stack).
@export var ui_layer: CanvasLayer
@export var screen_host: Control
@export var notifications: NotificationStack
var current_screen: Control
## The active 3D world: OpenWorld (careers) or VerificationArea (dev).
var world_area: Node3D
var history: Array[StringName] = []
var current_id: StringName = &""
## Title score on menus, in-cab radio while driving (Stage 6 E2).
var music: MusicDirector
## Recorded voice slot (dialogue, radio hosts); text-only until recordings exist.
var voice: VoiceLines


func _ready() -> void:
	# Toasts still appear while the game is paused (photo mode).
	notifications.process_mode = Node.PROCESS_MODE_ALWAYS
	music = MusicDirector.new()
	music.announce.connect(func(key: StringName, args: Dictionary) -> void: _on_notify(key, args, StatusBadge.Status.INFO))
	add_child(music)
	# Recorded dialogue / RJ lines when they exist; music ducks under them.
	voice = VoiceLines.new()
	voice.speaking.connect(music.set_duck)
	add_child(voice)
	show_screen(&"main_menu")


func make_screen(id: StringName) -> Control:
	match id:
		&"main_menu":
			return MainMenuScreen.create()
		&"settings":
			return SettingsScreen.create()
		&"gallery":
			return ComponentGallery.create()
		&"ledger":
			return LedgerScreen.create()
		&"business":
			return BusinessScreen.create()
		&"garage":
			return GarageScreen.create()
		&"dealer":
			return DealerScreen.create()
		&"workshop":
			return WorkshopScreen.create()
		&"job_board":
			return JobBoardScreen.create()
		&"profile":
			return ProfileScreen.create()
		&"skills":
			return SkillTreeScreen.create()
		&"dialogue":
			return DialogueScreen.create()
	return null


func show_screen(id: StringName, params: Dictionary = {}, push_history: bool = true) -> void:
	match id:
		&"back":
			var prev: StringName = history.pop_back() if not history.is_empty() else &"main_menu"
			show_screen(prev, {}, false)
			return
		&"quit":
			# Stop the music a few audio mixes before quitting so the
			# AudioServer releases the playback (it never does at shutdown).
			if music != null and music.is_playing() and music.audible:
				music.stop()
				get_tree().create_timer(0.15).timeout.connect(get_tree().quit.bind(0))
				return
			get_tree().quit()
			return
		&"new_career":
			# A new career starts in the open world at Dharashiv with a fresh,
			# seeded sim world (seed from wall clock is injected here, not in
			# Sim) and the finance.json starter: the used LP1109 on a loan.
			SimHost.new_career(int(Time.get_unix_time_from_system()))
			_enter_world(OpenWorld.new())
			return
		&"drive":
			# Back on the road from the garage / dealer / workshop yard.
			FleetUi.ensure_career()
			_enter_world(OpenWorld.new(FleetUi.truck_place()))
			return
		&"verification_area":
			# Developer entry: the Stage 1 physics test track stays reachable.
			if not SimHost.has_world():
				SimHost.new_world(1, Money.rupees(500000))
			_enter_world(VerificationArea.new())
			return
		&"load_career":
			var w: SimWorld = SaveService.load_world(String(params.get("career", "")))
			if w == null:
				_on_notify(&"ERR_SAVE_NOT_FOUND", {}, StatusBadge.Status.ERROR)
				return
			SimHost.replace_world(w)
			_enter_world(OpenWorld.new(FleetUi.truck_place()))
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
	if music != null:
		music.play_score()
	if s is ScreenBase:
		(s as ScreenBase).apply_params(params)
		(s as ScreenBase).navigate.connect(show_screen)
		(s as ScreenBase).notify.connect(_on_notify)
	screen_host.add_child(s)


func _enter_world(area: Node3D) -> void:
	_leave_world()
	if current_screen != null:
		history.append(current_id)
		current_screen.queue_free()
		current_screen = null
		current_id = &""
	world_area = area
	world_area.connect(&"exit_requested", func() -> void: show_screen(&"main_menu", {}, false))
	if area is VerificationArea:
		(area as VerificationArea).docked.connect(func() -> void: _on_notify(&"HUD_DOCKED", {}, StatusBadge.Status.OK))
	elif area is OpenWorld:
		(area as OpenWorld).ui_theme = screen_host.theme
		(area as OpenWorld).notify.connect(func(key: StringName, args: Dictionary) -> void: _on_notify(key, args, StatusBadge.Status.INFO))
		(area as OpenWorld).screen_requested.connect(func(id: StringName, params: Dictionary) -> void: show_screen(id, params))
	add_child(world_area)
	if music != null:
		if area is OpenWorld:
			music.start_radio()
		else:
			music.stop()
	if area is VerificationArea:
		(area as VerificationArea).hud.theme = screen_host.theme
		(area as VerificationArea).perf.theme = screen_host.theme
	SimHost.paused = false


func _leave_world() -> void:
	if world_area != null:
		SimHost.paused = true
		world_area.queue_free()
		world_area = null


func _on_notify(key: StringName, args: Dictionary, severity: StatusBadge.Status) -> void:
	notifications.push(key, args, severity)
