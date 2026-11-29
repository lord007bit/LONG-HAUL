class_name VehicleBodyTruck
extends VehicleBody3D
## Baseline for the Stage 1 physics spike: Godot's built-in VehicleBody3D
## (generic raycast vehicle) driven by the same EngineModel/GearboxModel, so
## the benchmark compares chassis/tyre models, not powertrains.

var spec: TruckSpec
var controls: TruckControls = TruckControls.new()
var player_controlled: bool = false
var auto_shift: bool = false
var engine_rpm: float = 0.0
var last_script_usec: int = 0
var _wheels: Array[VehicleWheel3D] = []
## Fairness rules for the spike (all verified in 4.7.2 vehicle_body_3d.cpp):
## - set_engine_force() gives the FULL force to EACH traction wheel, so the
##   axle force is divided by the traction wheel count;
## - VehicleWheel3D.brake is a per-step impulse cap (N·s) that is ignored while
##   that wheel has engine_force ≠ 0, so brake N·m → (T/r)·dt and drive is cut
##   while braking;
## - grip is a Coulomb cap suspension_force·dt·friction_slip with the forward
##   impulse weighted 0.5, so friction_slip = μ/2 for the same μ as TyreModel;
## - drag and rolling resistance are applied exactly as TruckBody applies them.
var surface: StringName = &"asphalt_dry"


func _init(p_spec: TruckSpec = null) -> void:
	spec = p_spec if p_spec != null else TruckSpec.sahyadri_lp1109(3000.0)


func _ready() -> void:
	mass = spec.total_mass()
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, spec.cog_height_m - 0.9, spec.cog_z_m())
	can_sleep = false
	# All resistance is modelled explicitly (tyres, rolling, aero). Godot's
	# default damping (physics/3d/default_linear_damp = 0.1/s, COMBINE) would
	# add ~6.3 kN (m·c·v) at 30 km/h on 7.6 t — spike finding, Stage 1.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	engine_rpm = spec.engine.idle_rpm
	spec.gearbox.set_gear(1)
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(2.3, 1.2, spec.wheelbase_m + 2.4 + spec.tandem_spacing_m * float(spec.axle_count - 2))
	shape.shape = box
	shape.position = Vector3(0, 0.45, 0)
	add_child(shape)
	var half_track: float = spec.track_m * 0.5
	var axles: PackedFloat32Array = spec.axle_z()
	var m: float = spec.total_mass()
	for i: int in spec.wheel_end_count():
		var axle: int = i / 2
		var w: VehicleWheel3D = VehicleWheel3D.new()
		w.position = Vector3(-half_track if i % 2 == 0 else half_track, -0.35, axles[axle])
		w.use_as_steering = axle == 0
		w.use_as_traction = spec.is_driven_axle(axle)
		w.wheel_radius = spec.wheel_radius_m
		w.wheel_rest_length = 0.22
		w.suspension_travel = 0.22
		# Same physical springs/dampers as TruckBody. VehicleBody3D multiplies
		# stiffness and damping by chassis mass (vehicle_body_3d.cpp
		# _update_suspension), so divide by it here.
		w.suspension_stiffness = spec.spring_rate_n_per_m(axle) / m
		w.damping_compression = spec.damper_rate_ns_per_m(axle) / m
		w.damping_relaxation = spec.damper_rate_ns_per_m(axle) / m
		w.suspension_max_force = spec.static_wheel_load_n(axle) * 4.0
		w.wheel_friction_slip = spec.tyre.mu_peak * 0.5
		w.wheel_roll_influence = 0.2
		add_child(w)
		_wheels.append(w)


func speed_ms() -> float:
	return global_transform.basis.z.dot(linear_velocity)


func _physics_process(delta: float) -> void:
	var t0: int = Time.get_ticks_usec()
	if player_controlled:
		controls.read_player_input()
	if controls.shift_up_requested:
		spec.gearbox.shift_up()
		controls.shift_up_requested = false
	if controls.shift_down_requested:
		spec.gearbox.shift_down()
		controls.shift_down_requested = false
	var gb: GearboxModel = spec.gearbox
	var omega: float = 0.0
	var n_tr: int = 0
	for w: VehicleWheel3D in _wheels:
		if w.use_as_traction:
			omega += w.get_rpm() * TAU / 60.0
			n_tr += 1
	omega /= maxf(n_tr, 1)
	var locked_rpm: float = gb.engine_rpm_from_wheel(omega)
	engine_rpm = clampf(maxf(locked_rpm, spec.engine.idle_rpm + 500.0 * controls.throttle), spec.engine.idle_rpm, spec.engine.redline_rpm)
	if auto_shift and controls.throttle > 0.05:
		if engine_rpm > spec.engine.redline_rpm * 0.9 and gb.gear < gb.gear_count():
			gb.shift_up()
		elif gb.gear > 1 and absf(speed_ms()) / spec.wheel_radius_m * gb.forward_ratios[gb.gear - 2] * gb.final_drive * 60.0 / TAU < spec.engine.redline_rpm * 0.6:
			gb.shift_down()
	var axle_torque: float = gb.wheel_torque(spec.engine.net_torque(engine_rpm, controls.throttle)) if gb.gear != 0 else 0.0
	var traction: int = 0
	for w: VehicleWheel3D in _wheels:
		if w.use_as_traction:
			traction += 1
	# VehicleBody3D convention: engine_force pushes along the body's +Z.
	var braking: bool = controls.brake > 0.0 or controls.handbrake
	engine_force = 0.0 if braking else axle_torque / spec.wheel_radius_m / maxf(traction, 1)
	var fz_total: float = 0.0
	for wi: int in _wheels.size():
		var w: VehicleWheel3D = _wheels[wi]
		var fz_wheel: float = spec.static_wheel_load_n(wi / 2)
		var front: bool = w.use_as_steering
		var t_nm: float = spec.brake_torque_per_wheel_nm   # per wheel-end, as LongitudinalSim
		var pedal: float = 1.0 if (controls.handbrake and not front) else controls.brake
		w.brake = t_nm / spec.wheel_radius_m * delta * pedal
		var col: Node3D = w.get_contact_body()
		if col != null:
			surface = SurfaceTags.surface_of(col)
			w.wheel_friction_slip = spec.tyre.effective_mu(fz_wheel, surface) * 0.5
			fz_total += fz_wheel
	var v: Vector3 = linear_velocity
	apply_central_force(-v * v.length() * 0.5 * LongitudinalSim.AIR_DENSITY * spec.drag_cda_m2)
	var fwd: float = speed_ms()
	if absf(fwd) > 0.05:
		apply_central_force(-global_transform.basis.z * signf(fwd) * spec.tyre.rolling_resistance * fz_total)
	steering = move_toward(steering, -controls.steer * 0.6 / (1.0 + absf(speed_ms()) / 15.0), 1.6 * delta)
	last_script_usec = Time.get_ticks_usec() - t0


func telemetry() -> Dictionary:
	return {"speed_kmh": speed_ms() * 3.6, "rpm": engine_rpm, "gear": spec.gearbox.gear,
		"brake_temp_c": 0.0, "surface": surface, "script_usec": last_script_usec}


func reset_to(xform: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = xform
	spec.gearbox.set_gear(1)
