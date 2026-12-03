class_name TruckBody
extends RigidBody3D
## Custom RigidBody3D truck (vehicles-physics §3, D-17). This adapter gathers
## contacts and applies forces; every model lives in pure Sim/VehicleModel
## classes: SuspensionModel (leaf/parabolic/air, bogies), TyreModel (Pacejka,
## relaxation), SteeringModel (Ackermann), Powertrain (engine dynamics,
## turbo, clutch, gearbox, AMT, fuel), RetarderModel (exhaust brake and
## hydraulic retarder), AirBrakeSystem (lag, reservoir, spring brakes),
## BrakeModel (fade), CargoLoad (shift, slosh, fragile, reefer) and
## VehicleCondition (wear, failures). Any axle layout from TruckSpec
## (twin steer, tag/pusher lift axles, tandem drive, tractors). Semi-trailers
## couple at the fifth wheel (TrailerBody + Generic6DOFJoint3D).
##
## The wheel/tyre loop is sub-stepped (SUBSTEPS per physics tick) and
## integrated semi-implicitly (Stage 1 finding: explicit Euler went unstable
## once C·r²·dt/(I·v) > 2). Wheel-ends are ray contacts (duals = one wide
## wheel, rendered as twins).

signal telemetry_updated(t: Dictionary)
signal vehicle_event(id: StringName)

const SUBSTEPS: int = 2
const STEER_LOCK_TIME_S: float = 1.6        # centre to full lock (power steering)
const WEAR_APPLY_S: float = 1.0
const DIFF_LOCK_MAX_KMH: float = 20.0
const LIFT_MAX_PAYLOAD_FRACTION: float = 0.4
const COUPLE_LATERAL_TOL_M: float = 0.30
const COUPLE_HEIGHT_TOL_M: float = 0.18
const COUPLE_YAW_TOL_RAD: float = 0.35
const COUPLE_MAX_SPEED_MS: float = 1.0
const KINGPIN_PITCH_LIMIT_RAD: float = 0.21  # ±12°
const KINGPIN_ROLL_LIMIT_RAD: float = 0.05   # ±3°
const KINGPIN_YAW_LIMIT_RAD: float = 1.48    # ±85° (cab contact)
const IMPACT_G: float = 0.6
const ASR_SLIP: float = 0.12
const ASR_MIN: float = 0.15
const ABS_RETARDER_SLIP: float = 0.15

var spec: TruckSpec
var controls: TruckControls = TruckControls.new()
var player_controlled: bool = false
var steer_angle: float = 0.0
var rig: WheelRig = WheelRig.new()
var powertrain: Powertrain
var air: AirBrakeSystem
var retarder: RetarderModel
var condition: VehicleCondition = VehicleCondition.new()
var wear_rng: SimRng = SimRng.new(&"wear", 1)
var cargo: CargoLoad = null
var trailer: TrailerBody = null
var diff_lock: bool = false
var axle_lifted: bool = false
var engine_rpm: float = 0.0
var last_script_usec: int = 0
var surface_default: StringName = &"asphalt_dry"
var ambient_c: float = 30.0
var wind_ms: Vector3 = Vector3.ZERO
var speed_limit_kmh: float = 0.0             # speed limiter upgrade (0 = none)
## Brake Master 2: the exhaust brake (retarder stage 1) blends in while the
## service brake is pressed, if the driver has not selected a stage.
var exhaust_blend: bool = false
var _blend_active: bool = false
## Steering-wheel input (or a scripted driver): `controls.steer` maps
## straight to the lock fraction, without the keyboard/gamepad speed filter.
var analog_steer: bool = false
var paint: Color = Color("c4623a")
## Decal set, accessories and AC of the model (TruckLook.from_fleet); null: stock.
var look: TruckLook = null
var wear_input: VehicleCondition.WearInput = VehicleCondition.WearInput.new()
var _joint: Generic6DOFJoint3D = null
var _diff_groups: Array = []
var _visual: TruckVisual = null
var _prev_velocity: Vector3 = Vector3.ZERO
var _body_accel: Vector3 = Vector3.ZERO
var _wear_t: float = 0.0
var _slosh_mass: float = 0.0
var _rated_power_w: float = 1.0
var _engine_power_w: float = 0.0
var _clutch_j_prev: float = 0.0
var _overrev_prev: float = 0.0
var _service_km: Dictionary = {}
var _events: Array[StringName] = []
## Stage 8 E5 (G6): cab electricals & cruise control state.
const HEADLIGHT_MODES: Array[StringName] = [&"auto", &"on", &"high", &"off"]
const WIPER_MODES: Array[StringName] = [&"auto", &"on", &"off"]
const CRUISE_MIN_KMH: float = 18.0
var indicator_dir: int = 0                   # -1 left, 0 off, +1 right
var hazard_on: bool = false
var headlight_mode: StringName = &"auto"
var wiper_mode: StringName = &"auto"
var cruise_kmh: float = 0.0
var _blinker_phase: float = 0.0
var _turn_armed: bool = false


