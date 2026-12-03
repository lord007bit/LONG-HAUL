class_name TruckVisual
extends Node3D
## Visual of a truck or semi-trailer at real-world scale, assembled from the
## production models (Stage 8 C, tools/blender/export_glb.py, built from the
## same trucks.json / bodies.json the physics uses):
##   truck_<id>.glb            cab, chassis, glazing, decal sets, accessories,
##                             tyre templates (one wheel node per wheel here,
##                             so they spin, steer and follow the suspension)
##   truck_<id>_interior.glb   cab interior, hand wheel, AC unit / dash fan
##                             (player's truck only)
##   body_<id>.glb             load body modules: front + 1 m mids repeated to
##                             the body length + rear (Assets/Bodies)
## TruckLook picks the decal set, accessories and AC; TruckMaterials binds
## the shared 2K sheets and the paint. Without a model (tests, new ids) the
## greybox boxes stand in.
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
var speedo_needle: Node3D = null
var rpm_needle: Node3D = null
var fuel_needle: Node3D = null
var mirror_right: MeshInstance3D = null
var mirror_left: MeshInstance3D = null
const GAUGE_MIN_RAD: float = deg_to_rad(125.0)
const GAUGE_MAX_RAD: float = deg_to_rad(-125.0)
static var _cluster_mat: StandardMaterial3D = null
static var _needle_mat: StandardMaterial3D = null
static var _default_mirror_mat: StandardMaterial3D = null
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


static func interior_glb_path(id: StringName) -> String:
	return "res://Assets/Trucks/truck_%s/truck_%s_interior.glb" % [id, id]


static func body_glb_path(body_id: StringName) -> String:
	return "res://Assets/Bodies/body_%s/body_%s.glb" % [body_id, body_id]


## Built from the production model (the exterior GLB exists).
var has_model: bool = false
## The hand wheel's tilt: the model's wheel faces the driver (-65° about X),
## the greybox torus is symmetric.
var _steer_tilt: float = WHEEL_TILT_RAD
## Per-wheel tyre templates of the model (`_tyre_single` / `_tyre_dual`).
var _tyre_single: Mesh = null
var _tyre_dual: Mesh = null
## Trailers borrow a truck's dual tyre (scaled to their radius).
const TRAILER_TYRE_FROM: StringName = &"signa_3523"
static var _trailer_tyre: Mesh = null


