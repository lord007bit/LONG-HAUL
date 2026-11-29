extends SceneTree
## Stage 3 vehicle envelope bench (vehicles-physics §9, Stage 3 acceptance):
## the full TruckBody/TrailerBody rigid-body model on Jolt, headless.
##
##   godot --headless --path game --fixed-fps 120 -s res://Tests/Bench/envelope_bench.gd
##   (ENVELOPE_OUT=path.json to write results; ENVELOPE_ONLY=name to run one group)
##
## Scenarios:
##   drivable/<truck>   every roster truck, fully loaded (tractors with a
##                      loaded semi-trailer): launch, 6 % climb, braking,
##                      low-speed full-lock circle vs. the published turning
##                      circle, upright throughout.
##   rollover           §9 quasi-static rollover, T = 2.0 m, h = 2.0 / 1.3 m.
##   slosh              §9 tanker 50 % vs 95 % fill, step steer.
##   jackknife          §9 tractor-semi, wet, hard braking, no ABS vs ABS.
##   fade               §9 7 % / 5 km descent: service brakes only vs
##                      exhaust brake + low gear.
##   repeatability      same input script twice -> identical end state.
## Every verdict line is "VERDICT name: PASS|FAIL (...)"; the process exits
## non-zero if any verdict fails (tools/test.sh gate).

const HZ: int = 120
const DT: float = 1.0 / 120.0
const G: float = 9.81
const ROSTER: Array[StringName] = [&"chhota_sathi", &"narmada_pro35", &"lp1109", &"lp1613", &"ecostar_1918",
	&"pro_2819", &"hauler_2825", &"signa_3523", &"captain_4423", &"vh4038", &"ultra_5530"]
const TICK_BUDGET_US: float = 1000.0

var results: Dictionary = {}
var verdicts: Dictionary = {}
var _root: Node3D = null
var _ground: StaticBody3D = null
var _costs: PackedInt32Array = PackedInt32Array()


func _initialize() -> void:
	Engine.physics_ticks_per_second = HZ
	Engine.max_physics_steps_per_frame = 1
	_run.call_deferred()


func _run() -> void:
	var only: String = OS.get_environment("ENVELOPE_ONLY")
	var t0: int = Time.get_ticks_msec()
	if only == "" or only == "drivable":
		var pick: String = OS.get_environment("ENVELOPE_TRUCK")
		for id: StringName in ROSTER:
			if pick == "" or pick == String(id):
				await _drivable(id)
	if only == "" or only == "rollover":
		await _rollover()
	if only == "" or only == "slosh":
		await _slosh()
	if only == "" or only == "jackknife":
		await _jackknife()
	if only == "" or only == "fade":
		await _fade()
	if only == "" or only == "repeatability":
		await _repeatability()
	results["wall_s"] = float(Time.get_ticks_msec() - t0) / 1000.0
	_finish()


# --- world helpers ---------------------------------------------------------

## Fresh world: a large flat ground, or an incline whose +Z runs downhill.
func _world(grade: float = 0.0) -> void:
	if _root != null:
		_root.queue_free()
		await process_frame
		await physics_frame
	_root = Node3D.new()
	_root.name = &"EnvelopeWorld"
	get_root().add_child(_root)
	_ground = StaticBody3D.new()
	var cs: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(3000, 2, 7000)
	cs.shape = box
	cs.position = Vector3(0, -1, 3000)
	_ground.add_child(cs)
	_ground.rotation = Vector3(atan(grade), 0, 0)
	_root.add_child(_ground)
	_costs = PackedInt32Array()


## Spawn transform at body-frame distance `z` along the ground.
func _spawn_xform(z: float, grade: float = 0.0) -> Transform3D:
	var b: Basis = Basis(Vector3.RIGHT, atan(grade))
	return Transform3D(b, b * Vector3(0, WheelRig.ORIGIN_HEIGHT + 0.12, z))


