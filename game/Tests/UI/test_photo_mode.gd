extends GutTest
## Stage 6 F: photo mode. Freeze and restore (pause, HUD, camera,
## environment, the real hour), the free camera (fly, look, range and ground
## limits), filters and time of day, the panel wiring, and the saved file.

const DIR: String = "user://test_photos"

var _root: Node3D
var _truck: Node3D
var _sky: SkyController
var _cam: Camera3D
var _ui: CanvasLayer
var _hud: Control


func before_each() -> void:
	_root = Node3D.new()
	add_child_autofree(_root)
	var ground: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0, -1, 0)   # top face at y = 0
	_root.add_child(ground)
	_truck = Node3D.new()
	_truck.position = Vector3(0, 1.5, 0)
	_root.add_child(_truck)
	_sky = SkyController.new()
	_root.add_child(_sky)
	_sky.preview_hour(15.0)
	_cam = Camera3D.new()
	_root.add_child(_cam)
	_cam.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 4, 14))
	_cam.fov = 72.0
	_cam.current = true
	_ui = CanvasLayer.new()
	_root.add_child(_ui)
	_hud = Control.new()
	_ui.add_child(_hud)


func after_each() -> void:
	get_tree().paused = false
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + "/" + f)


func _open() -> PhotoMode:
	var hide: Array[Node] = [_ui]
	var pm: PhotoMode = PhotoMode.new(_truck, _sky, _cam, hide)
	_root.add_child(pm)
	pm.enter()
	return pm


func test_enter_freezes_and_leave_restores() -> void:
	var exposure: float = _sky.env.tonemap_exposure
	var pm: PhotoMode = _open()
	assert_true(get_tree().paused, "the world is frozen")
	assert_eq(pm.process_mode, Node.PROCESS_MODE_ALWAYS, "photo mode runs while paused")
	assert_false(_ui.visible, "HUD hidden")
	assert_true(pm.camera.current, "the free camera takes over")
	assert_eq(pm.camera.global_transform.origin, _cam.global_transform.origin, "starting where the game camera was")
	assert_almost_eq(pm.camera.fov, 72.0, 0.01)
	assert_not_null(pm.panel)
	assert_true(pm.panel.is_inside_tree())
	pm.set_param(&"hour", 21.0)
	pm.set_param(&"exposure", 1.6)
	pm.set_param(&"filter", &"mono")
	var closed: Array = []
	pm.closed.connect(func() -> void: closed.append(true))
	pm.leave()
	assert_false(get_tree().paused, "unfrozen")
	assert_true(_ui.visible, "HUD back")
	assert_true(_cam.current, "game camera back")
	assert_almost_eq(_sky.hour_f, 15.0, 0.001, "the real hour is back")
	assert_almost_eq(_sky.env.tonemap_exposure, exposure, 0.001)
	assert_false(_sky.env.adjustment_enabled, "filter removed")
	assert_eq(closed.size(), 1)


func test_time_of_day_and_filters() -> void:
	var pm: PhotoMode = _open()
	var day_sun: float = _sky.sun.light_energy
	pm.set_param(&"hour", 23.0)
	assert_almost_eq(_sky.hour_f, 23.0, 0.001)
	assert_lt(_sky.sun.light_energy, day_sun, "night falls")
	pm.set_param(&"filter", &"mono")
	assert_true(_sky.env.adjustment_enabled)
	assert_almost_eq(_sky.env.adjustment_saturation, 0.0, 0.001, "black and white")
	pm.set_param(&"filter", &"warm")
	assert_true(_sky.env.adjustment_color_correction is GradientTexture1D, "warm grade")
	pm.set_param(&"filter", &"vivid")
	assert_gt(_sky.env.adjustment_saturation, 1.0)
	assert_null(_sky.env.adjustment_color_correction)
	pm.set_param(&"filter", &"none")
	assert_false(_sky.env.adjustment_enabled)
	pm.set_param(&"blur", 0.6)
	var attr: CameraAttributesPractical = pm.camera.attributes as CameraAttributesPractical
	assert_true(attr.dof_blur_far_enabled, "background blur on")
	var d: float = pm.camera.global_position.distance_to(_truck.global_position)
	assert_almost_eq(attr.dof_blur_far_distance, d + 4.0, 0.01, "focused on the truck")
	pm.set_param(&"fov", 35.0)
	assert_almost_eq(pm.camera.fov, 35.0, 0.01)
	pm.reset()
	assert_almost_eq(pm.camera.fov, 72.0, 0.01, "reset")
	assert_almost_eq(_sky.hour_f, 15.0, 0.001)
	pm.leave()


