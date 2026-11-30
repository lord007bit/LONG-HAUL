class_name TruckVisual
extends Node3D
## Greybox visual of a truck or semi-trailer at real-world scale, built from
## the spec dimensions (vehicles-physics §2 data, CMVR-checked). The cab,
## chassis and cab interior come from the truck's GLB
## (res://Assets/Trucks/truck_<id>/truck_<id>.glb, exported by
## tools/blender/export_glb.py from the same trucks.json) when it exists; the
## load body, fifth wheel and wheels are built here because they change with
## the fitted body and animate. The models (Stage 6 D1, truck_models.py) also
## carry the glazing and a full cab interior.
## Body frame: +Z forward, +X left, ground at y = -WheelRig.ORIGIN_HEIGHT.

const DARK: Color = Color(0.10, 0.10, 0.11)
const RUBBER: Color = Color(0.03, 0.03, 0.03)
const GLASS: Color = Color(0.12, 0.18, 0.22)
const STEEL: Color = Color(0.55, 0.56, 0.58)
const DECK: Color = Color(0.36, 0.25, 0.15)
const DUAL_GAP_M: float = 0.04

static var _materials: Dictionary = {}

var wheel_nodes: Array[Node3D] = []
var _spin: PackedFloat32Array = PackedFloat32Array()
var _radius: float = 0.5
var _travel: float = WheelRig.SUSPENSION_TRAVEL


static func mat(c: Color) -> StandardMaterial3D:
	var key: String = c.to_html(false)
	if not _materials.has(key):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.8
		_materials[key] = m
	return _materials[key]


static func glb_path(id: StringName) -> String:
	return "res://Assets/Trucks/truck_%s/truck_%s.glb" % [id, id]


## Driver's eye in the visual's frame (cab camera), set by _interior().
var cab_eye: Vector3 = Vector3(-0.55, 1.0, 2.2)
var steering_wheel: MeshInstance3D = null
const STEERING_RATIO: float = 20.0      # hand-wheel turns per road-wheel angle (typical HCV)
## Steering wheel ahead of the seat point, but never closer than this to the
## front bumper (the N1 mini truck seats its driver right at the front).
## tools/blender/truck_models.py builds the column and dashboard to the same rule.
const WHEEL_FROM_SEAT_M: float = 0.42
const WHEEL_MIN_BEHIND_FRONT_M: float = 0.26
## The GLB carries its own interior (seats, dashboard, column); the greybox
## boxes are only for trucks without a model.
var has_model_interior: bool = false
const WHEEL_TILT_RAD: float = deg_to_rad(65.0)