func _truck(spec: TruckSpec, xf: Transform3D, surface: StringName = &"asphalt_dry") -> TruckBody:
	var t: TruckBody = TruckBody.new(spec)
	t.surface_default = surface
	t.analog_steer = true
	t.auto_shift = true
	t.transform = xf
	_root.add_child(t)
	return t


func _trailer(tractor: TruckBody, tspec: TrailerSpec, surface: StringName = &"asphalt_dry") -> TrailerBody:
	var tr: TrailerBody = TrailerBody.new(tspec)
	tr.rig.surface_default = surface
	var b: Basis = tractor.global_transform.basis
	tr.transform = Transform3D(b, tractor.fifth_wheel_global() - b * tr.kingpin_local() + b.y * 0.03)
	_root.add_child(tr)
	tractor.couple(tr)
	return tr


func _settle(seconds: float, trucks: Array = []) -> void:
	for _i: int in int(seconds * HZ):
		await physics_frame
		_sample(trucks)


func _sample(trucks: Array) -> void:
	var us: int = 0
	for n: Variant in trucks:
		if n is TruckBody:
			us += (n as TruckBody).last_script_usec
		elif n is TrailerBody:
			us += (n as TrailerBody).last_script_usec
	if not trucks.is_empty():
		_costs.append(us)


var _verbose: bool = OS.get_environment("ENVELOPE_VERBOSE") == "1"
var _trace_i: int = 0


func _trace(tag: String, t: TruckBody) -> void:
	_trace_i += 1
	if not _verbose or _trace_i % HZ != 0:
		return
	var tel: Dictionary = t.telemetry()
	var slips: String = ""
	for w: WheelRig.Wheel in t.rig.wheels:
		slips += "%s%.2f/%.0f " % ["D" if w.driven else "", w.slip_ratio, w.load / 1000.0]
	var tr_info: String = ""
	if t.trailer != null:
		var tl: String = ""
		for w: WheelRig.Wheel in t.trailer.rig.wheels:
			tl += "%.0f/%s " % [w.load / 1000.0, w.contact]
		tr_info = " trailer y=%.2f loads=%s bs=%.2f/%.2f" % [t.trailer.global_position.y, tl, t.trailer.brake_service, t.trailer.brake_spring]
	print("    [%s] v=%.1f rpm=%.0f g=%d/%d clutch=%.2f lock=%s y=%.2f art=%.1f asr=%.2f wheels=%s%s" % [tag, tel["speed_kmh"], tel["rpm"],
		tel["gear"], tel["target_gear"], tel["clutch"], t.powertrain.clutch_locked, t.global_position.y, tel["articulation_deg"],
		t._asr_factor() if t.spec.has_abs else 1.0, slips, tr_info])


func _speed(t: TruckBody) -> float:
	return t.speed_ms()


func _roll_deg(n: Node3D) -> float:
	return rad_to_deg(absf(asin(clampf(n.global_transform.basis.x.y, -1.0, 1.0))))


func _upright(n: Node3D) -> bool:
	return n.global_transform.basis.y.dot(Vector3.UP) > 0.9


## (left load, right load) summed over the truck's wheels (N).
func _side_loads(rig: WheelRig) -> Vector2:
	var l: float = 0.0
	var r: float = 0.0
	for w: WheelRig.Wheel in rig.wheels:
		if w.left:
			l += w.load
		else:
			r += w.load
	return Vector2(l, r)


func _ltr(rig: WheelRig) -> float:
	var s: Vector2 = _side_loads(rig)
	return (s.x - s.y) / maxf(s.x + s.y, 1.0)


## Least-squares (Kåsa) circle fit in the ground plane; returns the radius.
func _fit_circle_radius(pts: PackedVector3Array) -> float:
	if pts.size() < 3:
		return 0.0
	var c: Vector2 = Vector2.ZERO
	for p: Vector3 in pts:
		c += Vector2(p.x, p.z)
	c /= float(pts.size())
	var m: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var v: Array[float] = [0.0, 0.0, 0.0]
	for p: Vector3 in pts:
		var x: float = p.x - c.x
		var y: float = p.z - c.y
		var row: Array[float] = [x, y, 1.0]
		var b: float = -(x * x + y * y)
		for i: int in 3:
			v[i] += row[i] * b
			for j: int in 3:
				m[i * 3 + j] += row[i] * row[j]
	var sol: Array[float] = _solve3(m, v)
	return sqrt(maxf(sol[0] * sol[0] * 0.25 + sol[1] * sol[1] * 0.25 - sol[2], 0.0))