func _init(p_spec: TruckSpec = null) -> void:
	spec = p_spec if p_spec != null else TruckSpec.sahyadri_lp1109(3000.0)


## auto_shift proxies the powertrain's automatic shifting (AMT or assist).
var auto_shift: bool:
	get:
		return powertrain.auto_shift if powertrain != null else _auto_shift_pending
	set(value):
		_auto_shift_pending = value
		if powertrain != null:
			powertrain.auto_shift = value
var _auto_shift_pending: bool = false


func _ready() -> void:
	add_to_group(&"trucks")
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	can_sleep = false
	# All resistance is modelled explicitly (tyres, rolling, aero). Godot's
	# default damping (0.1/s, COMBINE) would add ~6.3 kN at 30 km/h on 7.6 t.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	continuous_cd = false
	contact_monitor = true
	max_contacts_reported = 4
	powertrain = Powertrain.new(spec)
	powertrain.auto_shift = _auto_shift_pending or spec.gearbox_type == &"amt"
	air = AirBrakeSystem.for_spec(spec)
	retarder = RetarderModel.for_spec(spec)
	rig.surface_default = surface_default
	rig.has_abs = spec.has_abs
	for comp: Dictionary in _catalog_components():
		_service_km[StringName(comp["id"])] = float(comp.get("service_km", 0.0))
	_rated_power_w = _rated_power()
	_build_rig()
	_apply_mass()
	_build_body()
	_refresh_condition_effects()
	engine_rpm = powertrain.engine_rpm
	_prev_velocity = linear_velocity


func _catalog_components() -> Array[Dictionary]:
	return TruckCatalog.shared().components()


func _rated_power() -> float:
	var p: float = 0.0
	var e: EngineModel = spec.engine
	for i: int in e.rpm_points.size():
		p = maxf(p, e.torque_points[i] * e.rpm_points[i] * TAU / 60.0)
	return maxf(p, 1.0)


func _build_rig() -> void:
	var n: int = spec.axles.size()
	var static_n: PackedFloat32Array = PackedFloat32Array()
	var design_n: PackedFloat32Array = PackedFloat32Array()
	var bt: PackedFloat32Array = PackedFloat32Array()
	for i: int in n:
		static_n.append(spec.static_wheel_load_n(i))
		design_n.append(maxf(spec.axles[i].gvw_load_kg, spec.axle_load_kg(i)) * LongitudinalSim.G * 0.5)
		bt.append(spec.brake_torque_for_axle(i))
	var rate_mul: float = float(spec.get_meta(&"spring_mul", 1.0)) if spec.has_meta(&"spring_mul") else 1.0
	var susp_override: StringName = StringName(spec.get_meta(&"rear_susp", "")) if spec.has_meta(&"rear_susp") else &""
	var legacy: bool = spec.turning_circle_m <= 0.0
	if legacy:
		for a: TruckSpec.AxleSpec in spec.axles:
			a.suspension = &"legacy"
	rig.build(spec.axles, spec.axle_z(), -spec.wheelbase_m * 0.5, spec.tyre, spec.wheel_radius_m, static_n, design_n, bt,
		rate_mul, susp_override)
	if spec.has_meta(&"fade_start_add"):
		for w: WheelRig.Wheel in rig.wheels:
			w.brake.fade_start_c += float(spec.get_meta(&"fade_start_add"))
			w.brake.fade_full_c += float(spec.get_meta(&"fade_start_add"))
	_rebuild_diff_groups()


func _apply_mass() -> void:
	_slosh_mass = cargo.slosh_mass_kg() if cargo != null else 0.0
	mass = maxf(spec.total_mass() - _slosh_mass, 100.0)
	center_of_mass = Vector3(0, spec.cog_height_m - WheelRig.ORIGIN_HEIGHT, spec.cog_z_m())
	var l: float = maxf(spec.length_m, spec.wheelbase_m + 2.4)
	var w: float = spec.width_m
	var h: float = 2.0 * maxf(spec.cog_height_m, 0.8)
	inertia = Vector3(mass * (h * h + l * l) / 12.0, mass * (w * w + l * l) / 12.0, mass * (w * w + h * h) / 12.0)


