extends SceneTree
## Stage 1 physics spike benchmark (vehicles-physics §3.1, §9): custom
## RigidBody3D truck (TruckBody) vs Godot's VehicleBody3D (VehicleBodyTruck)
## on identical ground with the identical powertrain, springs, brakes, drag and
## scripted inputs. Headless with a fixed timestep so results do not depend on
## wall-clock speed:
##   godot --headless --path game --fixed-fps 120 -s res://Tests/Bench/vehicle_bench.gd
## Writes $BENCH_OUT (default <repo>/.test-out/vehicle_bench.json).
##
## Scenarios
##   accel_brake: settle 1 s → full throttle (auto-shift) to 60 km/h → release,
##                full service brake to standstill with the §9 0.4 s lag (in
##                the air-brake model for TruckBody, scripted for the baseline).
##   grade6:      start on a flat apron, full throttle up a 6 % ramp for 80 s;
##                steady speed = mean of the last 10 s (§9 gradeability row).
## Every run starts from the physics-frame callback (identical context), and
## dry runs are repeated in-process to check bitwise repeatability.

const TICKS_PER_S: int = 120
const PHASE_ACCEL_MAX_S: float = 90.0
const MAX_BRAKE_S: float = 20.0
const GRADE: float = 0.06
const GRADE_RUN_S: float = 80.0
const GRADE_AVG_S: float = 10.0

# §9 targets, verbatim (never loosened; failures are calibration findings).
const BRAKE_DRY_M: float = 35.0
const BRAKE_WET_M: float = 50.0
const BRAKE_TOL: float = 0.15
const GRADE_LOADED_MIN_KMH: float = 18.0
const GRADE_LOADED_MAX_KMH: float = 24.0
const GRADE_EMPTY_RATIO_MIN: float = 2.5
const TICK_BUDGET_US: float = 1000.0

var results: Dictionary = {}
var _queue: Array[Dictionary] = []
var _current: Dictionary = {}
var _world: Node3D
var _truck: Node3D
var _phase: StringName = &""
var _phase_tick: int = 0
var _rec: Dictionary = {}
# Packed arrays are value types: appending to one read out of a Dictionary
# appends to a copy (the first bench version recorded nothing). Keep members.
var _speed_trace: PackedFloat64Array = PackedFloat64Array()
var _script_usec: PackedInt64Array = PackedInt64Array()
var _traces: Dictionary = {}
var _pending_start: bool = true


func _initialize() -> void:
	Engine.physics_ticks_per_second = TICKS_PER_S
	Engine.max_physics_steps_per_frame = 1
	for model: StringName in [&"custom_rigid", &"vehicle_body"]:
		# lp1109: starter truck, 2 axles, 7.6 t. validation_28t: loaded 3-axle
		# §9 reference vehicle that the braking/gradeability targets refer to.
		for vehicle: StringName in [&"lp1109", &"validation_28t"]:
			for run: int in 2:
				_queue.append(_job(&"accel_brake", model, vehicle, &"asphalt_dry", run, -1.0))
			_queue.append(_job(&"accel_brake", model, vehicle, &"asphalt_wet", 0, -1.0))
		_queue.append(_job(&"grade6", model, &"validation_28t", &"asphalt_dry", 0, -1.0))
		_queue.append(_job(&"grade6", model, &"validation_28t_empty", &"asphalt_dry", 0, 0.0))
	# D-16: the chosen custom model with ABS on wet (VehicleBody3D has no ABS hook).
	_queue.append(_job(&"accel_brake", &"custom_rigid", &"validation_28t_abs", &"asphalt_wet", 0, -1.0))
	physics_frame.connect(_on_physics)


func _job(scenario: StringName, model: StringName, vehicle: StringName, surface: StringName, run: int, payload: float) -> Dictionary:
	return {"scenario": scenario, "model": model, "vehicle": vehicle, "surface": surface, "run": run, "payload": payload}


