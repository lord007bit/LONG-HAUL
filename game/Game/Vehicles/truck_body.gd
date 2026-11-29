class_name TruckBody
extends RigidBody3D
## Custom RigidBody3D truck (vehicles-physics §3.1, architecture §6.2 rule 6).
## This adapter only gathers contacts (ray casts) and applies forces; the
## engine, gearbox, tyre and brake maths live in pure Sim/VehicleModel classes.
## The wheel-spin/tyre loop is sub-stepped (SUBSTEPS per physics tick) and
## integrated semi-implicitly: the tyre force is linearised around the current
## slip, so the stiff wheel/tyre coupling stays stable at any speed. (Stage 1
## spike finding: explicit Euler went unstable once C·r²·dt/(I·v) > 2, which
## capped the truck at ~33 km/h. See docs/stage-1/stage-1-report.md.)
## Any axle count from TruckSpec (axle 0 steered, the rest driven); each
## wheel-end is one contact (rear duals act as one wide wheel).

signal telemetry_updated(t: Dictionary)

const SUBSTEPS: int = 2
const WHEEL_INERTIA: float = 18.0           # kg·m², dual wheel set (cal)
const STEER_MAX_RAD: float = 0.6            # ~34°
const STEER_RATE: float = 1.6               # rad/s
const SUSPENSION_TRAVEL: float = 0.22       # m

var spec: TruckSpec
var controls: TruckControls = TruckControls.new()
var player_controlled: bool = false
var auto_shift: bool = false
var steer_angle: float = 0.0
var wheels: Array[Dictionary] = []
var brakes: Array[BrakeModel] = []
var engine_rpm: float = 0.0
var last_script_usec: int = 0
var surface_default: StringName = &"asphalt_dry"
var _visual_wheels: Array[MeshInstance3D] = []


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
	continuous_cd = false
	engine_rpm = spec.engine.idle_rpm
	spec.gearbox.set_gear(1)
	_build_body()
	var half_track: float = spec.track_m * 0.5
	var axles: PackedFloat32Array = spec.axle_z()
	for i: int in spec.wheel_end_count():
		var axle: int = i / 2
		var mount: Vector3 = Vector3(-half_track if i % 2 == 0 else half_track, -0.35, axles[axle])
		wheels.append({"mount": mount, "front": axle == 0, "driven": spec.is_driven_axle(axle), "omega": 0.0,
			"compression": 0.0, "load": 0.0, "contact": false, "surface": surface_default,
			"slip_ratio": 0.0, "slip_angle": 0.0,
			"k": spec.spring_rate_n_per_m(axle), "c": spec.damper_rate_ns_per_m(axle)})
		var b: BrakeModel = BrakeModel.new()
		# Per wheel-end (rear duals share one drum), same as LongitudinalSim.
		b.max_torque_nm = spec.brake_torque_per_wheel_nm
		brakes.append(b)
		var wm: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = spec.wheel_radius_m
		cyl.bottom_radius = spec.wheel_radius_m
		cyl.height = 0.3 if axle == 0 else 0.55
		wm.mesh = cyl
		wm.rotation = Vector3(0, 0, PI / 2)
		add_child(wm)
		_visual_wheels.append(wm)


func _build_body() -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(2.3, 1.2, spec.wheelbase_m + 2.4 + spec.tandem_spacing_m * float(spec.axle_count - 2))
	shape.shape = box
	shape.position = Vector3(0, 0.45, 0)
	add_child(shape)
	var cab: MeshInstance3D = MeshInstance3D.new()
	var cab_mesh: BoxMesh = BoxMesh.new()
	cab_mesh.size = Vector3(2.3, 2.0, 1.8)
	cab.mesh = cab_mesh
	cab.position = Vector3(0, 1.0, spec.wheelbase_m * 0.5 + 0.6)
	var cab_mat: StandardMaterial3D = StandardMaterial3D.new()
	cab_mat.albedo_color = Color("c4623a")
	cab.material_override = cab_mat
	add_child(cab)
	var deck: MeshInstance3D = MeshInstance3D.new()
	var deck_mesh: BoxMesh = BoxMesh.new()
	deck_mesh.size = Vector3(2.3, 1.4, spec.wheelbase_m + 0.4)
	deck.mesh = deck_mesh
	deck.position = Vector3(0, 0.75, -0.7)
	var deck_mat: StandardMaterial3D = StandardMaterial3D.new()
	deck_mat.albedo_color = Color("1f6b45")
	deck.material_override = deck_mat
	add_child(deck)


