class_name WheelRig
extends RefCounted
## Wheel-ends of one rigid body (truck or semi-trailer): ray contacts,
## suspension (SuspensionModel, balance-beam bogies), Ackermann steering,
## brakes (BrakeModel per wheel-end) and the sub-stepped semi-implicit tyre
## loop (TruckBody.wheel_substep) with differential coupling. Only gathers
## contacts and applies forces; all maths is in Sim/VehicleModel.
## Body frame: +Z forward, +X left, origin ORIGIN_HEIGHT above level ground
## at rest.

const ORIGIN_HEIGHT: float = 0.9
const SUSPENSION_TRAVEL: float = 0.22
const WHEEL_INERTIA_SINGLE: float = 10.0     # kg·m² (cal), scaled by tyre radius
const WHEEL_INERTIA_DUAL: float = 18.0
const SLIP_WORK_MIN_SPEED: float = 0.5
const ABS_RELEASE_SLIP: float = 0.20     # slip ratio at which the modulator dumps
const ABS_MIN_SPEED: float = 1.5         # m/s; below this ABS hands over (wheels may stop)
const ABS_DUMP: float = 0.5
const ABS_MIN_SCALE: float = 0.05
const ABS_REAPPLY_PER_TICK: float = 0.06

class Wheel:
	extends RefCounted
	var axle: int = 0
	var left: bool = true
	var mount: Vector3 = Vector3.ZERO
	var lateral_x: float = 0.0
	var l_ahead: float = 0.0                 # ahead of the rear reference axle (Ackermann)
	var steered: bool = false
	var driven: bool = false
	var dual: bool = false
	var bogie: int = -1
	var liftable: bool = false
	var lifted: bool = false
	var spring_brake: bool = false
	var susp: SuspensionModel
	var brake: BrakeModel
	var brake_torque_max: float = 0.0
	var inertia: float = 18.0
	var inertia_extra: float = 0.0
	var abs_scale: float = 1.0               # ABS modulator pressure share (1 = full)           # driveline (engine) inertia share while the clutch is locked
	var omega: float = 0.0
	var compression: float = 0.0
	var load: float = 0.0
	var spring_force: float = 0.0
	var contact: bool = false
	var point: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.UP
	var surface: StringName = &"asphalt_dry"
	var slip_ratio: float = 0.0
	var slip_angle: float = 0.0
	var angle_state: float = 0.0
	var steer: float = 0.0
	var fx: float = 0.0
	var fy: float = 0.0
	var v_long: float = 0.0
	var v_lat: float = 0.0
	var r_vec: Vector3 = Vector3.ZERO
	var basis_z: Vector3 = Vector3.FORWARD
	var basis_x: Vector3 = Vector3.LEFT
	var drive_t: float = 0.0
	var brake_t: float = 0.0
	var locked: bool = false

var wheels: Array[Wheel] = []
var tyre: TyreModel
var radius: float = 0.5
var travel: float = SUSPENSION_TRAVEL
var surface_default: StringName = &"asphalt_dry"
var has_abs: bool = false
var grip_factor: float = 1.0
var _query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.new()
# per-tick accumulators for wear
var slip_work_j: float = 0.0
var brake_work_j: float = 0.0
var max_vertical_impulse_g: float = 0.0


## Builds the wheel-ends for `axles` at body-frame Z `axle_z` (one per axle).
## `rear_ref_z` is the Ackermann reference (theoretical rear axle).
func build(axles: Array[TruckSpec.AxleSpec], axle_z: PackedFloat32Array, rear_ref_z: float, p_tyre: TyreModel,
		p_radius: float, static_loads_n: PackedFloat32Array, design_loads_n: PackedFloat32Array, brake_torque: PackedFloat32Array,
		spring_rate_mul: float = 1.0, susp_override: StringName = &"") -> void:
	tyre = p_tyre
	radius = p_radius
	wheels.clear()
	for ai: int in axles.size():
		var a: TruckSpec.AxleSpec = axles[ai]
		for side: int in 2:
			var w: Wheel = Wheel.new()
			w.axle = ai
			w.left = side == 0
			w.lateral_x = a.track_m * 0.5 * (1.0 if w.left else -1.0)
			w.steered = a.steered
			w.driven = a.driven
			w.dual = a.dual
			w.bogie = a.bogie
			w.liftable = a.liftable
			w.spring_brake = not a.steered
			w.l_ahead = axle_z[ai] - rear_ref_z
			w.susp = _suspension(a, static_loads_n[ai], design_loads_n[ai], spring_rate_mul, susp_override)
			var comp0: float = w.susp.static_compression(static_loads_n[ai])
			w.compression = comp0
			w.mount = Vector3(w.lateral_x, -ORIGIN_HEIGHT + travel + radius - comp0, axle_z[ai])
			w.brake = BrakeModel.new()
			w.brake_torque_max = brake_torque[ai]
			w.brake.max_torque_nm = brake_torque[ai]
			w.inertia = (WHEEL_INERTIA_DUAL if a.dual else WHEEL_INERTIA_SINGLE) * pow(radius / 0.5, 4.0)
			wheels.append(w)


