extends GutTest
## Stage 1 runtime probes (godot-api-reference-strategy §4): engine version
## lock, project configuration, Jolt joints for the future fifth wheel, and
## Devanagari shaping with the shipped fonts. Results feed .skills/godot-4.7.2-api.


func test_engine_version_is_locked_to_4_7_2_stable() -> void:
	var v: Dictionary = Engine.get_version_info()
	assert_eq([int(v["major"]), int(v["minor"]), int(v["patch"])], [4, 7, 2])
	assert_eq(String(v["status"]), "stable")


func test_project_configuration() -> void:
	assert_eq(String(ProjectSettings.get_setting("physics/3d/physics_engine")), "Jolt Physics")
	assert_eq(int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")), 120)
	assert_true(bool(ProjectSettings.get_setting("physics/common/physics_interpolation")))
	assert_eq(String(ProjectSettings.get_setting("rendering/renderer/rendering_method")), "forward_plus")
	assert_eq(String(ProjectSettings.get_setting("internationalization/locale/fallback")), "en")


func _body(pos: Vector3, frozen: bool) -> RigidBody3D:
	var b: RigidBody3D = RigidBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(2.0, 1.0, 4.0)
	cs.shape = box
	b.add_child(cs)
	b.position = pos
	b.mass = 8000.0
	b.gravity_scale = 0.0
	b.freeze = frozen
	b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.collision_layer = 0          # bodies must not collide with each other
	b.collision_mask = 0
	return b


## Fifth-wheel design (vehicles-physics §4): Generic6DOFJoint3D at the
## kingpin, linear axes locked, yaw free, pitch limited.
func test_jolt_generic6dof_fifth_wheel() -> void:
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var tractor: RigidBody3D = _body(Vector3(0, 2, 0), true)
	var trailer: RigidBody3D = _body(Vector3(0, 2, -4), false)
	root.add_child(tractor)
	root.add_child(trailer)
	var j: Generic6DOFJoint3D = Generic6DOFJoint3D.new()
	j.position = Vector3(0, 2, -2)      # kingpin
	root.add_child(j)
	j.node_a = j.get_path_to(tractor)
	j.node_b = j.get_path_to(trailer)
	j.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)                 # yaw free
	j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, deg_to_rad(-6.0))     # pitch ±6°
	j.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, deg_to_rad(6.0))
	await wait_physics_frames(2)
	trailer.angular_velocity = Vector3(0.0, 1.0, 0.0)
	await wait_physics_frames(120)
	# Free yaw about the kingpin conserves angular momentum: spin about the
	# trailer's own CoG becomes rotation about the pin (parallel-axis theorem),
	# ω = I_cg / (I_cg + m·d²) = 13 333 / (13 333 + 8000·2²) ≈ 0.294 rad/s.
	var i_cg: float = 8000.0 * (2.0 * 2.0 + 4.0 * 4.0) / 12.0
	var expected_w: float = i_cg / (i_cg + 8000.0 * 4.0)
	assert_almost_eq(trailer.angular_velocity.y, expected_w, 0.02, "yaw is unconstrained (ω=%.3f)" % trailer.angular_velocity.y)
	var yaw: float = absf(trailer.global_basis.get_euler().y)
	assert_gt(yaw, 0.25, "keeps yawing (%.2f rad after 1 s)" % yaw)
	var pin_b: Vector3 = trailer.global_transform * Vector3(0, 0, 2)
	assert_lt(pin_b.distance_to(Vector3(0, 2, -2)), 0.05, "kingpin stays coupled")
	trailer.angular_velocity = Vector3(2.0, 0.0, 0.0)
	await wait_physics_frames(60)
	var up_dot: float = trailer.global_basis.y.dot(Vector3.UP)
	assert_gt(up_dot, cos(deg_to_rad(10.0)), "pitch held near the ±6° limit")
	assert_eq(PhysicsServer3D.joint_get_type(j.get_rid()), PhysicsServer3D.JOINT_TYPE_6DOF)


func test_jolt_cone_twist_joint_holds_anchor() -> void:
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	var a: RigidBody3D = _body(Vector3(10, 2, 0), true)
	var b: RigidBody3D = _body(Vector3(10, 2, -4), false)
	root.add_child(a)
	root.add_child(b)
	var j: ConeTwistJoint3D = ConeTwistJoint3D.new()
	j.position = Vector3(10, 2, -2)
	root.add_child(j)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	await wait_physics_frames(2)
	b.linear_velocity = Vector3(3, 0, 0)
	await wait_physics_frames(60)
	assert_lt((b.global_transform * Vector3(0, 0, 2)).distance_to(Vector3(10, 2, -2)), 0.05)


## Devanagari typography fixture (localization-architecture §6). The string is
## a glyph/shaping test of conjuncts and digits, not a translation.
func test_devanagari_shaping_with_fallback_font() -> void:
	var ts: TextServer = TextServerManager.get_primary_interface()
	assert_true(ts.has_feature(TextServer.FEATURE_SHAPING), "complex shaping available (%s)" % ts.get_name())
	var font: Font = ThemeDB.get_project_theme().default_font if ThemeDB.get_project_theme() != null else null
	assert_not_null(font, "project theme default font")
	if font == null:
		return
	var sample: String = "क्ष त्र ज्ञ श्र द्ध र्क ०१२३"    # loc-ok: glyph fixture, not player text
	var line: TextLine = TextLine.new()
	line.add_string(sample, font, 24)
	var glyphs: Array[Dictionary] = ts.shaped_text_get_glyphs(line.get_rid())
	var missing: int = 0
	for g: Dictionary in glyphs:
		if int(g["index"]) == 0 and String.chr(sample.unicode_at(int(g["start"]))) != " ":
			missing += 1
	assert_eq(missing, 0, "every Devanagari cluster has a glyph via the fallback chain")
	assert_gt(line.get_line_width(), 0.0)
	# Conjunct shaping merges code points: fewer glyphs than code points.
	assert_lt(glyphs.size(), sample.length(), "conjuncts shaped (%d glyphs / %d code points)" % [glyphs.size(), sample.length()])


## SubViewport (SUBVIEWPORT_API): own World3D, update modes and a texture are
## available headless. Pixel output is NOT verifiable with the dummy renderer.
func test_subviewport_own_world_and_texture() -> void:
	var sv: SubViewport = SubViewport.new()
	sv.size = Vector2i(256, 128)
	sv.own_world_3d = true
	sv.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child_autofree(sv)
	var cam: Camera3D = Camera3D.new()
	sv.add_child(cam)
	await wait_process_frames(2)
	assert_ne(sv.world_3d, get_tree().root.world_3d, "own_world_3d isolates the 3D world")
	var tex: ViewportTexture = sv.get_texture()
	assert_not_null(tex)
	assert_eq(tex.get_size(), Vector2(256, 128))
	assert_eq(sv.get_camera_3d(), cam)


## Simulated input (INPUT_API): parse_input_event drives InputMap actions the
## same way a device does; used by UI and vehicle input tests.
func test_parse_input_event_drives_actions() -> void:
	InputSetup.register_defaults()
	var ev: InputEventKey = InputEventKey.new()
	ev.physical_keycode = InputSetup.key_for(&"accelerate")
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await wait_process_frames(1)
	assert_true(Input.is_action_pressed(&"accelerate"))
	assert_almost_eq(Input.get_action_strength(&"accelerate"), 1.0, 0.001)
	ev = ev.duplicate() as InputEventKey
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await wait_process_frames(1)
	assert_false(Input.is_action_pressed(&"accelerate"))