func _build_body() -> void:
	var front_z: float = spec.wheelbase_m * 0.5 + spec.front_overhang_m
	var length: float = spec.length_m if spec.length_m > 0.0 else spec.wheelbase_m + 2.4 + spec.tandem_spacing_m * float(spec.axle_count - 2)
	if spec.length_m <= 0.0:
		front_z = length * 0.5
	var ground: float = -WheelRig.ORIGIN_HEIGHT
	var bottom: float = ground + maxf(spec.wheel_radius_m + 0.1, 0.55)
	var cab_len: float = spec.cab_length_m
	var cab_h: float = spec.cab_height_m if spec.cab_height_m > 0.0 else 2.2
	_add_box(&"CabCollider", Vector3(spec.width_m, ground + cab_h - bottom, cab_len), Vector3(0, (bottom + ground + cab_h) * 0.5, front_z - cab_len * 0.5))
	var rear_len: float = length - cab_len - 0.05
	var top: float = ground + spec.deck_height_m
	if spec.body_id != &"" and not spec.is_tractor():
		var b: Dictionary = TruckCatalog.shared().body(spec.body_id)
		top = ground + spec.deck_height_m + float(b.get("h", 0.0))
	elif spec.turning_circle_m <= 0.0:
		top = ground + 2.0
	_add_box(&"BodyCollider", Vector3(spec.width_m, top - bottom, rear_len), Vector3(0, (top + bottom) * 0.5, front_z - cab_len - 0.05 - rear_len * 0.5))
	_visual = TruckVisual.build(spec, paint, look)
	add_child(_visual)