func _suspension(a: TruckSpec.AxleSpec, static_n: float, design_n: float, rate_mul: float, override: StringName) -> SuspensionModel:
	var kind: StringName = a.suspension
	if override != &"" and not a.steered:
		kind = override
	return SuspensionModel.sized(kind, static_n, design_n, travel, rate_mul)


## Ray contacts and suspension forces (once per physics tick).
func contacts(state: PhysicsDirectBodyState3D, exclude: Array[RID], dt: float) -> void:
	var basis: Basis = state.transform.basis
	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	_query.exclude = exclude
	var ray_len: float = travel + radius
	max_vertical_impulse_g = 0.0
	for w: Wheel in wheels:
		w.contact = false
		w.spring_force = 0.0
		w.load = 0.0
		if w.lifted:
			w.compression = 0.0
			continue
		var origin: Vector3 = state.transform * w.mount
		_query.from = origin
		_query.to = origin - basis.y * ray_len
		var hit: Dictionary = space.intersect_ray(_query)
		var prev: float = w.compression
		if hit.is_empty():
			w.compression = 0.0
			continue
		var dist: float = origin.distance_to(hit["position"])
		var comp: float = clampf(ray_len - dist, 0.0, travel * 1.2)
		var comp_vel: float = (comp - prev) / dt
		w.compression = comp
		w.spring_force = w.susp.force(comp, comp_vel)
		w.susp.step_levelling(comp, dt)
		w.contact = true
		w.point = hit["position"]
		w.normal = hit["normal"]
		w.surface = SurfaceTags.surface_of(hit.get("collider"), surface_default)
	# Balance-beam bogies: the beam pivot equalises the load of the axles in
	# one group on each side.
	var groups: Dictionary = {}
	for w: Wheel in wheels:
		if w.bogie >= 0 and w.contact:
			var key: int = w.bogie * 2 + (0 if w.left else 1)
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append(w)
	for key: int in groups:
		var g: Array = groups[key]
		if g.size() < 2:
			continue
		var sum: float = 0.0
		for w: Wheel in g:
			sum += w.spring_force
		for w: Wheel in g:
			w.spring_force = sum / float(g.size())
	for w: Wheel in wheels:
		if not w.contact:
			continue
		w.load = w.spring_force
		state.apply_force(w.normal * w.spring_force, w.point - state.transform.origin)


## Per-tick kinematics at each contact (velocity in the wheel frame) and
## Ackermann steering for a bicycle angle `delta` and wheelbase `wb`.
func kinematics(state: PhysicsDirectBodyState3D, delta: float, wb: float, dt: float) -> void:
	var basis: Basis = state.transform.basis
	for w: Wheel in wheels:
		w.steer = SteeringModel.wheel_angle(delta, wb, w.l_ahead, w.lateral_x) if w.steered else 0.0
		if not w.contact:
			continue
		var wb_basis: Basis = basis.rotated(basis.y, -w.steer) if w.steer != 0.0 else basis
		w.basis_z = wb_basis.z
		w.basis_x = wb_basis.x
		w.r_vec = w.point - state.transform.origin
		var v_point: Vector3 = state.linear_velocity + state.angular_velocity.cross(w.r_vec)
		w.v_long = w.basis_z.dot(v_point)
		w.v_lat = w.basis_x.dot(v_point)
		var denom: float = maxf(absf(w.v_long), 1.5)
		w.angle_state = tyre.relax_slip_angle(w.angle_state, atan2(w.v_lat, denom), maxf(absf(w.v_long), 0.0) + 0.5, dt)


## Sets per-wheel brake torque for the given fractions; ABS caps it below
## the torque that would pass peak grip.
func set_brakes(service: float, spring: float, handbrake: bool, torque_factor: float) -> void:
	for w: Wheel in wheels:
		var f: float = service
		if w.spring_brake:
			f = maxf(f, spring)
			if handbrake:
				f = 1.0
		var t: float = w.brake.max_torque_nm * clampf(f, 0.0, 1.0) * w.brake.fade_factor() * torque_factor
		if has_abs and w.contact:
			var peak_t: float = tyre.effective_mu(w.load, w.surface) * grip_factor * w.load * radius
			# Modulator: dump pressure while the wheel is locking, then build
			# it back up (a 120 Hz approximation of a 5-10 Hz ABS cycle).
			if w.slip_ratio < -ABS_RELEASE_SLIP and absf(w.v_long) > ABS_MIN_SPEED:
				w.abs_scale = maxf(w.abs_scale * ABS_DUMP, ABS_MIN_SCALE)
			else:
				w.abs_scale = minf(w.abs_scale + ABS_REAPPLY_PER_TICK, 1.0)
			t = minf(t, peak_t * TruckSpec.ABS_EFFICIENCY) * w.abs_scale
		else:
			w.abs_scale = 1.0
		w.brake_t = t