static func build(spec: TruckSpec, paint: Color = Color("c4623a")) -> TruckVisual:
	var v: TruckVisual = TruckVisual.new()
	v.name = &"Visual"
	v._radius = spec.wheel_radius_m
	var g: float = -WheelRig.ORIGIN_HEIGHT
	var length: float = spec.length_m if spec.length_m > 0.0 else spec.wheelbase_m + 2.4
	var front_z: float = spec.wheelbase_m * 0.5 + spec.front_overhang_m if spec.length_m > 0.0 else length * 0.5
	var cab_len: float = spec.cab_length_m
	var cab_h: float = spec.cab_height_m if spec.cab_height_m > 0.0 else 2.2
	var w: float = spec.width_m
	var path: String = glb_path(spec.id)
	if spec.id != &"" and ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		var inst: Node3D = scene.instantiate()
		inst.name = &"CabChassis"
		# Physics comes from TruckBody: drop GLB wheels and any imported
		# collision bodies (-colonly hulls would collide with the truck).
		var drop: Array[Node] = inst.find_children("*_wheel_*", "", true, false)
		drop.append_array(inst.find_children("*", "CollisionObject3D", true, false))
		if spec.body_id != &"" or spec.is_tractor():
			drop.append_array(inst.find_children("*_deck", "", true, false))   # the fitted body replaces it
		for n: Node in drop:
			if is_instance_valid(n) and n.get_parent() != null:
				n.get_parent().remove_child(n)
				n.free()
		for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n
			var nm: String = String(mi.name)
			if nm.ends_with("_cab"):
				mi.material_override = mat(paint)
			elif nm.ends_with("_glass"):
				mi.material_override = glass_material()
			elif nm.ends_with("_interior"):
				v.has_model_interior = true
		inst.position = Vector3(0, g, 0)               # GLB origin is ground level at mid-wheelbase
		v.add_child(inst)
		v._interior(spec, front_z, g)
	else:
		var cab_floor: float = g + spec.wheel_radius_m + 0.15
		v._box(&"Cab", Vector3(w, cab_h - (cab_floor - g), cab_len), Vector3(0, (cab_floor + g + cab_h) * 0.5, front_z - cab_len * 0.5), paint)
		v._box(&"Windscreen", Vector3(w * 0.9, (cab_h - (cab_floor - g)) * 0.38, 0.04),
			Vector3(0, g + cab_h - (cab_h - (cab_floor - g)) * 0.27, front_z + 0.01), GLASS)
		v._box(&"Bumper", Vector3(w, 0.3, 0.2), Vector3(0, cab_floor - 0.1, front_z - 0.08), DARK)
		var rail_y: float = g + spec.wheel_radius_m + 0.22
		for x: float in [0.45, -0.45]:
			v._box(&"Rail", Vector3(0.1, 0.26, length - 0.4), Vector3(x, rail_y, front_z - 0.2 - (length - 0.4) * 0.5), DARK)
		v._interior(spec, front_z, g)
	# Fuel tank (left side, behind the cab); the models carry their own.
	if not v.has_model_interior:
		v._fuel_tank(spec, w, g, front_z, cab_len)
	if spec.is_tractor():
		var fw: Vector3 = Vector3(0, spec.fifth_wheel_height_m + g - 0.06, spec.wheelbase_m * 0.5 - spec.fifth_wheel_offset_m)
		v._box(&"FifthWheel", Vector3(1.0, 0.12, 1.0), fw, DARK)
	elif spec.body_id != &"":
		var bd: Dictionary = TruckCatalog.shared().body(spec.body_id)
		var body_z: float = front_z - cab_len - 0.1 - spec.body_length_m * 0.5
		v._load_body(bd, spec.body_length_m, w, g + spec.deck_height_m, body_z, paint)
	# Wheels.
	for a: int in spec.axles.size():
		var ax: TruckSpec.AxleSpec = spec.axles[a]
		var z: float = spec.axle_z()[a]
		for side: int in 2:
			var x: float = ax.track_m * 0.5 * (1.0 if side == 0 else -1.0)
			v._wheel(Vector3(x, g + spec.wheel_radius_m, z), spec.wheel_radius_m, spec.tyre_width_m, ax.dual)
	return v


static func build_trailer(t: TrailerSpec, paint: Color = Color("4a4f57")) -> TruckVisual:
	var v: TruckVisual = TruckVisual.new()
	v.name = &"Visual"
	v._radius = t.wheel_radius_m
	var g: float = -WheelRig.ORIGIN_HEIGHT
	var front_z: float = t.axle_group_x()
	var deck_y: float = g + t.deck_height_m
	v._box(&"Frame", Vector3(t.width_m * 0.9, 0.3, t.length_m), Vector3(0, deck_y - 0.15, front_z - t.length_m * 0.5), DARK)
	if t.body_h_m > 0.0:
		var cls_body: Dictionary = {"h": t.body_h_m, "closed": true}
		if t.classes.has(&"liquid") or t.classes.has(&"bulk") and t.id == &"cement_bulker":
			cls_body["tanker"] = true
		if t.id == &"car_carrier":
			cls_body = {"h": t.body_h_m, "frame": true}
		if t.id.begins_with(&"skeletal"):
			cls_body = {"h": t.body_h_m, "closed": true, "container": true}
		v._load_body(cls_body, t.length_m - 0.2, t.width_m, deck_y, front_z - t.length_m * 0.5, paint)
	var kp_z: float = front_z - t.kingpin_from_front_m
	v._box(&"Kingpin", Vector3(0.08, 0.1, 0.08), Vector3(0, g + t.plate_height_m - 0.05, kp_z), STEEL)
	var leg_z: float = kp_z - t.legs_from_kingpin_m
	for x: float in [0.9, -0.9]:
		v._box(&"Leg", Vector3(0.14, t.deck_height_m - 0.2, 0.14), Vector3(x, g + (t.deck_height_m - 0.2) * 0.5, leg_z), STEEL)
	for a: int in t.axles.size():
		var ax: TruckSpec.AxleSpec = t.axles[a]
		var z: float = front_z - ax.offset_m
		for side: int in 2:
			var x: float = ax.track_m * 0.5 * (1.0 if side == 0 else -1.0)
			v._wheel(Vector3(x, g + t.wheel_radius_m, z), t.wheel_radius_m, 0.295, ax.dual)
	return v


