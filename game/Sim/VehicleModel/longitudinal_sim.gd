class_name LongitudinalSim
extends RefCounted
## Point-mass longitudinal truck simulation used for validation envelopes
## (vehicles-physics §9: gradeability, braking) and for the fleet macro model.
## Deterministic: fixed dt, no randomness, no engine time.

const G: float = 9.81
const AIR_DENSITY: float = 1.2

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


func _init(p_spec: TruckSpec) -> void:
	spec = p_spec
	engine_rpm = spec.engine.idle_rpm
	spec.gearbox.set_gear(1)
	var wheels: int = spec.axle_count * 2
	for i: int in wheels:
		var b: BrakeModel = BrakeModel.new()
		b.max_torque_nm = spec.brake_torque_per_wheel_nm
		brakes.append(b)


func resistance_force() -> float:
	var theta: float = atan(grade)
	var m: float = spec.total_mass()
	var grade_f: float = m * G * sin(theta)
	var roll_f: float = spec.tyre.rolling_resistance * m * G * cos(theta) * (1.0 if speed_ms > 0.01 else 0.0)
	var aero_f: float = 0.5 * AIR_DENSITY * spec.drag_cda_m2 * speed_ms * speed_ms
	return grade_f + roll_f + aero_f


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
	# Traction limit on the driven axle.
	var m: float = spec.total_mass()
	var driven_load: float = m * G * spec.driven_axle_load_share
	var traction_limit: float = spec.tyre.effective_mu(driven_load / 2.0, surface) * driven_load
	drive_f = clampf(drive_f, -traction_limit, traction_limit)
	# Brakes: each wheel's torque, limited by total tyre grip.
	var brake_f: float = 0.0
	for b: BrakeModel in brakes:
		brake_f += b.torque(brake_pedal) / spec.wheel_radius_m
	var grip_total: float = spec.tyre.effective_mu(m * G / brakes.size(), surface) * m * G
	brake_f = minf(brake_f, grip_total)
	if speed_ms <= 0.0 and drive_f <= resistance_force():
		brake_f = 0.0
	var net: float = drive_f - resistance_force() - (brake_f if speed_ms > 0.0 else 0.0)
	var accel: float = net / m
	var new_speed: float = speed_ms + accel * dt
	if brake_pedal > 0.0 and new_speed < 0.0:
		new_speed = 0.0
	# Brake heating: each wheel absorbs its share of braking power.
	var absorbed: float = brake_f * speed_ms / brakes.size()
	for b: BrakeModel in brakes:
		b.step(absorbed if brake_pedal > 0.0 else 0.0, speed_ms, dt)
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