func _add_box(n: StringName, size: Vector3, pos: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = n
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(maxf(size.x, 0.1), maxf(size.y, 0.1), maxf(size.z, 0.1))
	shape.shape = box
	shape.position = pos
	add_child(shape)


func _rebuild_diff_groups() -> void:
	# Open cross-axle diffs split torque equally (each wheel spins freely);
	# a locked one couples the axle's two wheels. An open inter-axle diff
	# lets tandem axles turn at different mean speeds; a locked (or absent)
	# one forces equal mean axle speeds.
	_diff_groups = [[], []]
	var driven_axles: Array[int] = []
	for i: int in spec.axles.size():
		if spec.axles[i].driven:
			driven_axles.append(i)
	if diff_lock:
		for ai: int in driven_axles:
			(_diff_groups[0] as Array).append([ai * 2, ai * 2 + 1])
	if driven_axles.size() > 1 and (not spec.inter_axle_diff or diff_lock):
		(_diff_groups[1] as Array).append(driven_axles)


func _physics_process(_delta: float) -> void:
	if player_controlled:
		controls.read_player_input()
	if controls.couple_toggle_requested:
		controls.couple_toggle_requested = false
		if trailer != null:
			uncouple()
		else:
			try_couple_nearest()
	if controls.lift_axle_toggle_requested:
		controls.lift_axle_toggle_requested = false
		set_axle_lifted(not axle_lifted)


func speed_ms() -> float:
	# Truck forward is local +Z (cab at +Z).
	return global_transform.basis.z.dot(linear_velocity)


func _blend_exhaust() -> void:
	if not exhaust_blend:
		return
	if controls.brake > 0.2 and retarder.stage == 0 and retarder.max_stage() > 0:
		retarder.set_stage(1)
		_blend_active = true
	elif _blend_active and controls.brake <= 0.05:
		retarder.set_stage(0)
		_blend_active = false


func _consume_controls(fwd_speed: float) -> void:
	if controls.shift_up_requested:
		controls.shift_up_requested = false
		powertrain.request_shift(1, controls.clutch)
	if controls.shift_down_requested:
		controls.shift_down_requested = false
		powertrain.request_shift(-1, controls.clutch)
	if controls.retarder_delta != 0:
		retarder.set_stage(retarder.stage + controls.retarder_delta)
		controls.retarder_delta = 0
		_blend_active = false
	_blend_exhaust()
	if controls.parking_toggle_requested:
		controls.parking_toggle_requested = false
		air.parking_applied = not air.parking_applied
	if controls.diff_lock_toggle_requested:
		controls.diff_lock_toggle_requested = false
		set_diff_lock(not diff_lock, fwd_speed)
	if controls.engine_toggle_requested:
		controls.engine_toggle_requested = false
		powertrain.toggle_engine()
	if controls.indicator_left_requested:
		controls.indicator_left_requested = false
		indicator_dir = 0 if indicator_dir == -1 else -1
		_turn_armed = false
		_blinker_phase = 0.0
	if controls.indicator_right_requested:
		controls.indicator_right_requested = false
		indicator_dir = 0 if indicator_dir == 1 else 1
		_turn_armed = false
		_blinker_phase = 0.0
	if controls.hazard_toggle_requested:
		controls.hazard_toggle_requested = false
		hazard_on = not hazard_on
		_blinker_phase = 0.0
	if controls.headlight_cycle_requested:
		controls.headlight_cycle_requested = false
		var hi: int = (HEADLIGHT_MODES.find(headlight_mode) + 1) % HEADLIGHT_MODES.size()
		headlight_mode = HEADLIGHT_MODES[hi]
		_events.append(StringName("lights_" + String(headlight_mode)))
	if controls.wipers_cycle_requested:
		controls.wipers_cycle_requested = false
		var wi: int = (WIPER_MODES.find(wiper_mode) + 1) % WIPER_MODES.size()
		wiper_mode = WIPER_MODES[wi]
		_events.append(StringName("wipers_" + String(wiper_mode)))
	if controls.cruise_toggle_requested:
		controls.cruise_toggle_requested = false
		if cruise_kmh > 0.0:
			cruise_kmh = 0.0
			_events.append(&"cruise_off")
		elif fwd_speed * 3.6 >= CRUISE_MIN_KMH and powertrain.engine_running and not air.parking_applied:
			var cap_kmh: float = speed_limit_kmh if speed_limit_kmh > 0.0 else 95.0
			cruise_kmh = clampf(roundf(fwd_speed * 3.6), 20.0, cap_kmh)
			_events.append(&"cruise_set")
	if cruise_kmh > 0.0 and (controls.brake > 0.08 or controls.handbrake or air.parking_applied
			or not powertrain.engine_running or powertrain.target_gear <= 0):
		cruise_kmh = 0.0
		_events.append(&"cruise_off")


func set_diff_lock(on: bool, fwd_speed: float = 0.0) -> bool:
	if on and (not spec.has_diff_lock or absf(fwd_speed) * 3.6 > DIFF_LOCK_MAX_KMH):
		_events.append(&"diff_lock_refused")
		return false
	diff_lock = on
	_rebuild_diff_groups()
	return true


## Raises/lowers the liftable (tag/pusher) axles. Raising is refused above
## LIFT_MAX_PAYLOAD_FRACTION of the legal payload (the remaining axles would
## be overloaded).
func set_axle_lifted(on: bool) -> bool:
	var any: bool = false
	for w: WheelRig.Wheel in rig.wheels:
		any = any or w.liftable
	if not any:
		return false
	if on and spec.payload_kg > spec.max_payload_kg() * LIFT_MAX_PAYLOAD_FRACTION:
		_events.append(&"lift_refused")
		return false
	axle_lifted = on
	for w: WheelRig.Wheel in rig.wheels:
		if w.liftable:
			w.lifted = on
	return true


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var t0: int = Time.get_ticks_usec()
	var dt: float = state.step
	var basis: Basis = state.transform.basis
	var fwd_speed: float = basis.z.dot(state.linear_velocity)
	_consume_controls(fwd_speed)
	var a_world: Vector3 = (state.linear_velocity - _prev_velocity) / dt
	_prev_velocity = state.linear_velocity
	_body_accel = basis.inverse() * a_world
	# Steering: rate-limited, speed-sensitive for digital input.
	var max_steer: float = spec.max_steer_rad()
	var target: float = clampf(controls.steer, -1.0, 1.0) * max_steer if analog_steer \
		else SteeringModel.speed_limited_target(controls.steer, max_steer, fwd_speed)
	steer_angle = move_toward(steer_angle, target, max_steer / STEER_LOCK_TIME_S * dt)
	if indicator_dir != 0 and max_steer > 0.01:
		if float(indicator_dir) * steer_angle > max_steer * 0.28:
			_turn_armed = true
		elif _turn_armed and absf(steer_angle) < max_steer * 0.08:
			indicator_dir = 0
			_turn_armed = false
	# 1) Contacts + suspension.
	var exclude: Array[RID] = [get_rid()]
	if trailer != null:
		exclude.append(trailer.get_rid())
	rig.contacts(state, exclude, dt)
	rig.kinematics(state, steer_angle, spec.wheelbase_m, dt)
	# 2) Brakes: air system → service + spring fractions.
	var running: bool = powertrain.engine_running
	air.step(controls.brake, (powertrain.engine_rpm / spec.engine.redline_rpm) if running else 0.0, dt)
	rig.set_brakes(air.service_fraction(), air.spring_fraction(), controls.handbrake, condition.brake_torque_factor())
	if trailer != null:
		trailer.brake_service = air.service_fraction()
		trailer.brake_spring = air.spring_fraction()
	# 3) Powertrain and tyres, sub-stepped.
	var throttle: float = controls.throttle
	if cruise_kmh > 0.0 and controls.brake <= 0.05:
		var cruise_thr: float = clampf((cruise_kmh - fwd_speed * 3.6) * 0.12 + 0.16, 0.0, 1.0)
		throttle = maxf(throttle, cruise_thr)
	if speed_limit_kmh > 0.0 and fwd_speed * 3.6 > speed_limit_kmh:
		throttle = 0.0
	if spec.has_abs:
		throttle *= _asr_factor()
	var sub_dt: float = dt / SUBSTEPS
	var n_driven: int = maxi(rig.driven_count(), 1)
	var ground_omega: float = fwd_speed / spec.wheel_radius_m
	for _s: int in SUBSTEPS:
		var omega_d: float = rig.driven_omega()
		var axle_t: float = powertrain.step(sub_dt, throttle, controls.clutch, controls.brake, omega_d, retarder, ground_omega)
		var ret_t: float = powertrain.retarder_wheel_torque(retarder, omega_d, throttle, sub_dt)
		if spec.has_abs and _abs_retarder_cut():
			ret_t = 0.0      # ABS controls endurance braking (ECE R13 Annex 13)
		var per_wheel: float = (axle_t - signf(omega_d) * ret_t) / float(n_driven)
		var extra: float = powertrain.reflected_inertia() / float(n_driven)
		for w: WheelRig.Wheel in rig.wheels:
			var on: bool = w.driven and not w.lifted
			w.drive_t = per_wheel if on else 0.0
			w.inertia_extra = extra if on else 0.0
		rig.substep(sub_dt, _diff_groups[0], _diff_groups[1])
	rig.apply_tyre_forces(state, SUBSTEPS, dt)
	engine_rpm = powertrain.engine_rpm
	_engine_power_w = maxf(powertrain.last_engine_torque, 0.0) * engine_rpm * TAU / 60.0
	# 4) Aerodynamic drag (+ crosswind) at the centre of mass.
	var v_air: Vector3 = state.linear_velocity - wind_ms
	state.apply_central_force(-v_air * v_air.length() * 0.5 * LongitudinalSim.AIR_DENSITY * spec.drag_cda_m2)
	# 5) Cargo: slosh force, shifted-load moment.
	if cargo != null:
		_cargo_step(state, dt)
	# 6) Wear and condition.
	_accumulate_wear(state, dt, fwd_speed)
	for e: StringName in powertrain.consume_events():
		_events.append(e)
	last_script_usec = Time.get_ticks_usec() - t0


## Anti-slip regulation (fitted with ABS): trims the throttle when a driven
## wheel's slip ratio passes ASR_SLIP, down to ASR_MIN at ASR_SLIP + 0.15.
func _asr_factor() -> float:
	var worst: float = 0.0
	for w: WheelRig.Wheel in rig.wheels:
		if w.driven and w.contact and not w.lifted:
			worst = maxf(worst, w.slip_ratio)
	return clampf(1.0 - (worst - ASR_SLIP) / 0.15, ASR_MIN, 1.0)


## True while a driven wheel is locking under braking: the ABS module then
## switches the retarder/exhaust brake off so it cannot lock the drive axle.
func _abs_retarder_cut() -> bool:
	for w: WheelRig.Wheel in rig.wheels:
		if w.driven and w.contact and not w.lifted and w.slip_ratio < -ABS_RETARDER_SLIP:
			return true
	return false


func _deck_center() -> Vector3:
	var front_z: float = spec.wheelbase_m * 0.5 + spec.front_overhang_m
	var z: float = front_z - spec.cab_length_m - spec.body_length_m * 0.5
	return Vector3(0, spec.deck_height_m - WheelRig.ORIGIN_HEIGHT, z)


func _cargo_step(state: PhysicsDirectBodyState3D, dt: float) -> void:
	var a: Vector3 = _body_accel
	var basis: Basis = state.transform.basis
	# Gravity in the body frame: a rolled or pitched deck tips the free
	# surface, so the liquid feels -g_body as an in-plane acceleration.
	var g_body: Vector3 = basis.inverse() * Vector3(0, -LongitudinalSim.G, 0)
	var accel: Vector3 = Vector3(a.x - g_body.x, a.y, a.z - g_body.z)
	var f: Vector2 = cargo.step(accel, dt, ambient_c)
	var base: Vector3 = _deck_center() + Vector3(0, cargo.cog_above_deck(), 0)
	if _slosh_mass > 0.0:
		# The sloshing mass is not part of the rigid body. It presses on the
		# tank floor (body -Y, at its displaced position) and on the walls
		# (the pendulum spring/damper force).
		var off: Vector3 = Vector3(cargo.slosh_x.x, 0, cargo.slosh_z.x)
		state.apply_force(basis * Vector3(0, _slosh_mass * g_body.y, 0), basis * (base + off))
		state.apply_force(basis * Vector3(f.x, 0, f.y), basis * base)
	elif cargo.shift != Vector2.ZERO:
		# A shifted block moves the cargo weight: equivalent moment pair.
		var w: Vector3 = Vector3(0, -cargo.mass_kg * LongitudinalSim.G, 0)
		state.apply_force(w, basis * (base + Vector3(cargo.shift.x, 0, cargo.shift.y)))
		state.apply_force(-w, basis * base)


func _accumulate_wear(state: PhysicsDirectBodyState3D, dt: float, fwd_speed: float) -> void:
	var wi: VehicleCondition.WearInput = wear_input
	wi.km += absf(fwd_speed) * dt / 1000.0
	wi.engine_load_hours += dt / 3600.0 * clampf(_engine_power_w / _rated_power_w, 0.0, 1.0)
	wi.clutch_slip_j += powertrain.clutch_slip_energy_j - _clutch_j_prev
	_clutch_j_prev = powertrain.clutch_slip_energy_j
	wi.overrev_s += powertrain.overrev_s - _overrev_prev
	_overrev_prev = powertrain.overrev_s
	wi.brake_energy_j += rig.brake_work_j
	if rig.max_brake_temp() > rig.wheels[0].brake.fade_start_c:
		wi.brake_hot_s += dt
	wi.tyre_slip_j += rig.slip_work_j
	var vg: float = absf(_body_accel.y) / LongitudinalSim.G
	if vg > IMPACT_G and vg < 6.0:
		wi.impacts_g += (vg - IMPACT_G) * dt * 10.0
	var gvw: float = spec.gvw_kg if spec.gvw_kg > 0.0 else spec.total_mass()
	wi.overload_ratio = lerpf(wi.overload_ratio, spec.total_mass() / gvw, 0.01)
	for i: int in state.get_contact_count():
		var j: Vector3 = state.get_contact_impulse(i)
		wi.collision_j += j.length_squared() / (2.0 * mass)
	var derate: float = condition.step_coolant(_engine_power_w, _rated_power_w, ambient_c, absf(fwd_speed), dt)
	if condition.coolant_c > VehicleCondition.COOLANT_DERATE_C:
		wi.hot_coolant_s += dt
	powertrain.engine_power_factor = condition.engine_power_factor() * derate
	_wear_t += dt
	if _wear_t >= WEAR_APPLY_S:
		_wear_t = 0.0
		var fails: Array[StringName] = condition.apply(wi, wear_rng, _service_km)
		for f: StringName in fails:
			_events.append(StringName("failure_" + String(f)))
		wear_input = VehicleCondition.WearInput.new()
		wear_input.overload_ratio = wi.overload_ratio
		_refresh_condition_effects()


## Re-applies the condition's effects after an outside change (roadside fix).
func refresh_condition() -> void:
	if powertrain != null and rig != null:
		_refresh_condition_effects()


func _refresh_condition_effects() -> void:
	powertrain.clutch_capacity_factor = condition.clutch_capacity_factor()
	rig.grip_factor = condition.tyre_grip_factor()
	air.leak_bar_per_s = condition.air_leak_bar_per_s()
	var rate: float = condition.spring_rate_factor()
	for w: WheelRig.Wheel in rig.wheels:
		w.susp.condition_rate_factor = rate


## Loads cargo onto the deck (rigid trucks): updates payload, mass, CoG and
## suspension statics. Pass null to unload.
func load_cargo(c: CargoLoad) -> void:
	cargo = c
	spec.payload_kg = c.mass_kg if c != null else 0.0
	if c != null:
		spec.cargo_cog_above_deck_m = c.cog_above_deck()
	_rebuild_static_loads()
	_apply_mass()


func _rebuild_static_loads() -> void:
	for w: WheelRig.Wheel in rig.wheels:
		var n: float = spec.static_wheel_load_n(w.axle)
		if w.susp.kind == &"legacy":
			w.susp.k_main = n / TruckSpec.STATIC_SAG_M
		elif w.susp.kind == &"air":
			w.susp.air_preload_n = n
		w.brake_torque_max = spec.brake_torque_for_axle(w.axle)
		w.brake.max_torque_nm = w.brake_torque_max


# --- fifth wheel -----------------------------------------------------------

func fifth_wheel_local() -> Vector3:
	return Vector3(0, spec.fifth_wheel_height_m - WheelRig.ORIGIN_HEIGHT, spec.wheelbase_m * 0.5 - spec.fifth_wheel_offset_m)


func fifth_wheel_global() -> Vector3:
	return global_transform * fifth_wheel_local()


## Checks the coupling tolerances (lateral/longitudinal, height, angle,
## relative speed) against a trailer's kingpin. Returns "" when OK or the
## reason key.
func coupling_problem(t: TrailerBody) -> StringName:
	if not spec.is_tractor():
		return &"not_tractor"
	var fw: Vector3 = fifth_wheel_global()
	var kp: Vector3 = t.kingpin_global()
	var d: Vector3 = global_transform.basis.inverse() * (kp - fw)
	if Vector2(d.x, d.z).length() > COUPLE_LATERAL_TOL_M:
		return &"position"
	if absf(d.y) > COUPLE_HEIGHT_TOL_M:
		return &"height"
	var yaw: float = absf(global_transform.basis.z.signed_angle_to(t.global_transform.basis.z, Vector3.UP))
	if yaw > COUPLE_YAW_TOL_RAD:
		return &"angle"
	if (linear_velocity - t.linear_velocity).length() > COUPLE_MAX_SPEED_MS:
		return &"speed"
	return &""


func try_couple_nearest() -> bool:
	if not is_inside_tree():
		return false
	for n: Node in get_tree().get_nodes_in_group(&"trailers"):
		var t: TrailerBody = n as TrailerBody
		if t != null and t.tractor == null and coupling_problem(t) == &"":
			couple(t)
			return true
	_events.append(&"couple_failed")
	return false


## Couples a trailer at the kingpin with a Generic6DOFJoint3D: locked
## translation, free yaw (limited by cab contact), limited pitch and roll.
## Snaps the trailer so its kingpin sits on the plate (within tolerance).
func couple(t: TrailerBody) -> void:
	# A solo tractor may carry a virtual kingpin load (payload_kg) for
	# tests and AI; coupled, the real trailer loads the fifth wheel.
	if spec.payload_kg != 0.0:
		spec.payload_kg = 0.0
		_rebuild_static_loads()
		_apply_mass()
	var fw: Vector3 = fifth_wheel_global()
	t.global_position += fw - t.kingpin_global()
	trailer = t
	t.tractor = self
	t.set_coupled(true)
	add_collision_exception_with(t)
	_joint = Generic6DOFJoint3D.new()
	_joint.name = &"FifthWheel"
	add_child(_joint)
	_joint.global_transform = Transform3D(global_transform.basis, fw)
	_joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	_joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, true)
	for setter: StringName in [&"set_param_x", &"set_param_y", &"set_param_z"]:
		_joint.call(setter, Generic6DOFJoint3D.PARAM_LINEAR_LOWER_LIMIT, 0.0)
		_joint.call(setter, Generic6DOFJoint3D.PARAM_LINEAR_UPPER_LIMIT, 0.0)
	_joint.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	_joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -KINGPIN_PITCH_LIMIT_RAD)
	_joint.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, KINGPIN_PITCH_LIMIT_RAD)
	_joint.set_flag_y(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	_joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -KINGPIN_YAW_LIMIT_RAD)
	_joint.set_param_y(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, KINGPIN_YAW_LIMIT_RAD)
	_joint.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, true)
	_joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT, -KINGPIN_ROLL_LIMIT_RAD)
	_joint.set_param_z(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT, KINGPIN_ROLL_LIMIT_RAD)
	_joint.node_a = get_path()
	_joint.node_b = t.get_path()
	_events.append(&"coupled")