func _physics_process(_delta: float) -> void:
	if player_controlled:
		controls.read_player_input()
	if controls.shift_up_requested:
		spec.gearbox.shift_up()
		controls.shift_up_requested = false
	if controls.shift_down_requested:
		spec.gearbox.shift_down()
		controls.shift_down_requested = false


func speed_ms() -> float:
	# Truck forward is local +Z (cab at +Z).
	return global_transform.basis.z.dot(linear_velocity)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var t0: int = Time.get_ticks_usec()
	var dt: float = state.step
	var basis: Basis = state.transform.basis
	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	var fwd_speed: float = basis.z.dot(state.linear_velocity)
	# Steering: rate-limited, reduced with speed.
	var target: float = controls.steer * STEER_MAX_RAD / (1.0 + absf(fwd_speed) / 15.0)
	steer_angle = move_toward(steer_angle, target, STEER_RATE * dt)
	if auto_shift:
		_auto_shift(fwd_speed)
	# 1) Contacts + suspension (once per tick).
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
	query.exclude = [get_rid()]
	var ray_len: float = SUSPENSION_TRAVEL + spec.wheel_radius_m
	for i: int in wheels.size():
		var w: Dictionary = wheels[i]
		var origin: Vector3 = state.transform * (w["mount"] as Vector3)
		query.from = origin
		query.to = origin - basis.y * ray_len
		var hit: Dictionary = space.intersect_ray(query)
		var prev_comp: float = w["compression"]
		if hit.is_empty():
			w["contact"] = false
			w["compression"] = 0.0
			w["load"] = 0.0
			continue
		var dist: float = origin.distance_to(hit["position"])
		var comp: float = clampf(ray_len - dist, 0.0, SUSPENSION_TRAVEL)
		var comp_vel: float = (comp - prev_comp) / dt
		var fz: float = maxf(float(w["k"]) * comp + float(w["c"]) * comp_vel, 0.0)
		w["contact"] = true
		w["compression"] = comp
		w["load"] = fz
		w["point"] = hit["position"]
		w["normal"] = hit["normal"]
		var col: Object = hit.get("collider")
		w["surface"] = SurfaceTags.surface_of(col, surface_default)
		state.apply_force((hit["normal"] as Vector3) * fz, (hit["position"] as Vector3) - state.transform.origin)
	# 2) Powertrain: engine speed from driven wheels (clutch slips near idle).
	var gb: GearboxModel = spec.gearbox
	var driven_omega: float = 0.0
	var driven_n: int = 0
	for w: Dictionary in wheels:
		if w["driven"]:
			driven_omega += w["omega"]
			driven_n += 1
	driven_omega /= maxf(driven_n, 1)
	var locked_rpm: float = gb.engine_rpm_from_wheel(driven_omega)
	engine_rpm = clampf(maxf(locked_rpm, spec.engine.idle_rpm + 500.0 * controls.throttle), spec.engine.idle_rpm, spec.engine.redline_rpm)
	var axle_torque: float = gb.wheel_torque(spec.engine.net_torque(engine_rpm, controls.throttle)) if gb.gear != 0 else 0.0
	# 3) Tyre forces with sub-stepped wheel spin.
	var sub_dt: float = dt / SUBSTEPS
	var total_force: Dictionary = {}
	for i: int in wheels.size():
		var w: Dictionary = wheels[i]
		if not w["contact"]:
			w["omega"] = float(w["omega"]) * 0.98
			continue
		var steer: float = steer_angle if w["front"] else 0.0
		var wheel_basis: Basis = basis.rotated(basis.y, -steer)
		var r_vec: Vector3 = (w["point"] as Vector3) - state.transform.origin
		var v_point: Vector3 = state.linear_velocity + state.angular_velocity.cross(r_vec)
		var v_long: float = wheel_basis.z.dot(v_point)
		var v_lat: float = wheel_basis.x.dot(v_point)
		var drive_t: float = axle_torque / driven_n if w["driven"] else 0.0
		var pedal: float = 1.0 if (controls.handbrake and not w["front"]) else controls.brake
		var brake_t: float = brakes[i].torque(pedal)
		if spec.has_abs:
			# Ideal ABS (D-16): cap brake torque just below the torque that
			# would take the tyre past peak grip, so the wheel never locks.
			var peak_t: float = spec.tyre.effective_mu(w["load"], w["surface"]) * float(w["load"]) * spec.wheel_radius_m
			brake_t = minf(brake_t, peak_t * TruckSpec.ABS_EFFICIENCY)
		var fx_acc: float = 0.0
		var fy_acc: float = 0.0
		var omega: float = w["omega"]
		for s: int in SUBSTEPS:
			var r: WheelStep = wheel_substep(spec.tyre, omega, v_long, v_lat, drive_t, brake_t, w["load"], w["surface"],
				spec.wheel_radius_m, WHEEL_INERTIA, sub_dt)
			fx_acc += r.fx
			fy_acc += r.fy
			omega = r.omega
			w["slip_ratio"] = r.slip
			w["slip_angle"] = r.angle
		w["omega"] = omega
		var fx: float = fx_acc / SUBSTEPS
		var fy: float = fy_acc / SUBSTEPS
		# Rolling resistance opposes travel.
		fx -= signf(v_long) * spec.tyre.rolling_force(w["load"]) if absf(v_long) > 0.05 else 0.0
		var force: Vector3 = wheel_basis.z * fx + wheel_basis.x * fy
		state.apply_force(force, r_vec)
		brakes[i].step(absf(brake_t * omega), absf(v_long), dt)
	# 4) Aerodynamic drag at the centre of mass.
	var v: Vector3 = state.linear_velocity
	state.apply_central_force(-v * v.length() * 0.5 * LongitudinalSim.AIR_DENSITY * spec.drag_cda_m2)
	last_script_usec = Time.get_ticks_usec() - t0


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
		brake_t: float, load: float, surface: StringName, radius: float, inertia: float, dt: float) -> WheelStep:
	var out: WheelStep = WheelStep.new()
	var denom: float = maxf(absf(v_long), 1.5)
	var raw: float = (omega * radius - v_long) / denom
	var slip: float = clampf(raw, -1.0, 1.0)
	var angle: float = atan2(v_lat, denom)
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


