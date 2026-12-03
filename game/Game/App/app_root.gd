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
## Real seconds between autosaves while a career is on the road (Stage 7).
const AUTOSAVE_INTERVAL_S: float = 300.0
## Real seconds driven since the last timed autosave.
var autosave_clock: float = 0.0
## Speaks focused controls and toasts when menu narration is on (GDD §7).
var narrator: MenuNarrator
## Seconds between stopping all audio and quitting (see show_screen quit).
const QUIT_AUDIO_DRAIN_S: float = 0.2
## Tests replace the final quit (Callable(code: int)); empty = SceneTree.quit.
var quit_override: Callable = Callable()


func _ready() -> void:
	# Closing the window goes through the game's own quit path (save, stop
	# the music so the audio server releases its playback, then quit).
	get_tree().auto_accept_quit = false
	# Toasts still appear while the game is paused (photo mode).
	notifications.process_mode = Node.PROCESS_MODE_ALWAYS
	music = MusicDirector.new()
	music.announce.connect(func(key: StringName, args: Dictionary) -> void: _on_notify(key, args, StatusBadge.Status.INFO))
	add_child(music)
	# Recorded dialogue / RJ lines when they exist; music ducks under them.
	voice = VoiceLines.new()
	voice.speaking.connect(music.set_duck)
	add_child(voice)
	narrator = MenuNarrator.new()
	add_child(narrator)
	# Stage 7: careers are saved: every few minutes on the road, each new
	# game day, on every screen change and when the game closes.
	SimHost.sim_event.connect(_on_sim_event)
	show_screen(&"main_menu")
	# Exported builds: `-- --release-smoke` plays the real flow and exits.
	if ReleaseSmoke.requested():
		add_child(ReleaseSmoke.new(self))
	# `-- --bench-route`: the Pune -> Solapur performance run (Stage 7 S7-F).
	elif BenchRoute.requested():
		add_child(BenchRoute.new(self))


func _exit_tree() -> void:
	if SimHost.sim_event.is_connected(_on_sim_event):
		SimHost.sim_event.disconnect(_on_sim_event)


## Closing the window (or the OS asking the game to quit) saves the career
## and quits like the Quit button.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		show_screen(&"quit")


func _quit(code: int = 0) -> void:
	WorldKit.finish_pending()
	TruckAudio.settle_before_quit()
	if quit_override.is_valid():
		quit_override.call(code)
	else:
		get_tree().quit(code)


## Saves the active career (no-op without one). In the open world the truck's
## wear, fuel and odometer are written back to the Sim first.
func autosave(reason: StringName) -> Error:
	if not SimHost.has_world() or SimHost.career_id == "":
		return ERR_UNAVAILABLE
	if world_area is OpenWorld and world_area.is_inside_tree():
		(world_area as OpenWorld).record_truck_use()
	autosave_clock = 0.0
	var err: Error = SaveService.save_active(reason)
	if err != OK:
		push_warning("AppRoot: autosave (%s) failed: %s" % [reason, error_string(err)])
		_on_notify(&"ERR_SAVE_FAILED", {}, StatusBadge.Status.ERROR)
	return err


## Counts real time on the road only (menus and the pause menu stop it).
func _process(delta: float) -> void:
	if not (world_area is OpenWorld) or SimHost.paused or get_tree().paused:
		return
	var ow: OpenWorld = world_area as OpenWorld
	if music != null and ow.truck != null:
		var t: Dictionary = ow.truck.telemetry()
		var red: float = maxf(ow.truck.spec.engine.redline_rpm, 1000.0)
		music.set_engine_load(ow.truck.controls.throttle, float(t.get("rpm", 0.0)) / red)
	autosave_clock += delta
	if autosave_clock >= AUTOSAVE_INTERVAL_S:
		autosave_clock = 0.0
		autosave(&"timer")


func _on_sim_event(e: SimEvent) -> void:
	if e.type == &"day_changed":
		autosave(&"day")


func make_screen(id: StringName) -> Control:
	match id:
		&"main_menu":
			return MainMenuScreen.create()
		&"settings":
			return SettingsScreen.create()
		&"credits":
			return CreditsScreen.create()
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
			autosave(&"quit")
			# Stop every sound a few audio mixes before quitting so the
			# AudioServer releases the playbacks (it never does at shutdown):
			# the music, and the truck engines and world audio with the world.
			_leave_world()
			if music != null and music.is_playing():
				music.stop()
			get_tree().create_timer(QUIT_AUDIO_DRAIN_S).timeout.connect(_quit.bind(0))
			return
		&"new_career":
			# A new career starts in the open world at Dharashiv with a fresh,
			# seeded sim world (seed from wall clock is injected here, not in
			# Sim) and the finance.json starter: the used LP1109 on a loan.
			SimHost.new_career(int(Time.get_unix_time_from_system()))
			# Each career gets its own save folder and is saved at once, so
			# Continue works from the first minute.
			SimHost.career_id = SaveService.next_career_id()
			autosave(&"new_career")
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
			var career: String = String(params.get("career", ""))
			var w: SimWorld = SaveService.load_world(career)
			if w == null:
				_on_notify(&"ERR_SAVE_NOT_FOUND", {}, StatusBadge.Status.ERROR)
				return
			_leave_world()
			SimHost.replace_world(w)
			SimHost.career_id = career
			_enter_world(OpenWorld.new(FleetUi.truck_place()))
			return
	var s: Control = make_screen(id)
	if s == null:
		push_error("AppRoot: unknown screen %s" % id)
		return
	# Leaving the road (or changing screens) saves the career.
	autosave(&"screen")
	var from_road: bool = world_area is OpenWorld
	_leave_world()
	if from_road and push_history:
		# "Back" from a screen opened on the road drives on.
		history.append(&"drive")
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
		# Out of the tree now, so its _exit_tree (truck use) still writes to
		# this career's world, not to one loaded or started right after.
		if world_area.is_inside_tree():
			world_area.get_parent().remove_child(world_area)
		world_area.queue_free()
		world_area = null


## "Dismiss notification" key (Stage 8 E1): toasts close without the mouse.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"dismiss_toast") and notifications.dismiss_newest():
		get_viewport().set_input_as_handled()


func _on_notify(key: StringName, args: Dictionary, severity: StatusBadge.Status) -> void:
	notifications.push(key, args, severity)
	if MenuNarrator.enabled:
		narrator.speak(LocaleService.text(key, args))