func uncouple() -> bool:
	if trailer == null:
		return false
	if absf(speed_ms()) > COUPLE_MAX_SPEED_MS:
		_events.append(&"uncouple_refused")
		return false
	if _joint != null:
		_joint.queue_free()
		_joint = null
	remove_collision_exception_with(trailer)
	trailer.set_coupled(false)
	trailer.tractor = null
	trailer = null
	_events.append(&"uncoupled")
	return true


## Articulation angle (rad, + = trailer swung to the truck's left).
func articulation_rad() -> float:
	if trailer == null:
		return 0.0
	return global_transform.basis.z.signed_angle_to(trailer.global_transform.basis.z, global_transform.basis.y)


func _process(delta: float) -> void:
	if indicator_dir != 0 or hazard_on:
		_blinker_phase = fmod(_blinker_phase + delta * 1.5, 1.0)
	else:
		_blinker_phase = 0.0
	if _visual != null:
		_visual.update_wheels(rig, steer_angle, delta)
		_visual.update_gauges(absf(speed_ms()) * 3.6, engine_rpm, spec.engine.redline_rpm,
			powertrain.fuel_l / maxf(spec.fuel_tank_l, 1.0))
	for e: StringName in _events:
		vehicle_event.emit(e)
	_events.clear()
	telemetry_updated.emit(telemetry())