func _spec_for(job: Dictionary) -> TruckSpec:
	match StringName(job["vehicle"]):
		&"validation_28t":
			return TruckSpec.validation_28t()
		&"validation_28t_empty":
			return TruckSpec.validation_28t(0.0)
		&"validation_28t_abs":
			var abs_spec: TruckSpec = TruckSpec.validation_28t()
			abs_spec.has_abs = true
			return abs_spec
		_:
			return TruckSpec.sahyadri_lp1109(3000.0)


func _make_truck(job: Dictionary) -> Node3D:
	var spec: TruckSpec = _spec_for(job)
	if StringName(job["model"]) == &"custom_rigid":
		var t: TruckBody = TruckBody.new(spec)
		t.auto_shift = true
		return t
	var v: VehicleBodyTruck = VehicleBodyTruck.new(spec)
	v.auto_shift = true
	return v


func _key(job: Dictionary) -> String:
	return "%s/%s/%s/%s/run%d" % [job["scenario"], job["model"], job["vehicle"], job["surface"], job["run"]]


func _start_next() -> void:
	if _world != null:
		_world.free()          # immediate: no overlap with the next run's world
		_world = null
		_truck = null
	if _queue.is_empty():
		_finish()
		return
	_current = _queue.pop_front()
	_world = Node3D.new()
	root.add_child(_world)
	var start: Vector3 = Vector3(0, 1.3, 0)
	if StringName(_current["scenario"]) == &"grade6":
		TestTrackBuilder.build_ramp(_world, -60.0, 60.0, 0.0, 0.0)
		TestTrackBuilder.build_ramp(_world, 0.0, 1800.0, GRADE, 0.0)
		start = Vector3(0, 1.3, -40.0)
	else:
		TestTrackBuilder.build_flat(_world, 2500.0)
	if StringName(_current["surface"]) != &"asphalt_dry":
		for c: Node in _world.get_children():
			c.set_meta(&"surface", _current["surface"])
	_truck = _make_truck(_current)
	_truck.transform = Transform3D(Basis.IDENTITY, start)
	_world.add_child(_truck)
	_phase = &"settle"
	_phase_tick = 0
	_speed_trace = PackedFloat64Array()
	_script_usec = PackedInt64Array()
	_rec = {"t_0_40": -1.0, "v_max_kmh": 0.0, "brake_start_z": 0.0, "brake_dist_m": -1.0,
		"brake_from_kmh": 0.0, "pos_hash": "", "grade_sum": 0.0, "grade_n": 0}


func _controls() -> TruckControls:
	return _truck.get(&"controls") as TruckControls


func _speed_kmh() -> float:
	return float(_truck.call(&"speed_ms")) * 3.6