func _auto_shift(fwd_speed: float) -> void:
	var gb: GearboxModel = spec.gearbox
	if gb.gear <= 0 or controls.throttle <= 0.05:
		return
	if engine_rpm > spec.engine.redline_rpm * 0.9 and gb.gear < gb.gear_count():
		gb.shift_up()
	elif gb.gear > 1:
		var omega: float = absf(fwd_speed) / spec.wheel_radius_m
		var down: float = gb.forward_ratios[gb.gear - 2] * gb.final_drive
		if omega * down * 60.0 / TAU < spec.engine.redline_rpm * 0.6:
			gb.shift_down()


func _process(_delta: float) -> void:
	for i: int in mini(_visual_wheels.size(), wheels.size()):
		var w: Dictionary = wheels[i]
		var m: Vector3 = w["mount"]
		var wm: MeshInstance3D = _visual_wheels[i]
		wm.position = m - Vector3(0, SUSPENSION_TRAVEL + spec.wheel_radius_m - float(w["compression"]) - spec.wheel_radius_m, 0)
		wm.rotation = Vector3(wm.rotation.x + float(w["omega"]) * _delta, -steer_angle if w["front"] else 0.0, PI / 2)
	telemetry_updated.emit(telemetry())


func telemetry() -> Dictionary:
	var max_temp: float = 0.0
	for b: BrakeModel in brakes:
		max_temp = maxf(max_temp, b.temperature_c)
	var surface: StringName = wheels[0]["surface"] if not wheels.is_empty() else surface_default
	return {"speed_kmh": speed_ms() * 3.6, "rpm": engine_rpm, "gear": spec.gearbox.gear,
		"brake_temp_c": max_temp, "surface": surface, "script_usec": last_script_usec}


func reset_to(xform: Transform3D) -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = xform
	for w: Dictionary in wheels:
		w["omega"] = 0.0
		w["compression"] = 0.0
	spec.gearbox.set_gear(1)