## `look`: decal set, accessories and AC (null: stock look, no AC).
## `with_interior`: also load the cab interior model (the player's truck;
## traffic and previews leave it out).
static func build(spec: TruckSpec, paint: Color = Color("c4623a"), look: TruckLook = null, with_interior: bool = true) -> TruckVisual:
	var v: TruckVisual = TruckVisual.new()
	v.name = &"Visual"
	v._radius = spec.wheel_radius_m
	if look == null:
		look = TruckLook.new()
	var g: float = -WheelRig.ORIGIN_HEIGHT
	var length: float = spec.length_m if spec.length_m > 0.0 else spec.wheelbase_m + 2.4
	var front_z: float = spec.wheelbase_m * 0.5 + spec.front_overhang_m if spec.length_m > 0.0 else length * 0.5
	var cab_len: float = spec.cab_length_m
	var cab_h: float = spec.cab_height_m if spec.cab_height_m > 0.0 else 2.2
	var w: float = spec.width_m
	var path: String = glb_path(spec.id)
	if spec.id != &"" and ResourceLoader.exists(path):
		v.has_model = true
		var inst: Node3D = (load(path) as PackedScene).instantiate()
		inst.name = &"CabChassis"
		# Physics comes from TruckBody: drop any imported collision bodies
		# (-colonly hulls would collide with the truck), the static wheel
		# set (the wheels are built per wheel from the tyre templates so
		# they can spin and steer) and the parts the look does not show.
		var drop: Array[Node] = inst.find_children("*", "CollisionObject3D", true, false)
		for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
			var nm: String = String(n.name)
			if nm.ends_with("_wheel_set"):
				drop.append(n)
			elif nm.ends_with("_tyre_single") or nm.ends_with("_tyre_dual"):
				if nm.ends_with("_tyre_single"):
					v._tyre_single = (n as MeshInstance3D).mesh
				else:
					v._tyre_dual = (n as MeshInstance3D).mesh
				drop.append(n)
			elif nm.ends_with("_deck") and (spec.body_id != &"" or spec.is_tractor()):
				drop.append(n)   # the fitted body replaces it
			elif not _part_shown(nm, look):
				drop.append(n)
		for n: Node in drop:
			if is_instance_valid(n) and n.get_parent() != null:
				n.get_parent().remove_child(n)
				n.free()
		inst.position = Vector3(0, g, 0)               # GLB origin is ground level at mid-wheelbase
		TruckMaterials.apply(inst, paint, paint)
		v.add_child(inst)
		var ipath: String = interior_glb_path(spec.id)
		if with_interior and ResourceLoader.exists(ipath):
			v._add_interior(ipath, look, paint, g)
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
	if not v.has_model:
		v._fuel_tank(spec, w, g, front_z, cab_len)
	if spec.is_tractor():
		if not v.has_model:
			var fw: Vector3 = Vector3(0, spec.fifth_wheel_height_m + g - 0.06, spec.wheelbase_m * 0.5 - spec.fifth_wheel_offset_m)
			v._box(&"FifthWheel", Vector3(1.0, 0.12, 1.0), fw, DARK)
	elif spec.body_id != &"":
		var bd: Dictionary = TruckCatalog.shared().body(spec.body_id)
		var body_front: float = front_z - cab_len - 0.1
		if not v._add_body(spec.body_id, body_front, spec.body_length_m, w, g + spec.deck_height_m, 0.0, body_paint(bd, paint), look):
			v._load_body(bd, spec.body_length_m, w, g + spec.deck_height_m, body_front - spec.body_length_m * 0.5, paint)
	# Wheels.
	for a: int in spec.axles.size():
		var ax: TruckSpec.AxleSpec = spec.axles[a]
		var z: float = spec.axle_z()[a]
		for side: int in 2:
			var x: float = ax.track_m * 0.5 * (1.0 if side == 0 else -1.0)
			v._wheel(Vector3(x, g + spec.wheel_radius_m, z), spec.wheel_radius_m, spec.tyre_width_m, ax.dual)
	return v


## Whether exterior part `node_name` shows for `look`: the base markings and
## the chosen decal set, the owned accessories, and the stock bumper unless
## the chrome bumper replaces it.
static func _part_shown(node_name: String, look: TruckLook) -> bool:
	var i: int = node_name.find("_decal_")
	if i >= 0:
		var item: String = node_name.substr(i + 7)
		return item == "base" or item == String(look.decal)
	i = node_name.find("_acc_")
	if i >= 0:
		return look.has(StringName(node_name.substr(i + 5)))
	if node_name.ends_with("_bumper"):
		return not look.has(&"chrome_bumper")
	return true


## The cab interior model: seats, dashboard, sleeper, the hand wheel (moved
## to its own animated node) and the AC unit or the dash fan.
func _add_interior(path: String, look: TruckLook, paint: Color, g: float) -> void:
	var inst: Node3D = (load(path) as PackedScene).instantiate()
	inst.name = &"Interior"
	var steering: MeshInstance3D = null
	var drop: Array[Node] = []
	for n: Node in inst.find_children("*", "MeshInstance3D", true, false):
		var nm: String = String(n.name)
		if nm.ends_with("_steering"):
			steering = n
		elif nm.ends_with("_ac_unit") and not look.ac or nm.ends_with("_dash_fan") and look.ac:
			drop.append(n)
		elif nm.ends_with("_acc_tassels") and not look.has(&"tassels"):
			drop.append(n)
	for n: Node in drop:
		n.get_parent().remove_child(n)
		n.free()
	if steering != null:
		steering.get_parent().remove_child(steering)
		steering.owner = null
		steering_wheel = steering
		steering_wheel.name = &"SteeringWheel"
		_steer_tilt = -WHEEL_TILT_RAD
	inst.position = Vector3(0, g, 0)
	TruckMaterials.apply(inst, paint, paint)
	if steering_wheel != null:
		TruckMaterials.apply(steering_wheel, paint, paint)
	add_child(inst)
	has_model_interior = true