func _on_physics() -> void:
	if _pending_start:
		_pending_start = false
		_start_next()
		return
	if _truck == null or not _truck.is_inside_tree():
		return
	_phase_tick += 1
	var c: TruckControls = _controls()
	var v: float = _speed_kmh()
	_speed_trace.append(v)
	_script_usec.append(int(_truck.get(&"last_script_usec")))
	if _phase == &"settle":
		if _phase_tick >= TICKS_PER_S:
			_phase = &"accel" if StringName(_current["scenario"]) == &"accel_brake" else &"climb"
			_phase_tick = 0
		return
	if _phase == &"climb":
		c.throttle = 1.0
		c.brake = 0.0
		if _phase_tick > int((GRADE_RUN_S - GRADE_AVG_S) * TICKS_PER_S):
			_rec["grade_sum"] = float(_rec["grade_sum"]) + v
			_rec["grade_n"] = int(_rec["grade_n"]) + 1
		if _phase_tick >= int(GRADE_RUN_S * TICKS_PER_S):
			_end_run()
		return
	if _phase == &"accel":
		c.throttle = 1.0
		c.brake = 0.0
		_rec["v_max_kmh"] = maxf(float(_rec["v_max_kmh"]), v)
		if float(_rec["t_0_40"]) < 0.0 and v >= 40.0:
			_rec["t_0_40"] = _phase_tick / float(TICKS_PER_S)
		if v >= 60.0 or _phase_tick >= int(PHASE_ACCEL_MAX_S * TICKS_PER_S):
			_phase = &"brake"
			_phase_tick = 0
			_rec["brake_from_kmh"] = v
			_rec["brake_start_z"] = _truck.global_position.z
		return
	if _phase == &"brake":
		c.throttle = 0.0
		# §9 lag 0.4 s: TruckBody models it in AirBrakeSystem (dead time +
		# first-order apply = 0.4 s equivalent); the VehicleBody3D baseline has
		# no actuation model, so its pedal is delayed by the script.
		var scripted_lag: bool = StringName(_current["model"]) != &"custom_rigid"
		c.brake = 0.0 if (scripted_lag and _phase_tick < int(0.4 * TICKS_PER_S)) else 1.0
		if (absf(v) < 0.3 and _phase_tick > int(0.5 * TICKS_PER_S)) or _phase_tick >= int(MAX_BRAKE_S * TICKS_PER_S):
			_rec["brake_dist_m"] = _truck.global_position.z - float(_rec["brake_start_z"])
			_end_run()


func _end_run() -> void:
	_rec["pos_hash"] = var_to_str(_truck.global_transform).sha256_text()
	_record()
	_start_next()


func _record() -> void:
	var sorted: Array = Array(_script_usec)
	sorted.sort()
	var sum: int = 0
	for u: int in _script_usec:
		sum += u
	var key: String = _key(_current)
	var r: Dictionary = {
		"ticks": _script_usec.size(),
		"script_us_mean": snappedf(float(sum) / maxf(_script_usec.size(), 1), 0.1),
		"script_us_p95": sorted[int(sorted.size() * 0.95)] if not sorted.is_empty() else 0,
		"script_us_max": sorted.back() if not sorted.is_empty() else 0,
		"speed_trace_sha256": _speed_trace.to_byte_array().hex_encode().sha256_text(),
		"final_pose_sha256": _rec["pos_hash"],
	}
	if StringName(_current["scenario"]) == &"accel_brake":
		r["t_0_40_s"] = snappedf(float(_rec["t_0_40"]), 0.001)
		r["brake_from_kmh"] = snappedf(float(_rec["brake_from_kmh"]), 0.01)
		r["brake_dist_m"] = snappedf(float(_rec["brake_dist_m"]), 0.01)
	else:
		r["steady_kmh"] = snappedf(float(_rec["grade_sum"]) / maxf(int(_rec["grade_n"]), 1), 0.01)
	results[key] = r
	_traces[key] = _speed_trace
	print("BENCH %s %s" % [key, JSON.stringify(r)])


func _verdict(ok: bool) -> String:
	return "PASS" if ok else "FAIL"


