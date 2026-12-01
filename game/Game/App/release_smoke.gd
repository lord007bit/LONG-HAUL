class_name ReleaseSmoke
extends Node
## End-to-end check that runs inside a shipped build (Stage 7 S7-D): the
## exported game started with `-- --release-smoke` plays the real flow and
## exits 0 on success, 1 on any failure (no test framework in exports):
##   new career -> open world reaches PLAYING -> pause menu -> manual save ->
##   exit to the main menu -> Continue loads the same career -> credits
##   screen -> quit. In an export it also checks the package: no Tests/ or
##   GUT, and the raw data files (JSON, relief, licence texts) are there.
## Saves go to user://release_smoke (removed at the end).

const ARG: String = "--release-smoke"
const SAVE_ROOT: String = "user://release_smoke"
const LOAD_TIMEOUT_S: float = 240.0

var app: AppRoot


static func requested() -> bool:
	return OS.get_cmdline_user_args().has(ARG)


func _init(p_app: AppRoot) -> void:
	app = p_app
	name = &"ReleaseSmoke"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_run.call_deferred()


func _say(msg: String) -> void:
	print("RELEASE_SMOKE ", msg)


func _fail(reason: String) -> void:
	_say("FAIL " + reason)
	_clean()
	get_tree().quit(1)


func _clean() -> void:
	for c: String in SaveService.list_careers():
		SaveService.delete_career(c)
	DirAccess.remove_absolute(SAVE_ROOT)
	SaveService.root_dir = SaveService.ROOT


func _playing() -> bool:
	var ow: OpenWorld = app.world_area as OpenWorld
	return ow != null and ow.phase == OpenWorld.Phase.PLAYING


func _wait_playing() -> bool:
	var t0: int = Time.get_ticks_msec()
	while not _playing() and Time.get_ticks_msec() - t0 < int(LOAD_TIMEOUT_S * 1000.0):
		await get_tree().process_frame
	return _playing()


func _run() -> void:
	_say("start: Godot %s, %s, debug build %s" % [Engine.get_version_info()["string"], OS.get_name(), OS.is_debug_build()])
	SaveService.root_dir = SAVE_ROOT
	_clean()
	SaveService.root_dir = SAVE_ROOT
	# An exported game ships without the test suite and the GUT addon.
	if not OS.has_feature("editor"):
		if DirAccess.dir_exists_absolute("res://Tests") or FileAccess.file_exists("res://addons/gut/plugin.cfg"):
			_fail("the export contains Tests/ or addons/gut/")
			return
		for p: String in ["res://Data/Vehicles/trucks.json", "res://Data/World/macro_relief.bin", "res://Assets/Fonts/OFL-NotoSans.txt"]:
			if not FileAccess.file_exists(p):
				_fail("the export is missing %s" % p)
				return
	var menu: MainMenuScreen = app.current_screen as MainMenuScreen
	if menu == null:
		_fail("main menu is not the first screen")
		return
	if menu.gallery_button.visible != OS.is_debug_build():
		_fail("developer entries visible in a release build")
		return
	app.show_screen(&"new_career")
	if SimHost.career_id == "" or SaveService.list_careers().is_empty():
		_fail("new career was not saved")
		return
	var t_load: int = Time.get_ticks_msec()
	if not await _wait_playing():
		_fail("open world did not reach PLAYING in %d s" % int(LOAD_TIMEOUT_S))
		return
	_say("open world playing after %d ms" % (Time.get_ticks_msec() - t_load))
	var ow: OpenWorld = app.world_area as OpenWorld
	await get_tree().create_timer(2.0).timeout
	_say("step: pause and save")
	var pm: PauseMenu = ow.open_pause_menu()
	if not get_tree().paused:
		_fail("pause menu did not pause the game")
		return
	if ow.save_now() != OK:
		_fail("manual save failed")
		return
	var career: String = SimHost.career_id
	var hash_saved: String = SaveService.load_world(career).state_hash()
	_say("step: exit to menu")
	pm.exit_button.pressed.emit()
	await get_tree().process_frame
	menu = app.current_screen as MainMenuScreen
	if menu == null or menu.continue_button.disabled:
		_fail("Continue is not available after exiting to the menu")
		return
	var expected: String = SaveService.load_world(career).state_hash()
	_say("step: continue")
	menu._on_continue_pressed()
	if SimHost.career_id != career or SimHost.world.state_hash() != expected:
		_fail("Continue did not load the saved career")
		return
	if not await _wait_playing():
		_fail("open world did not reload")
		return
	_say("continue reloaded %s (saved state %s)" % [career, hash_saved.left(8)])
	_say("step: credits")
	app.show_screen(&"credits")
	var credits: CreditsScreen = app.current_screen as CreditsScreen
	if credits == null or credits.entries.size() < 4 or credits.licence_text.text.length() < 200:
		_fail("credits screen has no licence texts")
		return
	_say("credits: %d licence entries" % credits.entries.size())
	_clean()
	_say("OK")
	# The game's own quit path (it stops the music before quitting).
	SimHost.career_id = ""
	app.show_screen(&"quit")