## Paint of the load body's panels: reefers are white, tippers bare steel,
## closed boxes a shade lighter than the cab, open bodies a shade darker.
static func body_paint(bd: Dictionary, paint: Color) -> Color:
	var id: String = String(bd.get("id", ""))
	if bd.get("reefer_unit", false):
		return Color(0.92, 0.92, 0.9)
	if bd.get("tipper", false):
		return Color(0.35, 0.35, 0.37)
	if id.begins_with("tanker"):
		return STEEL
	if id == "bulker":
		return Color(0.85, 0.85, 0.82)
	return paint.lightened(0.15) if bd.get("closed", false) else paint.darkened(0.15)


static var _module_lengths: Dictionary = {}
const BODY_REF_W: float = 2.5
const BODY_MID_L: float = 1.0
const BODY_MODULES_JSON: String = "res://Assets/Bodies/body_modules.json"


## {front_l, rear_l, h} of a body model (written by export_glb.py --body).
static func body_modules(body_id: StringName) -> Dictionary:
	if _module_lengths.is_empty() and FileAccess.file_exists(BODY_MODULES_JSON):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(BODY_MODULES_JSON))
		if d is Dictionary:
			_module_lengths = d
	return _module_lengths.get(String(body_id), {})


## Assembles body model `body_id` (front + repeated 1 m mids + rear) from
## `front_z` back over `length` m, `width` wide, deck top at `deck_y`;
## `h` > 0 rescales its height (trailers). False when there is no model.
func _add_body(body_id: StringName, front_z: float, length: float, width: float, deck_y: float, h: float, paint: Color,
		look: TruckLook, node_name: StringName = &"Body") -> bool:
	var path: String = body_glb_path(body_id)
	var dims: Dictionary = body_modules(body_id)
	if not ResourceLoader.exists(path) or dims.is_empty():
		return false
	var fl: float = float(dims.get("front_l", 0.8))
	var rl: float = float(dims.get("rear_l", 0.5))
	var hm: float = float(dims.get("h", 0.0))
	var sy: float = h / hm if h > 0.0 and hm > 0.0 else 1.0
	var mid_total: float = length - fl - rl
	var n_mid: int = maxi(roundi(mid_total / BODY_MID_L), 1) if mid_total > 0.3 else 0
	var sz_mid: float = mid_total / (n_mid * BODY_MID_L) if n_mid > 0 else 1.0
	var s_end: float = 1.0 if n_mid > 0 else length / maxf(fl + rl, 0.01)
	var root: Node3D = Node3D.new()
	root.name = node_name
	root.position = Vector3(0, deck_y, front_z)
	add_child(root)
	var src: Node = (load(path) as PackedScene).instantiate()
	var prefix: String = "body_%s_" % body_id
	var mods: Dictionary = {}
	for m: String in ["front", "mid", "rear", "legs"]:
		mods[m] = []
	for n: Node in src.find_children("*", "MeshInstance3D", true, false):
		var part: String = String(n.name).trim_prefix(prefix)
		var mod: String = part.get_slice("_", 0)
		if not mods.has(mod) or not _part_shown(part, look):
			continue
		(mods[mod] as Array).append(n)
	var sx: float = width / BODY_REF_W
	var place: Array = [["front", 0.0, s_end]]
	for i: int in n_mid:
		place.append(["mid", fl * s_end + i * BODY_MID_L * sz_mid, sz_mid])
	place.append(["rear", fl * s_end + n_mid * BODY_MID_L * sz_mid, s_end])
	for p: Array in place:
		var holder: Node3D = Node3D.new()
		holder.name = StringName("%s%d" % [p[0], root.get_child_count()])
		holder.position = Vector3(0, 0, -float(p[1]))
		holder.scale = Vector3(sx, sy, float(p[2]))
		root.add_child(holder)
		for n: MeshInstance3D in mods[p[0]]:
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = n.name
			mi.mesh = n.mesh
			mi.transform = n.transform
			var aabb: AABB = n.mesh.get_aabb()
			if String(n.name).contains("_decal_") and aabb.size.z < aabb.size.x:
				# Front/rear-facing art keeps its proportions on a narrower
				# body (it shrinks to the width, centred on its pivot).
				var k: float = minf(sx, sy)
				mi.scale = Vector3(k / sx, k / sy, 1.0)
			holder.add_child(mi)
	src.free()
	TruckMaterials.apply(root, paint, paint)
	return true