func _finish() -> void:
	var verdicts: Dictionary = {}
	for model: String in ["custom_rigid", "vehicle_body"]:
		# Repeatability (same process) for each repeated configuration.
		for vehicle: String in ["lp1109", "validation_28t"]:
			var base: String = "accel_brake/%s/%s/asphalt_dry/" % [model, vehicle]
			var ta: PackedFloat64Array = _traces.get(base + "run0", PackedFloat64Array())
			var tb: PackedFloat64Array = _traces.get(base + "run1", PackedFloat64Array())
			var first: int = -1
			var max_dv: float = 0.0
			for i: int in mini(ta.size(), tb.size()):
				if ta[i] != tb[i]:
					if first < 0:
						first = i
					max_dv = maxf(max_dv, absf(ta[i] - tb[i]))
			var same: bool = not ta.is_empty() and ta.size() == tb.size() and first < 0 \
				and (results[base + "run0"] as Dictionary)["final_pose_sha256"] == (results[base + "run1"] as Dictionary)["final_pose_sha256"]
			results["repeat/%s/%s" % [model, vehicle]] = {"bitwise_identical": same, "first_divergent_tick": first, "max_divergence_kmh": max_dv}
			verdicts["%s/determinism_in_process/%s" % [model, vehicle]] = _verdict(same)
		# §9 braking (loaded reference vehicle).
		var dry: float = float((results.get("accel_brake/%s/validation_28t/asphalt_dry/run0" % model, {}) as Dictionary).get("brake_dist_m", -1.0))
		var wet: float = float((results.get("accel_brake/%s/validation_28t/asphalt_wet/run0" % model, {}) as Dictionary).get("brake_dist_m", -1.0))
		verdicts["%s/brake_dry_35m" % model] = "%s (%.1f m)" % [_verdict(absf(dry - BRAKE_DRY_M) <= BRAKE_DRY_M * BRAKE_TOL), dry]
		verdicts["%s/brake_wet_50m" % model] = "%s (%.1f m)" % [_verdict(absf(wet - BRAKE_WET_M) <= BRAKE_WET_M * BRAKE_TOL), wet]
		# §9 gradeability.
		var loaded: float = float((results.get("grade6/%s/validation_28t/asphalt_dry/run0" % model, {}) as Dictionary).get("steady_kmh", 0.0))
		var empty: float = float((results.get("grade6/%s/validation_28t_empty/asphalt_dry/run0" % model, {}) as Dictionary).get("steady_kmh", 0.0))
		verdicts["%s/grade6_loaded_18_24" % model] = "%s (%.1f km/h)" % [_verdict(loaded >= GRADE_LOADED_MIN_KMH and loaded <= GRADE_LOADED_MAX_KMH), loaded]
		verdicts["%s/grade6_empty_ratio_2.5" % model] = "%s (%.2f×)" % [_verdict(loaded > 0.0 and empty / loaded >= GRADE_EMPTY_RATIO_MIN), empty / maxf(loaded, 0.001)]
		# Script cost per 120 Hz tick (worst p95 over all runs of the model).
		var worst: int = 0
		for k: String in results:
			if k.contains("/%s/" % model) and results[k] is Dictionary and (results[k] as Dictionary).has("script_us_p95"):
				worst = maxi(worst, int((results[k] as Dictionary)["script_us_p95"]))
		verdicts["%s/tick_cost_p95_le_1ms" % model] = "%s (%d µs)" % [_verdict(worst <= TICK_BUDGET_US), worst]
	var wet_abs: float = float((results.get("accel_brake/custom_rigid/validation_28t_abs/asphalt_wet/run0", {}) as Dictionary).get("brake_dist_m", -1.0))
	var wet_locked: float = float((results.get("accel_brake/custom_rigid/validation_28t/asphalt_wet/run0", {}) as Dictionary).get("brake_dist_m", -1.0))
	var dry_c: float = float((results.get("accel_brake/custom_rigid/validation_28t/asphalt_dry/run0", {}) as Dictionary).get("brake_dist_m", -1.0))
	verdicts["custom_rigid/abs_wet_shorter_than_locked_longer_than_dry"] = "%s (%.1f m)" % [_verdict(wet_abs > dry_c and wet_abs < wet_locked * 0.95), wet_abs]
	results["verdicts"] = verdicts
	results["engine"] = Engine.get_version_info()["string"]
	results["physics_engine"] = ProjectSettings.get_setting("physics/3d/physics_engine")
	results["fixed_tick_hz"] = TICKS_PER_S
	var out: String = OS.get_environment("BENCH_OUT")
	if out.is_empty():
		out = ProjectSettings.globalize_path("res://").path_join("../.test-out/vehicle_bench.json")
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var f: FileAccess = FileAccess.open(out, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(results, "  ", true))
		f.close()
	for k: String in verdicts:
		print("VERDICT %s: %s" % [k, verdicts[k]])
	print("BENCH_DONE %s" % out)
	quit(0)
