class_name Powertrain
extends RefCounted
## Engine + clutch + gearbox state machine (vehicles-physics §3.5). Pure and
## deterministic; TruckBody feeds it the mean driven-wheel speed every
## sub-step and applies the returned axle torque.
##
## * Engine: rotational dynamics while the clutch slips or is open; idle
##   governor; rev limiter (fuel cut); first-order turbo boost lag; exhaust
##   brake through RetarderModel; fuel flow from a BSFC map; stall below
##   STALL_RPM with the clutch closed (manual clutch only).
## * Clutch: torque capacity x engagement. Slips when the transmitted torque
##   exceeds capacity; locks when the engine and gearbox-input speeds cross.
##   Slip energy heats the clutch and feeds wear. Auto-clutch assist (the
##   default) manages launch, stop and shifts like a two-pedal truck.
## * Gearbox: shift time with torque interruption (neutral while shifting),
##   synchromesh assumption. With the manual clutch a shift without the pedal
##   down grinds and is refused unless the speeds already match (float shift).
## * Automatic shifting (AMT trucks and the "auto" assist): eco and power maps.

const STALL_RPM_FRACTION: float = 0.55       # of idle
const CLUTCH_CAPACITY_X_PEAK: float = 1.8    # capacity / peak engine torque (cal)
const CLUTCH_ENGAGE_RATE: float = 2.5        # engagement per second (auto)
const CLUTCH_THERMAL_MASS_J_PER_C: float = 9000.0
const CLUTCH_COOLING_W_PER_C: float = 30.0
const FLOAT_SHIFT_RPM: float = 150.0
const STARTER_TIME_S: float = 0.8
const AMBIENT_C: float = 35.0
const SHIFT_DWELL_S: float = 2.0
const LUG_TORQUE_FRACTION: float = 0.9      # power map: downshift below this share of peak torque

var spec: TruckSpec
var engine_rpm: float = 0.0
var engine_running: bool = true
var boost: float = 0.0
var clutch_auto: bool = true
var clutch_engagement: float = 1.0
var clutch_locked: bool = false
var clutch_temp_c: float = AMBIENT_C
var clutch_slip_energy_j: float = 0.0        # cumulative (wear)
var auto_shift: bool = false
var amt_mode: StringName = &"eco"            # eco | power
var target_gear: int = 1
var shift_from_gear: int = 1
var shift_timer: float = 0.0
var fuel_l: float = 0.0
var fuel_used_l: float = 0.0
var fuel_flow_lps: float = 0.0
var engine_power_factor: float = 1.0         # wear/upgrade derate of torque
var clutch_capacity_factor: float = 1.0      # worn clutch slips
var overrev_s: float = 0.0                   # cumulative time above redline (wear)
var events: Array[StringName] = []           # stall, grind, out_of_fuel (consumed by the adapter)
var last_engine_torque: float = 0.0          # net crank torque incl. exhaust brake
var last_retarder_w: float = 0.0
var last_clutch_slip_w: float = 0.0
var _starter_t: float = 0.0
var _shift_dwell: float = 0.0
var _slip_dir: float = 0.0
var _input_omega: float = 0.0


func _init(p_spec: TruckSpec) -> void:
	spec = p_spec
	engine_rpm = spec.engine.idle_rpm
	fuel_l = spec.fuel_tank_l
	auto_shift = spec.gearbox_type == &"amt"
	spec.gearbox.set_gear(1)
	target_gear = 1
	clutch_locked = false
	clutch_engagement = 0.0


func gear() -> int:
	return spec.gearbox.gear if shift_timer <= 0.0 else 0


func is_shifting() -> bool:
	return shift_timer > 0.0


## Engine inertia reflected to the driven wheels (sum over all of them,
## kg·m²) while the clutch is locked in gear; 0 otherwise. The wheel
## integrator adds it to the driven wheel-ends so the engine's flywheel
## resists wheelspin and is braked with the wheels.
func reflected_inertia() -> float:
	if not clutch_locked or gear() == 0:
		return 0.0
	var r: float = _total_ratio(gear())
	return spec.engine.inertia_kgm2 * r * r


func clutch_capacity_nm() -> float:
	var peak: float = 0.0
	for t: float in spec.engine.torque_points:
		peak = maxf(peak, t)
	return peak * CLUTCH_CAPACITY_X_PEAK * clutch_capacity_factor