## 3x3 linear solve (Cramer's rule, float64).
func _solve3(m: Array[float], v: Array[float]) -> Array[float]:
	var det: float = _det3(m)
	var out: Array[float] = [0.0, 0.0, 0.0]
	if absf(det) < 1e-12:
		return out
	for k: int in 3:
		var mk: Array[float] = m.duplicate()
		for r: int in 3:
			mk[r * 3 + k] = v[r]
		out[k] = _det3(mk) / det
	return out


func _det3(m: Array[float]) -> float:
	return m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6])


func _p95(a: PackedInt32Array) -> int:
	if a.is_empty():
		return 0
	var s: Array = Array(a)
	s.sort()
	return int(s[mini(int(s.size() * 0.95), s.size() - 1)])


func _verdict(name: String, ok: bool, detail: String) -> void:
	verdicts[name] = "%s (%s)" % ["PASS" if ok else "FAIL", detail]


# --- drivable --------------------------------------------------------------

func _drivable(id: StringName) -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var out: Dictionary = {}
	# 1) Launch + braking on the flat.
	await _world(0.0)
	var rig_nodes: Array = await _loaded_rig(id, _spawn_xform(0.0))
	var t: TruckBody = rig_nodes[0]
	await _settle(1.5, rig_nodes)
	var y0: float = t.global_position.y
	var max_roll: float = 0.0
	var time_40: float = -1.0
	var tt: float = 0.0
	t.controls.throttle = 1.0
	while tt < 60.0:
		await physics_frame
		_sample(rig_nodes)
		_trace("launch", t)
		tt += DT
		max_roll = maxf(max_roll, _roll_deg(t))
		if _speed(t) * 3.6 >= 40.0:
			time_40 = tt
			break
	t.controls.throttle = 0.0
	t.controls.brake = 1.0
	var z0: float = t.global_position.z
	var bt: float = 0.0
	while _speed(t) > 0.05 and bt < 20.0:
		await physics_frame
		_sample(rig_nodes)
		bt += DT
		max_roll = maxf(max_roll, _roll_deg(t))
	var brake_m: float = t.global_position.z - z0
	t.controls.brake = 0.0
	out["t_0_40_s"] = time_40
	out["brake_40_m"] = brake_m
	out["ride_height_drift_m"] = absf(t.global_position.y - y0)
	# 2) Low-speed full-lock circle: outer front wheel path vs. the published
	#    kerb-to-kerb turning circle.
	t.controls.steer = 1.0
	var pts: PackedVector3Array = PackedVector3Array()
	var ct: float = 0.0
	while ct < 40.0:
		await physics_frame
		_sample(rig_nodes)
		ct += DT
		t.controls.throttle = clampf((6.0 / 3.6 - _speed(t)) * 0.5 + 0.12, 0.0, 0.6)
		t.controls.brake = 0.3 if _speed(t) > 8.0 / 3.6 else 0.0
		if ct > 12.0:
			var outer: WheelRig.Wheel = t.rig.wheels[0]      # front-left is outer in a right turn
			pts.append(t.global_transform * Vector3(outer.mount.x + 0.15, 0, outer.mount.z))
	var dia: float = 2.0 * _fit_circle_radius(pts)
	t.controls.steer = 0.0
	out["turning_circle_m"] = dia
	out["turning_circle_spec_m"] = t.spec.turning_circle_m
	var upright_flat: bool = _upright(t)
	for n: Variant in rig_nodes:
		upright_flat = upright_flat and _upright(n)
	# 3) 6 % climb from rest, fully loaded: sustained speed.
	await _world(-0.06)
	rig_nodes = await _loaded_rig(id, _spawn_xform(200.0, -0.06))
	t = rig_nodes[0]
	t.air.parking_applied = true
	await _settle(1.5, rig_nodes)
	t.air.parking_applied = false                    # hill start: release with the throttle
	t.controls.throttle = 1.0
	var v_hist: PackedFloat32Array = PackedFloat32Array()
	for _i: int in 70 * HZ:
		await physics_frame
		_sample(rig_nodes)
		_trace("climb", t)
		max_roll = maxf(max_roll, _roll_deg(t))
		v_hist.append(_speed(t) * 3.6)
	var climb: float = 0.0
	for k: int in range(v_hist.size() - 10 * HZ, v_hist.size()):
		climb += v_hist[k]
	climb /= float(10 * HZ)
	out["grade6_kmh"] = climb
	out["max_roll_deg"] = max_roll
	out["script_p95_us"] = _p95(_costs)
	var events: PackedStringArray = PackedStringArray()
	var trailer_mass: float = (rig_nodes[1] as TrailerBody).spec.total_mass() if rig_nodes.size() > 1 else 0.0
	out["mass_kg"] = t.spec.total_mass() + trailer_mass
	results["drivable/" + String(id)] = out
	var tc_err: float = absf(dia - t.spec.turning_circle_m) / t.spec.turning_circle_m
	var ok: bool = time_40 > 0.0 and time_40 < 60.0 and brake_m > 3.0 and brake_m < 25.0 and climb >= 8.0 \
		and max_roll < 8.0 and upright_flat and tc_err <= 0.10 and _p95(_costs) <= TICK_BUDGET_US
	_verdict("drivable/" + String(id), ok, "%.0f kg: 0-40 %.1f s, brake 40->0 %.1f m, 6%% climb %.1f km/h, TC %.1f/%.1f m, roll max %.1f°, p95 %d µs%s"
		% [out["mass_kg"], time_40, brake_m, climb, dia, t.spec.turning_circle_m, max_roll, _p95(_costs), "" if events.is_empty() else " " + ",".join(events)])
	print("  ", "drivable/", id, " ", verdicts["drivable/" + String(id)])


