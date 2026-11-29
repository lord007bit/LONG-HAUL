extends GutTest
## Stage 3 fifth wheel (vehicles-physics §4): coupling tolerances, the
## Generic6DOF kingpin joint under tow, and uncoupling rules, on the real
## TruckBody / TrailerBody with Jolt.

const HZ: int = 120

var _root: Node3D


func before_each() -> void:
	_root = Node3D.new()
	add_child_autofree(_root)
	var ground: StaticBody3D = StaticBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(400, 2, 1200)
	cs.shape = box
	cs.position = Vector3(0, -1, 500)
	ground.add_child(cs)
	_root.add_child(ground)


func _tractor() -> TruckBody:
	var t: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"vh4038", 0.0))
	t.auto_shift = true
	t.analog_steer = true
	t.position = Vector3(0, WheelRig.ORIGIN_HEIGHT + 0.1, 0)
	_root.add_child(t)
	return t


func _parked_trailer(t: TruckBody) -> TrailerBody:
	var cat: TruckCatalog = TruckCatalog.shared()
	var ts: TrailerSpec = TrailerSpec.from_dict(cat.trailer(&"flatbed_40ft"), 0.0)
	ts.payload_kg = ts.legal_payload_kg(t.spec.design_kingpin_kg()) * 0.5
	var tr: TrailerBody = TrailerBody.new(ts)
	tr.position = Vector3(0, WheelRig.ORIGIN_HEIGHT + 0.1, -10.0)
	_root.add_child(tr)
	tr.align_to_tractor(t)
	return tr


func test_parked_trailer_on_its_legs_is_within_coupling_tolerance() -> void:
	var t: TruckBody = _tractor()
	await wait_physics_frames(2)
	var tr: TrailerBody = _parked_trailer(t)
	await wait_physics_frames(HZ)              # settle: trailer front on its landing legs
	assert_false(tr.coupled)
	assert_eq(t.coupling_problem(tr), &"", "legs hold the kingpin at fifth-wheel height (Δy %.2f m)"
		% (t.global_transform.basis.inverse() * (tr.kingpin_global() - t.fifth_wheel_global())).y)


func test_coupling_tolerances_reject_misalignment() -> void:
	var t: TruckBody = _tractor()
	await wait_physics_frames(2)
	var tr: TrailerBody = _parked_trailer(t)
	await wait_physics_frames(2)
	var home: Transform3D = tr.global_transform
	tr.global_position = home.origin + t.global_basis.x * (TruckBody.COUPLE_LATERAL_TOL_M + 0.2)
	assert_eq(t.coupling_problem(tr), &"position", "kingpin beside the jaws")
	tr.global_transform = home
	tr.global_position = home.origin + Vector3.UP * (TruckBody.COUPLE_HEIGHT_TOL_M + 0.1)
	assert_eq(t.coupling_problem(tr), &"height", "trailer too high for the plate")
	tr.global_transform = home
	var pin: Vector3 = tr.kingpin_global()
	var rot: Transform3D = Transform3D(Basis(Vector3.UP, TruckBody.COUPLE_YAW_TOL_RAD + 0.15), Vector3.ZERO)
	tr.global_transform = Transform3D(rot.basis * home.basis, pin + rot.basis * (home.origin - pin))
	assert_eq(t.coupling_problem(tr), &"angle", "trailer swung beyond the yaw tolerance")
	tr.global_transform = home
	assert_eq(t.coupling_problem(tr), &"")
	var rigid: TruckBody = TruckBody.new(TruckCatalog.shared().spec(&"lp1109", 0.0))
	rigid.position = Vector3(20, WheelRig.ORIGIN_HEIGHT + 0.1, 0)
	_root.add_child(rigid)
	assert_eq(rigid.coupling_problem(tr), &"not_tractor")


func test_couple_tow_and_uncouple() -> void:
	var t: TruckBody = _tractor()
	await wait_physics_frames(2)
	var tr: TrailerBody = _parked_trailer(t)
	await wait_physics_frames(HZ / 2)
	assert_true(t.try_couple_nearest(), "couples when aligned")
	assert_eq(t.trailer, tr)
	assert_true(tr.coupled)
	t.air.parking_applied = false
	t.controls.throttle = 0.8
	var max_gap: float = 0.0
	for _i: int in 10 * HZ:
		await wait_physics_frames(1)
		max_gap = maxf(max_gap, tr.kingpin_global().distance_to(t.fifth_wheel_global()))
	assert_gt(tr.linear_velocity.length() * 3.6, 10.0, "trailer is towed (%.1f km/h)" % (tr.linear_velocity.length() * 3.6))
	assert_lt(max_gap, 0.10, "kingpin stays in the jaws under tow (max gap %.3f m)" % max_gap)
	assert_lt(absf(rad_to_deg(t.articulation_rad())), 3.0, "straight tow, straight trailer")
	assert_false(t.uncouple(), "no uncoupling on the move")
	t.controls.throttle = 0.0
	t.controls.brake = 0.8
	for _i: int in 12 * HZ:
		await wait_physics_frames(1)
		if absf(t.speed_ms()) < 0.05:
			break
	assert_true(t.uncouple(), "uncouples at rest")
	assert_null(t.trailer)
	assert_false(tr.coupled)
	assert_eq(tr.brake_spring, 1.0, "trailer spring brakes hold it once uncoupled")