func _box(n: StringName, size: Vector3, pos: Vector3, c: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(maxf(size.x, 0.01), maxf(size.y, 0.01), maxf(size.z, 0.01))
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat(c)
	mi.name = n
	add_child(mi)
	return mi


func _fuel_tank(spec: TruckSpec, w: float, g: float, front_z: float, cab_len: float) -> void:
	var tank: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.28
	cyl.bottom_radius = 0.28
	cyl.height = clampf(spec.fuel_tank_l / 300.0, 0.4, 1.4)
	tank.mesh = cyl
	tank.material_override = mat(STEEL)
	tank.rotation = Vector3(PI / 2, 0, 0)
	tank.position = Vector3(w * 0.5 - 0.35, g + spec.wheel_radius_m + 0.05, front_z - cab_len - 0.2 - cyl.height * 0.5)
	tank.name = &"FuelTank"
	add_child(tank)


static var _glass: StandardMaterial3D = null


## Tinted, see-through glazing for the model's _glass mesh (glTF alpha is not
## relied on), double-sided so the windscreen reads from the cab too.
static func glass_material() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.10, 0.14, 0.16, 0.22)
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.05
		_glass.metallic = 0.3
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass


## Steering wheel hub in the visual's frame for a seat point `s`.
static func wheel_position(spec: TruckSpec, s: Vector3, front_z: float) -> Vector3:
	var behind: float = maxf(spec.seat_offset.z - WHEEL_FROM_SEAT_M, WHEEL_MIN_BEHIND_FRONT_M)
	return Vector3(s.x, s.y - 0.12, front_z - behind)


func _interior(spec: TruckSpec, front_z: float, g: float) -> void:
	# Right-hand drive: the driver sits right of centre (-X).
	var s: Vector3 = Vector3(-spec.seat_offset.x, g + spec.seat_offset.y, front_z - spec.seat_offset.z)
	cab_eye = s + Vector3(0, 0.12, 0.05)
	if not has_model_interior:
		_box(&"Seat", Vector3(0.5, 0.12, 0.5), s + Vector3(0, -0.45, -0.1), DARK)
		_box(&"SeatBack", Vector3(0.5, 0.6, 0.1), s + Vector3(0, -0.1, -0.38), DARK)
		_box(&"Dashboard", Vector3(spec.width_m * 0.85, 0.3, 0.35), Vector3(0, s.y - 0.25, front_z - 0.35), DARK)
	var wheel: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.2
	torus.outer_radius = 0.24
	wheel.mesh = torus
	wheel.material_override = mat(DARK)
	wheel.position = wheel_position(spec, s, front_z)
	wheel.rotation = Vector3(deg_to_rad(65.0), 0, 0)
	wheel.name = &"SteeringWheel"
	add_child(wheel)
	steering_wheel = wheel


