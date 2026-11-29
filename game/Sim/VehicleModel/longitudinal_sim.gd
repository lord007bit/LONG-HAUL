class_name LongitudinalSim
extends RefCounted
## Point-mass longitudinal truck simulation used for validation envelopes
## (vehicles-physics §9: gradeability, braking) and for the fleet macro model.
## Deterministic: fixed dt, no randomness, no engine time.

const G: float = 9.81
const AIR_DENSITY: float = 1.2
const LOAD_TRANSFER_ITERATIONS: int = 4

var spec: TruckSpec
var speed_ms: float = 0.0
var distance_m: float = 0.0
var engine_rpm: float = 0.0
var grade: float = 0.0               # rise/run, e.g. 0.06 for 6%
var surface: StringName = &"asphalt_dry"
var throttle: float = 0.0
var brake_pedal: float = 0.0
var auto_shift: bool = true
var brakes: Array[BrakeModel] = []
## Per wheel-end: true while the wheel is locked and sliding (non-ABS only).
var locked: Array[bool] = []
## Longitudinal acceleration of the previous step (m/s²); drives the
## quasi-static load transfer between the front and rear axles.
var last_accel: float = 0.0


func _init(p_spec: TruckSpec) -> void:
	spec = p_spec
	engine_rpm = spec.engine.idle_rpm
	spec.gearbox.set_gear(1)
	var wheels: int = spec.axle_count * 2
	for i: int in wheels:
		var b: BrakeModel = BrakeModel.new()
		b.max_torque_nm = spec.brake_torque_per_wheel_nm
		brakes.append(b)
		locked.append(false)


func resistance_force() -> float:
	var theta: float = atan(grade)
	var m: float = spec.total_mass()
	var grade_f: float = m * G * sin(theta)
	var roll_f: float = spec.tyre.rolling_resistance * m * G * cos(theta) * (1.0 if speed_ms > 0.01 else 0.0)
	var aero_f: float = 0.5 * AIR_DENSITY * spec.drag_cda_m2 * speed_ms * speed_ms
	return grade_f + roll_f + aero_f


## Static axle loads plus quasi-static longitudinal load transfer
## ΔW = m·a·h / L for a longitudinal acceleration a (braking moves load onto
## the front axle). Returns Vector2(front axle N, rear axles N).
func axle_loads(accel: float = NAN) -> Vector2:
	var a: float = last_accel if is_nan(accel) else accel
	var m: float = spec.total_mass()
	var w: float = m * G * cos(atan(grade))
	var transfer: float = m * a * spec.cog_height_m / spec.wheelbase_m
	var front: float = clampf(w * (1.0 - spec.driven_axle_load_share) - transfer, 0.0, w)
	return Vector2(front, w - front)


func wheel_load(i: int, loads: Vector2) -> float:
	if i < 2:
		return loads.x * 0.5
	return loads.y / float(brakes.size() - 2)


## Braking force one wheel can transmit (N) and whether it is locked after
## this step. Pure. With ABS the controller holds the tyre just below peak
## grip. Without ABS a wheel whose brake demand exceeds peak grip locks and
## slides at the lower sliding friction until the demand falls below the
## sliding force (D-16).
func wheel_brake_force(demand_n: float, load_n: float, was_locked: bool) -> Vector2:
	var peak: float = spec.tyre.effective_mu(load_n, surface) * load_n
	if spec.has_abs:
		return Vector2(minf(demand_n, peak * TruckSpec.ABS_EFFICIENCY), 0.0)
	var slide: float = spec.tyre.sliding_mu(load_n, surface) * load_n
	if was_locked:
		return Vector2(demand_n, 0.0) if demand_n < slide else Vector2(slide, 1.0)
	return Vector2(slide, 1.0) if demand_n > peak else Vector2(demand_n, 0.0)


func any_wheel_locked() -> bool:
	return locked.has(true)


func _choose_gear() -> void:
	# Pick the gear that gives the most wheel force at the current speed while
	# keeping engine rpm inside [idle, redline).
	var gb: GearboxModel = spec.gearbox
	var best_gear: int = gb.gear
	var best_force: float = -INF
	var original: int = gb.gear
	for g: int in range(1, gb.gear_count() + 1):
		gb.set_gear(g)
		var omega: float = speed_ms / spec.wheel_radius_m
		var rpm: float = maxf(gb.engine_rpm_from_wheel(omega), spec.engine.idle_rpm)
		if rpm >= spec.engine.redline_rpm * 0.98:
			continue
		var f: float = gb.wheel_torque(spec.engine.net_torque(rpm, 1.0)) / spec.wheel_radius_m
		if f > best_force:
			best_force = f
			best_gear = g
	gb.set_gear(best_gear if best_force > -INF else original)