## Fully loaded rig: rigid trucks with their legal payload on the deck;
## tractors coupled to a semi-trailer at its legal payload for that tractor.
func _loaded_rig(id: StringName, xf: Transform3D) -> Array:
	var cat: TruckCatalog = TruckCatalog.shared()
	var s: TruckSpec = cat.spec(id, 0.0)
	if not s.is_tractor():
		s.payload_kg = s.max_payload_kg()
		var t: TruckBody = _truck(s, xf)
		return [t]
	var t2: TruckBody = _truck(s, xf)
	await physics_frame
	var tid: StringName = &"flatbed_40ft" if id == &"vh4038" else &"lowbed_3axle"
	var ts: TrailerSpec = TrailerSpec.from_dict(cat.trailer(tid), 0.0)
	ts.payload_kg = ts.legal_payload_kg(s.design_kingpin_kg())
	if s.gcw_kg > 0.0:
		ts.payload_kg = minf(ts.payload_kg, s.gcw_kg - s.kerb_mass_kg - ts.kerb_mass_kg)
	var tr: TrailerBody = _trailer(t2, ts)
	return [t2, tr]


# --- rollover --------------------------------------------------------------

func _rollover() -> void:
	var thresholds: Dictionary = {}
	for h: float in [2.0, 1.3]:
		await _world(0.0)
		var s: TruckSpec = TruckSpec.validation_28t(18500.0)
		s.track_m = 2.0
		s.cog_height_m = h
		var t: TruckBody = _truck(s, _spawn_xform(0.0))
		await _settle(1.0, [t])
		# Slow ramp steer (ISO 14791-style quasi-steady): reach 60 km/h on the
		# straight, then wind on lock at 0.8°/s of bicycle angle with full
		# throttle until an inner wheel unloads. A steady circle cannot reach
		# 0.77 g: a 28.5 t truck runs out of power against cornering drag.
		var target: float = 60.0 / 3.6
		var ramp: bool = false
		var delta: float = 0.0
		var a_f: float = 0.0
		var lift_a: float = -1.0
		var peak_a: float = 0.0
		var tt: float = 0.0
		while tt < 120.0:
			await physics_frame
			_sample([t])
			tt += DT
			var v: float = _speed(t)
			if not ramp:
				t.controls.throttle = clampf((target - v) * 0.8 + 0.4, 0.0, 1.0)
				ramp = v >= target - 0.2
			else:
				t.controls.throttle = 1.0
				delta = minf(delta + deg_to_rad(0.8) * DT, s.max_steer_rad())
				t.controls.steer = delta / s.max_steer_rad()
			var a: float = absf(v * t.angular_velocity.y) / G
			a_f = lerpf(a_f, a, 1.0 - exp(-DT / 0.3))
			peak_a = maxf(peak_a, a_f)
			var sides: Vector2 = _side_loads(t.rig)
			var inner: float = minf(sides.x, sides.y)
			if _verbose and int(tt * HZ) % int(HZ) == 0:
				print("    [roll h=%.1f] t=%.0f v=%.1f km/h a=%.3f g R=%.1f m inner=%.0f outer=%.0f kN steer=%.2f thr=%.2f g=%d" % [h, tt, v * 3.6, a_f,
					v / maxf(absf(t.angular_velocity.y), 1e-3), inner / 1000.0, maxf(sides.x, sides.y) / 1000.0, t.steer_angle, t.controls.throttle, t.powertrain.gear()])
			if inner < 0.02 * (sides.x + sides.y) and ramp:
				lift_a = a_f
				break
			if not _upright(t):
				lift_a = a_f
				break
		thresholds[h] = {"lift_g": lift_a, "peak_g": peak_a, "ssf": 2.0 / (2.0 * h), "speed_kmh": _speed(t) * 3.6}
		print("  rollover h=%.1f: wheel lift at %.3f g (peak %.3f g, %.1f km/h)" % [h, lift_a, peak_a, _speed(t) * 3.6])
	results["rollover"] = {"h2.0": thresholds[2.0], "h1.3": thresholds[1.3]}
	var hi: float = float(thresholds[2.0]["lift_g"])
	var lo: float = float(thresholds[1.3]["lift_g"])
	_verdict("rollover/high_cog_below_ssf_0.50", hi > 0.0 and hi < 0.50, "%.3f g" % hi)
	_verdict("rollover/low_cog_below_ssf_0.77", lo > 0.0 and lo < 0.77, "%.3f g" % lo)
	_verdict("rollover/high_cog_markedly_lower", hi > 0.0 and lo > 0.0 and hi < lo * 0.8, "%.3f vs %.3f g" % [hi, lo])


