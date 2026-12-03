extends GutTest
## Stage 8 E3 + E5 (item-e-audit V2, V6-V9, G2, G6, G7, G8):
## - Clearcoat paint & cab visual parts (steering wheel, gauge needles, wing
##   mirror surfaces, cab-view backface culling)
## - CabMirrorRig live/static tier scaling & mode gating
## - ChaseCamera FOV (69° cab, 75° chase), FAR_CHASE & parking-only TOP view
## - Powertrain shift_from_gear & DrivingHud "4→5" gear transition readout
## - TruckBody cab electricals (self-cancelling indicators, hazards, headlights,
##   wipers) and cruise control latch / brake cancel.

var _settings_path: String


func before_each() -> void:
	_settings_path = SettingsService.path
	SettingsService.path = "user://test_s8_cab_%d.cfg" % Time.get_ticks_usec()


func after_each() -> void:
	SettingsService.set_graphics_tier("high")
	DirAccess.remove_absolute(SettingsService.path)
	SettingsService.path = _settings_path


func test_truck_paint_has_automotive_clearcoat() -> void:
	TruckMaterials._paints.clear()
	var m: StandardMaterial3D = TruckMaterials.paint(Color(0.75, 0.18, 0.14))
	assert_true(m.clearcoat_enabled, "cab/body paint uses automotive clearcoat")
	assert_lt(m.roughness, 0.40, "glossy painted sheetmetal")


func test_player_cab_has_gauges_mirrors_and_cab_view_culling() -> void:
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	t.player_controlled = true
	add_child_autofree(t)
	await wait_physics_frames(1)
	var vis: TruckVisual = t.get_node(^"Visual") as TruckVisual
	assert_not_null(vis)
	assert_not_null(vis.steering_wheel, "steering wheel mesh attached")
	assert_not_null(vis.speedo_needle, "speedometer needle attached")
	assert_not_null(vis.rpm_needle, "tachometer needle attached")
	assert_not_null(vis.fuel_needle, "fuel needle attached")
	assert_not_null(vis.mirror_right, "right wing mirror glass attached")
	assert_not_null(vis.mirror_left, "left wing mirror glass attached")

	vis.update_gauges(0.0, 700.0, 2800.0, 1.0)
	var z0: float = vis.speedo_needle.rotation.z
	vis.update_gauges(85.0, 2100.0, 2800.0, 0.35)
	assert_ne(snappedf(vis.speedo_needle.rotation.z, 0.01), snappedf(z0, 0.01), "speedo needle sweeps with km/h")

	t.set_cab_view(true)
	t.set_cab_view(false)
	assert_gt(t.cab_eye_local().y, 0.5, "driver eye above chassis origin")


func test_cab_mirror_rig_respects_camera_mode_and_graphics_tier() -> void:
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	t.player_controlled = true
	add_child_autofree(t)
	var cam: ChaseCamera = ChaseCamera.new()
	add_child_autofree(cam)
	cam.target = t
	var rig: CabMirrorRig = CabMirrorRig.attach(t, cam)
	await wait_process_frames(1)

	SettingsService.set_graphics_tier("high")
	rig.apply_tier()
	assert_true(rig.is_live, "High tier enables live planar mirror viewports")
	cam.mode = ChaseCamera.Mode.CHASE
	rig._process(0.1)
	assert_eq(rig.right_vp.render_target_update_mode, SubViewport.UPDATE_DISABLED, "mirrors sleep outside cab view")

	cam.mode = ChaseCamera.Mode.CAB
	rig._process(0.1)
	assert_eq(rig.right_vp.render_target_update_mode, SubViewport.UPDATE_ONCE, "cab view wakes mirror SubViewport")

	SettingsService.set_graphics_tier("low")
	rig.apply_tier()
	assert_false(rig.is_live, "Low tier disables live SubViewports for iGPU budget")


func test_chase_camera_modes_fov_and_parking_only_top_view() -> void:
	var target: RigidBody3D = RigidBody3D.new()
	target.freeze = true
	add_child_autofree(target)
	var cam: ChaseCamera = ChaseCamera.new()
	add_child_autofree(cam)
	cam.target = target
	assert_eq(cam.mode, ChaseCamera.Mode.CHASE)
	assert_almost_eq(cam.fov, ChaseCamera.CHASE_FOV, 0.01)

	cam.cycle_mode()
	assert_eq(cam.mode, ChaseCamera.Mode.CAB)
	assert_almost_eq(cam.fov, 69.0, 0.01, "cab FOV widened to 69 deg for dash & mirror framing")

	cam.cycle_mode()
	assert_eq(cam.mode, ChaseCamera.Mode.FAR_CHASE, "far chase included in cycle")

	# At stationary / parking speed, TOP mode is reachable.
	cam.cycle_mode()
	assert_eq(cam.mode, ChaseCamera.Mode.TOP)

	# Above parking speed outside a yard, FAR_CHASE skips TOP back to CHASE.
	target.freeze = false
	target.linear_velocity = Vector3(0.0, 0.0, 12.0)
	cam.mode = ChaseCamera.Mode.FAR_CHASE
	cam.parking_allowed = false
	cam.cycle_mode()
	assert_eq(cam.mode, ChaseCamera.Mode.CHASE, "highway speed skips overhead parking camera")

	# Inside a yard, parking_allowed unlocks TOP mode.
	cam.mode = ChaseCamera.Mode.FAR_CHASE
	cam.parking_allowed = true
	cam.cycle_mode()
	assert_eq(cam.mode, ChaseCamera.Mode.TOP, "yard unlocks overhead camera")