func step(dt: float) -> void:
	if auto_shift and throttle > 0.0:
		_choose_gear()
	var gb: GearboxModel = spec.gearbox
	var omega: float = speed_ms / spec.wheel_radius_m
	# Clutch slip below idle-equivalent speed: engine held at idle-to-1200 rpm.
	var locked_rpm: float = gb.engine_rpm_from_wheel(omega)
	engine_rpm = clampf(maxf(locked_rpm, spec.engine.idle_rpm + 500.0 * throttle), spec.engine.idle_rpm, spec.engine.redline_rpm)
	var drive_f: float = 0.0
	if gb.gear != 0:
		drive_f = gb.wheel_torque(spec.engine.net_torque(engine_rpm, throttle)) / spec.wheel_radius_m
	# Traction limit on the driven axle(s), with load transfer.
	var m: float = spec.total_mass()
	var loads: Vector2 = axle_loads()
	var driven_wheels: float = float(brakes.size() - 2)
	var traction_limit: float = spec.tyre.effective_mu(loads.y / driven_wheels, surface) * loads.y
	drive_f = clampf(drive_f, -traction_limit, traction_limit)
	# Brakes: per wheel, limited by that wheel's grip (lock-up without ABS).
	# Load transfer depends on the deceleration the brakes produce, so the
	# axle loads are solved by a short fixed-point iteration before any wheel
	# is allowed to lock (no artificial lock-up from a one-step lag).
	var brake_f: float = 0.0
	var wheel_f: PackedFloat64Array = PackedFloat64Array()
	wheel_f.resize(brakes.size())
	var new_locked: Array[bool] = locked.duplicate()
	var moving: bool = speed_ms > 0.0
	var demands: PackedFloat64Array = PackedFloat64Array()
	demands.resize(brakes.size())
	for i: int in brakes.size():
		demands[i] = brakes[i].torque(brake_pedal) / spec.wheel_radius_m
	if moving:
		var a_guess: float = last_accel
		for _iter: int in LOAD_TRANSFER_ITERATIONS:
			brake_f = 0.0
			var loads_i: Vector2 = axle_loads(a_guess)
			for i: int in brakes.size():
				var r: Vector2 = wheel_brake_force(demands[i], wheel_load(i, loads_i), locked[i])
				wheel_f[i] = r.x
				new_locked[i] = r.y > 0.5
				brake_f += r.x
			a_guess = (drive_f - resistance_force() - brake_f) / m
	else:
		for i: int in new_locked.size():
			new_locked[i] = false
	locked = new_locked
	if speed_ms <= 0.0 and drive_f <= resistance_force():
		brake_f = 0.0
	var net: float = drive_f - resistance_force() - (brake_f if moving else 0.0)
	var accel: float = net / m
	var new_speed: float = speed_ms + accel * dt
	if brake_pedal > 0.0 and new_speed < 0.0:
		new_speed = 0.0
	last_accel = (new_speed - speed_ms) / dt
	# Brake heating: a rolling wheel's brake absorbs its braking power; a
	# locked wheel's energy goes into the sliding tyre, not the drum.
	for i: int in brakes.size():
		var absorbed: float = 0.0 if locked[i] else wheel_f[i] * speed_ms
		brakes[i].step(absorbed if brake_pedal > 0.0 else 0.0, speed_ms, dt)
	distance_m += (speed_ms + new_speed) * 0.5 * dt
	speed_ms = new_speed


## Runs until speed settles (|Δv| < tol over 1 s) or max_seconds; returns km/h.
func settle_speed(dt: float, max_seconds: float) -> float:
	var t: float = 0.0
	var last: float = -1.0
	var window: float = 0.0
	while t < max_seconds:
		step(dt)
		t += dt
		window += dt
		if window >= 1.0:
			if absf(speed_ms - last) < 0.002:
				break
			last = speed_ms
			window = 0.0
	return speed_ms * 3.6


## Stopping distance from the current speed with the given pedal and a pure
## application lag (seconds) during which the truck coasts.
func stopping_distance(pedal: float, lag_s: float, dt: float) -> float:
	var start: float = distance_m
	throttle = 0.0
	brake_pedal = 0.0
	var t: float = 0.0
	while t < lag_s:
		distance_m += speed_ms * dt
		t += dt
	brake_pedal = pedal
	var guard: int = 0
	while speed_ms > 0.0 and guard < 200000:
		step(dt)
		guard += 1
	return distance_m - start
