extends GutTest
## Verification area (Stage 1 deliverable 8) at runtime, headless: the truck
## settles on the track, crosses the speed-breaker upright, reads the wet
## surface tag, climbs the ghat and triggers the docking zone. Each check
## repositions the truck with reset_to() so the test runs in seconds.

var area: VerificationArea


func before_each() -> void:
	area = VerificationArea.new(VerificationArea.Model.CUSTOM_RIGID_BODY)
	add_child_autofree(area)
	area.truck.set(&"player_controlled", false)


func _controls() -> TruckControls:
	return area.truck.get(&"controls") as TruckControls


func _place(z: float, x: float = 3.0) -> void:
	area.truck.call(&"reset_to", Transform3D(Basis.IDENTITY, Vector3(x, 1.3, z)))


func test_truck_settles_on_track() -> void:
	await wait_seconds(1.5)
	var y: float = area.truck.global_position.y
	assert_between(y, 0.6, 1.4, "rests on its suspension (y=%.2f)" % y)
	assert_lt(absf(float(area.truck.call(&"speed_ms"))), 0.3)


func test_speed_breaker_crossed_upright() -> void:
	_place(40.0)
	await wait_seconds(1.0)
	_controls().throttle = 1.0
	await wait_until(func() -> bool: return area.truck.global_position.z > 68.0, 12.0)
	assert_gt(area.truck.global_position.z, 68.0, "crossed the breaker at z=60")
	assert_gt(area.truck.global_basis.y.dot(Vector3.UP), 0.95, "upright")


func test_wet_patch_surface_reaches_tyres() -> void:
	_place(140.0)
	await wait_seconds(1.0)
	assert_eq(StringName((area.truck.call(&"telemetry") as Dictionary)["surface"]), &"asphalt_wet")


func test_ghat_climb_gains_height() -> void:
	_place(352.0)
	await wait_seconds(1.0)
	var y0: float = area.truck.global_position.y
	_controls().throttle = 1.0
	await wait_seconds(5.0)
	assert_gt(area.truck.global_position.y - y0, 0.3, "climbing the 6 % ghat")


func test_docking_zone_emits_docked() -> void:
	watch_signals(area)
	_place(13.0, -40.0)
	await wait_seconds(2.0)
	assert_signal_emitted(area, "docked")


func test_vehicle_body_model_drives() -> void:
	area.switch_model()
	area.truck.set(&"player_controlled", false)
	await wait_seconds(1.0)
	_controls().throttle = 1.0
	await wait_seconds(3.0)
	assert_gt(float(area.truck.call(&"speed_ms")) * 3.6, 10.0, "VehicleBody3D baseline accelerates")