## One sub-step of every wheel-end. `wheel_groups` lists arrays of wheel
## indices that spin together (locked cross-axle diffs); `axle_groups`
## lists arrays of axle indices whose mean spin is equalised (locked or
## absent inter-axle diff). Both couplings conserve angular momentum.
func substep(sub_dt: float, wheel_groups: Array = [], axle_groups: Array = []) -> void:
	for w: Wheel in wheels:
		if not w.contact:
			w.omega *= 0.995
			continue
		var load: float = w.load * grip_factor
		var r: TruckBody.WheelStep = TruckBody.wheel_substep(tyre, w.omega, w.v_long, w.v_lat, w.drive_t, w.brake_t,
			load, w.surface, radius, w.inertia + w.inertia_extra, sub_dt, w.angle_state)
		w.fx += r.fx
		w.fy += r.fy
		w.omega = r.omega
		w.slip_ratio = r.slip
		w.slip_angle = r.angle
	for g: Array in wheel_groups:
		var sum_i: float = 0.0
		var sum_l: float = 0.0
		for idx: int in g:
			var wi: float = wheels[idx].inertia + wheels[idx].inertia_extra
			sum_i += wi
			sum_l += wi * wheels[idx].omega
		if sum_i > 0.0:
			for idx: int in g:
				wheels[idx].omega = sum_l / sum_i
	for g: Array in axle_groups:
		var sum_i: float = 0.0
		var sum_l: float = 0.0
		for ai: int in g:
			for side: int in 2:
				var w: Wheel = wheels[ai * 2 + side]
				sum_i += w.inertia + w.inertia_extra
				sum_l += (w.inertia + w.inertia_extra) * w.omega
		if sum_i <= 0.0:
			continue
		var target: float = sum_l / sum_i
		for ai: int in g:
			var a: Wheel = wheels[ai * 2]
			var b: Wheel = wheels[ai * 2 + 1]
			var shift: float = target - (a.omega + b.omega) * 0.5
			a.omega += shift
			b.omega += shift


## Applies the averaged tyre forces and rolling resistance, heats brakes.
func apply_tyre_forces(state: PhysicsDirectBodyState3D, substeps: int, dt: float) -> void:
	slip_work_j = 0.0
	brake_work_j = 0.0
	for w: Wheel in wheels:
		if not w.contact:
			w.fx = 0.0
			w.fy = 0.0
			w.brake.step(0.0, absf(w.v_long), dt)
			continue
		var fx: float = w.fx / float(substeps)
		var fy: float = w.fy / float(substeps)
		w.fx = 0.0
		w.fy = 0.0
		if absf(w.v_long) > 0.05:
			fx -= signf(w.v_long) * tyre.rolling_force(w.load)
		state.apply_force(w.basis_z * fx + w.basis_x * fy, w.r_vec)
		var absorbed: float = absf(w.brake_t * w.omega)
		w.locked = w.brake_t > 0.0 and absf(w.omega) < 0.05 and absf(w.v_long) > 1.0
		w.brake.step(absorbed, absf(w.v_long), dt)
		brake_work_j += absorbed * dt
		if absf(w.v_long) > SLIP_WORK_MIN_SPEED:
			slip_work_j += (absf(fx * (w.omega * radius - w.v_long)) + absf(fy * w.v_lat)) * dt


## Mean spin of the driven wheels in contact (falls back to all driven).
func driven_omega() -> float:
	var s: float = 0.0
	var n: int = 0
	for w: Wheel in wheels:
		if w.driven and not w.lifted:
			s += w.omega
			n += 1
	return s / float(maxi(n, 1))


func driven_count() -> int:
	var n: int = 0
	for w: Wheel in wheels:
		if w.driven and not w.lifted:
			n += 1
	return n


func max_brake_temp() -> float:
	var m: float = 0.0
	for w: Wheel in wheels:
		m = maxf(m, w.brake.temperature_c)
	return m


func any_locked() -> bool:
	for w: Wheel in wheels:
		if w.locked:
			return true
	return false


func reset() -> void:
	for w: Wheel in wheels:
		w.omega = 0.0
		w.angle_state = 0.0