# --- slosh -----------------------------------------------------------------

func _slosh() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var out: Dictionary = {}
	for fill: float in [0.5, 0.95]:
		await _world(0.0)
		var s: TruckSpec = cat.spec(&"lp1613", 0.0, &"tanker_single")
		var body: Dictionary = cat.body(&"tanker_single")
		var tank_vol: float = s.body_length_m * CargoLoad.TANK_WIDTH_M * CargoLoad.TANK_HEIGHT_M * 0.78
		var mass: float = tank_vol * fill * 1000.0
		var c: CargoLoad = CargoLoad.from_data(cat.cargo(&"water"), mass, s.body_length_m, s.width_m,
			{"compartments": 1, "baffles": false})
		var t: TruckBody = _truck(s, _spawn_xform(0.0))
		t.load_cargo(c)
		await _settle(1.5, [t])
		var tt: float = 0.0
		var target: float = 50.0 / 3.6
		var ltr_peak: float = 0.0
		var ltr_steady: float = 0.0
		var steady_n: int = 0
		var post: PackedFloat32Array = PackedFloat32Array()
		var steer: float = atan(s.wheelbase_m / 160.0) / s.max_steer_rad()   # ~0.12 g at 50 km/h
		while tt < 40.0:
			await physics_frame
			_sample([t])
			tt += DT
			var v: float = _speed(t)
			t.controls.throttle = clampf((target - v) * 0.8 + 0.3, 0.0, 1.0)
			# Step steer at t = 25 s for 3 s, then straight.
			t.controls.steer = steer if tt >= 25.0 and tt < 28.0 else 0.0
			var ltr: float = absf(_ltr(t.rig))
			if tt >= 25.0 and tt < 28.0:
				ltr_peak = maxf(ltr_peak, ltr)
				if tt >= 27.0:
					ltr_steady += ltr
					steady_n += 1
			# Persisting load oscillation once the suspension's own roll
			# transient has settled (1.5-7.5 s after the steer returns).
			if tt >= 29.5 and tt < 35.5:
				post.append(_ltr(t.rig))
		ltr_steady /= float(maxi(steady_n, 1))
		var mean: float = 0.0
		for x: float in post:
			mean += x
		mean /= float(maxi(post.size(), 1))
		var amp: float = 0.0
		for x: float in post:
			amp = maxf(amp, absf(x - mean))
		out["fill_%d" % int(fill * 100.0)] = {"mass_kg": mass, "slosh_kg": c.slosh_mass_kg(), "ltr_peak": ltr_peak,
			"ltr_steady": ltr_steady, "overshoot": ltr_peak / maxf(ltr_steady, 1e-4), "post_osc_amp": amp,
			"margin": 1.0 - ltr_peak}
		print("  slosh %d%%: LTR peak %.3f steady %.3f overshoot %.2f post-osc %.4f" % [int(fill * 100.0), ltr_peak, ltr_steady, ltr_peak / maxf(ltr_steady, 1e-4), amp])
	results["slosh"] = out
	var a: Dictionary = out["fill_50"]
	var b: Dictionary = out["fill_95"]
	_verdict("slosh/50pct_larger_load_oscillation", float(a["post_osc_amp"]) > 2.0 * float(b["post_osc_amp"]),
		"post-step LTR oscillation %.4f vs %.4f" % [a["post_osc_amp"], b["post_osc_amp"]])
	_verdict("slosh/50pct_lower_dynamic_margin", float(a["overshoot"]) > float(b["overshoot"]) * 1.1,
		"LTR overshoot %.2f vs %.2f (peak/steady)" % [a["overshoot"], b["overshoot"]])
	_verdict("slosh/50pct_lower_rollover_margin", float(a["margin"]) < float(b["margin"]),
		"rollover margin 1-LTR %.3f vs %.3f" % [a["margin"], b["margin"]])