func test_free_camera_flies_looks_and_stays_near_the_truck() -> void:
	var pm: PhotoMode = _open()
	var start: Vector3 = pm.camera.global_position
	pm.fly(Vector3(0, 0, 1), 1.0)
	assert_almost_eq(pm.camera.global_position.z, start.z - PhotoMode.MOVE_MPS, 0.01, "forward is where the camera looks")
	pm.fly(Vector3(1, 0, 0), 0.5, true)
	assert_almost_eq(pm.camera.global_position.x, PhotoMode.MOVE_MPS * PhotoMode.FAST_MUL * 0.5, 0.01, "strafe, fast")
	var far: Vector3 = pm.constrain(Vector3(500, 5, 0))
	assert_almost_eq(far.distance_to(_truck.global_position), PhotoMode.RANGE_M, 0.01, "kept within range")
	pm.look(Vector2(0, -100000))
	assert_almost_eq(pm.camera.global_transform.basis.get_euler().x, deg_to_rad(85.0), 0.01, "pitch is limited")
	pm.set_param(&"roll", 20.0)
	assert_almost_eq(pm.camera.global_transform.basis.get_euler().z, deg_to_rad(20.0), 0.02, "tilted horizon")
	pm.leave()


func test_camera_stays_above_the_ground() -> void:
	get_tree().paused = false
	await wait_physics_frames(2)
	var pm: PhotoMode = _open()
	var g: float = pm.ground_height(Vector3(5, 3, 5))
	assert_almost_eq(g, 0.0, 0.01, "ground found under the camera")
	var p: Vector3 = pm.constrain(Vector3(5, -3, 5))
	assert_almost_eq(p.y, PhotoMode.MIN_CLEARANCE_M, 0.01, "lifted above the ground")
	pm.leave()


func test_panel_drives_the_photo_mode() -> void:
	var pm: PhotoMode = _open()
	assert_eq(pm.panel.filter_dropdown.item_count, PhotoMode.FILTERS.size())
	assert_eq(pm.panel.filter_dropdown.selected_id(), &"none")
	assert_almost_eq(pm.panel.fov_slider.value, 72.0, 0.01, "panel shows the settings")
	pm.panel.fov_slider.value = 40.0
	assert_almost_eq(pm.camera.fov, 40.0, 0.01, "slider changes the camera")
	pm.panel.filter_dropdown.select(PhotoMode.FILTERS.keys().find(&"film"))
	pm.panel.filter_dropdown.item_selected.emit(PhotoMode.FILTERS.keys().find(&"film"))
	assert_eq(StringName(pm.settings["filter"]), &"film")
	assert_true(pm.panel.hint.text.contains("F2"), "the hint names the photo mode key")
	for c: Control in [pm.panel.fov_slider, pm.panel.filter_dropdown, pm.panel.capture_button, pm.panel.exit_button]:
		assert_eq(c.focus_mode, Control.FOCUS_NONE, "no control can swallow Enter or the fly keys")
	pm.panel.exit_button.pressed.emit()
	assert_false(pm.active, "Close leaves")
	assert_false(get_tree().paused)


func test_photos_are_saved_with_unique_names() -> void:
	assert_eq(PhotoMode.save_photo(null, DIR), "", "no image, no file")
	var img: Image = Image.create_empty(16, 9, false, Image.FORMAT_RGB8)
	img.fill(Color.ORANGE)
	var stamp: Dictionary = {"year": 2026, "month": 11, "day": 29, "hour": 18, "minute": 5, "second": 7}
	var a: String = PhotoMode.save_photo(img, DIR, stamp)
	assert_eq(a, DIR + "/longhaul_20261129_180507.png")
	assert_true(FileAccess.file_exists(a))
	var b: String = PhotoMode.save_photo(img, DIR, stamp)
	assert_eq(b, DIR + "/longhaul_20261129_180507_2.png", "a second shot in the same second gets a counter")
	var back: Image = Image.load_from_file(a)
	assert_eq(back.get_size(), Vector2i(16, 9))


func test_the_sim_clock_stops_while_photographing() -> void:
	SimHost.new_career(20261129)
	SimHost.paused = false
	assert_eq(SimHost.process_mode, Node.PROCESS_MODE_INHERIT, "the sim follows the tree pause")
	var pm: PhotoMode = _open()
	assert_false(SimHost.can_process(), "frozen with the world")
	pm.leave()
	assert_true(SimHost.can_process())
	SimHost.paused = true


func test_photo_keys_are_bound() -> void:
	assert_true(InputMap.has_action(&"photo_mode"))
	assert_true(InputMap.has_action(&"photo_capture"))
	assert_eq(InputSetup.key_for(&"photo_mode"), KEY_F2)