func _total_ratio(g: int) -> float:
	var gb: GearboxModel = spec.gearbox
	if g == 0:
		return 0.0
	if g == -1:
		return -gb.reverse_ratio * gb.final_drive
	return gb.forward_ratios[g - 1] * gb.final_drive


## Requests a gear change (+1 / -1) or a direct gear (`direct` >= -1).
## Returns false when refused (grind with the manual clutch, out of range).
func request_shift(delta: int, clutch_pedal: float = 0.0, direct: int = -2) -> bool:
	var gb: GearboxModel = spec.gearbox
	var from: int = target_gear
	var to: int = direct if direct >= -1 else from + delta
	if to < -1 or to > gb.gear_count() or to == from:
		return false
	if not clutch_auto and clutch_pedal < 0.6:
		var in_rpm: float = absf(_input_omega * _total_ratio(to)) * 60.0 / TAU
		if to == 0 or absf(in_rpm - engine_rpm) > FLOAT_SHIFT_RPM:
			if to != 0:
				events.append(&"grind")
				return false
	shift_from_gear = from
	target_gear = to
	gb.set_gear(to)
	shift_timer = spec.shift_time_s if to != 0 else 0.0
	return true


func toggle_engine() -> void:
	if engine_running:
		engine_running = false
	elif fuel_l > 0.0:
		_starter_t = STARTER_TIME_S


