class_name TrailerBody
extends RigidBody3D
## Semi-trailer as a separate RigidBody3D (vehicles-physics §3.9). Its
## wheel-ends use the same WheelRig/Sim models as the truck; its brakes are
## fed pneumatically from the tractor while coupled (service and spring
## fractions) and keep their own thermal state. Uncoupled, it stands on its
## landing legs with its spring brakes applied. The fifth-wheel joint is
## created by TruckBody.couple().
## Body frame: +Z forward, origin at the axle-group centre, ORIGIN_HEIGHT
## above level ground.

const SUBSTEPS: int = 2

var spec: TrailerSpec
var tractor: TruckBody = null
var rig: WheelRig = WheelRig.new()
var cargo: CargoLoad = null
var brake_service: float = 0.0
var brake_spring: float = 1.0
var coupled: bool = false
var last_script_usec: int = 0
var paint: Color = Color("4a4f57")
var _legs: Array[CollisionShape3D] = []
var _visual: TruckVisual = null
var _prev_velocity: Vector3 = Vector3.ZERO
var _slosh_mass: float = 0.0


func _init(p_spec: TrailerSpec = null) -> void:
	spec = p_spec if p_spec != null else TrailerSpec.from_dict(TruckCatalog.shared().trailer(&"skeletal_40ft"), 0.0)


func _ready() -> void:
	add_to_group(&"trailers")
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	can_sleep = false
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.0
	rig.has_abs = spec.has_abs
	_build_rig()
	_apply_mass()
	_build_body()
	set_coupled(false)


func _front_z() -> float:
	return spec.axle_group_x()


func _build_rig() -> void:
	var axle_z: PackedFloat32Array = PackedFloat32Array()
	var static_n: PackedFloat32Array = PackedFloat32Array()
	var design_n: PackedFloat32Array = PackedFloat32Array()
	var bt: PackedFloat32Array = PackedFloat32Array()
	var legal: float = spec.axle_group_load_kg(spec.max_payload_kg) / float(spec.axles.size())
	for i: int in spec.axles.size():
		axle_z.append(_front_z() - spec.axles[i].offset_m)
		static_n.append(spec.static_wheel_load_n(i))
		design_n.append(legal * LongitudinalSim.G * 0.5)
		bt.append(spec.brake_torque_per_wheel_nm)
	rig.build(spec.axles, axle_z, 0.0, spec.tyre, spec.wheel_radius_m, static_n, design_n, bt)


func _apply_mass() -> void:
	_slosh_mass = cargo.slosh_mass_kg() if cargo != null else 0.0
	mass = maxf(spec.total_mass() - _slosh_mass, 100.0)
	center_of_mass = Vector3(0, spec.cog_height_m() - WheelRig.ORIGIN_HEIGHT, _front_z() - spec.cog_x())
	var l: float = spec.length_m
	var w: float = spec.width_m
	var h: float = 2.0 * spec.cog_height_m()
	inertia = Vector3(mass * (h * h + l * l) / 12.0, mass * (w * w + l * l) / 12.0, mass * (w * w + h * h) / 12.0)


func _build_body() -> void:
	var g: float = -WheelRig.ORIGIN_HEIGHT
	var top: float = g + spec.deck_height_m + maxf(spec.body_h_m, 0.3)
	var bottom: float = g + spec.deck_height_m - 0.3
	var shape: CollisionShape3D = CollisionShape3D.new()
	shape.name = &"BodyCollider"
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(spec.width_m, top - bottom, spec.length_m)
	shape.shape = box
	shape.position = Vector3(0, (top + bottom) * 0.5, _front_z() - spec.length_m * 0.5)
	add_child(shape)
	var leg_z: float = kingpin_local().z - spec.legs_from_kingpin_m
	var leg_h: float = spec.deck_height_m - 0.3
	for x: float in [0.9, -0.9]:
		var leg: CollisionShape3D = CollisionShape3D.new()
		leg.name = &"LandingLeg"
		var lb: BoxShape3D = BoxShape3D.new()
		lb.size = Vector3(0.25, leg_h, 0.25)
		leg.shape = lb
		leg.position = Vector3(x, g + leg_h * 0.5, leg_z)
		add_child(leg)
		_legs.append(leg)
	_visual = TruckVisual.build_trailer(spec, paint)
	add_child(_visual)