## Landing legs / frame helper for trailers: the body model's `legs` module.
func _add_body_module(body_id: StringName, module: String, pos: Vector3, scale_v: Vector3, node_name: StringName) -> void:
	var path: String = body_glb_path(body_id)
	if not ResourceLoader.exists(path):
		return
	var src: Node = (load(path) as PackedScene).instantiate()
	var holder: Node3D = Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.scale = scale_v
	for n: Node in src.find_children("*", "MeshInstance3D", true, false):
		if String(n.name).trim_prefix("body_%s_" % body_id).get_slice("_", 0) == module and not String(n.name).contains("_decal_"):
			var mi: MeshInstance3D = MeshInstance3D.new()
			mi.name = n.name
			mi.mesh = (n as MeshInstance3D).mesh
			mi.transform = (n as MeshInstance3D).transform
			holder.add_child(mi)
	src.free()
	add_child(holder)
	TruckMaterials.apply(holder, STEEL, STEEL)


## Body model id for a trailer: skeletal trailers carry a container, the
## bulker and reefer their own bodies; flat decks share the flatbed. The car
## carrier keeps its built frame (no model).
static func trailer_body_id(t: TrailerSpec) -> StringName:
	if t.id == &"car_carrier":
		return &""
	if t.id.begins_with(&"skeletal"):
		return &"container"
	if t.id == &"cement_bulker":
		return &"bulker"
	if t.id.begins_with(&"reefer"):
		return &"reefer"
	if t.classes.has(&"liquid") or t.id.begins_with(&"tanker"):
		return &"tanker_single"
	if t.body_h_m <= 0.0:
		return &"flatbed"
	return &"container"