func telemetry() -> Dictionary:
	var surface: StringName = rig.wheels[0].surface if not rig.wheels.is_empty() else surface_default
	var warnings: Array[StringName] = []
	if air.low_pressure_warning():
		warnings.append(&"air_low")
	if condition.coolant_c > VehicleCondition.COOLANT_DERATE_C:
		warnings.append(&"overheat")
	if powertrain.fuel_l < spec.fuel_tank_l * 0.1:
		warnings.append(&"fuel_low")
	if rig.max_brake_temp() > rig.wheels[0].brake.fade_start_c:
		warnings.append(&"brakes_hot")
	for f: StringName in condition.failures:
		warnings.append(StringName("fail_" + String(f)))
	return {"speed_kmh": speed_ms() * 3.6, "rpm": engine_rpm, "redline_rpm": spec.engine.redline_rpm,
		"idle_rpm": spec.engine.idle_rpm, "gear": powertrain.gear(), "target_gear": powertrain.target_gear,
		"shift_from": powertrain.shift_from_gear, "shifting": powertrain.is_shifting(),
		"brake_temp_c": rig.max_brake_temp(), "surface": surface, "script_usec": last_script_usec,
		"air_bar": air.reservoir_bar, "air_system": air.system, "parking": air.parking_applied or air.spring_fraction() > 0.5,
		"retarder_stage": retarder.stage, "retarder_max": retarder.max_stage(), "retarder_oil_c": retarder.oil_c,
		"diff_lock": diff_lock, "axle_lifted": axle_lifted, "fuel_l": powertrain.fuel_l, "fuel_tank_l": spec.fuel_tank_l,
		"fuel_lph": powertrain.fuel_flow_lps * 3600.0, "coolant_c": condition.coolant_c, "clutch": powertrain.clutch_engagement,
		"clutch_auto": powertrain.clutch_auto, "engine_running": powertrain.engine_running, "boost": powertrain.boost,
		"articulation_deg": rad_to_deg(articulation_rad()), "coupled": trailer != null, "abs": spec.has_abs,
		"cargo_damage": cargo.damage if cargo != null else 0.0, "steer_deg": rad_to_deg(steer_angle),
		"odometer_km": condition.odometer_km, "auto_shift": powertrain.auto_shift, "warnings": warnings,
		"indicator": indicator_dir, "hazard": hazard_on, "blinker_lit": (indicator_dir != 0 or hazard_on) and _blinker_phase < 0.52,
		"headlights": headlight_mode, "wipers": wiper_mode, "cruise_kmh": cruise_kmh,
		"mass_kg": spec.total_mass(), "wheel_locked": rig.any_locked(),
		"lateral_g": _body_accel.x / 9.81, "long_g": _body_accel.z / 9.81,
		"fade_start_c": rig.wheels[0].brake.fade_start_c if not rig.wheels.is_empty() else 250.0}