# --- jackknife -------------------------------------------------------------

const JACKKNIFE_PEDAL: float = 0.7


func _jackknife() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var out: Dictionary = {}
	var all_costs: PackedInt32Array = PackedInt32Array()
	for with_abs: bool in [false, true]:
		await _world(0.0)
		var s: TruckSpec = cat.spec(&"vh4038", 0.0)
		s.has_abs = with_abs
		var t: TruckBody = _truck(s, _spawn_xform(0.0), &"asphalt_wet")
		await physics_frame
		var ts: TrailerSpec = TrailerSpec.from_dict(cat.trailer(&"flatbed_40ft"), 0.0)
		ts.payload_kg = ts.legal_payload_kg(s.design_kingpin_kg())
		ts.has_abs = with_abs
		var tr: TrailerBody = _trailer(t, ts, &"asphalt_wet")
		tr.rig.has_abs = with_abs
		await _settle(1.5, [t, tr])
		var tt: float = 0.0
		var target: float = 60.0 / 3.6
		var braking: bool = false
		var max_art: float = 0.0
		var locked_ticks: int = 0
		var steer: float = atan(s.wheelbase_m / 300.0) / s.max_steer_rad()   # gentle curve, R ≈ 300 m
		while tt < 80.0:
			await physics_frame
			_sample([t, tr])
			tt += DT
			var v: float = _speed(t)
			if not braking:
				t.controls.throttle = clampf((target - v) * 0.8 + 0.4, 0.0, 1.0)
				if v >= target - 0.3 and tt > 10.0:
					braking = true
					tt = 70.0
					t.retarder.set_stage(t.retarder.max_stage())
				continue
			# Hard braking with the retarder left on (the classic wet-road
			# jackknife: retarder + service torque lock the drive axle first).
			t.controls.throttle = 0.0
			t.controls.brake = JACKKNIFE_PEDAL
			t.controls.steer = steer
			var drive_locked: bool = false
			for w: WheelRig.Wheel in t.rig.wheels:
				drive_locked = drive_locked or (w.driven and w.locked)
			locked_ticks += 1 if drive_locked else 0
			max_art = maxf(max_art, absf(rad_to_deg(t.articulation_rad())))
			if _verbose and int((tt - 70.0) * HZ) % 30 == 0:
				var lk: String = ""
				for w: WheelRig.Wheel in t.rig.wheels:
					lk += "L" if w.locked else "."
				lk += "|"
				for w: WheelRig.Wheel in tr.rig.wheels:
					lk += "L" if w.locked else "."
				print("    [jk abs=%s] v=%.1f art=%.1f yaw=%.3f locks=%s rpm=%.0f g=%d cl=%.2f/%s slip=%.2f,%.2f dt=%.0f,%.0f bt=%.0f,%.0f" % [with_abs, v * 3.6, rad_to_deg(t.articulation_rad()), t.angular_velocity.y, lk, t.powertrain.engine_rpm, t.powertrain.gear(), t.powertrain.clutch_engagement, t.powertrain.clutch_locked, t.rig.wheels[2].slip_ratio, t.rig.wheels[3].slip_ratio, t.rig.wheels[2].drive_t, t.rig.wheels[3].drive_t, t.rig.wheels[2].brake_t, t.rig.wheels[3].brake_t])
			if absf(v) < 0.3 or max_art > 60.0:
				break
		out["abs" if with_abs else "no_abs"] = {"max_articulation_deg": max_art, "drive_axle_locked_s": float(locked_ticks) / HZ}
		print("  jackknife abs=%s: max articulation %.1f°, drive axle locked %.2f s" % [with_abs, max_art, float(locked_ticks) / HZ])
		all_costs.append_array(_costs)
	results["jackknife"] = out
	var na: float = float(out["no_abs"]["max_articulation_deg"])
	var wa: float = float(out["abs"]["max_articulation_deg"])
	_verdict("jackknife/no_abs_diverges", na > 30.0, "%.1f° with %.2f s drive-axle lock" % [na, out["no_abs"]["drive_axle_locked_s"]])
	_verdict("jackknife/abs_bounded", wa < 10.0, "%.1f°" % wa)
	_verdict("tick_cost/tractor_semi_p95_le_1ms", _p95(all_costs) <= TICK_BUDGET_US, "%d µs (truck + trailer, sub-steps included)" % _p95(all_costs))
	results["tick_cost_tractor_semi_p95_us"] = _p95(all_costs)