static func build_trailer(t: TrailerSpec, paint: Color = Color("4a4f57"), look: TruckLook = null) -> TruckVisual:
	var v: TruckVisual = TruckVisual.new()
	v.name = &"Visual"
	v._radius = t.wheel_radius_m
	if look == null:
		look = TruckLook.new()
	var g: float = -WheelRig.ORIGIN_HEIGHT
	var front_z: float = t.axle_group_x()
	var deck_y: float = g + t.deck_height_m
	var kp_z: float = front_z - t.kingpin_from_front_m
	var leg_z: float = kp_z - t.legs_from_kingpin_m
	var frame_top: float = deck_y - 0.16
	var bid: StringName = trailer_body_id(t)
	var has_frame: bool = v._add_body(&"trailer_frame", front_z, t.length_m, minf(t.width_m, BODY_REF_W), frame_top, 0.0, DARK, look, &"Frame")
	if has_frame:
		var leg_h: float = frame_top - g
		v._add_body_module(&"trailer_frame", "legs", Vector3(0, frame_top, leg_z), Vector3(1.0, leg_h / 1.26, 1.0), &"Legs")
	else:
		v._box(&"Frame", Vector3(t.width_m * 0.9, 0.3, t.length_m), Vector3(0, deck_y - 0.15, front_z - t.length_m * 0.5), DARK)
		for x: float in [0.9, -0.9]:
			v._box(&"Leg", Vector3(0.14, t.deck_height_m - 0.2, 0.14), Vector3(x, g + (t.deck_height_m - 0.2) * 0.5, leg_z), STEEL)
	var bd: Dictionary = TruckCatalog.shared().body(bid) if bid != &"" and bid != &"flatbed" else {"id": String(bid)}
	var placed: bool = bid != &"" and v._add_body(bid, front_z - 0.1, t.length_m - 0.2, t.width_m, deck_y, t.body_h_m,
		body_paint(bd, paint), look)
	if not placed and (t.body_h_m > 0.0 or bid == &""):
		var cls_body: Dictionary = {"h": t.body_h_m, "closed": true}
		if t.classes.has(&"liquid") or t.classes.has(&"bulk") and t.id == &"cement_bulker":
			cls_body["tanker"] = true
		if t.id == &"car_carrier":
			cls_body = {"h": t.body_h_m, "frame": true}
		if t.id.begins_with(&"skeletal"):
			cls_body = {"h": t.body_h_m, "closed": true, "container": true}
		v._load_body(cls_body, t.length_m - 0.2, t.width_m, deck_y, front_z - t.length_m * 0.5, paint)
	v._box(&"Kingpin", Vector3(0.08, 0.1, 0.08), Vector3(0, g + t.plate_height_m - 0.05, kp_z), STEEL)
	if _trailer_tyre == null and ResourceLoader.exists(glb_path(TRAILER_TYRE_FROM)):
		var src: Node = (load(glb_path(TRAILER_TYRE_FROM)) as PackedScene).instantiate()
		for n: Node in src.find_children("*_tyre_dual", "MeshInstance3D", true, false):
			_trailer_tyre = (n as MeshInstance3D).mesh
		src.free()
	v._tyre_dual = _trailer_tyre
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
static var _cab_glass: StandardMaterial3D = null
const GLASS_TINT: Color = Color(0.10, 0.14, 0.16, 0.22)


## Tinted, see-through glazing for the model's _glass mesh (glTF alpha is not
## relied on), double-sided so the windscreen reads from the cab too.
static func glass_material() -> StandardMaterial3D:
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = GLASS_TINT
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.roughness = 0.05
		_glass.metallic = 0.3
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass


## Stage 8 E2: the glazing seen from the driver's seat. From inside, the
## windscreen and side windows cover most of the screen, and the outside
## glass (blended, double-sided, lit, shadow- and fog-sampled) was drawn two
## layers deep over all of it: the owner's E1 benchmark showed the cab view
## costing 15 to 25 ms more GPU time than the chase view with fewer draw
## calls. Here: one layer (only the inner faces, which face away from an
## eye inside the cab), unshaded, no fog. Same tint and alpha; glass
## reflections cannot be seen from inside anyway.
static func cab_glass_material() -> StandardMaterial3D:
	if _cab_glass == null:
		_cab_glass = StandardMaterial3D.new()
		_cab_glass.resource_name = "M_glass_cab_view"
		_cab_glass.albedo_color = GLASS_TINT
		_cab_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_cab_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_cab_glass.cull_mode = BaseMaterial3D.CULL_FRONT
		_cab_glass.disable_fog = true
	return _cab_glass


## Whether the cheap inside glazing is on (the cab camera is active).
var cab_view: bool = false


## Swaps every glazing surface between the outside glass and the cab-view
## glass (ChaseCamera calls this through TruckBody.set_cab_view).
func set_cab_view(on: bool) -> void:
	if on == cab_view:
		return
	cab_view = on
	var from: Material = glass_material() if on else cab_glass_material()
	var to: Material = cab_glass_material() if on else glass_material()
	for n: Node in find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.material_override == from:
			mi.material_override = to
		if mi.mesh == null:
			continue
		for i: int in mi.mesh.get_surface_count():
			if mi.get_surface_override_material(i) == from:
				mi.set_surface_override_material(i, to)


