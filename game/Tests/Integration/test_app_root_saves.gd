extends GutTest
## Stage 7 (S1 fix): careers are saved in the real game. AppRoot (main.tscn)
## gives a new career its own save folder and saves it at once, on every
## screen change and leaving the road, each new game day and when the window
## closes; Continue / Load then bring it back. Saves go to a temp folder.

const MAIN: String = "res://Game/App/main.tscn"

var _root: String
var app: AppRoot
var quit_codes: Array[int] = []


func before_each() -> void:
	_root = "user://test_app_saves_%d" % Time.get_ticks_usec()
	SaveService.root_dir = _root
	SimHost.paused = true
	SimHost.career_id = ""
	app = (load(MAIN) as PackedScene).instantiate() as AppRoot
	app.quit_override = func(code: int) -> void: quit_codes.append(code)
	add_child(app)


func after_each() -> void:
	if app != null:
		var ow: OpenWorld = app.world_area as OpenWorld
		if ow != null and ow.streamer != null:
			ow.streamer.wait_for_jobs()
		app.free()
		app = null
	get_tree().auto_accept_quit = true
	quit_codes.clear()
	for c: String in SaveService.list_careers():
		SaveService.delete_career(c)
	DirAccess.remove_absolute(_root)
	SaveService.root_dir = SaveService.ROOT
	SimHost.career_id = ""
	SimHost.paused = true
	# A world left for a screen is queue_freed outside the tree; let the
	# deletion queue run so it is not counted as an orphan.
	await wait_process_frames(2)
	WorldKit.finish_pending()


func _sequence(career: String) -> int:
	return int(SaveService.career_meta(career).get("sequence", 0))


func _menu() -> MainMenuScreen:
	return app.current_screen as MainMenuScreen


func test_first_launch_has_nothing_to_continue() -> void:
	assert_true(_menu().continue_button.disabled, "no saves: Continue is off")
	assert_true(_menu().load_button.disabled, "no saves: Load is off")
	assert_eq(_menu().gallery_button.visible, OS.is_debug_build(), "dev entries only in debug builds")
	assert_eq(_menu().verification_button.visible, OS.is_debug_build())
	assert_eq(_menu().dev_separator.visible, OS.is_debug_build())


func test_new_career_is_saved_at_once_and_on_leaving_the_road() -> void:
	app.show_screen(&"new_career")
	assert_eq(SimHost.career_id, "career-1", "the first career's folder")
	assert_true(app.world_area is OpenWorld, "on the road")
	assert_eq(SaveService.list_careers(), PackedStringArray(["career-1"]), "saved before the first drive")
	assert_eq(_sequence("career-1"), 1)
	# Esc > Save and exit to menu.
	app.world_area.emit_signal(&"exit_requested")
	assert_null(app.world_area, "left the road")
	assert_eq(_sequence("career-1"), 2, "leaving the road saved")
	assert_false(_menu().continue_button.disabled, "Continue is on")
	assert_false(_menu().load_button.disabled, "Load is on")


func test_continue_loads_the_latest_career() -> void:
	app.show_screen(&"new_career")
	app.show_screen(&"main_menu", {}, false)
	app.show_screen(&"new_career")
	assert_eq(SimHost.career_id, "career-2", "a second career gets its own folder")
	var hash2: String = SimHost.world.state_hash()
	app.show_screen(&"main_menu", {}, false)
	SimHost.new_world(1, Money.rupees(1000))
	assert_eq(SaveService.latest_career(), "career-2")
	_menu()._on_continue_pressed()
	assert_eq(SimHost.career_id, "career-2", "Continue picks the latest save")
	assert_eq(SimHost.world.state_hash(), hash2, "with its state")
	assert_true(app.world_area is OpenWorld)


func test_load_lists_careers_by_name() -> void:
	app.show_screen(&"new_career")
	app.show_screen(&"main_menu", {}, false)
	_menu()._on_load_pressed()
	assert_eq(MainMenuScreen.career_label("career-1"), LocaleService.text(&"UI_CAREER_NAME", {"n": 1}))
	assert_eq(MainMenuScreen.career_label("odd"), "odd", "other folder names as they are")


func test_day_change_screens_and_window_close_save() -> void:
	app.show_screen(&"new_career")
	var s0: int = _sequence("career-1")
	SimHost.sim_event.emit(SimEvent.new(&"day_changed", SimHost.world.clock.game_seconds, {"day": 2}))
	assert_eq(_sequence("career-1"), s0 + 1, "a new game day saves")
	app.show_screen(&"settings")
	assert_eq(_sequence("career-1"), s0 + 2, "opening a screen from the road saves")
	assert_eq(app.history.back(), &"drive", "Back from that screen drives on")
	assert_false(get_tree().auto_accept_quit, "the window close goes through the game")
	app._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_eq(_sequence("career-1"), s0 + 3, "closing the window saves")
	await wait_seconds(0.3)
	assert_eq(quit_codes, [0] as Array[int], "and quits (after the music stops)")


func test_timed_autosave_runs_only_on_the_road() -> void:
	app.show_screen(&"new_career")
	var s0: int = _sequence("career-1")
	SimHost.paused = false
	app._process(AppRoot.AUTOSAVE_INTERVAL_S + 1.0)
	assert_eq(_sequence("career-1"), s0 + 1, "five minutes on the road save")
	app.show_screen(&"main_menu", {}, false)
	var s1: int = _sequence("career-1")
	app._process(AppRoot.AUTOSAVE_INTERVAL_S + 1.0)
	assert_eq(_sequence("career-1"), s1, "no timed save in the menus")


func test_worlds_without_a_career_are_never_saved() -> void:
	app.show_screen(&"verification_area")
	assert_eq(SimHost.career_id, "", "the developer track is not a career")
	assert_eq(app.autosave(&"manual"), ERR_UNAVAILABLE)
	assert_true(SaveService.list_careers().is_empty())
