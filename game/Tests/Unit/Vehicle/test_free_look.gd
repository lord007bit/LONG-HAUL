extends GutTest
## Stage 8 E1 (item-e-audit G3/G4/G5): free look (mouse, keys, right stick),
## auto-recentre, the "always" / "hold right button" modes and their
## settings, the driving cursor, and the dismiss-notification key.

var _settings_path: String


func before_each() -> void:
	_settings_path = SettingsService.path
	SettingsService.path = "user://test_look_%d.cfg" % Time.get_ticks_usec()


func after_each() -> void:
	SettingsService.set_look_mode("always")
	SettingsService.set_look_sensitivity(1.0)
	SettingsService.set_look_invert_y(false)
	DirAccess.remove_absolute(SettingsService.path)
	SettingsService.path = _settings_path
	ChaseCamera.reduce_motion = false
	DriveMouse.release()
	await wait_process_frames(3)


func _cam(mode: ChaseCamera.Mode) -> ChaseCamera:
	var target: RigidBody3D = RigidBody3D.new()
	target.freeze = true
	add_child_autofree(target)
	var cam: ChaseCamera = ChaseCamera.new()
	add_child_autofree(cam)
	cam.target = target
	cam.mode = mode
	cam.input_enabled = true
	return cam


func _motion(dx: float, dy: float) -> InputEventMouseMotion:
	var m: InputEventMouseMotion = InputEventMouseMotion.new()
	m.relative = Vector2(dx, dy)
	return m


func _rmb(pressed: bool) -> InputEventMouseButton:
	var b: InputEventMouseButton = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_RIGHT
	b.pressed = pressed
	return b


func test_mouse_turns_the_cab_view_and_clamps() -> void:
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.CAB)
	assert_true(cam.handle_look_input(_motion(-100.0, 0.0)), "always mode: the mouse looks")
	assert_gt(cam.look_yaw, 0.0, "mouse left turns the head left")
	cam.handle_look_input(_motion(0.0, -50.0))
	assert_gt(cam.look_pitch, 0.0, "mouse up looks up")
	cam.handle_look_input(_motion(-100000.0, 100000.0))
	assert_almost_eq(cam.look_yaw, ChaseCamera.CAB_YAW_MAX, 1e-5, "head turn clamped")
	assert_almost_eq(cam.look_pitch, ChaseCamera.CAB_PITCH_MIN, 1e-5, "look-down clamped")
	# The view really turns: looking 90 degrees left points along the truck's +X.
	cam.look_yaw = PI / 2.0
	cam.look_pitch = 0.0
	cam._physics_process(1.0 / 60.0)
	var fwd: Vector3 = -cam.global_transform.basis.z
	assert_gt(fwd.x, 0.95, "looking out of the left window")


func test_invert_and_sensitivity_settings() -> void:
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.CAB)
	SettingsService.set_look_invert_y(true)
	cam.handle_look_input(_motion(0.0, -50.0))
	assert_lt(cam.look_pitch, 0.0, "inverted: mouse up looks down")
	cam.reset_look()
	SettingsService.set_look_invert_y(false)
	cam.handle_look_input(_motion(-100.0, 0.0))
	var normal: float = cam.look_yaw
	cam.reset_look()
	SettingsService.set_look_sensitivity(2.0)
	cam.handle_look_input(_motion(-100.0, 0.0))
	assert_almost_eq(cam.look_yaw, normal * 2.0, 1e-5, "sensitivity scales the turn")
	SettingsService.set_look_sensitivity(99.0)
	assert_eq(float(SettingsService.get_value("controls", "look_sensitivity")), SettingsService.LOOK_SENSITIVITY_MAX, "clamped")
	var on_disk: ConfigFile = ConfigFile.new()
	assert_eq(on_disk.load(SettingsService.path), OK)
	assert_eq(float(on_disk.get_value("controls", "look_sensitivity")), SettingsService.LOOK_SENSITIVITY_MAX, "saved")


func test_hold_mode_looks_only_with_the_right_button() -> void:
	assert_true(SettingsService.set_look_mode("hold"))
	assert_false(SettingsService.set_look_mode("sideways"), "unknown mode refused")
	assert_eq(ChaseCamera.look_mode, ChaseCamera.LookMode.HOLD)
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.CHASE)
	assert_false(cam.handle_look_input(_motion(-100.0, 0.0)), "button up: the mouse is free")
	assert_eq(cam.look_yaw, 0.0)
	assert_eq(DriveMouse.wanted(true, cam), Input.MOUSE_MODE_HIDDEN, "cursor hidden, not captured")
	assert_true(cam.handle_look_input(_rmb(true)))
	assert_eq(DriveMouse.wanted(true, cam), Input.MOUSE_MODE_CAPTURED, "captured while looking")
	cam.handle_look_input(_motion(-100.0, 0.0))
	assert_gt(cam.look_yaw, 0.0, "button held: the mouse looks")
	cam.handle_look_input(_rmb(false))
	for i: int in 60:
		cam._recenter(1.0 / 60.0)
	assert_lt(absf(cam.look_yaw), 0.01, "letting go springs the view back")