## Steering wheel hub in the visual's frame for a seat point `s`.
static func wheel_position(spec: TruckSpec, s: Vector3, front_z: float) -> Vector3:
	var behind: float = maxf(spec.seat_offset.z - WHEEL_FROM_SEAT_M, WHEEL_MIN_BEHIND_FRONT_M)
	return Vector3(s.x, s.y - 0.12, front_z - behind)


func _interior(spec: TruckSpec, front_z: float, g: float) -> void:
	# Right-hand drive: the driver sits right of centre (-X).
	var off: Vector3 = spec.seat_offset if spec.seat_offset != Vector3.ZERO else Vector3(0.55, 1.85, 0.85)
	var s: Vector3 = Vector3(-off.x, g + off.y, front_z - off.z)
	var w_pos: Vector3 = wheel_position(spec, s, front_z)
	cab_eye = s + Vector3(0, 0.12, 0.05)
	if not has_model:
		_box(&"Seat", Vector3(0.5, 0.12, 0.5), s + Vector3(0, -0.45, -0.1), DARK)
		_box(&"SeatBack", Vector3(0.5, 0.6, 0.1), s + Vector3(0, -0.1, -0.38), DARK)
		_box(&"Dashboard", Vector3(spec.width_m * 0.85, 0.3, 0.35), Vector3(0, s.y - 0.25, front_z - 0.35), DARK)
	_build_cluster(w_pos)
	_build_mirrors(spec, off, front_z, g)
	if steering_wheel != null:
		# The interior model's wheel (_add_interior), placed on the column.
		steering_wheel.position = w_pos
		steering_wheel.rotation = Vector3(_steer_tilt, 0, 0)
		add_child(steering_wheel)
		return
	var wheel: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.2
	torus.outer_radius = 0.24
	wheel.mesh = torus
	wheel.material_override = mat(DARK)
	wheel.position = w_pos
	wheel.rotation = Vector3(_steer_tilt, 0, 0)
	wheel.name = &"SteeringWheel"
	add_child(wheel)
	steering_wheel = wheel


func _build_cluster(w_pos: Vector3) -> void:
	var pod: Node3D = Node3D.new()
	pod.name = &"InstrumentCluster"
	pod.position = Vector3(w_pos.x, w_pos.y + 0.025, w_pos.z + 0.22)
	pod.basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -deg_to_rad(22.0))
	var hood: MeshInstance3D = MeshInstance3D.new()
	hood.name = &"ClusterHood"
	var hbox: BoxMesh = BoxMesh.new()
	hbox.size = Vector3(0.34, 0.115, 0.065)
	hood.mesh = hbox
	hood.material_override = mat(DARK)
	hood.position = Vector3(0.0, 0.0, -0.034)
	pod.add_child(hood)
	var face: MeshInstance3D = MeshInstance3D.new()
	face.name = &"ClusterFace"
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.31, 0.096)
	face.mesh = quad
	face.material_override = _cluster_face_material()
	pod.add_child(face)
	rpm_needle = _make_needle(&"RpmNeedle", Vector3(-0.098, -0.006, 0.0025), 0.032)
	speedo_needle = _make_needle(&"SpeedoNeedle", Vector3(0.0, -0.008, 0.0025), 0.038)
	fuel_needle = _make_needle(&"FuelNeedle", Vector3(0.098, -0.006, 0.0025), 0.027)
	pod.add_child(rpm_needle)
	pod.add_child(speedo_needle)
	pod.add_child(fuel_needle)
	add_child(pod)
	update_gauges(0.0, 0.0, 2600.0, 1.0)


func _make_needle(n_name: StringName, pos: Vector3, length_m: float) -> Node3D:
	var pivot: Node3D = Node3D.new()
	pivot.name = n_name
	pivot.position = pos
	var ptr: MeshInstance3D = MeshInstance3D.new()
	var b: BoxMesh = BoxMesh.new()
	b.size = Vector3(0.0032, length_m, 0.0018)
	ptr.mesh = b
	ptr.position = Vector3(0.0, length_m * 0.42, 0.0)
	ptr.material_override = _needle_material()
	pivot.add_child(ptr)
	return pivot