func kingpin_local() -> Vector3:
	return Vector3(0, spec.plate_height_m - WheelRig.ORIGIN_HEIGHT, _front_z() - spec.kingpin_from_front_m)


func kingpin_global() -> Vector3:
	return global_transform * kingpin_local()


func set_coupled(on: bool) -> void:
	coupled = on
	for leg: CollisionShape3D in _legs:
		leg.set_deferred(&"disabled", on)
	if not on:
		brake_service = 0.0
		brake_spring = 1.0


## Places the trailer straight behind a tractor with the kingpin on its
## fifth wheel.
func align_to_tractor(t: TruckBody) -> void:
	global_transform = Transform3D(t.global_transform.basis, global_position)
	global_position += t.fifth_wheel_global() - kingpin_global()
	linear_velocity = t.linear_velocity
	angular_velocity = Vector3.ZERO
	rig.reset()


func load_cargo(c: CargoLoad) -> void:
	cargo = c
	spec.payload_kg = c.mass_kg if c != null else 0.0
	if c != null:
		spec.cargo_cog_above_deck_m = c.cog_above_deck()
	for w: WheelRig.Wheel in rig.wheels:
		if w.susp.kind == &"air":
			w.susp.air_preload_n = spec.static_wheel_load_n(w.axle)
	_apply_mass()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	var t0: int = Time.get_ticks_usec()
	var dt: float = state.step
	var exclude: Array[RID] = [get_rid()]
	if tractor != null:
		exclude.append(tractor.get_rid())
	var a_world: Vector3 = (state.linear_velocity - _prev_velocity) / dt
	_prev_velocity = state.linear_velocity
	rig.contacts(state, exclude, dt)
	rig.kinematics(state, 0.0, 1.0, dt)
	var torque_factor: float = tractor.condition.brake_torque_factor() if tractor != null else 1.0
	rig.set_brakes(brake_service, brake_spring if coupled else 1.0, false, torque_factor)
	var sub_dt: float = dt / SUBSTEPS
	for _s: int in SUBSTEPS:
		for w: WheelRig.Wheel in rig.wheels:
			w.drive_t = 0.0
		rig.substep(sub_dt)
	rig.apply_tyre_forces(state, SUBSTEPS, dt)
	var v: Vector3 = state.linear_velocity - (tractor.wind_ms if tractor != null else Vector3.ZERO)
	state.apply_central_force(-v * v.length() * 0.5 * LongitudinalSim.AIR_DENSITY * spec.cda_add_m2)
	if cargo != null:
		var basis: Basis = state.transform.basis
		var accel: Vector3 = basis.inverse() * a_world
		var f: Vector2 = cargo.step(accel, dt)
		var base: Vector3 = Vector3(0, spec.deck_height_m - WheelRig.ORIGIN_HEIGHT + cargo.cog_above_deck(), _front_z() - spec.payload_cog_x())
		if _slosh_mass > 0.0:
			var off: Vector3 = Vector3(cargo.slosh_x.x, 0, cargo.slosh_z.x)
			state.apply_force(Vector3(0, -_slosh_mass * LongitudinalSim.G, 0), basis * (base + off))
			state.apply_force(basis * Vector3(f.x, 0, f.y), basis * base)
		elif cargo.shift != Vector2.ZERO:
			var wgt: Vector3 = Vector3(0, -cargo.mass_kg * LongitudinalSim.G, 0)
			state.apply_force(wgt, basis * (base + Vector3(cargo.shift.x, 0, cargo.shift.y)))
			state.apply_force(-wgt, basis * base)
	last_script_usec = Time.get_ticks_usec() - t0


func _process(delta: float) -> void:
	if _visual != null:
		_visual.update_wheels(rig, 0.0, delta)