## One step. `driven_omega` is the mean driven-wheel angular speed (rad/s).
## Returns the total torque at the driven wheels (N·m, sum over all driven
## wheel-ends; negative = engine/exhaust braking). Retarder torque is not
## included (see retarder_wheel_torque).
func step(dt: float, throttle_in: float, clutch_pedal: float, brake_pedal: float, driven_omega: float,
		retarder: RetarderModel, ground_omega: float = NAN) -> float:
	var eng: EngineModel = spec.engine
	_input_omega = driven_omega
	# The shift controller judges road speed (wheel-equivalent ground speed
	# when the caller knows it), so wheelspin cannot trigger upshifts.
	var shift_omega: float = driven_omega if is_nan(ground_omega) else ground_omega
	if _starter_t > 0.0:
		_starter_t -= dt
		engine_rpm = lerpf(engine_rpm, eng.idle_rpm * 0.4, 0.2)
		if _starter_t <= 0.0:
			engine_running = true
			engine_rpm = eng.idle_rpm
	if shift_timer > 0.0:
		shift_timer = maxf(shift_timer - dt, 0.0)
	_shift_dwell = maxf(_shift_dwell - dt, 0.0)
	var g: int = gear()
	var ratio: float = _total_ratio(g)
	var eff: float = spec.gearbox.efficiency
	# Clutch engagement target.
	var target_e: float
	if clutch_auto:
		var in_rpm: float = absf(driven_omega * ratio) * 60.0 / TAU
		if g == 0 or shift_timer > 0.0:
			target_e = 0.0
		elif in_rpm < eng.idle_rpm * 0.9 and throttle_in < 0.05 and (brake_pedal > 0.05 or in_rpm < eng.idle_rpm * 0.5):
			target_e = 0.0                               # rolling to a stop / holding
		elif in_rpm >= eng.idle_rpm * 1.02 or clutch_locked:
			target_e = 1.0
		else:
			target_e = clampf((engine_rpm - eng.idle_rpm - 60.0) / 450.0, 0.0, 1.0)
		if target_e > clutch_engagement:
			# Synchronised after a shift: the controller closes the clutch fast.
			var synced: bool = absf(engine_rpm - in_rpm) < FLOAT_SHIFT_RPM and in_rpm > eng.idle_rpm
			var rate: float = CLUTCH_ENGAGE_RATE * (4.0 if synced else 1.0)
			clutch_engagement = minf(clutch_engagement + rate * dt, target_e)
		else:
			clutch_engagement = target_e
	else:
		var p: float = 1.0 - clampf(clutch_pedal, 0.0, 1.0)
		clutch_engagement = smoothstep(0.15, 0.85, p) if g != 0 else 0.0
		if shift_timer > 0.0:
			clutch_engagement = 0.0
	var cap: float = clutch_capacity_nm() * clutch_engagement
	# Engine torque.
	var running: bool = engine_running and fuel_l > 0.0
	var thr: float = clampf(throttle_in, 0.0, 1.0) if running else 0.0
	if running and clutch_auto and shift_timer > 0.0 and target_gear != 0:
		# Automated shift: throttle cut, then rev-matched to the new gear.
		var sync_rpm: float = absf(driven_omega * _total_ratio(target_gear)) * 60.0 / TAU
		thr = clampf((sync_rpm - engine_rpm) / 150.0, 0.0, 1.0)
	if running:
		thr = maxf(thr, clampf((eng.idle_rpm - engine_rpm) / 120.0, 0.0, 1.0))   # idle governor
		if engine_rpm >= eng.redline_rpm:
			thr = 0.0                                                            # rev limiter
		boost = eng.step_boost(boost, thr, dt)
	else:
		boost = 0.0
	var t_eng: float
	if running:
		t_eng = eng.net_torque_boosted(engine_rpm, thr, boost)
		if t_eng > 0.0:
			t_eng *= engine_power_factor
	else:
		t_eng = -eng.friction_torque(engine_rpm) - (40.0 if engine_rpm > 1.0 else 0.0)
	var t_exh: float = retarder.exhaust_torque(engine_rpm, eng.idle_rpm, eng.redline_rpm, throttle_in) if retarder != null else 0.0
	var t_crank: float = t_eng - t_exh
	last_engine_torque = t_crank
	var omega_e: float = engine_rpm * TAU / 60.0
	var omega_in: float = driven_omega * ratio
	var t_clutch: float = 0.0
	last_clutch_slip_w = 0.0
	if g == 0 or cap <= 0.0:
		clutch_locked = false
		omega_e += t_crank * dt / eng.inertia_kgm2
	elif clutch_locked:
		if absf(t_crank) > cap:
			clutch_locked = false
			t_clutch = cap * signf(t_crank)
			omega_e += (t_crank - t_clutch) * dt / eng.inertia_kgm2
		else:
			t_clutch = t_crank
			omega_e = omega_in
	else:
		var dir: float = signf(omega_e - omega_in)
		t_clutch = cap * dir
		var new_omega: float = omega_e + (t_crank - t_clutch) * dt / eng.inertia_kgm2
		last_clutch_slip_w = absf(t_clutch * (omega_e - omega_in))
		# Lock when the speeds meet: on the engine side this step, or on the
		# wheel side during the last wheel update (the slip reversed).
		var crossed: bool = _slip_dir != 0.0 and dir != _slip_dir
		if dir == 0.0 or signf(new_omega - omega_in) != dir or crossed:
			if absf(t_crank) <= cap:
				clutch_locked = true
				new_omega = omega_in
				t_clutch = t_crank
		omega_e = new_omega
		_slip_dir = dir
	if clutch_locked or cap <= 0.0:
		_slip_dir = 0.0
	clutch_slip_energy_j += last_clutch_slip_w * dt
	clutch_temp_c += (last_clutch_slip_w - CLUTCH_COOLING_W_PER_C * (clutch_temp_c - AMBIENT_C)) * dt / CLUTCH_THERMAL_MASS_J_PER_C
	engine_rpm = maxf(omega_e * 60.0 / TAU, 0.0)
	if engine_rpm > eng.redline_rpm * 1.02:
		overrev_s += dt
	# Stall: a closed clutch dragging the engine below the stall speed.
	if running and engine_rpm < eng.idle_rpm * STALL_RPM_FRACTION and _starter_t <= 0.0:
		if clutch_auto:
			clutch_locked = false
			clutch_engagement = 0.0
			engine_rpm = eng.idle_rpm * STALL_RPM_FRACTION
		else:
			engine_running = false
			events.append(&"stall")
	if not running and engine_rpm < 1.0:
		engine_rpm = 0.0
	# Fuel.
	if running:
		var brake_power: float = maxf(t_eng, 0.0) * omega_e
		fuel_flow_lps = eng.fuel_flow_lps(engine_rpm, thr, brake_power, spec.bsfc_min_g_kwh)
		fuel_used_l += fuel_flow_lps * dt
		fuel_l = maxf(fuel_l - fuel_flow_lps * dt, 0.0)
		if fuel_l <= 0.0:
			engine_running = false
			events.append(&"out_of_fuel")
	else:
		fuel_flow_lps = 0.0
	if auto_shift and clutch_auto:
		_auto_shift(throttle_in, shift_omega)
	var wheel_t: float = t_clutch * ratio
	return wheel_t * eff if wheel_t * signf(ratio) > 0.0 else wheel_t / eff