# --- fade ------------------------------------------------------------------

func _fade() -> void:
	var cat: TruckCatalog = TruckCatalog.shared()
	var out: Dictionary = {}
	for mode: StringName in [&"service_only", &"exhaust_low_gear"]:
		await _world(0.07)
		var s: TruckSpec = cat.spec(&"pro_2819", 0.0)
		s.payload_kg = s.max_payload_kg()
		var t: TruckBody = _truck(s, _spawn_xform(20.0, 0.07))
		t.auto_shift = false
		await _settle(1.0, [t])
		var fresh: float = t.rig.wheels[2].brake.fade_factor()
		if mode == &"service_only":
			t.powertrain.request_shift(0, 1.0, 0)
		else:
			t.powertrain.request_shift(0, 1.0, 3)
			t.retarder.set_stage(t.retarder.max_stage())
		var start: Vector3 = t.global_position
		var target: float = 30.0 / 3.6
		var tt: float = 0.0
		var max_temp: float = 0.0
		var service_sum: float = 0.0
		while t.global_position.distance_to(start) < 5000.0 and tt < 1200.0:
			await physics_frame
			tt += DT
			var v: float = _speed(t)
			t.controls.throttle = 0.0
			t.controls.brake = clampf((v - target) * 0.8 + 0.12, 0.0, 1.0)
			if mode == &"exhaust_low_gear" and v < target:
				t.controls.brake = 0.0
			service_sum += t.controls.brake * DT
			max_temp = maxf(max_temp, t.rig.max_brake_temp())
		var w: WheelRig.Wheel = t.rig.wheels[2]
		var fade: float = 1.0
		for ww: WheelRig.Wheel in t.rig.wheels:
			fade = minf(fade, ww.brake.fade_factor() / fresh)
		out[String(mode)] = {"max_brake_temp_c": max_temp, "fade_start_c": w.brake.fade_start_c, "available_fraction": fade,
			"distance_m": t.global_position.distance_to(start), "time_s": tt, "mean_pedal": service_sum / maxf(tt, 1.0),
			"end_speed_kmh": _speed(t) * 3.6}
		print("  fade %s: max %.0f °C (fade from %.0f), available %.0f%%, %.0f m in %.0f s, end %.1f km/h" % [mode, max_temp, w.brake.fade_start_c, fade * 100.0, t.global_position.distance_to(start), tt, _speed(t) * 3.6])
	results["fade"] = out
	var a: Dictionary = out["service_only"]
	var b: Dictionary = out["exhaust_low_gear"]
	_verdict("fade/service_only_exceeds_threshold_and_loses_30pct", float(a["max_brake_temp_c"]) > float(a["fade_start_c"]) and float(a["available_fraction"]) <= 0.70,
		"%.0f °C, %.0f%% available" % [a["max_brake_temp_c"], float(a["available_fraction"]) * 100.0])
	_verdict("fade/exhaust_low_gear_stays_below_threshold", float(b["max_brake_temp_c"]) < float(b["fade_start_c"]) and float(b["end_speed_kmh"]) < 45.0,
		"%.0f °C, end %.1f km/h" % [b["max_brake_temp_c"], b["end_speed_kmh"]])