static func _needle_material() -> StandardMaterial3D:
	if _needle_mat == null:
		_needle_mat = StandardMaterial3D.new()
		_needle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_needle_mat.albedo_color = Color(1.0, 0.30, 0.12)
	return _needle_mat


static func _cluster_face_material() -> StandardMaterial3D:
	if _cluster_mat != null:
		return _cluster_mat
	var w: int = 256
	var h: int = 80
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.06, 0.08, 1.0))
	var dials: Array[Dictionary] = [
		{"cx": 48.0, "cy": 45.0, "r": 29.0, "kind": 0},
		{"cx": 128.0, "cy": 46.0, "r": 33.0, "kind": 1},
		{"cx": 208.0, "cy": 45.0, "r": 25.0, "kind": 2},
	]
	for y: int in h:
		for x: int in w:
			for d: Dictionary in dials:
				var dx: float = float(x) + 0.5 - float(d["cx"])
				var dy: float = float(y) + 0.5 - float(d["cy"])
				var dist: float = sqrt(dx * dx + dy * dy)
				var r: float = float(d["r"])
				if dist > r + 2.0:
					continue
				if dist >= r:
					img.set_pixel(x, y, Color(0.26, 0.29, 0.34, 1.0))
					continue
				img.set_pixel(x, y, Color(0.08, 0.10, 0.13, 1.0))
				if dist < 3.2:
					img.set_pixel(x, y, Color(0.22, 0.24, 0.28, 1.0))
					continue
				# Angle measured clockwise from 12 o'clock (-PI..PI), active sweep [-125°, +125°].
				var ang_deg: float = rad_to_deg(atan2(dx, -dy))
				if absf(ang_deg) > 127.0:
					continue
				var frac: float = (ang_deg + 125.0) / 250.0
				var kind: int = int(d["kind"])
				if dist >= r - 4.5 and dist <= r - 2.2:
					if kind == 0 and frac >= 0.40 and frac <= 0.64:
						img.set_pixel(x, y, Color(0.18, 0.72, 0.34, 1.0))
					elif kind == 0 and frac >= 0.82:
						img.set_pixel(x, y, Color(0.92, 0.20, 0.16, 1.0))
					elif kind == 2 and frac <= 0.16:
						img.set_pixel(x, y, Color(0.95, 0.58, 0.12, 1.0))
				if dist >= r - 7.5 and dist <= r - 1.5:
					var steps: float = 6.0 if kind == 1 else (5.0 if kind == 0 else 4.0)
					var pos_s: float = frac * steps
					var near_major: float = absf(pos_s - roundf(pos_s))
					var near_minor: float = absf(pos_s * 2.0 - roundf(pos_s * 2.0))
					if near_major < 0.045:
						img.set_pixel(x, y, Color(0.92, 0.95, 0.98, 1.0))
					elif dist >= r - 4.8 and near_minor < 0.055:
						img.set_pixel(x, y, Color(0.58, 0.64, 0.70, 1.0))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_cluster_mat = m
	return _cluster_mat