func test_recentres_after_a_pause_only_while_moving() -> void:
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.CHASE)
	cam.add_look(1.0, 0.0)
	for i: int in 180:
		cam._recenter(1.0 / 60.0)
	assert_almost_eq(cam.look_yaw, 1.0, 1e-5, "parked: the view stays where it was put")
	var body: RigidBody3D = cam.target as RigidBody3D
	body.freeze = false
	body.gravity_scale = 0.0
	body.linear_velocity = Vector3(0, 0, 10.0)
	cam.add_look(0.0, 0.0)   # fresh look input restarts the delay
	for i: int in 60:   # 1 s: still inside the recentre delay
		cam._recenter(1.0 / 60.0)
	assert_almost_eq(cam.look_yaw, 1.0, 1e-5, "no recentre before the delay")
	for i: int in 180:
		cam._recenter(1.0 / 60.0)
	assert_lt(absf(cam.look_yaw), 0.05, "moving: back to the road after the delay")


func test_chase_orbit_and_top_view() -> void:
	var base: Vector3 = Vector3(0, 5, -14)
	var side: Vector3 = ChaseCamera.orbit_offset(base, PI / 2.0, 0.0)
	assert_almost_eq(side.length(), base.length(), 1e-4, "orbit keeps the distance")
	assert_almost_eq(side.y, 5.0, 1e-4)
	assert_gt(absf(side.x), 13.0, "a quarter turn moves the camera beside the truck")
	var up: Vector3 = ChaseCamera.orbit_offset(base, 0.0, -0.5)
	assert_gt(up.y, base.y, "looking down raises the camera")
	assert_gt(ChaseCamera.orbit_offset(base, 0.0, 2.0).y, 0.999, "never below the truck")
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.TOP)
	assert_false(cam.mouse_looks(), "the top view does not look around")
	cam.add_look(1.0, 1.0)
	assert_eq(cam.look_yaw, 0.0)
	assert_eq(DriveMouse.wanted(true, cam), Input.MOUSE_MODE_HIDDEN)
	cam.mode = ChaseCamera.Mode.CHASE
	cam.add_look(0.5, 0.0)
	cam.cycle_mode()
	assert_eq(cam.look_yaw, 0.0, "changing camera resets the look")


func test_cursor_outside_driving_and_look_actions() -> void:
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.CHASE)
	assert_eq(DriveMouse.wanted(true, cam), Input.MOUSE_MODE_CAPTURED, "always mode: captured while driving")
	assert_eq(DriveMouse.wanted(false, cam), Input.MOUSE_MODE_VISIBLE, "menus get the cursor back")
	for a: StringName in [&"look_left", &"look_right", &"look_up", &"look_down", &"dismiss_toast"]:
		assert_true(InputMap.has_action(a), "%s registered" % a)
		assert_ne(InputSetup.key_for(a), KEY_NONE)
	Input.action_press(&"look_left")
	cam._axis_look(0.5)
	Input.action_release(&"look_left")
	assert_gt(cam.look_yaw, 0.0, "the look-left key turns left")


## E1 playtest: a full-screen Control (the app's screen host) swallowed
## every mouse event, so mouse look never reached _unhandled_input. Mouse
## look now reads _input (before the GUI), only while driving.
func test_mouse_look_gets_past_full_screen_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child_autofree(layer)
	var blocker: Control = Control.new()
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(blocker)
	var cam: ChaseCamera = _cam(ChaseCamera.Mode.CHASE)
	# A small relative: Viewport.push_input scales the event's coordinates by
	# the headless stretch transform (observed 20x), so a large relative wraps
	# the chase yaw past PI and flips its sign. -1 px still turns left after
	# scaling without wrapping; direction is covered in full by the direct
	# handle_look_input tests above.
	var ev: InputEventMouseMotion = _motion(-1.0, 0.0)
	ev.position = Vector2(100, 100)
	get_viewport().push_input(ev)
	assert_gt(cam.look_yaw, 0.0, "the mouse turns the view under a full-screen Control")
	cam.reset_look()
	cam.input_enabled = false   # pause menu, map, photo mode
	get_viewport().push_input(ev)
	assert_eq(cam.look_yaw, 0.0, "no look outside driving")


func test_screen_host_lets_the_mouse_through() -> void:
	var main: Node = (load("res://Game/App/main.tscn") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
	var host: Control = main.get_node("UiLayer/ScreenHost") as Control
	assert_eq(host.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the screen host never eats driving input")
	main.free()


func test_dismiss_key_closes_the_newest_toast() -> void:
	var stack: NotificationStack = (load("res://UI/Components/General/notification_stack.tscn") as PackedScene).instantiate() as NotificationStack
	add_child_autofree(stack)
	assert_false(stack.dismiss_newest(), "nothing to close")
	stack.push(&"UI_DEV_PUSH_TOAST", {}, StatusBadge.Status.INFO, 0.0)
	stack.push(&"HUD_DOCKED", {}, StatusBadge.Status.INFO, 0.0)
	await wait_process_frames(1)
	assert_true(stack.dismiss_newest())
	await wait_process_frames(2)
	var left: int = 0
	for c: Node in stack.get_children():
		if c is Toast and not c.is_queued_for_deletion():
			left += 1
	assert_eq(left, 1, "one toast closed, one left")