# --- repeatability ---------------------------------------------------------

func _repeat_once() -> String:
	await _world(0.0)
	var t: TruckBody = _truck(TruckCatalog.shared().spec(&"lp1109", 6000.0), _spawn_xform(0.0))
	await _settle(1.0, [t])
	for i: int in 30 * HZ:
		await physics_frame
		t.controls.throttle = 1.0 if i < 15 * HZ else 0.0
		t.controls.brake = 0.6 if i >= 22 * HZ else 0.0
		t.controls.steer = 0.06 * sin(float(i) / HZ * 0.8)   # weave, ≤ ~0.2 g at speed
	return "%s|%s|%s|%.9f" % [t.global_transform, t.linear_velocity, t.angular_velocity, t.powertrain.fuel_used_l]


func _repeatability() -> void:
	var a: String = await _repeat_once()
	var b: String = await _repeat_once()
	var c: String = await _repeat_once()
	if _verbose:
		print("    a=", a, "\n    b=", b, "\n    c=", c)
	results["repeatability"] = {"a": a, "b": b, "c": c}
	_verdict("repeatability/same_machine_identical", a == b, "60 s script, end state %s" % ("identical" if a == b else "differs"))


# --- output ----------------------------------------------------------------

func _finish() -> void:
	results["verdicts"] = verdicts
	var failed: int = 0
	for k: String in verdicts:
		print("VERDICT %s: %s" % [k, verdicts[k]])
		if String(verdicts[k]).begins_with("FAIL"):
			failed += 1
	var path: String = OS.get_environment("ENVELOPE_OUT")
	if path != "":
		var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(results, "  "))
			f.close()
	print("envelope_bench: %d verdicts, %d failed, %.1f s" % [verdicts.size(), failed, results.get("wall_s", 0.0)])
	if _root != null:
		_root.free()
	quit(1 if failed > 0 else 0)