func _build_mirrors(spec: TruckSpec, off: Vector3, front_z: float, g: float) -> void:
	if _default_mirror_mat == null:
		_default_mirror_mat = StandardMaterial3D.new()
		_default_mirror_mat.albedo_color = Color(0.46, 0.54, 0.62)
		_default_mirror_mat.metallic = 0.82
		_default_mirror_mat.roughness = 0.08
	var mini_cab: bool = spec.gvw_kg <= 2500.0
	var heavy_cab: bool = spec.gvw_kg >= 16000.0
	var mh: float = 0.18 if mini_cab else (0.38 if heavy_cab else 0.30)
	var mw: float = 0.13 if mini_cab else 0.19
	var reach: float = 0.12 if mini_cab else 0.20
	var bump_d: float = 0.06 if mini_cab else 0.18
	var hw: float = maxf(spec.width_m, 1.5) * 0.5
	var my: float = g + (off.y - 0.30) + 0.08 + mh * 0.5
	var mz: float = front_z - bump_d - 0.04
	for s: int in [-1, 1]:
		var head: Node3D = Node3D.new()
		head.name = &"MirrorHeadR" if s < 0 else &"MirrorHeadL"
		head.position = Vector3(float(s) * (hw + reach), my, mz)
		head.basis = Basis(Vector3.UP, PI + float(s) * deg_to_rad(22.0))
		var shell: MeshInstance3D = MeshInstance3D.new()
		var sb: BoxMesh = BoxMesh.new()
		sb.size = Vector3(mw + 0.024, mh + 0.024, 0.045)
		shell.mesh = sb
		shell.position = Vector3(0.0, 0.0, -0.024)
		shell.material_override = mat(DARK)
		head.add_child(shell)
		var glass: MeshInstance3D = MeshInstance3D.new()
		glass.name = &"MirrorGlassR" if s < 0 else &"MirrorGlassL"
		var q: QuadMesh = QuadMesh.new()
		q.size = Vector2(mw, mh)
		glass.mesh = q
		glass.position = Vector3(0.0, 0.0, 0.002)
		glass.material_override = _default_mirror_mat
		head.add_child(glass)
		add_child(head)
		if s < 0:
			mirror_right = glass
		else:
			mirror_left = glass


## Updates the 3D cockpit gauges from live truck telemetry.
func update_gauges(speed_kmh: float, rpm: float, max_rpm: float, fuel_frac: float) -> void:
	if speedo_needle != null:
		speedo_needle.rotation.z = lerpf(GAUGE_MIN_RAD, GAUGE_MAX_RAD, clampf(absf(speed_kmh) / 120.0, 0.0, 1.0))
	if rpm_needle != null:
		rpm_needle.rotation.z = lerpf(GAUGE_MIN_RAD, GAUGE_MAX_RAD, clampf(rpm / maxf(max_rpm, 1000.0), 0.0, 1.0))
	if fuel_needle != null:
		fuel_needle.rotation.z = lerpf(GAUGE_MIN_RAD, GAUGE_MAX_RAD, clampf(fuel_frac, 0.0, 1.0))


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
	var tpl: Mesh = _tyre_dual if dual else _tyre_single
	if tpl != null:
		# The model's tyre + rim (+ the inner twin): built on the left side
		# (+X outboard) with its hub at the tyre radius above the origin;
		# the right side is the same turned about Y.
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = &"Tyre"
		mi.mesh = tpl
		var aabb: AABB = tpl.get_aabb()
		var k: float = r / maxf(aabb.size.y * 0.5, 0.01)
		var hub: Vector3 = aabb.get_center()
		mi.scale = Vector3.ONE * k
		mi.position = Vector3(-hub.x, -hub.y, -hub.z) * k
		if center.x < 0.0:
			mi.position.x = -mi.position.x
			mi.rotation = Vector3(0, PI, 0)
		pivot.add_child(mi)
		TruckMaterials.apply(mi, RUBBER, RUBBER)
	else:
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
		steering_wheel.basis = Basis(Vector3.RIGHT, _steer_tilt) * Basis(Vector3.UP, -steer * STEERING_RATIO)
	for i: int in mini(wheel_nodes.size(), rig.wheels.size()):
		var w: WheelRig.Wheel = rig.wheels[i]
		var p: Node3D = wheel_nodes[i]
		var y: float = w.mount.y - _travel + w.compression if not w.lifted else w.mount.y - _travel + 0.2
		p.position = Vector3(w.mount.x, y, w.mount.z)
		_spin[i] = fmod(_spin[i] + w.omega * delta, TAU)
		p.basis = Basis(Vector3.UP, -w.steer) * Basis(Vector3.RIGHT, _spin[i])