## Cab camera on/off: the visual swaps to its cheap inside glazing.
func set_cab_view(on: bool) -> void:
	if _visual != null:
		_visual.set_cab_view(on)


## Driver's eye point in the truck's local frame (cockpit camera).
func cab_eye_local() -> Vector3:
	return (_visual.transform * _visual.cab_eye) if _visual != null else Vector3(-0.55, 1.0, 2.2)


func reset_to(xform: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = xform
	_prev_velocity = Vector3.ZERO
	rig.reset()
	steer_angle = 0.0
	powertrain.request_shift(0, 1.0, 1)
	powertrain.shift_timer = 0.0
	if trailer != null:
		trailer.align_to_tractor(self)



## Result of one wheel sub-step (pure; unit-tested in test_vehicle_models).
class WheelStep:
	var omega: float
	var fx: float
	var fy: float
	var slip: float
	var angle: float


## One semi-implicit wheel sub-step. Solves
##   I·Δω/dt = T_drive − r·(Fx + k·Δω) − T_brake,   k = ∂Fx/∂ω
## so the stiff tyre cannot make the wheel oscillate. Brake torque can lock
## the wheel but never reverse it. Static and deterministic.
static func wheel_substep(tyre: TyreModel, omega: float, v_long: float, v_lat: float, drive_t: float,
		brake_t: float, load: float, surface: StringName, radius: float, inertia: float, dt: float,
		relaxed_angle: float = NAN) -> WheelStep:
	var out: WheelStep = WheelStep.new()
	var denom: float = maxf(absf(v_long), 1.5)
	var raw: float = (omega * radius - v_long) / denom
	var slip: float = clampf(raw, -1.0, 1.0)
	var angle: float = atan2(v_lat, denom) if is_nan(relaxed_angle) else relaxed_angle
	var f: Vector2 = tyre.forces(slip, angle, load, surface)
	var k: float = 0.0
	if absf(raw) < 1.0:
		var h: float = 1e-4
		var f2: Vector2 = tyre.forces(slip + h, angle, load, surface)
		k = maxf((f2.x - f.x) / h, 0.0) * radius / denom
	var eff: float = inertia / dt + radius * k
	var free_t: float = drive_t - f.x * radius
	var d_omega: float
	if omega == 0.0 and absf(free_t) <= brake_t:
		d_omega = 0.0                                   # held by the brake
	else:
		var dir: float = signf(omega) if omega != 0.0 else signf(free_t)
		d_omega = (free_t - dir * brake_t) / eff
		if omega != 0.0 and signf(omega + d_omega) != signf(omega) and brake_t > 0.0:
			d_omega = -omega                            # lock, never reverse
	out.omega = omega + d_omega
	out.fx = f.x + k * d_omega                          # force consistent with the new ω
	out.fy = f.y
	out.slip = slip
	out.angle = angle
	return out