## Hydraulic retarder torque at the driven wheels (positive = braking) and
## its oil heating; the retarder sits on the propeller shaft (after the
## gearbox), so it works in any gear.
func retarder_wheel_torque(retarder: RetarderModel, driven_omega: float, throttle: float, dt: float) -> float:
	if retarder == null or retarder.retarder_stages <= 0:
		last_retarder_w = 0.0
		return 0.0
	var shaft_omega: float = driven_omega * spec.gearbox.final_drive
	var t: float = retarder.retarder_torque(shaft_omega * 60.0 / TAU, throttle)
	last_retarder_w = absf(t * shaft_omega)
	retarder.step(last_retarder_w, dt)
	return t * spec.gearbox.final_drive


func _auto_shift(throttle: float, driven_omega: float) -> void:
	if shift_timer > 0.0:
		return
	var gb: GearboxModel = spec.gearbox
	var eng: EngineModel = spec.engine
	if target_gear <= 0:
		return
	var span: float = eng.redline_rpm - eng.idle_rpm
	var speed_rpm: float = absf(driven_omega * _total_ratio(target_gear)) * 60.0 / TAU
	var up_at: float
	var down_at: float
	if (amt_mode == &"power" or throttle > 0.9) and clutch_locked:
		# Power map: upshift where the next gear's wheel torque overtakes this
		# one's (or at the rev limit); downshift only when lugging below the
		# torque plateau. A dwell after each shift stops hunting on grades,
		# where every shift costs road speed.
		var redline_cut: float = eng.redline_rpm * 0.97
		var forced: bool = speed_rpm > redline_cut or speed_rpm < eng.idle_rpm * 1.1
		if _shift_dwell > 0.0 and not forced:
			return
		var now_t: float = _wheel_torque_at(target_gear, driven_omega)
		if target_gear < gb.gear_count():
			var up_t: float = _wheel_torque_at(target_gear + 1, driven_omega)
			if up_t > 0.0 and (up_t >= now_t or speed_rpm > redline_cut):
				if request_shift(1):
					_shift_dwell = SHIFT_DWELL_S
				return
		if target_gear > 1 and speed_rpm < _lug_rpm():
			var lower_rpm: float = absf(driven_omega * _total_ratio(target_gear - 1)) * 60.0 / TAU
			if lower_rpm < eng.redline_rpm * 0.92:
				if request_shift(-1):
					_shift_dwell = SHIFT_DWELL_S
		return
	if amt_mode == &"power" or throttle > 0.9:
		up_at = eng.idle_rpm + span * 0.92
		down_at = eng.idle_rpm + span * 0.38
	else:
		up_at = eng.idle_rpm + span * lerpf(0.42, 0.75, clampf(throttle, 0.0, 1.0))
		down_at = eng.idle_rpm + span * 0.22
	if speed_rpm > up_at and target_gear < gb.gear_count():
		var next_rpm: float = absf(driven_omega * _total_ratio(target_gear + 1)) * 60.0 / TAU
		if next_rpm > eng.idle_rpm * 1.05:
			request_shift(1)
	elif speed_rpm < down_at and target_gear > 1 and clutch_locked:
		request_shift(-1)
	elif target_gear > 1 and speed_rpm < eng.idle_rpm * 0.9 and throttle > 0.05:
		request_shift(0, 0.0, 1)                     # stopped in a high gear: start in first


## Engine speed (rising side of the curve) where full-load torque first
## reaches LUG_TORQUE_FRACTION of its peak.
func _lug_rpm() -> float:
	var eng: EngineModel = spec.engine
	var peak: float = 0.0
	for t: float in eng.torque_points:
		peak = maxf(peak, t)
	var want: float = peak * LUG_TORQUE_FRACTION
	for i: int in eng.rpm_points.size():
		if eng.torque_points[i] >= want:
			if i == 0:
				return eng.rpm_points[0]
			var t0: float = eng.torque_points[i - 1]
			var t1: float = eng.torque_points[i]
			return lerpf(eng.rpm_points[i - 1], eng.rpm_points[i], (want - t0) / maxf(t1 - t0, 1e-3))
	return eng.idle_rpm


## Full-load wheel torque in gear `g` at this wheel speed (0 if the engine
## would be outside idle..redline).
func _wheel_torque_at(g: int, driven_omega: float) -> float:
	var eng: EngineModel = spec.engine
	var rpm: float = absf(driven_omega * _total_ratio(g)) * 60.0 / TAU
	if rpm < eng.idle_rpm * 1.05 or rpm > eng.redline_rpm * 0.97:
		return 0.0
	return eng.net_torque(rpm, 1.0) * absf(_total_ratio(g))


func consume_events() -> Array[StringName]:
	var e: Array[StringName] = events.duplicate()
	events.clear()
	return e