func _load_body(bd: Dictionary, length: float, width: float, deck_y: float, center_z: float, paint: Color) -> void:
	var h: float = float(bd.get("h", 1.5))
	var id: String = String(bd.get("id", ""))
	if bd.get("tanker", false) or id.begins_with("tanker") or id == "bulker":
		var tank: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = minf(h, width) * 0.5
		cyl.bottom_radius = cyl.top_radius
		cyl.height = length
		tank.mesh = cyl
		tank.material_override = mat(STEEL if id != "bulker" else Color(0.85, 0.85, 0.82))
		tank.rotation = Vector3(PI / 2, 0, 0)
		tank.position = Vector3(0, deck_y + cyl.top_radius, center_z)
		tank.name = &"Tank"
		add_child(tank)
		return
	_box(&"Deck", Vector3(width, 0.12, length), Vector3(0, deck_y - 0.06, center_z), DECK)
	if bd.get("frame", false):
		for x: float in [width * 0.5 - 0.05, -width * 0.5 + 0.05]:
			_box(&"CarrierFrame", Vector3(0.08, h, length), Vector3(x, deck_y + h * 0.5, center_z), STEEL)
		_box(&"UpperDeck", Vector3(width, 0.08, length), Vector3(0, deck_y + h * 0.55, center_z), STEEL)
		return
	if bd.get("closed", false):
		var c: Color = Color(0.92, 0.92, 0.9) if bd.get("reefer_unit", false) else (Color(0.2, 0.35, 0.55) if bd.get("container", false) else paint.lightened(0.15))
		_box(&"Box", Vector3(width, h, length), Vector3(0, deck_y + h * 0.5, center_z), c)
		if bd.get("reefer_unit", false):
			_box(&"ReeferUnit", Vector3(width * 0.6, 0.5, 0.35), Vector3(0, deck_y + h - 0.3, center_z + length * 0.5 + 0.17), STEEL)
		return
	# Open body: side walls, tail gate and headboard.
	var wall: float = 0.06
	var c2: Color = paint.darkened(0.15) if not bd.get("tipper", false) else Color(0.35, 0.35, 0.37)
	for x: float in [width * 0.5 - wall * 0.5, -width * 0.5 + wall * 0.5]:
		_box(&"Side", Vector3(wall, h, length), Vector3(x, deck_y + h * 0.5, center_z), c2)
	_box(&"Tailgate", Vector3(width, h, wall), Vector3(0, deck_y + h * 0.5, center_z - length * 0.5 + wall * 0.5), c2)
	_box(&"Headboard", Vector3(width, h + 0.2, wall), Vector3(0, deck_y + (h + 0.2) * 0.5, center_z + length * 0.5 - wall * 0.5), c2)


func _wheel(center: Vector3, r: float, tyre_w: float, dual: bool) -> void:
	var pivot: Node3D = Node3D.new()
	pivot.name = &"Wheel%d" % wheel_nodes.size()
	pivot.position = center
	var offsets: PackedFloat32Array = PackedFloat32Array([0.0]) if not dual else PackedFloat32Array([tyre_w * 0.5 + DUAL_GAP_M * 0.5, -tyre_w * 0.5 - DUAL_GAP_M * 0.5])
	for o: float in offsets:
		var mi: MeshInstance3D = MeshInstance3D.new()
		var cyl: CylinderMesh = CylinderMesh.new()
		cyl.top_radius = r
		cyl.bottom_radius = r
		cyl.height = tyre_w
		cyl.radial_segments = 20
		mi.mesh = cyl
		mi.material_override = mat(RUBBER)
		mi.rotation = Vector3(0, 0, PI / 2)
		mi.position = Vector3(o if center.x > 0.0 else -o, 0, 0)
		pivot.add_child(mi)
	add_child(pivot)
	wheel_nodes.append(pivot)
	_spin.append(0.0)


## Places and spins the wheels from the rig state.
func update_wheels(rig: WheelRig, steer: float, delta: float) -> void:
	if steering_wheel != null:
		# Road-wheel angle × steering ratio; +steer is a right turn, which
		# turns the hand wheel clockwise as seen by the driver.
		steering_wheel.basis = Basis(Vector3.RIGHT, WHEEL_TILT_RAD) * Basis(Vector3.UP, -steer * STEERING_RATIO)
	for i: int in mini(wheel_nodes.size(), rig.wheels.size()):
		var w: WheelRig.Wheel = rig.wheels[i]
		var p: Node3D = wheel_nodes[i]
		var y: float = w.mount.y - _travel + w.compression if not w.lifted else w.mount.y - _travel + 0.2
		p.position = Vector3(w.mount.x, y, w.mount.z)
		_spin[i] = fmod(_spin[i] + w.omega * delta, TAU)
		p.basis = Basis(Vector3.UP, -w.steer) * Basis(Vector3.RIGHT, _spin[i])