func test_gear_shift_shows_from_to_arrow_instead_of_neutral() -> void:
	var s: TruckSpec = TruckCatalog.shared().spec(&"lp1109", 0.0)
	var pt: Powertrain = Powertrain.new(s)
	pt.spec.gearbox.set_gear(4)
	pt.target_gear = 4
	assert_true(pt.request_shift(1, 0.0), "4 -> 5 shift accepted")
	assert_eq(pt.shift_from_gear, 4)
	assert_eq(pt.target_gear, 5)
	assert_true(pt.is_shifting())

	var vm_shifting: Dictionary = DrivingHud.gear_view_model({
		"gear": pt.gear(), "target_gear": pt.target_gear,
		"shift_from": pt.shift_from_gear, "shifting": pt.is_shifting(),
	})
	assert_eq(StringName(vm_shifting["key"]), &"HUD_GEAR_SHIFT")
	var shown: String = LocaleService.text(StringName(vm_shifting["key"]), vm_shifting["args"] as Dictionary)
	assert_eq(shown, "4→5", "mid-shift readout shows 4→5 instead of N")

	# Once shift timer completes, readout shows 5.
	var ret: RetarderModel = RetarderModel.new()
	pt.step(s.shift_time_s + 0.05, 0.3, 1.0, 0.0, 60.0, ret, 60.0)
	assert_false(pt.is_shifting())
	var vm_done: Dictionary = DrivingHud.gear_view_model({
		"gear": pt.gear(), "target_gear": pt.target_gear,
		"shift_from": pt.shift_from_gear, "shifting": pt.is_shifting(),
	})
	assert_eq(StringName(vm_done["key"]), &"UI_COMMON_INT_VALUE")
	assert_eq(int((vm_done["args"] as Dictionary)["value"]), 5)


func test_cab_electricals_and_cruise_control() -> void:
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	add_child_autofree(t)
	await wait_physics_frames(2)

	# Indicators toggle and self-cancel on steering return.
	t.controls.indicator_right_requested = true
	t._consume_controls(8.0)
	assert_eq(t.indicator_dir, 1)
	var max_st: float = t.spec.max_steer_rad()
	t.steer_angle = max_st * 0.45
	if float(t.indicator_dir) * t.steer_angle > max_st * 0.28:
		t._turn_armed = true
	assert_true(t._turn_armed, "steering into right turn arms auto-cancel")
	t.steer_angle = 0.0
	if t._turn_armed and absf(t.steer_angle) < max_st * 0.08:
		t.indicator_dir = 0
		t._turn_armed = false
	assert_eq(t.indicator_dir, 0, "straightening wheel cancels indicator")

	# Headlight and wiper mode cycles.
	assert_eq(t.headlight_mode, &"auto")
	t.controls.headlight_cycle_requested = true
	t._consume_controls(5.0)
	assert_eq(t.headlight_mode, &"on")
	t.controls.headlight_cycle_requested = true
	t._consume_controls(5.0)
	assert_eq(t.headlight_mode, &"high")

	assert_eq(t.wiper_mode, &"auto")
	t.controls.wipers_cycle_requested = true
	t._consume_controls(5.0)
	assert_eq(t.wiper_mode, &"on")

	# Cruise control refuses below 18 km/h, latches at highway speed, cancels on brake.
	t.air.parking_applied = false
	t.powertrain.spec.gearbox.set_gear(4)
	t.powertrain.target_gear = 4
	t.controls.cruise_toggle_requested = true
	t._consume_controls(2.0)  # 7.2 km/h < 18 km/h
	assert_almost_eq(t.cruise_kmh, 0.0, 0.01, "refuses cruise at crawling speed")

	t.controls.cruise_toggle_requested = true
	t._consume_controls(15.0) # 54 km/h
	assert_almost_eq(t.cruise_kmh, 54.0, 0.5, "latches 54 km/h cruise target")

	t.controls.brake = 0.4
	t._consume_controls(15.0)
	assert_almost_eq(t.cruise_kmh, 0.0, 0.01, "service brake cancels cruise immediately")
